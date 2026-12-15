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
    private static var sessionDirURL: URL?
    private static var workerPID: pid_t?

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

    private static func isWorkerAlive(_ pid: pid_t) -> Bool {
        if kill(pid, 0) == 0 { return true }
        return errno == EPERM
    }

    private static func activeSessionDir() -> URL? {
        lock.lock()
        defer { lock.unlock() }
        guard let dir = sessionDirURL,
              let pid = workerPID,
              isWorkerAlive(pid),
              FileManager.default.fileExists(atPath: dir.appendingPathComponent("ready").path) else {
            return nil
        }
        return dir
    }

    private static func ensureSessionStarted() async throws -> URL {
        if let existing = activeSessionDir() {
            return existing
        }

        let dir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("adobe-downloader-root-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: dir,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )

        let workerURL = dir.appendingPathComponent("worker.sh")
        let readyURL = dir.appendingPathComponent("ready")
        let pidURL = dir.appendingPathComponent("worker.pid")
        let appPID = ProcessInfo.processInfo.processIdentifier

        let workerScript = """
        #!/bin/sh
        SESSION_DIR="$1"
        APP_PID="$2"
        echo $$ > "$SESSION_DIR/worker.pid"
        /usr/bin/touch "$SESSION_DIR/ready"
        while [ ! -f "$SESSION_DIR/stop" ] && /bin/kill -0 "$APP_PID" 2>/dev/null; do
            for req in "$SESSION_DIR"/req-*.sh; do
                [ -e "$req" ] || continue
                base="${req%.sh}"
                if [ ! -e "$base.lock" ]; then
                    : > "$base.lock"
                    /bin/sh "$req" > "$base.out" 2>&1
                    echo $? > "$base.exit"
                    /bin/rm -f "$req" "$base.lock"
                fi
            done
            /bin/sleep 0.05
        done
        /bin/rm -rf "$SESSION_DIR"
        """
        try Data(workerScript.utf8).write(to: workerURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: workerURL.path)

        let launchCmd = "(/bin/sh \(shellQuoted(workerURL.path)) \(shellQuoted(dir.path)) \(appPID) >/dev/null 2>&1 &)"
        do {
            try await runAppleScriptAsAdmin(launchCmd)
        } catch {
            try? FileManager.default.removeItem(at: dir)
            throw error
        }

        for _ in 0..<100 {
            if FileManager.default.fileExists(atPath: readyURL.path),
               let pidStr = try? String(contentsOf: pidURL, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
               let pid = pid_t(pidStr) {
                lock.lock()
                sessionDirURL = dir
                workerPID = pid
                lock.unlock()
                return dir
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }

        try? FileManager.default.removeItem(at: dir)
        throw HelperError.operationFailed("Timed out waiting for administrator session to start.")
    }

    private static func runAppleScriptAsAdmin(_ command: String) async throws {
        try await Task.detached(priority: .userInitiated) {
            let escaped = command
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
            let source = "do shell script \"\(escaped)\" with administrator privileges"
            var errorInfo: NSDictionary?
            guard let script = NSAppleScript(source: source) else {
                throw HelperError.operationFailed("Failed to initialize administrator authorization script.")
            }
            _ = script.executeAndReturnError(&errorInfo)
            if let errorInfo {
                let message = (errorInfo[NSAppleScript.errorMessage] as? String)
                    ?? (errorInfo[NSAppleScript.errorBriefMessage] as? String)
                    ?? "Administrator authorization failed."
                throw HelperError.operationFailed(message)
            }
        }.value
    }

    static func runShell(_ command: String) async throws -> String {
        let dir = try await ensureSessionStarted()
        let id = UUID().uuidString
        let base = dir.appendingPathComponent("req-\(id)")
        let tmpURL = dir.appendingPathComponent("tmp-\(id).sh")
        let reqURL = URL(fileURLWithPath: base.path + ".sh")
        let outURL = URL(fileURLWithPath: base.path + ".out")
        let exitURL = URL(fileURLWithPath: base.path + ".exit")

        try Data((command + "\n").utf8).write(to: tmpURL, options: .atomic)
        try FileManager.default.moveItem(at: tmpURL, to: reqURL)

        defer {
            try? FileManager.default.removeItem(at: outURL)
            try? FileManager.default.removeItem(at: exitURL)
            try? FileManager.default.removeItem(at: reqURL)
        }

        while true {
            try Task.checkCancellation()
            if FileManager.default.fileExists(atPath: exitURL.path),
               let exitRaw = try? String(contentsOf: exitURL, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
               let exitCode = Int32(exitRaw) {
                let output = (try? String(contentsOf: outURL, encoding: .utf8)) ?? ""
                if exitCode != 0 {
                    throw HelperError.operationFailed(output.isEmpty ? "Command exited with code \(exitCode)" : output)
                }
                return output
            }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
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

        let dir = try await ensureSessionStarted()
        let id = UUID().uuidString
        let base = dir.appendingPathComponent("req-\(id)")
        let tmpURL = dir.appendingPathComponent("tmp-\(id).sh")
        let reqURL = URL(fileURLWithPath: base.path + ".sh")
        let outURL = URL(fileURLWithPath: base.path + ".out")
        let exitURL = URL(fileURLWithPath: base.path + ".exit")
        let cancelURL = URL(fileURLWithPath: base.path + ".cancel")

        FileManager.default.createFile(atPath: outURL.path, contents: Data())

        lock.lock()
        activeCancelFileURL = cancelURL
        lock.unlock()
        defer {
            lock.lock()
            if activeCancelFileURL == cancelURL {
                activeCancelFileURL = nil
            }
            lock.unlock()
            try? FileManager.default.removeItem(at: outURL)
            try? FileManager.default.removeItem(at: exitURL)
            try? FileManager.default.removeItem(at: cancelURL)
            try? FileManager.default.removeItem(at: reqURL)
        }

        let env = [
            "\(HDPIMHeadlessInstallRunner.localExecutionEnvironmentKey)=1",
            "\(HDPIMHeadlessInstallRunner.userHomeEnvironmentKey)=\(shellQuoted(userHome))",
            "\(HDPIMHeadlessInstallRunner.cancelFileEnvironmentKey)=\(shellQuoted(cancelURL.path))"
        ].joined(separator: " ")

        let quotedArgs = arguments.map(shellQuoted).joined(separator: " ")
        let scriptContent = "\(env) \(shellQuoted(appExecutable)) \(quotedArgs)\n"
        try Data(scriptContent.utf8).write(to: tmpURL, options: .atomic)
        try FileManager.default.moveItem(at: tmpURL, to: reqURL)

        var offset: UInt64 = 0
        var terminalOutput = ""
        var committed = false
        var cancellationSent = false

        while true {
            if !cancellationSent && (Task.isCancelled || HDPIMOperationContext.cancellation?.isCancelled == true) {
                try? Data("1".utf8).write(to: cancelURL, options: .atomic)
                cancellationSent = true
            }

            if let handle = try? FileHandle(forReadingFrom: outURL) {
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
                let remaining = terminalOutput.trimmingCharacters(in: .whitespacesAndNewlines)
                if remaining == "RESULT|SUCCESS" {
                    committed = true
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
