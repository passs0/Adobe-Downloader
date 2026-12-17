import SwiftUI

struct TipsSheetView: View {
    @StorageValue(\.interfaceLanguage) private var interfaceLanguage
    @ObservedObject private var storage = StorageData.shared
    @EnvironmentObject private var networkManager: NetworkManager
    @Binding var showTipsSheet: Bool
    @Binding var showLanguagePicker: Bool

    var body: some View {
        let _ = interfaceLanguage
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Text("Welcome to Adobe Downloader")
                    .font(.title3.weight(.semibold))
                Text("Default preferences have been configured for your Mac. You can change these anytime in Settings.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)
            .padding(.bottom, 16)

            Form {
                Section {
                    HStack {
                        Toggle("Use Default Language", isOn: Binding(
                            get: { storage.useDefaultLanguage },
                            set: { storage.useDefaultLanguage = $0 }
                        ))
                        Spacer()
                        Text(getLanguageName(code: storage.defaultLanguage))
                            .foregroundStyle(.secondary)
                        Button("Choose…") {
                            showLanguagePicker = true
                        }
                        .controlSize(.small)
                    }

                    HStack {
                        Toggle("Use Default Download Folder", isOn: Binding(
                            get: { storage.useDefaultDirectory },
                            set: { storage.useDefaultDirectory = $0 }
                        ))
                        Spacer()
                        Text(formatPath(storage.defaultDirectory))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Button("Choose…") {
                            selectDirectory()
                        }
                        .controlSize(.small)
                    }

                    Toggle("Ask Before Re-downloading Existing Files", isOn: Binding(
                        get: { storage.confirmRedownload },
                        set: {
                            storage.confirmRedownload = $0
                            NotificationCenter.default.post(name: .storageDidChange, object: nil)
                        }
                    ))

                    HStack {
                        Toggle("Download Apple Silicon Builds", isOn: Binding(
                            get: { storage.downloadAppleSilicon },
                            set: { newValue in
                                storage.downloadAppleSilicon = newValue
                                Task {
                                    await networkManager.fetchProducts()
                                }
                            }
                        ))
                        .disabled(networkManager.isFetchingProducts)
                        Spacer()
                        Text(AppStatics.cpuArchitecture)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)

            Divider()

            HStack {
                Spacer()
                Button("Continue") {
                    showTipsSheet = false
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(width: 500)
    }

    private func formatPath(_ path: String) -> String {
        if path.isEmpty { return "Not Set" }
        return URL(fileURLWithPath: path).lastPathComponent
    }

    private func selectDirectory() {
        let panel = NSOpenPanel()
        panel.title = "Choose Default Download Folder"
        panel.canCreateDirectories = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = false

        if panel.runModal() == .OK {
            storage.defaultDirectory = panel.url?.path ?? "Downloads"
            storage.useDefaultDirectory = true
        }
    }

    private func getLanguageName(code: String) -> String {
        AppStatics.supportedLanguages.first { $0.code == code }?.name ?? code
    }
}
