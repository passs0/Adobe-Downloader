//
//  HDPIMCommand.swift
//  Adobe Downloader
//
//  Created by X1a0He on 2026/03/18.
//

import Foundation
import Darwin

protocol HDPIMCommand {
    var commandName: String { get }

    var commandDetails: String? { get }

    func execute() async throws

    func rollBack() async throws

    func getDeleteEntries() -> [HDPIMDeleteEntry]

    func getPimxCommandFragments() -> [HDPIMPimxCommandFragment]
}

extension HDPIMCommand {
    var commandDetails: String? { nil }

    func getDeleteEntries() -> [HDPIMDeleteEntry] { [] }

    func getPimxCommandFragments() -> [HDPIMPimxCommandFragment] { [] }
}

struct HDPIMShellExecutionResult {
    let output: String
    let exitCode: Int32
}

enum HDPIMCommandError: Int, Error, LocalizedError {
    case success = 0
    case pimxInvalid = 3
    case fileNotFound = 7
    case targetConflict = 9
    case moveFileFailed = 10
    case copyFileFailed = 11
    case createDirectoryFailed = 15
    case getPermissionFailed = 17
    case setPermissionFailed = 18
    case getOwnerFailed = 19
    case setOwnerFailed = 20
    case createSymlinkFailed = 21
    case setDisplayAttributesFailed = 35
    case runProgramFailed = 38
    case fileLockedByProcess = 39
    case registerApplicationFailed = 41
    case patchFailed = 58
    case conflictingProcess = 131
    case xmlHashMismatch = 134
    case backupFailed = 198

    var errorDescription: String? {
        String(format: AppLocalized("HDPIM 命令错误 (%d): %@"), rawValue, description)
    }

    var description: String {
        switch self {
        case .success: return AppLocalized("成功")
        case .pimxInvalid: return AppLocalized("PIMX 无效/损坏")
        case .fileNotFound: return AppLocalized("文件未找到")
        case .targetConflict: return AppLocalized("目标路径冲突")
        case .moveFileFailed: return AppLocalized("无法移动文件")
        case .copyFileFailed: return AppLocalized("无法复制文件")
        case .createDirectoryFailed: return AppLocalized("创建目录失败")
        case .getPermissionFailed: return AppLocalized("无法获取权限")
        case .setPermissionFailed: return AppLocalized("无法设置权限")
        case .getOwnerFailed: return AppLocalized("无法获取所有者")
        case .setOwnerFailed: return AppLocalized("无法设置所有者")
        case .createSymlinkFailed: return AppLocalized("无法创建符号链接")
        case .setDisplayAttributesFailed: return AppLocalized("无法设置显示属性")
        case .runProgramFailed: return AppLocalized("程序运行失败")
        case .fileLockedByProcess: return AppLocalized("文件被进程锁定")
        case .registerApplicationFailed: return AppLocalized("注册应用失败")
        case .patchFailed: return AppLocalized("补丁应用失败")
        case .conflictingProcess: return AppLocalized("冲突进程运行中")
        case .xmlHashMismatch: return AppLocalized("XML 哈希校验失败")
        case .backupFailed: return AppLocalized("备份失败")
        }
    }

    var isFatal: Bool {
        self != .success
    }
}

enum HDPIMCommandExecutor {
    private static var useLocalExecution: Bool {
        ProcessInfo.processInfo.environment[HDPIMHeadlessInstallRunner.localExecutionEnvironmentKey] == "1"
    }

    static func executeShell(_ command: String) async throws -> String {
        if useLocalExecution {
            let result = try await executeLocalShellResult(command)
            if result.exitCode == 0 {
                return result.output.isEmpty ? "Success" : result.output
            }
            return "Error: Command failed with exit code \(result.exitCode): \(result.output)"
        }

        return try await HelperManager.shared.executeShell(command)
    }

    static func executeShellResult(_ command: String) async throws -> HDPIMShellExecutionResult {
        if useLocalExecution {
            return try await executeLocalShellResult(command)
        }

        let marker = "__ADOBE_DOWNLOADER_EXIT_CODE_\(UUID().uuidString.replacingOccurrences(of: "-", with: "_"))__"
        let wrappedCommand = "{ \(command)\n}; __ad_status=$?; printf '\\n\(marker):%d\\n' \"$__ad_status\"; exit 0"
        let output = try await HelperManager.shared.executeShell(wrappedCommand)
        return parseShellResult(output: output, marker: marker)
    }

    static func executeShellChecked(
        _ command: String,
        targetPath: String? = nil,
        onError error: HDPIMCommandError = .moveFileFailed
    ) async throws {
        let result = try await executeShell(command)
        if result.hasPrefix("Error:") {
            print("[HDPIM] Shell command failed: \(command)")
            print("[HDPIM] Error output: \(result)")
            if result.localizedCaseInsensitiveContains("Operation not permitted"),
               let targetPath,
               let bundlePath = HDPIMAppBundlePermissions.enclosingAppBundlePath(for: targetPath) {
                throw HDPIMInstallError.appManagementPermissionRequired([bundlePath])
            }
            throw error
        }
    }

    static func pathExists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: path)
    }

    private static func executeLocalShellResult(_ command: String) async throws -> HDPIMShellExecutionResult {
        try await HDPIMProcessRunner.run(executable: "/bin/sh", arguments: ["-c", command])
    }

    private static func parseShellResult(output: String, marker: String) -> HDPIMShellExecutionResult {
        guard let markerRange = output.range(of: "\(marker):", options: .backwards) else {
            return HDPIMShellExecutionResult(
                output: output.trimmingCharacters(in: .whitespacesAndNewlines),
                exitCode: 0
            )
        }

        let commandOutput = String(output[..<markerRange.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let statusStart = markerRange.upperBound
        let statusTail = output[statusStart...]
        let statusText = statusTail
            .split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .first
            .map(String.init)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "0"
        let exitCode = Int32(statusText) ?? 0

        return HDPIMShellExecutionResult(
            output: commandOutput,
            exitCode: exitCode
        )
    }
}

class HDPIMCommandEngine {

    private let propertyTable: HDPIMPropertyTable

    init(propertyTable: HDPIMPropertyTable) {
        self.propertyTable = propertyTable
    }

    func generateCommands(from descriptors: [PIMXCommandDescriptor]) -> [HDPIMCommand] {
        descriptors.compactMap { descriptor -> HDPIMCommand? in
            switch descriptor {
            case .moveFile(let source, let target, let pimxTarget):
                return MoveFileCommand(source: source, target: target, pimxTargetPath: pimxTarget)
            case .mergeDirectory(let source, let target, let pimxTarget):
                return MergeDirectoryCommand(source: source, target: target, pimxTargetPath: pimxTarget)
            case .copyFile(let source, let target, let pimxTarget):
                return CopyFileCommand(source: source, target: target, pimxTargetPath: pimxTarget)
            case .blindCopy(let source, let target, let pimxTarget):
                return BlindCopyCommand(source: source, target: target, pimxTargetPath: pimxTarget)
            case .createDirectory(let path, let pimxPath):
                return CreateDirectoryCommand(path: path, pimxPath: pimxPath)
            case .deleteFile(let target, _):
                return DeleteFileCommand(target: target)
            case .deleteDirectory(let source, let isRecursiveDelete, let isUserPreferences):
                return DeleteDirectoryCommand(
                    source: source,
                    isRecursiveDelete: isRecursiveDelete,
                    isUserPreferences: isUserPreferences
                )
            case .createSymlink(let source, let target, let pimxTarget):
                return CreateSymlinkCommand(source: source, target: target, pimxTargetPath: pimxTarget)
            case .unlockPath(let path, let active):
                return UnlockPathCommand(path: path, active: active)
            case .localizeFile(let source, let target):
                return LocalizeFileCommand(source: source, target: target)
            case .macAlias(let target, let path, let permanent):
                return MacAliasCommand(target: target, path: path, isPermanent: permanent)
            case .permission(let path, let mode):
                return ChmodCommand(path: path, mode: mode)
            case .owner(let path, let uid, let gid):
                return ChownerCommand(path: path, uid: uid, gid: gid)
            case .runProgram(let execution, let repair, let uninstall):
                return RunProgramCommand(execution: execution, repair: repair, uninstall: uninstall)
            case .registerApplication(let path):
                return RegisterApplicationCommand(path: path)
            case .setDisplayAttributes(let target, let icon):
                return SetDisplayAttributesCommand(target: target, icon: icon)
            case .touch(let path):
                return TouchCommand(path: path)
            case .folderIcon(let folderPath, let iconPath):
                return SetDisplayAttributesCommand(target: folderPath, icon: iconPath)
            }
        }
    }

    func executeAll(
        commands: [HDPIMCommand],
        commandWillExecute: ((HDPIMCommand) throws -> Void)? = nil,
        commandDidExecute: ((HDPIMCommand) -> Void)? = nil,
        progressHandler: ((Int, Int, String) -> Void)? = nil
    ) async throws -> (
        executedCommands: [HDPIMCommand],
        deleteEntries: [HDPIMDeleteEntry],
        pimxFragments: [HDPIMPimxCommandFragment]
    ) {
        var executed: [HDPIMCommand] = []
        var deleteEntries: [HDPIMDeleteEntry] = []
        var pimxFragments: [HDPIMPimxCommandFragment] = []

        for (index, command) in commands.enumerated() {
            progressHandler?(index, commands.count, command.commandName)
            let heartbeatTask = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    if Task.isCancelled { break }
                    let detail = command.commandDetails ?? command.commandName
                    progressHandler?(index, commands.count, String(format: AppLocalized("%@ 正在处理: %@"), command.commandName, detail))
                }
            }

            do {
                try HDPIMOperationContext.checkCancellation()
                try commandWillExecute?(command)
                try await command.execute()
                executed.append(command)
                commandDidExecute?(command)
                try HDPIMOperationContext.checkCancellation()
                heartbeatTask.cancel()
                await heartbeatTask.value
                deleteEntries.append(contentsOf: command.getDeleteEntries())
                pimxFragments.append(contentsOf: command.getPimxCommandFragments())
            } catch {
                heartbeatTask.cancel()
                await heartbeatTask.value
                if error is HDPIMInstallError {
                    throw error
                }
                let cmdError = error as? HDPIMCommandError

                if cmdError?.isFatal ?? true {
                    throw HDPIMInstallError.commandFailed(
                        command: command.commandName,
                        error: error,
                        executedCommands: executed,
                        deleteEntries: deleteEntries,
                        pimxFragments: pimxFragments
                    )
                } else {
                    print("Command '\(command.commandName)' failed (non-fatal): \(error.localizedDescription)")
                }
            }
        }

        return (executed, deleteEntries, pimxFragments)
    }
}

enum HDPIMInstallError: Error, LocalizedError {
    case commandFailed(
        command: String,
        error: Error,
        executedCommands: [HDPIMCommand],
        deleteEntries: [HDPIMDeleteEntry],
        pimxFragments: [HDPIMPimxCommandFragment]
    )
    case extractionFailed(String)
    case pimxNotFound(String)
    case packageNameMismatch(expected: String, actual: String)
    case rollbackFailed(String)
    case databaseError(String)
    case cancelled
    case conflictingProcessDetected([String])
    case hostValidationFailed(String)
    case appManagementPermissionRequired([String])

    var errorDescription: String? {
        switch self {
        case .commandFailed(let cmd, let err, _, _, _):
            return String(format: AppLocalized("安装命令 '%@' 执行失败: %@"), cmd, err.localizedDescription)
        case .extractionFailed(let msg): return String(format: AppLocalized("解压失败: %@"), msg)
        case .pimxNotFound(let path): return String(format: AppLocalized("PIMX 文件不存在: %@"), path)
        case .packageNameMismatch(let expected, let actual):
            return String(format: AppLocalized("包名不匹配: 期望 %@, 实际 %@"), expected, actual)
        case .rollbackFailed(let msg): return String(format: AppLocalized("回滚失败: %@"), msg)
        case .databaseError(let msg): return String(format: AppLocalized("数据库错误: %@"), msg)
        case .cancelled: return AppLocalized("安装已取消")
        case .conflictingProcessDetected(let processes):
            return String(format: AppLocalized("检测到冲突进程正在运行: %@，请关闭后重试"), processes.joined(separator: ", "))
        case .hostValidationFailed(let msg):
            return msg
        case .appManagementPermissionRequired(let bundles):
            let list = bundles.joined(separator: ", ")
            return "macOS App Management permission is required to update or replace \(list). Open System Settings → Privacy & Security → App Management, enable Adobe Downloader (if already listed after an update, remove it with '-' and re-add it), relaunch Adobe Downloader, and retry."
        }
    }
}

enum HDPIMAppBundlePermissions {
    static func enclosingAppBundlePath(for path: String) -> String? {
        let standardized = URL(fileURLWithPath: path).standardizedFileURL.path
        let components = standardized.split(separator: "/", omittingEmptySubsequences: false)
        var current = ""
        for component in components {
            if component.isEmpty {
                if current.isEmpty { current = "/" }
                continue
            }
            current = current == "/" ? "/\(component)" : "\(current)/\(component)"
            if component.lowercased().hasSuffix(".app") {
                return current
            }
        }
        return nil
    }

    static func isOperationNotPermitted(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSPOSIXErrorDomain && nsError.code == Int(EPERM) {
            return true
        }
        if nsError.domain == NSCocoaErrorDomain && nsError.code == NSFileWriteNoPermissionError {
            if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError,
               underlying.domain == NSPOSIXErrorDomain && underlying.code == Int(EPERM) {
                return true
            }
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError,
           isOperationNotPermitted(underlying) {
            return true
        }
        return false
    }

    static func verifyWritableAppBundles(for changes: [HDPIMFileChange]) throws {
        var existingBundles: [String] = []
        var seen = Set<String>()
        for change in changes {
            guard let bundlePath = enclosingAppBundlePath(for: change.path),
                  seen.insert(bundlePath).inserted else {
                continue
            }
            var info = stat()
            if lstat(bundlePath, &info) == 0 {
                existingBundles.append(bundlePath)
            }
        }

        guard !existingBundles.isEmpty else { return }

        var blocked: [String] = []
        for bundlePath in existingBundles {
            if isAppBundleWriteBlocked(at: bundlePath) {
                blocked.append(bundlePath)
            }
        }

        if !blocked.isEmpty {
            throw HDPIMInstallError.appManagementPermissionRequired(blocked)
        }
    }

    /// Automatically cleans up stale rollback artifacts, terminates running processes inside
    /// target `.app` bundles being fully reinstalled, and removes corrupt/partial bundles that
    /// would otherwise block installation.
    static func prepareAndCleanBlockingArtifacts(
        for changes: [HDPIMFileChange],
        fullInstallTargets: Set<String>,
        log: (String) -> Void
    ) {
        var targetBundles: [String] = []
        var seen = Set<String>()
        for change in changes {
            guard let bundlePath = enclosingAppBundlePath(for: change.path),
                  seen.insert(bundlePath).inserted else {
                continue
            }
            var info = stat()
            if lstat(bundlePath, &info) == 0 {
                targetBundles.append(bundlePath)
            }
        }

        guard !targetBundles.isEmpty else { return }

        // 1. Terminate any running processes executing from inside the target .app bundles
        HDPIMConflictingProcessDetector.terminateProcessesInsideBundles(targetBundles, log: log)

        let fm = FileManager.default
        for bundlePath in targetBundles {
            let bundleURL = URL(fileURLWithPath: bundlePath, isDirectory: true)

            // 2. Recursively remove orphaned .adobe-rollback-* / .adobe-restore-* files inside the bundle
            cleanupOrphanedArtifactsRecursively(in: bundleURL, log: log)

            // 3. If this bundle is targeted by a full install or is corrupt (missing its Info.plist or main executable),
            //    proactively remove the old bundle so MoveFile writes cleanly.
            let isFullInstallTarget = fullInstallTargets.contains(bundlePath)
            let isCorrupt = isAppBundleCorrupt(at: bundleURL)
            if isFullInstallTarget || isCorrupt {
                let reason = isCorrupt ? "corrupt or incomplete previous bundle" : "previous bundle before full install"
                do {
                    try fm.removeItem(at: bundleURL)
                    log("[HDPIM Preflight] Removed \(reason): \(bundlePath)")
                } catch {
                    // Best-effort: if macOS App Management blocks removal, verifyWritableAppBundles will surface a clear error.
                    log("[HDPIM Preflight] Could not pre-remove \(bundlePath): \(error.localizedDescription)")
                }
            }
        }
    }

    private static func isAppBundleCorrupt(at bundleURL: URL) -> Bool {
        let infoPlistURL = bundleURL.appendingPathComponent("Contents/Info.plist")
        let macOSDirURL = bundleURL.appendingPathComponent("Contents/MacOS")
        let fm = FileManager.default
        if !fm.fileExists(atPath: infoPlistURL.path) {
            return true
        }
        if let plist = NSDictionary(contentsOf: infoPlistURL),
           let executable = plist["CFBundleExecutable"] as? String,
           !executable.isEmpty {
            let execURL = macOSDirURL.appendingPathComponent(executable)
            if !fm.fileExists(atPath: execURL.path) {
                return true
            }
        }
        return false
    }

    private static func cleanupOrphanedArtifactsRecursively(in directory: URL, log: (String) -> Void) {
        let fm = FileManager.default
        guard let deepEnumerator = fm.enumerator(at: directory, includingPropertiesForKeys: nil) else { return }
        var removedCount = 0
        var toRemove: [URL] = []
        while let item = deepEnumerator.nextObject() as? URL {
            let name = item.lastPathComponent
            if name.hasPrefix(".adobe-rollback-") || name.hasPrefix(".adobe-restore-") {
                toRemove.append(item)
            }
        }
        for item in toRemove.reversed() {
            do {
                try fm.removeItem(at: item)
                removedCount += 1
            } catch {
                // Stop spamming if TCC blocks deletions inside this bundle.
                if isOperationNotPermitted(error) { break }
            }
        }
        if removedCount > 0 {
            log("[HDPIM Preflight] Cleaned up \(removedCount) orphaned rollback artifact(s) in \(directory.lastPathComponent)")
        }
    }

    private static func isAppBundleWriteBlocked(at bundlePath: String) -> Bool {
        let candidates = [
            "\(bundlePath)/Contents/Info.plist",
            "\(bundlePath)/Contents",
            bundlePath
        ]

        for candidate in candidates {
            var info = stat()
            guard lstat(candidate, &info) == 0 else { continue }
            var times = [info.st_atimespec, info.st_mtimespec]
            if utimensat(AT_FDCWD, candidate, &times, AT_SYMLINK_NOFOLLOW) != 0 && errno == EPERM {
                return true
            }
            if lchflags(candidate, info.st_flags) != 0 && errno == EPERM {
                return true
            }
            return false
        }
        return false
    }
}

class TouchCommand: HDPIMCommand {
    let path: String
    var commandName: String { "Touch" }

    init(path: String) {
        self.path = path
    }

    func execute() async throws {
        _ = try await HDPIMCommandExecutor.executeShell("touch \"\(path)\"")
    }

    func rollBack() async throws {  }
}
