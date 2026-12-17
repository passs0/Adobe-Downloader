import SwiftUI

struct ExistingFileAlertView: View {
    @StorageValue(\.interfaceLanguage) private var interfaceLanguage
    let path: URL
    let onUseExisting: () -> Void
    let onRedownload: () -> Void
    let onCancel: () -> Void
    let iconImage: NSImage?

    var body: some View {
        let _ = interfaceLanguage
        VStack(spacing: 0) {
            VStack(spacing: 14) {
                ZStack(alignment: .bottomTrailing) {
                    Group {
                        if let iconImage {
                            Image(nsImage: iconImage)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFit()
                        } else {
                            Image(systemName: "app.fill")
                                .resizable()
                                .scaledToFit()
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 56, height: 56)

                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(.orange)
                        .offset(x: 6, y: 4)
                }

                VStack(spacing: 6) {
                    Text("Installer Already Exists")
                        .font(.headline)

                    Text("An existing installer was found at the location below. You can install using the existing files or download a fresh copy.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button(action: { NSWorkspace.shared.activateFileViewerSelecting([path]) }) {
                    HStack(spacing: 6) {
                        Image(systemName: "folder")
                            .foregroundStyle(.secondary)
                        Text(path.path)
                            .font(.system(size: 12, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(NSColor.controlBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color.secondary.opacity(0.2), lineWidth: 0.5)
                    )
                }
                .buttonStyle(.plain)
                .help("Reveal in Finder")
            }
            .padding(20)

            Divider()

            HStack(spacing: 10) {
                Button("Cancel", action: onCancel)
                    .buttonStyle(.bordered)
                    .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Re-download", action: onRedownload)
                    .buttonStyle(.bordered)

                Button("Use Existing", action: onUseExisting)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(width: 440)
    }
}
