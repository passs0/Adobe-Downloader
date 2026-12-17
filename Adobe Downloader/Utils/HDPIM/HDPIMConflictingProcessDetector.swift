import Foundation
import AppKit
import Darwin

final class HDPIMConflictingProcessDetector {

    static func detectConflictingProcesses(
        conflictingProcesses: [ConflictingProcessInfo]
    ) -> [RunningConflictingProcess] {
        let runningApps = NSWorkspace.shared.runningApplications
        var conflicts: [RunningConflictingProcess] = []
        var matchedPIDs = Set<pid_t>()

        let compiledRegexes: [(ConflictingProcessInfo, NSRegularExpression)] = conflictingProcesses.compactMap { info in
            guard let regex = try? NSRegularExpression(pattern: info.regularExpression) else { return nil }
            return (info, regex)
        }

        for (processInfo, regex) in compiledRegexes {
            for app in runningApps {
                guard let bundleURL = app.bundleURL,
                      let executableURL = app.executableURL else {
                    continue
                }

                let executableName = executableURL.lastPathComponent
                let range = NSRange(executableName.startIndex..., in: executableName)

                if regex.firstMatch(in: executableName, range: range) != nil,
                   matchedPIDs.insert(app.processIdentifier).inserted {
                    conflicts.append(RunningConflictingProcess(
                        processInfo: processInfo,
                        pid: app.processIdentifier,
                        bundlePath: bundleURL.path,
                        executablePath: executableURL.path,
                        canForceKill: processInfo.forceKillAllowed == "true"
                    ))
                }
            }
        }

        let currentPID = getpid()
        for (pid, execPath) in listAllProcessPaths() where pid != currentPID && !matchedPIDs.contains(pid) {
            let executableName = URL(fileURLWithPath: execPath).lastPathComponent
            let range = NSRange(executableName.startIndex..., in: executableName)
            for (processInfo, regex) in compiledRegexes {
                if regex.firstMatch(in: executableName, range: range) != nil,
                   matchedPIDs.insert(pid).inserted {
                    let bundlePath = HDPIMAppBundlePermissions.enclosingAppBundlePath(for: execPath) ?? execPath
                    conflicts.append(RunningConflictingProcess(
                        processInfo: processInfo,
                        pid: pid,
                        bundlePath: bundlePath,
                        executablePath: execPath,
                        canForceKill: processInfo.forceKillAllowed == "true"
                    ))
                    break
                }
            }
        }

        return conflicts
    }

    static func terminateProcesses(_ processes: [RunningConflictingProcess]) -> [RunningConflictingProcess] {
        var remainingProcesses: [RunningConflictingProcess] = []

        for process in processes {
            if let app = NSRunningApplication(processIdentifier: process.pid) {
                if process.canForceKill {
                    app.forceTerminate()
                } else {
                    app.terminate()
                }

                usleep(100_000)

                if app.isTerminated == false {
                    remainingProcesses.append(process)
                }
            } else {
                let signal = process.canForceKill ? SIGKILL : SIGTERM
                _ = Darwin.kill(process.pid, signal)
                usleep(100_000)
                if Darwin.kill(process.pid, 0) == 0 || errno == EPERM {
                    remainingProcesses.append(process)
                }
            }
        }

        return remainingProcesses
    }

    static func terminateProcessesInsideBundles(_ bundlePaths: [String], log: (String) -> Void) {
        let prefixes = bundlePaths.map { path in
            let standardized = URL(fileURLWithPath: path).standardizedFileURL.path
            return standardized.hasSuffix("/") ? standardized : standardized + "/"
        }
        let currentPID = getpid()
        for (pid, execPath) in listAllProcessPaths() where pid != currentPID {
            guard prefixes.contains(where: { execPath.hasPrefix($0) }) else { continue }
            log("[HDPIM Preflight] Stopping running process inside target bundle: \(URL(fileURLWithPath: execPath).lastPathComponent) (PID \(pid))")
            if let app = NSRunningApplication(processIdentifier: pid) {
                app.terminate()
                usleep(200_000)
                if !app.isTerminated {
                    app.forceTerminate()
                    usleep(100_000)
                }
            } else {
                _ = Darwin.kill(pid, SIGTERM)
                usleep(200_000)
                if Darwin.kill(pid, 0) == 0 {
                    _ = Darwin.kill(pid, SIGKILL)
                    usleep(100_000)
                }
            }
        }
    }

    private static func listAllProcessPaths() -> [(pid_t, String)] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(count) + 64)
        let bytes = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        guard bytes > 0 else { return [] }
        let actualCount = Int(bytes) / MemoryLayout<pid_t>.stride
        var results: [(pid_t, String)] = []
        results.reserveCapacity(actualCount)
        var pathBuffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        for index in 0..<actualCount {
            let pid = pids[index]
            guard pid > 0 else { continue }
            let length = proc_pidpath(pid, &pathBuffer, UInt32(pathBuffer.count))
            guard length > 0 else { continue }
            let path = String(cString: pathBuffer)
            if !path.isEmpty {
                results.append((pid, path))
            }
        }
        return results
    }
}

struct RunningConflictingProcess {
    let processInfo: ConflictingProcessInfo
    let pid: pid_t
    let bundlePath: String
    let executablePath: String
    let canForceKill: Bool
}
