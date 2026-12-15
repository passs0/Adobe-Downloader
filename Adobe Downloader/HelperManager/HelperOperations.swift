import Foundation

extension HelperManager {

    func installPackage(
        at packagePath: String,
        target: String = "/"
    ) async throws {
        if isUsingAdminFallback {
            _ = try await AdminPrivilegedRunner.runShell("/usr/sbin/installer -pkg \(AdminPrivilegedRunner.shellQuoted(packagePath)) -target \(AdminPrivilegedRunner.shellQuoted(target))")
            return
        }
        let client = try getClient()
        let operation = HelperOperation.installPackage(
            packagePath: packagePath,
            targetPath: target
        )

        try await withCheckedThrowingContinuation { continuation in
            client.execute(operation) { result in
                switch result {
                case .success:
                    continuation.resume()
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func uninstallPath(_ path: String) async throws {
        if isUsingAdminFallback {
            _ = try await AdminPrivilegedRunner.runShell("/bin/rm -rf -- \(AdminPrivilegedRunner.shellQuoted(path))")
            return
        }
        let client = try getClient()
        let operation = HelperOperation.uninstallPath(path: path)

        try await withCheckedThrowingContinuation { continuation in
            client.execute(operation) { result in
                switch result {
                case .success:
                    continuation.resume()
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func executeHDPIMInstall(
        productDir: String,
        userHome: String,
        executablePath: String? = nil,
        progress: @escaping (String) -> Void
    ) async throws {
        if isUsingAdminFallback {
            try await AdminPrivilegedRunner.runHeadlessHDPIM(
                arguments: [HDPIMHeadlessInstallRunner.installArgument, productDir],
                userHome: userHome,
                executablePath: executablePath,
                progress: progress
            )
            return
        }
        let client = try getClient()
        let operation = HelperOperation.hdpimInstall(
            productDir: productDir,
            userHome: userHome,
            executablePath: executablePath
        )

        try await client.executeInstallation(operation, progress: progress)
    }

    func executeHDPIMUninstall(
        request: HDPIMUninstallHelperRequest,
        userHome: String,
        executablePath: String? = nil,
        progress: @escaping (String) -> Void
    ) async throws {
        if isUsingAdminFallback {
            let payload = try JSONEncoder().encode(request).base64EncodedString()
            try await AdminPrivilegedRunner.runHeadlessHDPIM(
                arguments: [HDPIMHeadlessInstallRunner.uninstallArgument, payload],
                userHome: userHome,
                executablePath: executablePath,
                progress: progress
            )
            return
        }
        let client = try getClient()
        let operation = HelperOperation.hdpimUninstall(
            request: request,
            userHome: userHome,
            executablePath: executablePath
        )

        try await client.executeInstallation(operation, progress: progress)
    }

    func cancelCurrentOperation() async throws {
        if isUsingAdminFallback {
            AdminPrivilegedRunner.requestCancellation()
            return
        }
        let client = try getClient()
        let operation = HelperOperation.cancelOperation

        try await withCheckedThrowingContinuation { continuation in
            client.execute(operation) { result in
                switch result {
                case .success:
                    continuation.resume()
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func executeShell(_ command: String) async throws -> String {
        if isUsingAdminFallback {
            return try await AdminPrivilegedRunner.runShell(command)
        }
        let client = try getClient()
        let operation = HelperOperation.executeShell(command: command)

        return try await withCheckedThrowingContinuation { continuation in
            client.execute(operation) { result in
                switch result {
                case .success(let result):
                    continuation.resume(returning: result.output)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func copyFile(from source: String, to destination: String) async throws {
        if isUsingAdminFallback {
            _ = try await AdminPrivilegedRunner.runShell("/bin/cp -R \(AdminPrivilegedRunner.shellQuoted(source)) \(AdminPrivilegedRunner.shellQuoted(destination))")
            return
        }
        let client = try getClient()
        let operation = HelperOperation.copyFile(
            source: source,
            destination: destination
        )

        try await withCheckedThrowingContinuation { continuation in
            client.execute(operation) { result in
                switch result {
                case .success:
                    continuation.resume()
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func setPermissions(path: String, mode: Int) async throws {
        if isUsingAdminFallback {
            let octal = String(mode, radix: 8)
            _ = try await AdminPrivilegedRunner.runShell("/bin/chmod \(octal) \(AdminPrivilegedRunner.shellQuoted(path))")
            return
        }
        let client = try getClient()
        let operation = HelperOperation.setPermissions(path: path, mode: mode)

        try await withCheckedThrowingContinuation { continuation in
            client.execute(operation) { result in
                switch result {
                case .success:
                    continuation.resume()
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func triggerTCCPrompt() async throws {
        if isUsingAdminFallback {
            return
        }
        let client = try getClient()
        let operation = HelperOperation.triggerTCCPrompt

        try await withCheckedThrowingContinuation { continuation in
            client.execute(operation) { result in
                switch result {
                case .success:
                    continuation.resume()
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

private enum AdminPrivilegedRunner {
    private static let lock = NSLock()
    private static var activeCancelFileURL: URL?

    static func shellQuoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\"'\"'") + "'"
    }

    static func requestCancellation() {
        lock.lock()
        let url = activeCancelFileURL
        lock.unlock()
        if let url {
            try? Data("1".utf8).write(to: url, options: .atomic)
        }
    }

    static func runShell(_ command: String) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let escaped = command
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
            let source = "do shell script \"\(escaped)\" with administrator privileges"
            var errorInfo: NSDictionary?
            guard let script = NSAppleScript(source: source) else {
                throw HelperError.operationFailed("Failed to initialize administrator authorization script.")
            }
            let result = script.executeAndReturnError(&errorInfo)
            if let errorInfo {
                let message = (errorInfo[NSAppleScript.errorMessage] as? String)
                    ?? (errorInfo[NSAppleScript.errorBriefMessage] as? String)
                    ?? "Administrator authorization failed."
                throw HelperError.operationFailed(message)
            }
            return result.stringValue ?? ""
        }.value
    }

    static func runHeadlessHDPIM(
        arguments: [String],
        userHome: String,
        executablePath: String?,
        progress: @escaping (String) -> Void
    ) async throws {
        guard let appExecutable = executablePath ?? Bundle.main.executablePath else {
            throw HelperError.operationFailed("Unable to locate Adobe Downloader executable.")
        }

        let sessionDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("adobe-downloader-admin-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: sessionDir, withIntermediateDirectories: true)

        let logURL = sessionDir.appendingPathComponent("output.log")
        let exitURL = sessionDir.appendingPathComponent("exit.code")
        let cancelURL = sessionDir.appendingPathComponent("cancel.flag")
        FileManager.default.createFile(atPath: logURL.path, contents: Data())

        lock.lock()
        activeCancelFileURL = cancelURL
        lock.unlock()
        defer {
            lock.lock()
            if activeCancelFileURL == cancelURL {
                activeCancelFileURL = nil
            }
            lock.unlock()
            try? FileManager.default.removeItem(at: sessionDir)
        }

        let env = [
            "\(HDPIMHeadlessInstallRunner.localExecutionEnvironmentKey)=1",
            "\(HDPIMHeadlessInstallRunner.userHomeEnvironmentKey)=\(shellQuoted(userHome))",
            "\(HDPIMHeadlessInstallRunner.cancelFileEnvironmentKey)=\(shellQuoted(cancelURL.path))"
        ].joined(separator: " ")

        let quotedArgs = arguments.map(shellQuoted).joined(separator: " ")
        let runnerCmd = "\(env) \(shellQuoted(appExecutable)) \(quotedArgs) > \(shellQuoted(logURL.path)) 2>&1; echo $? > \(shellQuoted(exitURL.path))"
        let launchCmd = "(\(runnerCmd)) >/dev/null 2>&1 &"

        _ = try await runShell(launchCmd)

        var offset: UInt64 = 0
        var terminalOutput = ""
        var committed = false
        var cancellationSent = false

        while true {
            if !cancellationSent && (Task.isCancelled || HDPIMOperationContext.cancellation?.isCancelled == true) {
                try? Data("1".utf8).write(to: cancelURL, options: .atomic)
                cancellationSent = true
            }

            if let handle = try? FileHandle(forReadingFrom: logURL) {
                defer { try? handle.close() }
                try? handle.seek(toOffset: offset)
                let data = (try? handle.readToEnd()) ?? Data()
                if !data.isEmpty {
                    offset += UInt64(data.count)
                    if let chunk = String(data: data, encoding: .utf8), !chunk.isEmpty {
                        terminalOutput += chunk
                        while let newline = terminalOutput.firstIndex(of: "\n") {
                            let line = String(terminalOutput[..<newline]).trimmingCharacters(in: .whitespacesAndNewlines)
                            terminalOutput.removeSubrange(...newline)
                            if line == "RESULT|SUCCESS" { committed = true }
                        }
                        progress(chunk)
                    }
                }
            }

            if FileManager.default.fileExists(atPath: exitURL.path),
               let exitRaw = try? String(contentsOf: exitURL, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
               let exitCode = Int32(exitRaw) {
                if !terminalOutput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    if terminalOutput.trimmingCharacters(in: .whitespacesAndNewlines) == "RESULT|SUCCESS" {
                        committed = true
                    }
                }
                if exitCode != 0 {
                    throw HelperError.installationFailed("Process exited with code \(exitCode)")
                }
                if !committed {
                    throw HelperError.installationFailed("Operation ended without completion confirmation.")
                }
                return
            }

            try await Task.sleep(nanoseconds: 100_000_000)
        }
    }
}
