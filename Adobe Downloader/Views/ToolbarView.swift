import SwiftUI

struct BeautifulSearchField: View {
    @StorageValue(\.interfaceLanguage) private var interfaceLanguage
    @Binding var text: String
    
    var body: some View {
        let _ = interfaceLanguage
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13))
                .foregroundColor(.secondary.opacity(0.7))
            
            TextField(AppLocalized("搜索应用"), text: $text)
                .textFieldStyle(PlainTextFieldStyle())
                .font(.system(size: 13))
            
            if !text.isEmpty {
                Button(action: { text = "" }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary.opacity(0.7))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(NSColor.controlBackgroundColor).opacity(0.3))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.secondary.opacity(0.1), lineWidth: 1)
                )
        )
    }
}

struct FlatToggleStyle: ToggleStyle {
    var onColor: Color = .accentColor
    var offColor: Color = .gray.opacity(0.3)
    var thumbColor: Color = .white

    func makeBody(configuration: Configuration) -> some View {
        Toggle(isOn: configuration.$isOn) {
            configuration.label
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .tint(onColor)
    }
}

struct FlatSegmentedPickerStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.vertical, 4)
            .padding(.horizontal, 1)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(NSColor.windowBackgroundColor).opacity(0.3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.secondary.opacity(0.15), lineWidth: 1)
                    )
            )
    }
}

struct ToolbarView: ToolbarContent {
    @StorageValue(\.interfaceLanguage) private var interfaceLanguage
    @Binding var currentApiVersion: String
    @Binding var showDownloadManager: Bool
    let isRefreshing: Bool
    let downloadTasksCount: Int
    let onRefresh: () -> Void
    let openSettings: () -> Void
    
    var body: some ToolbarContent {
        let _ = interfaceLanguage
        ToolbarItemGroup(placement: .navigation) {
            ToolbarAPIVersionPicker(currentApiVersion: $currentApiVersion)
            .help(AppLocalized("切换 API 版本"))
            .disabled(isRefreshing)
        }
        
        ToolbarItemGroup(placement: .primaryAction) {
            Button(action: { showDownloadManager.toggle() }) {
                ToolbarDownloadButtonLabel(downloadTasksCount: downloadTasksCount)
            }
            .help(downloadTasksCount > 0 ? AppLocalized("Open Download Manager (\(downloadTasksCount) tasks)") : AppLocalized("打开下载管理"))
            
            Button(action: onRefresh) {
                ToolbarRefreshButtonLabel(isRefreshing: isRefreshing)
            }
            .help(isRefreshing ? AppLocalized("正在刷新产品列表") : AppLocalized("刷新产品列表"))
            .disabled(isRefreshing)
            
            Button(action: openSettings) {
                Label(AppLocalized("设置"), systemImage: "gearshape")
            }
            .help(AppLocalized("打开设置"))
        }
    }
}

private struct ToolbarAPIVersionPicker: View {
    @Binding var currentApiVersion: String

    var body: some View {
        Picker("API", selection: $currentApiVersion) {
            Text("v4").tag("4")
            Text("v5").tag("5")
            Text("v6").tag("6")
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }
}

private struct ToolbarRefreshButtonLabel: View {
    @StorageValue(\.interfaceLanguage) private var interfaceLanguage
    let isRefreshing: Bool
    
    var body: some View {
        let _ = interfaceLanguage
        HStack(spacing: 6) {
            if isRefreshing {
                ProgressView()
                    .controlSize(.small)
                Text(AppLocalized("刷新中"))
            } else {
                Label(AppLocalized("刷新"), systemImage: "arrow.clockwise")
            }
        }
    }
}

private struct ToolbarDownloadButtonLabel: View {
    @StorageValue(\.interfaceLanguage) private var interfaceLanguage
    let downloadTasksCount: Int
    
    var body: some View {
        let _ = interfaceLanguage
        HStack(spacing: 6) {
            Label(AppLocalized("下载管理"), systemImage: downloadTasksCount > 0 ? "arrow.down.circle.fill" : "arrow.down.circle")
                .foregroundStyle(downloadTasksCount > 0 ? Color.accentColor : Color.primary)

            if downloadTasksCount > 0 {
                Text(downloadTasksCount.formatted())
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color.accentColor)
            }
        }
    }
}
