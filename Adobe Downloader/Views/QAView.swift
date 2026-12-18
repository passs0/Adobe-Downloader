import SwiftUI

struct QAView: View {
    private let items: [(question: String, answer: String)] = [
        (
            "Why is the Helper tool needed?",
            "The privileged Helper runs installer and cleanup tasks that require administrator permissions without prompting for your password repeatedly."
        ),
        (
            "Why do downloads sometimes fail?",
            "Downloads can fail due to an unstable network connection, Adobe server timeouts, or low disk space. Check your connection and disk space, then retry."
        ),
        (
            "How do I fix a failed installation?",
            "Confirm that Helper is enabled in the Helper tab, ensure you have enough free disk space, and try installing again. If issues persist, re-register Helper."
        ),
        (
            "What if Helper shows as not enabled?",
            "Open the Helper tab to check its status. Click Enable Helper if not registered, or Open Login Items to allow Adobe Downloader under Allow in the Background in System Settings → General → Login Items & Extensions."
        ),
        (
            "Why are IPCBox and HDBox downloaded?",
            "Adobe’s official installer pipeline relies on HDBox for standard app installs and IPCBox for Photoshop-family installs. Enable Helper first so these components can be installed automatically."
        )
    ]

    var body: some View {
        SettingSection("Frequently Asked Questions") {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                DisclosureGroup(item.question) {
                    Text(item.answer)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                        .padding(.bottom, 2)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                if index < items.count - 1 {
                    SettingRowDivider()
                }
            }
        }
        .disclosureGroupStyle(FullRowDisclosureGroupStyle())
    }
}
