import SwiftUI

struct ToolbarView: ToolbarContent {
    @Binding var currentApiVersion: String
    @Binding var showDownloadManager: Bool
    let isRefreshing: Bool
    let downloadTasksCount: Int
    let onRefresh: () -> Void
    let openSettings: () -> Void

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Menu {
                Picker("Catalog Feed", selection: $currentApiVersion) {
                    Text("Catalog v6 (Latest)").tag("6")
                    Text("Catalog v5").tag("5")
                    Text("Catalog v4").tag("4")
                }
            } label: {
                Label("v\(currentApiVersion)", systemImage: "line.3.horizontal.decrease.circle")
            }
            .help("Choose Adobe catalog feed version")
            .disabled(isRefreshing)

            Button(action: { showDownloadManager.toggle() }) {
                ToolbarDownloadButtonLabel(downloadTasksCount: downloadTasksCount)
            }
            .help(downloadTasksCount > 0 ? "Downloads (\(downloadTasksCount))" : "Downloads")

            Button(action: onRefresh) {
                if isRefreshing {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
            }
            .help(isRefreshing ? "Refreshing app catalog…" : "Refresh app catalog")
            .disabled(isRefreshing)

            Button(action: openSettings) {
                Label("Settings", systemImage: "gearshape")
            }
            .help("Settings (⌘,)")
        }
    }
}

private struct ToolbarDownloadButtonLabel: View {
    let downloadTasksCount: Int

    var body: some View {
        HStack(spacing: 4) {
            Label("Downloads", systemImage: downloadTasksCount > 0 ? "arrow.down.circle.fill" : "arrow.down.circle")
                .foregroundStyle(downloadTasksCount > 0 ? Color.accentColor : Color.primary)

            if downloadTasksCount > 0 {
                Text(downloadTasksCount.formatted())
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Color.accentColor)
            }
        }
    }
}
