import SwiftUI
import AppKit

struct HelperStatusSection: View {
    @ObservedObject private var manager = HelperManager.shared
    @State private var showMigrationConfirmation = false
    @State private var showRegistrationConfirmation = false
    @State private var showDiagnostics = false

    var body: some View {
        SettingSection("Privileged Helper") {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SettingsStatusChip(
                        icon: manager.isInstalled ? "checkmark.shield.fill" : "exclamationmark.shield.fill",
                        text: manager.state.title,
                        tint: manager.isInstalled ? .green : .orange
                    )
                    if manager.isBusy { ProgressView().controlSize(.small) }
                    Spacer()
                    Button("Refresh") {
                        Task { await manager.checkStatus() }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(manager.isBusy)
                }

                Text(manager.state.guidance)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !manager.errorDetails.isEmpty {
                    Text(manager.errorDetails)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                }

                if !manager.migrationReport.isEmpty {
                    Text(manager.migrationReport)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }

                HStack(spacing: 8) {
                    if manager.state == .legacyDetected {
                        Button("Migrate Legacy Helper") { showMigrationConfirmation = true }
                            .buttonStyle(.borderedProminent)
                    } else if manager.state == .connectionFailed {
                        Button("Reconnect") { Task { await manager.reconnect() } }
                            .buttonStyle(.borderedProminent)
                    } else if !manager.isInstalled && manager.state != .requiresApproval {
                        Button("Enable Helper") {
                            Task { do { try await manager.install() } catch { } }
                        }
                        .buttonStyle(.borderedProminent)
                    }

                    if manager.state != .adminFallback {
                        Button("Open Login Items") { manager.openBackgroundSettings() }
                            .buttonStyle(.bordered)
                    }

                    if manager.state == .enabled || manager.state == .connectionFailed || manager.state == .registrationFailed {
                        Button("Re-register") { showRegistrationConfirmation = true }
                            .buttonStyle(.bordered)
                    }
                }
                .controlSize(.regular)
                .disabled(manager.isBusy)

                Divider()

                DisclosureGroup("Not listed in Login Items?") {
                    Text("Check the status above first. When approval is required, look for Adobe Downloader under Allow in the Background in System Settings → General → Login Items & Extensions. Adding the app to Open at Login or Full Disk Access does not enable the background helper.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                }

                DisclosureGroup("Diagnostics", isExpanded: $showDiagnostics) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(manager.diagnostics)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .padding(.top, 4)
                        Button("Copy Diagnostics") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(manager.diagnostics, forType: .string)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
            .padding(12)
        }
        .disclosureGroupStyle(FullRowDisclosureGroupStyle())
        .task { await manager.checkStatus() }
        .alert("Migrate Legacy Helper?", isPresented: $showMigrationConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Back Up & Migrate") {
                Task { do { try await manager.migrateLegacyHelper() } catch { } }
            }
        } message: {
            Text("Finish any active install or cleanup first. Administrator permission is required to stop the old helper, back up its files, and register the new version.\n\n" + manager.legacyPaths.joined(separator: "\n"))
        }
        .alert("Re-register Helper?", isPresented: $showRegistrationConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Re-register") {
                Task { do { try await manager.reinstall() } catch { } }
            }
        } message: {
            Text("This stops the current helper service and registers it again. Finish any active install or cleanup first.")
        }
    }
}
