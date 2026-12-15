import Darwin
import Foundation

final class HDPIMPCDCompletion {
    private typealias OpenSession = @convention(c) (UnsafeMutablePointer<UnsafeMutableRawPointer?>, Int32) -> Int32
    private typealias GetDomainDataKeys = @convention(c) (
        UnsafeMutableRawPointer,
        Int32,
        UnsafePointer<CChar>,
        UnsafeMutablePointer<UnsafeMutablePointer<UnsafePointer<CChar>?>?>
    ) -> Int32
    private typealias RemoveDomainData = @convention(c) (
        UnsafeMutableRawPointer, Int32, UnsafePointer<CChar>, UnsafePointer<CChar>
    ) -> Int32
    private typealias SessionOperation = @convention(c) (UnsafeMutableRawPointer) -> Int32

    private static let libraryPath = "/Library/Application Support/Adobe/Adobe Desktop Common/HDBox/HDPIM.dylib"
    private let library: UnsafeMutableRawPointer
    private let openSession: OpenSession
    private let getDomainDataKeys: GetDomainDataKeys
    private let removeDomainData: RemoveDomainData
    private let commitSession: SessionOperation
    private let rollbackSession: SessionOperation
    private let closeSession: SessionOperation
    private var activeSession: UnsafeMutableRawPointer?
    private var unresolvedSessionError: String?

    init() throws {
        guard let library = dlopen(Self.libraryPath, RTLD_NOW | RTLD_LOCAL) else {
            let detail = dlerror().map { String(cString: $0) } ?? "Unknown dylib error"
            throw HDPIMPCDCompletionError("Failed to load HDPIM product registration cleanup API: \(detail)")
        }

        do {
            openSession = try Self.resolve("pcdOpenSessionNoCreate", from: library, as: OpenSession.self)
            getDomainDataKeys = try Self.resolve("pcdGetDomainDataKeys", from: library, as: GetDomainDataKeys.self)
            removeDomainData = try Self.resolve("pcdRemoveDomainData", from: library, as: RemoveDomainData.self)
            commitSession = try Self.resolve("pcdSessionCommit", from: library, as: SessionOperation.self)
            rollbackSession = try Self.resolve("pcdSessionRollback", from: library, as: SessionOperation.self)
            closeSession = try Self.resolve("pcdCloseSession", from: library, as: SessionOperation.self)
            self.library = library
        } catch {
            dlclose(library)
            throw error
        }
    }

    deinit {
        if activeSession == nil {
            dlclose(library)
        }
    }

    func removeProduct(appID: String, leid: String) throws {
        guard activeSession == nil else {
            throw HDPIMPCDCompletionError(unresolvedSessionError ?? "PCD session has not been safely closed; cannot continue cleaning up product registration")
        }

        let subdomains = (appID == leid ? [appID] : [appID, leid]).filter { !$0.isEmpty }
        guard !subdomains.isEmpty else { return }
        guard subdomains.allSatisfy({ !$0.utf8.contains(0) }) else {
            throw HDPIMPCDCompletionError("Product AMT identity contains a null character; stopped cleaning up PCD registration")
        }

        var openedSession: UnsafeMutableRawPointer?
        let openStatus = openSession(&openedSession, 0)
        activeSession = openedSession
        guard openStatus == 0 else {
            if openStatus == 8, openedSession == nil { return }
            let detail = "Failed to open existing PCD session (status \(openStatus))"
            if openedSession != nil {
                // 打开失败的非空句柄可能尚未初始化，不能调用事务或关闭接口。
                let failure = "\(detail); returned a session in an unknown state; keeping connection and dylib open until the current uninstall process exits"
                unresolvedSessionError = failure
                throw HDPIMPCDCompletionError(failure)
            }
            throw HDPIMPCDCompletionError(detail)
        }
        guard let session = openedSession else {
            throw HDPIMPCDCompletionError("PCD API reported open succeeded, but did not return a session")
        }

        do {
            let entries = try subdomains.map { subdomain in
                (subdomain: subdomain, keys: try copyKeys(session: session, subdomain: subdomain))
            }
            for entry in entries {
                for key in entry.keys {
                    let status = entry.subdomain.withCString { subdomainPointer in
                        key.withCString { keyPointer in
                            removeDomainData(session, 1, subdomainPointer, keyPointer)
                        }
                    }
                    try Self.requireSuccess(status, operation: "Remove PCD registration key for this product")
                }
            }
            try Self.requireSuccess(commitSession(session), operation: "Commit PCD registration cleanup for this product")
        } catch {
            let originalFailure = error.localizedDescription
            let rollbackStatus = rollbackSession(session)
            guard rollbackStatus == 0 else {
                // close 会再次提交；回滚失败时必须连同动态库保留到进程退出。
                let failure = "\(originalFailure); PCD rollback failed (status \(rollbackStatus)); keeping connection and dylib open until the current uninstall process exits"
                unresolvedSessionError = failure
                throw HDPIMPCDCompletionError(failure)
            }
            let closeStatus = closeSession(session)
            if closeStatus == 0 {
                activeSession = nil
                throw HDPIMPCDCompletionError("\(originalFailure); PCD changes have been rolled back")
            }
            let failure = "\(originalFailure); PCD changes were rolled back, but closing session failed (status \(closeStatus)); stopped subsequent registration cleanup"
            unresolvedSessionError = failure
            throw HDPIMPCDCompletionError(failure)
        }

        let closeStatus = closeSession(session)
        guard closeStatus == 0 else {
            let failure = "PCD registration cleanup for this product was committed, but closing session failed (status \(closeStatus)); stopped subsequent registration cleanup"
            unresolvedSessionError = failure
            throw HDPIMPCDCompletionError(failure)
        }
        activeSession = nil
    }

    private func copyKeys(session: UnsafeMutableRawPointer, subdomain: String) throws -> [String] {
        var keyList: UnsafeMutablePointer<UnsafePointer<CChar>?>?
        let status = subdomain.withCString { pointer in
            getDomainDataKeys(session, 1, pointer, &keyList)
        }
        guard status == 0 || status == 8 else {
            throw HDPIMPCDCompletionError("Failed to enumerate PCD registration keys for this product (status \(status))")
        }
        guard let keyList else {
            throw HDPIMPCDCompletionError("PCD API did not return a valid registration key list")
        }
        if status == 8 {
            guard keyList.pointee == nil else {
                throw HDPIMPCDCompletionError("PCD API reported an empty result, but returned a non-empty registration key list")
            }
            return []
        }

        // 原数组和字符串属于 session；复制后执行删除，不释放原生内存。
        var keys: [String] = []
        var index = 0
        while let keyPointer = keyList[index] {
            guard let key = String(validatingUTF8: keyPointer) else {
                throw HDPIMPCDCompletionError("PCD registration key is not valid UTF-8; stopped cleanup")
            }
            keys.append(key)
            index += 1
        }
        return keys
    }

    private static func requireSuccess(_ status: Int32, operation: String) throws {
        guard status == 0 else {
            throw HDPIMPCDCompletionError("\(operation) failed (status \(status))")
        }
    }

    private static func resolve<T>(_ name: String, from library: UnsafeMutableRawPointer, as type: T.Type) throws -> T {
        guard let symbol = dlsym(library, name) else {
            throw HDPIMPCDCompletionError("Current HDPIM is missing product registration cleanup API \(name)")
        }
        return unsafeBitCast(symbol, to: type)
    }
}

private struct HDPIMPCDCompletionError: LocalizedError {
    let errorDescription: String?

    init(_ description: String) {
        errorDescription = description
    }
}
