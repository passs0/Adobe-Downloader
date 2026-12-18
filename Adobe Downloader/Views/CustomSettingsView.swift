import SwiftUI

struct CustomSettingsView: View {
    @State private var selectedTab: SettingsTab = .general
    @StateObject private var cleanupViewModel = CleanupViewModel()
    @Environment(\.dismiss) private var dismiss

    enum SettingsTab: String, CaseIterable, Identifiable {
        case general
        case helper
        case cleanup
        case qa
        case about

        var id: String { rawValue }

        var title: String {
            switch self {
            case .general: return "General"
            case .helper:  return "Helper"
            case .cleanup: return "Cleanup"
            case .qa:      return "FAQ"
            case .about:   return "About"
            }
        }

        var icon: String {
            switch self {
            case .general: return "gearshape"
            case .helper:  return "lock.shield"
            case .cleanup: return "trash"
            case .qa:      return "questionmark.circle"
            case .about:   return "info.circle"
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                List(SettingsTab.allCases, selection: $selectedTab) { tab in
                    Label(tab.title, systemImage: tab.icon)
                        .tag(tab)
                }
                .listStyle(.sidebar)
                .frame(width: 184)

                Divider()

                ScrollView {
                    content
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .top)
                        .id(selectedTab)
                }
                .background(Color(nsColor: .windowBackgroundColor))
            }

            Divider()

            HStack {
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.bar)
        }
        .frame(
            minWidth: 720,
            idealWidth: 780,
            maxWidth: 1080,
            minHeight: 540,
            idealHeight: 620,
            maxHeight: 880
        )
        .onAppear {
            selectedTab = .general
        }
    }

    @ViewBuilder
    private var content: some View {
        switch selectedTab {
        case .general:
            GeneralSettingsView()
        case .helper:
            HelperView()
        case .cleanup:
            CleanupView(viewModel: cleanupViewModel)
        case .qa:
            QAView()
        case .about:
            AboutAppView()
        }
    }
}
