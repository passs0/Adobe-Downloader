import SwiftUI

struct CleanConfigView: View {
    @State private var showConfirmation = false
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var chipInfo: String = ""
    @State private var helperStatus: PrivilegedHelperAdapter.HelperStatus = .noFound

    private static let systemBuild: String = {
        var size = 0
        guard sysctlbyname("kern.osversion", nil, &size, nil, 0) == 0, size > 0 else {
            return ""
        }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("kern.osversion", &buffer, &size, nil, 0) == 0 else {
            return ""
        }
        return String(cString: buffer)
    }()

    private var systemVersionText: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let versionNumber = "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
        guard !Self.systemBuild.isEmpty else { return "macOS \(versionNumber)" }
        return "macOS \(versionNumber) (\(Self.systemBuild))"
    }

    private func getChipInfo() -> String {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        var machine = [CChar](repeating: 0, count: size)
        sysctlbyname("machdep.cpu.brand_string", &machine, &size, nil, 0)
        let chipName = String(cString: machine)

        if chipName.contains("Apple") {
            return chipName
        } else {
            return chipName.components(separatedBy: "@")[0].trimmingCharacters(in: .whitespaces)
        }
    }

    var body: some View {
        SettingSection("System & Reset") {
            SettingRow(
                title: systemVersionText,
                subtitle: chipInfo.isEmpty ? "Loading hardware info…" : chipInfo,
                icon: "desktopcomputer",
                iconTint: .secondary
            ) {
                EmptyView()
            }

            SettingRowDivider()

            SettingRow(
                title: "Reset App",
                subtitle: "Clears all Adobe Downloader preferences and quits the app.",
                icon: "arrow.counterclockwise",
                iconTint: .red
            ) {
                Button("Reset…", role: .destructive) {
                    showConfirmation = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .alert("Reset Adobe Downloader?", isPresented: $showConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Reset & Quit", role: .destructive) {
                cleanConfig()
            }
        } message: {
            Text("This clears all app settings and quits Adobe Downloader.")
        }
        .alert("Reset Status", isPresented: $showAlert) {
            Button("OK") { }
        } message: {
            Text(alertMessage)
        }
        .onAppear {
            chipInfo = getChipInfo()
        }
        .task {
            PrivilegedHelperAdapter.shared.getHelperStatus { status in
                helperStatus = status
            }
        }
    }

    private func cleanConfig() {
        do {
            let downloadsURL = try FileManager.default.url(
                for: .downloadsDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: false
            )
            let scriptURL = downloadsURL.appendingPathComponent("clean-config.sh")

            guard let scriptPath = Bundle.main.path(forResource: "clean-config", ofType: "sh"),
                  let scriptContent = try? String(contentsOfFile: scriptPath, encoding: .utf8) else {
                throw NSError(
                    domain: "ScriptError",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "Couldn’t read the reset script."]
                )
            }

            try scriptContent.write(to: scriptURL, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

            if helperStatus == .installed {
                PrivilegedHelperAdapter.shared.executeCommand("open -a Terminal \(scriptURL.path)") { output in
                    if output.starts(with: "Error") {
                        alertMessage = "Failed to reset configuration: \(output)"
                        showAlert = true
                    } else {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            exit(0)
                        }
                    }
                }
            } else {
                let terminalURL = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
                NSWorkspace.shared.open(
                    [scriptURL],
                    withApplicationAt: terminalURL,
                    configuration: NSWorkspace.OpenConfiguration()
                ) { _, error in
                    if let error = error {
                        alertMessage = "Failed to open Terminal: \(error.localizedDescription)"
                        showAlert = true
                        return
                    }

                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        exit(0)
                    }
                }
            }
        } catch {
            alertMessage = "Failed to reset configuration: \(error.localizedDescription)"
            showAlert = true
        }
    }
}

struct CleanupLog: Identifiable {
    let id = UUID()
    let timestamp: Date
    let command: String
    let status: LogStatus
    let message: String

    enum LogStatus {
        case running
        case success
        case error
        case cancelled
    }

    static func getCleanupDescription(for command: String) -> String {
        if let title = command.components(separatedBy: " | [Cleanup]").first,
           title != command,
           !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return title
        }

        if command.contains("Library/Logs") || command.contains("DiagnosticReports") {
            if command.contains("Adobe Creative Cloud") {
                return "Cleaning Creative Cloud logs…"
            } else if command.contains("CrashReporter") {
                return "Cleaning crash reports…"
            } else {
                return "Cleaning application logs…"
            }
        } else if command.contains("Library/Caches") {
            return "Cleaning cache files…"
        } else if command.contains("Library/Preferences") {
            return "Cleaning preference files…"
        } else if command.contains("Applications") {
            if command.contains("Creative Cloud") {
                return "Removing Creative Cloud app…"
            } else {
                return "Removing Adobe applications…"
            }
        } else if command.contains("LaunchAgents") || command.contains("LaunchDaemons") {
            return "Removing launch services…"
        } else if command.contains("security") {
            return "Cleaning keychain entries…"
        } else if command.contains("AdobeGenuineClient") || command.contains("AdobeGCClient") {
            return "Removing Adobe Genuine Service…"
        } else if command.contains("hosts") {
            return "Cleaning hosts entries…"
        } else if command.contains("kill") {
            return "Stopping Adobe processes…"
        } else if command.contains("receipts") {
            return "Cleaning installer receipts…"
        } else {
            return "Cleaning remaining files…"
        }
    }
}
