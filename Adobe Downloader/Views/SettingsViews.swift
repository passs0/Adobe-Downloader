//
//  SettingsViews.swift
//
//  Created by X1a0He on 2024/10/30.
//

import SwiftUI
import Combine


private enum AboutViewConstants {
    static let appIconSize: CGFloat = 96
    static let titleFontSize: CGFloat = 18
    static let subtitleFontSize: CGFloat = 14
    static let linkFontSize: CGFloat = 14
    static let licenseFontSize: CGFloat = 12

    static let verticalSpacing: CGFloat = 12
    static let formPadding: CGFloat = 8

    static let links: [(title: String, url: String)] = [
        ("GitHub: passs0/Adobe-Downloader", "https://github.com/passs0/Adobe-Downloader"),
        ("Upstream: X1a0He/Adobe-Downloader", "https://github.com/X1a0He/Adobe-Downloader"),
    ]
}

struct SettingSection<Content: View>: View {
    let title: String
    let footer: String?
    @ViewBuilder let content: () -> Content

    init(_ title: String, footer: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.secondary.opacity(0.9))
                .padding(.horizontal, 4)

            VStack(spacing: 0) {
                content()
            }
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 0.5)
            )

            if let footer = footer {
                Text(footer)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary.opacity(0.75))
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
            }
        }
    }
}

struct SettingRow<Trailing: View>: View {
    let title: String
    let subtitle: String?
    let icon: String?
    let iconTint: Color?
    @ViewBuilder let trailing: () -> Trailing

    init(
        title: String,
        subtitle: String? = nil,
        icon: String? = nil,
        iconTint: Color? = nil,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.iconTint = iconTint
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            if let icon = icon {
                ZStack {
                    RoundedRectangle(cornerRadius: 5)
                        .fill((iconTint ?? .secondary).opacity(0.14))
                        .frame(width: 22, height: 22)
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(iconTint ?? .secondary)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13))
                    .foregroundColor(.primary.opacity(0.9))
                if let subtitle = subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary.opacity(0.75))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }
}

struct SettingRowDivider: View {
    var body: some View {
        Divider()
            .padding(.horizontal, 12)
            .opacity(0.5)
    }
}

struct SettingsStatusChip: View {
    let icon: String?
    let text: String
    let tint: Color

    init(icon: String? = nil, text: String, tint: Color = .secondary) {
        self.icon = icon
        self.text = text
        self.tint = tint
    }

    var body: some View {
        HStack(spacing: 4) {
            if let icon = icon {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(tint)
            }
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(tint.opacity(0.9))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(
            Capsule().fill(tint.opacity(0.12))
        )
        .overlay(
            Capsule().strokeBorder(tint.opacity(0.22), lineWidth: 0.5)
        )
    }
}

enum FullDiskAccessPermission {
    static var isGranted: Bool {
        protectedProbePaths.contains { canAccessProtectedPath($0) }
    }

    static func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    static func helperIsGranted() async -> Bool? {
        do {
            let output = try await HelperManager.shared.executeShell(helperProbeCommand)
            return output.trimmingCharacters(in: .whitespacesAndNewlines) == "granted"
        } catch {
            return nil
        }
    }

    private static var helperProbeCommand: String {
        let checks = protectedProbePaths.map { path in
            let quotedPath = shellQuoted(path)
            return "p=\(quotedPath); if [ -e \"$p\" ]; then if [ -d \"$p\" ]; then /bin/ls \"$p\" >/dev/null 2>&1 && /bin/echo granted && exit 0; else /bin/cat \"$p\" >/dev/null 2>&1 && /bin/echo granted && exit 0; fi; fi"
        }
        return (checks + ["/bin/echo denied"]).joined(separator: "; ")
    }

    private static var protectedProbePaths: [String] {
        let home = NSHomeDirectory()
        return [
            "\(home)/Library/Application Support/com.apple.TCC/TCC.db",
            "\(home)/Library/Safari",
            "\(home)/Library/Messages",
            "\(home)/Library/Mail",
            "\(home)/Library/Containers/com.apple.Safari"
        ]
    }

    private static func canAccessProtectedPath(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) else {
            return false
        }

        if isDirectory.boolValue {
            return (try? FileManager.default.contentsOfDirectory(atPath: path)) != nil
        }

        guard let handle = FileHandle(forReadingAtPath: path) else {
            return false
        }

        try? handle.close()
        return true
    }

    private static func shellQuoted(_ value: String) -> String {
        "'\(value.replacingOccurrences(of: "'", with: "'\\''"))'"
    }
}

enum AppManagementPermission {
    static func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_SystemPolicyAppBundles") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}

struct X1a0HeCCInstallStatus {
    let isInstalled: Bool
    let hdBoxVersion: String
    let ipcBoxVersion: String
    let hasComponents: Bool
    let issues: [String]

    var statusText: String {
        isInstalled ? AppLocalized("已安装") : (hasComponents ? AppLocalized("组件不完整") : AppLocalized("未安装"))
    }

    var statusIcon: String {
        isInstalled ? "checkmark.circle.fill" : "xmark.circle.fill"
    }

    var statusTint: Color {
        isInstalled ? .green : .orange
    }

    var subtitle: String {
        guard isInstalled else {
            return hasComponents ? (issues.first ?? AppLocalized("组件不完整")) : AppLocalized("下载 HDBox 和 IPCBox 组件")
        }

        return "HDBox \(displayVersion(hdBoxVersion)) / IPCBox \(displayVersion(ipcBoxVersion))"
    }

    static func detect() -> X1a0HeCCInstallStatus {
        let components = X1a0HeCCComponents.inspect()
        return X1a0HeCCInstallStatus(
            isInstalled: components.allSatisfy(\.isComplete),
            hdBoxVersion: components.first { $0.name == "HDBox" }?.version ?? "",
            ipcBoxVersion: components.first { $0.name == "IPCBox" }?.version ?? "",
            hasComponents: components.contains { $0.present },
            issues: components.flatMap(\.issues)
        )
    }

    private func displayVersion(_ version: String) -> String {
        version.isEmpty ? AppLocalized("未知 Setup 组件版本号") : version
    }

}

struct ExternalLinkView: View {
    let title: String
    let url: String

    var body: some View {
        Link(title, destination: URL(string: url)!)
            .font(.system(size: AboutViewConstants.linkFontSize))
            .foregroundColor(.blue)
    }
}

struct HelperView: View {
    var body: some View {
        HelperStatusSection()
            .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

struct AboutAppView: View {
    @StorageValue(\.interfaceLanguage) private var interfaceLanguage
    @State private var debugTapCount = 0
    @State private var showDebugRestartAlert = false

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown"
    }

    var body: some View {
        let _ = interfaceLanguage
        VStack(alignment: .leading, spacing: 20) {
            SettingSection(AppLocalized("关于 Adobe Downloader")) {
                VStack(spacing: 14) {
                    ZStack(alignment: .bottomTrailing) {
                        Image(nsImage: NSApp.applicationIconImage)
                            .resizable()
                            .frame(width: AboutViewConstants.appIconSize, height: AboutViewConstants.appIconSize)

                        if AppDebugMode.isEnabled {
                            Text("DEBUG")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundColor(.black)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.yellow))
                                .offset(x: 5, y: 3)
                        }
                    }
                    .frame(width: AboutViewConstants.appIconSize, height: AboutViewConstants.appIconSize)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        handleDebugIconTap()
                    }

                    VStack(spacing: 4) {
                        Text("Adobe Downloader \(appVersion)")
                            .font(.system(size: AboutViewConstants.titleFontSize, weight: .semibold))
                        Text("Maintained by passs0 · Upstream by X1a0He")
                            .font(.system(size: AboutViewConstants.subtitleFontSize))
                            .foregroundColor(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 12)
                .padding(.vertical, 16)
            }

            SettingSection(AppLocalized("相关链接")) {
                VStack(spacing: 0) {
                    ForEach(Array(AboutViewConstants.links.enumerated()), id: \.offset) { idx, link in
                        HStack(spacing: 10) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 5)
                                    .fill(Color.blue.opacity(0.14))
                                    .frame(width: 22, height: 22)
                                Image(systemName: idx == 0 ? "chevron.left.forwardslash.chevron.right" : "arrow.triangle.branch")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.blue)
                            }
                            ExternalLinkView(title: link.title, url: link.url)
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)

                        if idx < AboutViewConstants.links.count - 1 {
                            SettingRowDivider()
                        }
                    }
                }
            }

            HStack {
                Spacer()
                Text(AppLocalized("GNU 通用公共许可证 GPL v3."))
                    .font(.system(size: AboutViewConstants.licenseFontSize))
                    .foregroundColor(.secondary.opacity(0.75))
                Spacer()
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .alert(AppLocalized("调试模式已开启"), isPresented: $showDebugRestartAlert) {
            Button(AppLocalized("确定")) {
                AppDebugMode.restartApplication()
            }
        } message: {
            Text(AppLocalized("需要重启 Adobe Downloader 后生效。"))
        }
    }

    private func handleDebugIconTap() {
        debugTapCount += 1

        guard debugTapCount >= 5 else {
            return
        }

        debugTapCount = 0
        AppDebugMode.requestNextLaunch()
        showDebugRestartAlert = true
    }
}

struct PulsingCircle: View {
    let color: Color
    @State private var isAnimating = false

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.15))
                .frame(width: isAnimating ? 20 : 8, height: isAnimating ? 20 : 8)
                .opacity(isAnimating ? 0 : 0.8)
                .animation(
                    .easeOut(duration: 2.5)
                    .repeatForever(autoreverses: false),
                    value: isAnimating
                )

            Circle()
                .fill(color.opacity(0.3))
                .frame(width: isAnimating ? 14 : 6, height: isAnimating ? 14 : 6)
                .opacity(isAnimating ? 0 : 0.7)
                .animation(
                    .easeOut(duration: 2.0)
                    .delay(0.4)
                    .repeatForever(autoreverses: false),
                    value: isAnimating
                )

            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
                .scaleEffect(isAnimating ? 1.15 : 1.0)
                .opacity(0.95)
                .animation(
                    .easeInOut(duration: 1.8)
                    .repeatForever(autoreverses: true),
                    value: isAnimating
                )

            Circle()
                .fill(
                    RadialGradient(
                        gradient: Gradient(colors: [
                            color.opacity(0.8),
                            color.opacity(0.3),
                            Color.clear
                        ]),
                        center: .center,
                        startRadius: 1,
                        endRadius: 4
                    )
                )
                .frame(width: 8, height: 8)
                .scaleEffect(isAnimating ? 1.3 : 0.8)
                .opacity(isAnimating ? 0.6 : 1.0)
                .animation(
                    .easeInOut(duration: 2.2)
                    .repeatForever(autoreverses: true),
                    value: isAnimating
                )
        }
        .frame(width: 16, height: 16)
        .onAppear {
            withAnimation {
                isAnimating = true
            }
        }
        .onDisappear {
            isAnimating = false
        }
    }
}

@MainActor
final class GeneralSettingsViewModel: ObservableObject {
    @Published var isDownloadingSetup = false
    @Published var setupDownloadProgress = 0.0
    @Published var setupDownloadStatus = ""
    @Published var ccInstallStatus = X1a0HeCCInstallStatus.detect()
    @Published var showAlert = false
    @Published var alertMessage = ""
    @Published var isSuccess = false
    @Published var showLanguagePicker = false
    @Published var showDownloadOnlyConfirmAlert = false
    @Published var helperConnectionStatus: HelperConnectionStatus = .disconnected
    @Published var fullDiskAccessGranted = FullDiskAccessPermission.isGranted
    @Published var helperFullDiskAccessGranted: Bool?
    @Published var isCheckingHelperFullDiskAccess = false
    @Published var downloadAppleSilicon: Bool {
        didSet {
            StorageData.shared.downloadAppleSilicon = downloadAppleSilicon
        }
    }

    var defaultLanguage: String {
        get { StorageData.shared.defaultLanguage }
        set { StorageData.shared.defaultLanguage = newValue }
    }

    var defaultDirectory: String {
        get { StorageData.shared.defaultDirectory }
        set { StorageData.shared.defaultDirectory = newValue }
    }

    var useDefaultLanguage: Bool {
        get { StorageData.shared.useDefaultLanguage }
        set { StorageData.shared.useDefaultLanguage = newValue }
    }

    var useDefaultDirectory: Bool {
        get { StorageData.shared.useDefaultDirectory }
        set { StorageData.shared.useDefaultDirectory = newValue }
    }

    var confirmRedownload: Bool {
        get { StorageData.shared.confirmRedownload }
        set {
            StorageData.shared.confirmRedownload = newValue
            objectWillChange.send()
        }
    }

    var deleteCompletedTasksWithFiles: Bool {
        get { StorageData.shared.deleteCompletedTasksWithFiles }
        set {
            StorageData.shared.deleteCompletedTasksWithFiles = newValue
            objectWillChange.send()
        }
    }

    var maxConcurrentDownloads: Int {
        get { StorageData.shared.maxConcurrentDownloads }
        set {
            StorageData.shared.maxConcurrentDownloads = newValue
            objectWillChange.send()
        }
    }

    @Published var automaticallyChecksForUpdates: Bool

    @Published var isCancelled = false

    private var cancellables = Set<AnyCancellable>()

    enum HelperConnectionStatus {
        case connected
        case connecting
        case disconnected
    }

    init() {
        self.automaticallyChecksForUpdates = AppUpdateChecker.shared.automaticallyChecksForUpdates
        self.downloadAppleSilicon = StorageData.shared.downloadAppleSilicon

        self.helperConnectionStatus = .connecting

        PrivilegedHelperAdapter.shared.$connectionState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                switch state {
                case .connected:
                    self?.helperConnectionStatus = .connected
                case .disconnected:
                    self?.helperConnectionStatus = .disconnected
                case .connecting:
                    self?.helperConnectionStatus = .connecting
                }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: .storageDidChange)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
    }

    deinit {
        cancellables.removeAll()
    }

    func updateAutomaticallyChecksForUpdates(_ newValue: Bool) {
        automaticallyChecksForUpdates = newValue
        AppUpdateChecker.shared.automaticallyChecksForUpdates = newValue
    }

    func cancelDownload() {
        isCancelled = true
    }

    func refreshCCInstallStatus() {
        ccInstallStatus = X1a0HeCCInstallStatus.detect()
    }

    func refreshFullDiskAccessStatus() {
        refreshAppFullDiskAccessStatus()
        refreshHelperFullDiskAccessStatus()
    }

    func refreshAppFullDiskAccessStatus() {
        fullDiskAccessGranted = FullDiskAccessPermission.isGranted
    }

    func refreshHelperFullDiskAccessStatus() {
        isCheckingHelperFullDiskAccess = true

        Task { [weak self] in
            let helperGranted = await FullDiskAccessPermission.helperIsGranted()
            await MainActor.run {
                self?.helperFullDiskAccessGranted = helperGranted
                self?.isCheckingHelperFullDiskAccess = false
            }
        }
    }
}

struct GeneralSettingsView: View {
    @StateObject private var viewModel = GeneralSettingsViewModel()
    @State private var showHelperAlert = false
    @State private var helperAlertMessage = ""
    @State private var helperAlertSuccess = false
    @EnvironmentObject private var networkManager: NetworkManager

    var body: some View {
        GeneralSettingsContent(
            viewModel: viewModel,
            showHelperAlert: $showHelperAlert,
            helperAlertMessage: $helperAlertMessage,
            helperAlertSuccess: $helperAlertSuccess
        )
    }
}

private struct GeneralSettingsContent: View {
    @ObservedObject var viewModel: GeneralSettingsViewModel
    @Binding var showHelperAlert: Bool
    @Binding var helperAlertMessage: String
    @Binding var helperAlertSuccess: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            DownloadSettingsView(viewModel: viewModel)
            CCSettingsView(viewModel: viewModel)
            UpdateSettingsView(viewModel: viewModel)
            CleanConfigView()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .modifier(GeneralSettingsAlerts(
            viewModel: viewModel,
            showHelperAlert: $showHelperAlert,
            helperAlertMessage: $helperAlertMessage,
            helperAlertSuccess: $helperAlertSuccess
        ))
        .onReceive(NotificationCenter.default.publisher(for: .storageDidChange)) { _ in
            viewModel.objectWillChange.send()
        }
    }
}

struct InterfaceLanguageSettingRow: View {
    @StorageValue(\.interfaceLanguage) private var interfaceLanguage
    @ObservedObject private var storage = StorageData.shared

    var body: some View {
        let _ = interfaceLanguage
        SettingRow(
            title: AppLocalized("界面语言"),
            subtitle: AppLocalized("选择 App 界面语言，切换后立即生效"),
            icon: "character.book.closed",
            iconTint: .blue
        ) {
            Picker("", selection: $storage.interfaceLanguage) {
                ForEach(AppInterfaceLanguage.allCases) { language in
                    Text(language.title).tag(language.rawValue)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(width: 150, alignment: .trailing)
        }
    }
}

struct PermissionSettingsView: View {
    @StorageValue(\.interfaceLanguage) private var interfaceLanguage
    @ObservedObject var viewModel: GeneralSettingsViewModel
    @State private var showAppPermissionGuide = false
    @State private var showAppManagementGuide = false
    @State private var showHelperPermissionGuide = false

    var body: some View {
        let _ = interfaceLanguage
        SettingSection(
            AppLocalized("权限设置"),
            footer: AppLocalized("清理用户容器、群组容器和文档目录时，Adobe Downloader 与 Helper 都建议加入全磁盘访问")
        ) {
            SettingRow(
                title: AppLocalized("App 全磁盘访问权限"),
                subtitle: viewModel.fullDiskAccessGranted
                    ? AppLocalized("Adobe Downloader 已具备访问受保护用户目录的权限")
                    : AppLocalized("未授权时，Containers、Group Containers 和 Documents 清理可能失败"),
                icon: "externaldrive.badge.checkmark",
                iconTint: viewModel.fullDiskAccessGranted ? .green : .orange
            ) {
                HStack(spacing: 8) {
                    SettingsStatusChip(
                        icon: viewModel.fullDiskAccessGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                        text: viewModel.fullDiskAccessGranted ? AppLocalized("已授权") : AppLocalized("未授权"),
                        tint: viewModel.fullDiskAccessGranted ? .green : .orange
                    )

                    Button("Open Settings") {
                        showAppPermissionGuide = true
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    PermissionRefreshButton {
                        viewModel.refreshAppFullDiskAccessStatus()
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
            }

            SettingRowDivider()

            SettingRow(
                title: "App Management Permission",
                subtitle: "Required by macOS to update or replace existing Adobe apps (such as CCXProcess.app)",
                icon: "app.badge.checkmark",
                iconTint: .blue
            ) {
                Button("Open Settings") {
                    showAppManagementGuide = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .fixedSize(horizontal: true, vertical: false)
            }

            SettingRowDivider()

            SettingRow(
                title: AppLocalized("Helper 全磁盘访问权限"),
                subtitle: helperPermissionSubtitle,
                icon: "lock.shield.fill",
                iconTint: helperPermissionTint
            ) {
                HStack(spacing: 8) {
                    SettingsStatusChip(
                        icon: helperPermissionIcon,
                        text: helperPermissionText,
                        tint: helperPermissionTint
                    )

                    Button("Open Settings") {
                        showHelperPermissionGuide = true
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    PermissionRefreshButton(isLoading: viewModel.isCheckingHelperFullDiskAccess) {
                        viewModel.refreshHelperFullDiskAccessStatus()
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .onAppear {
            viewModel.refreshFullDiskAccessStatus()
        }
        .alert(AppLocalized("设置 Adobe Downloader 全磁盘访问"), isPresented: $showAppPermissionGuide) {
            Button(AppLocalized("取消"), role: .cancel) { }
            Button(AppLocalized("前往设置")) {
                FullDiskAccessPermission.openSettings()
            }
        } message: {
            Text(AppLocalized("1. Find \"Adobe Downloader\" in System Settings\n2. Toggle it on to grant Full Disk Access\n3. Return here and click the refresh button to verify"))
        }
        .alert("Configure App Management", isPresented: $showAppManagementGuide) {
            Button(AppLocalized("取消"), role: .cancel) { }
            Button(AppLocalized("前往设置")) {
                AppManagementPermission.openSettings()
            }
        } message: {
            Text("1. Find \"Adobe Downloader\" in System Settings → Privacy & Security → App Management\n2. Toggle it on (if already listed after an app update, remove it with '-' and re-add Adobe Downloader)\n3. Relaunch Adobe Downloader and retry the installation")
        }
        .alert(AppLocalized("Helper 权限说明"), isPresented: $showHelperPermissionGuide) {
            Button(AppLocalized("知道了"), role: .cancel) { }
        } message: {
            Text(AppLocalized("Helper's permission status can be checked via the refresh button on the right.\n\nIf access to protected directories is needed, Helper will automatically request authorization when performing operations."))
        }
    }

    private var helperPermissionSubtitle: String {
        switch viewModel.helperFullDiskAccessGranted {
        case .some(true):
            return AppLocalized("Helper 已具备访问受保护用户目录的权限")
        case .some(false):
            return "com.x1a0he.macOS.Adobe-Downloader.helper " + AppLocalized("未授权")
        case .none:
            return viewModel.helperConnectionStatus == .disconnected
                ? AppLocalized("Helper 未连接，无法检测权限状态")
                : AppLocalized("正在检测权限...")
        }
    }

    private var helperPermissionIcon: String {
        switch viewModel.helperFullDiskAccessGranted {
        case .some(true):
            return "checkmark.circle.fill"
        case .some(false):
            return "exclamationmark.triangle.fill"
        case .none:
            return "questionmark.circle.fill"
        }
    }

    private var helperPermissionText: String {
        switch viewModel.helperFullDiskAccessGranted {
        case .some(true):
            return AppLocalized("已授权")
        case .some(false):
            return AppLocalized("未授权")
        case .none:
            return AppLocalized("无法检测")
        }
    }

    private var helperPermissionTint: Color {
        switch viewModel.helperFullDiskAccessGranted {
        case .some(true):
            return .green
        case .some(false):
            return .orange
        case .none:
            return .secondary
        }
    }
}

private struct PermissionRefreshButton: View {
    @StorageValue(\.interfaceLanguage) private var interfaceLanguage
    var isLoading = false
    let action: () -> Void

    var body: some View {
        let _ = interfaceLanguage
        Button(action: action) {
            ZStack {
                ProgressView()
                    .scaleEffect(0.55)
                    .opacity(isLoading ? 1 : 0)

                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.secondary)
                    .opacity(isLoading ? 0 : 1)
            }
            .frame(width: 24, height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isLoading)
        .help(AppLocalized("刷新权限状态"))
    }
}

private struct GeneralSettingsAlerts: ViewModifier {
    @StorageValue(\.interfaceLanguage) private var interfaceLanguage
    @ObservedObject var viewModel: GeneralSettingsViewModel
    @Binding var showHelperAlert: Bool
    @Binding var helperAlertMessage: String
    @Binding var helperAlertSuccess: Bool
    @EnvironmentObject private var networkManager: NetworkManager

    func body(content: Content) -> some View {
        let _ = interfaceLanguage
        content
            .alert(helperAlertSuccess ? AppLocalized("操作成功") : AppLocalized("操作失败"), isPresented: $showHelperAlert) {
                Button(AppLocalized("确定")) { }
            } message: {
                Text(helperAlertMessage)
            }
            .alert(viewModel.isSuccess ? AppLocalized("操作成功") : AppLocalized("操作失败"), isPresented: $viewModel.showAlert) {
                Button(AppLocalized("确定")) { }
            } message: {
                Text(viewModel.alertMessage)
            }
            .alert(AppLocalized("确认下载"), isPresented: $viewModel.showDownloadOnlyConfirmAlert) {
                Button(AppLocalized("取消"), role: .cancel) { }
                Button(AppLocalized("确定")) {
                    Task {
                        startDownloadSetup()
                    }
                }
            } message: {
                Text(AppLocalized("确定要下载 HDBox 和 IPCBox 组件吗？"))
            }
    }

    private func startDownloadSetup() {
        guard viewModel.helperConnectionStatus == .connected else {
            viewModel.isSuccess = false
            viewModel.alertMessage = HelperManager.shared.status
            viewModel.showAlert = true
            return
        }

        viewModel.isDownloadingSetup = true
        viewModel.isCancelled = false

        Task {
            do {
                try await globalNewDownloadUtils.downloadX1a0HeCCPackages(
                    progressHandler: { progress, status in
                        viewModel.setupDownloadProgress = progress
                        viewModel.setupDownloadStatus = status
                    },
                    cancellationHandler: { viewModel.isCancelled }
                )
                viewModel.isSuccess = true
                viewModel.alertMessage = AppLocalized("HDBox 和 IPCBox 下载成功")
                viewModel.refreshCCInstallStatus()
            } catch NetworkError.cancelled {
                viewModel.isSuccess = false
                viewModel.alertMessage = AppLocalized("下载已取消")
            } catch {
                viewModel.isSuccess = false
                viewModel.alertMessage = error.localizedDescription
            }

            viewModel.showAlert = true
            viewModel.isDownloadingSetup = false
        }
    }
}

struct DownloadSettingsView: View {
    @ObservedObject var viewModel: GeneralSettingsViewModel

    var body: some View {
        SettingSection(
            "Downloads",
            footer: "Configure default language, save folder, architecture, and concurrency."
        ) {
            LanguageSettingRow(viewModel: viewModel)
            SettingRowDivider()
            DirectorySettingRow(viewModel: viewModel)
            SettingRowDivider()
            RedownloadConfirmRow(viewModel: viewModel)
            SettingRowDivider()
            DeleteCompletedTasksRow(viewModel: viewModel)
            SettingRowDivider()
            ArchitectureSettingRow(viewModel: viewModel)
            SettingRowDivider()
            ConcurrentDownloadsSettingRow(viewModel: viewModel)
        }
    }
}

struct HelperSettingsView: View {
    @ObservedObject var viewModel: GeneralSettingsViewModel
    @Binding var showHelperAlert: Bool
    @Binding var helperAlertMessage: String
    @Binding var helperAlertSuccess: Bool

    var body: some View {
        HelperStatusRow(
            viewModel: viewModel,
            showHelperAlert: $showHelperAlert,
            helperAlertMessage: $helperAlertMessage,
            helperAlertSuccess: $helperAlertSuccess
        )
    }
}

struct CCSettingsView: View {
    @ObservedObject var viewModel: GeneralSettingsViewModel

    var body: some View {
        SettingSection(
            "Installer Components",
            footer: "HDBox and IPCBox components required by Adobe’s native installer."
        ) {
            SetupComponentRow(viewModel: viewModel)
        }
        .onAppear {
            viewModel.refreshCCInstallStatus()
        }
    }
}

struct UpdateSettingsView: View {
    @ObservedObject var viewModel: GeneralSettingsViewModel
    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown"
    }
    private var buildVersion: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown"
    }

    var body: some View {
        SettingSection(
            "Updates",
            footer: "Checks GitHub Releases for new versions."
        ) {
            SettingRow(
                title: "Current Version",
                subtitle: nil,
                icon: "number.circle",
                iconTint: .secondary
            ) {
                SettingsStatusChip(
                    icon: nil,
                    text: "\(appVersion) (\(buildVersion))",
                    tint: .secondary
                )
            }
            SettingRowDivider()
            AutoUpdateRow(viewModel: viewModel)
        }
    }
}

struct LanguageSettingRow: View {
    @ObservedObject var viewModel: GeneralSettingsViewModel

    var body: some View {
        SettingRow(
            title: "Default Language",
            subtitle: subtitleText,
            icon: "globe",
            iconTint: .blue
        ) {
            HStack(spacing: 8) {
                if viewModel.useDefaultLanguage {
                    Button("Choose…") {
                        viewModel.showLanguagePicker = true
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                Toggle("", isOn: Binding(
                    get: { viewModel.useDefaultLanguage },
                    set: { viewModel.useDefaultLanguage = $0 }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
            }
        }
        .sheet(isPresented: $viewModel.showLanguagePicker) {
            LanguagePickerView(languages: AppStatics.supportedLanguages) { language in
                viewModel.defaultLanguage = language
                viewModel.showLanguagePicker = false
            }
        }
    }

    private var subtitleText: String {
        if viewModel.useDefaultLanguage {
            return getLanguageName(code: viewModel.defaultLanguage)
        }
        return "Ask before each download"
    }

    private func getLanguageName(code: String) -> String {
        AppStatics.supportedLanguages.first { $0.code == code }?.name ?? code
    }
}

struct DirectorySettingRow: View {
    @ObservedObject var viewModel: GeneralSettingsViewModel

    var body: some View {
        SettingRow(
            title: "Default Folder",
            subtitle: subtitleText,
            icon: "folder",
            iconTint: .orange
        ) {
            HStack(spacing: 8) {
                if viewModel.useDefaultDirectory {
                    Button("Choose…") {
                        selectDirectory()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                Toggle("", isOn: $viewModel.useDefaultDirectory)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
            }
        }
    }

    private var subtitleText: String {
        if viewModel.useDefaultDirectory {
            let path = viewModel.defaultDirectory
            return path.isEmpty ? "Not set" : URL(fileURLWithPath: path).lastPathComponent
        }
        return "Ask where to save each download"
    }

    private func selectDirectory() {
        let panel = NSOpenPanel()
        panel.title = "Choose Default Download Folder"
        panel.canCreateDirectories = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = false

        if panel.runModal() == .OK {
            viewModel.defaultDirectory = panel.url?.path ?? ""
            viewModel.useDefaultDirectory = true
        }
    }
}

struct RedownloadConfirmRow: View {
    @ObservedObject var viewModel: GeneralSettingsViewModel

    var body: some View {
        SettingRow(
            title: "Confirm Before Redownloading",
            subtitle: viewModel.confirmRedownload
                ? "Prompt before overwriting an existing installer"
                : "Overwrite existing installers automatically",
            icon: "exclamationmark.triangle",
            iconTint: .orange
        ) {
            Toggle("", isOn: $viewModel.confirmRedownload)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
    }
}

struct ArchitectureSettingRow: View {
    @ObservedObject var viewModel: GeneralSettingsViewModel
    @ObservedObject private var networkManager = globalNetworkManager

    var body: some View {
        SettingRow(
            title: "Apple Silicon Packages",
            subtitle: viewModel.downloadAppleSilicon
                ? "Download native arm64 installers"
                : "Download Intel (x86_64) installers",
            icon: "cpu",
            iconTint: .purple
        ) {
            HStack(spacing: 8) {
                SettingsStatusChip(
                    icon: "memorychip",
                    text: "Mac: \(AppStatics.cpuArchitecture)",
                    tint: .secondary
                )
                if networkManager.isFetchingProducts {
                    ProgressView()
                        .controlSize(.small)
                }
                Toggle("", isOn: $viewModel.downloadAppleSilicon)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
                    .disabled(networkManager.isFetchingProducts)
            }
        }
        .onChange(of: viewModel.downloadAppleSilicon) { _ in
            Task {
                await networkManager.fetchProducts()
            }
        }
    }
}

struct HelperStatusRow: View {
    @ObservedObject var viewModel: GeneralSettingsViewModel
    @Binding var showHelperAlert: Bool
    @Binding var helperAlertMessage: String
    @Binding var helperAlertSuccess: Bool

    var body: some View {
        HelperStatusSection()
    }
}

struct SetupComponentRow: View {
    @ObservedObject var viewModel: GeneralSettingsViewModel

    var body: some View {
        SettingRow(
            title: "Setup Components",
            subtitle: viewModel.isDownloadingSetup
                ? viewModel.setupDownloadStatus
                : viewModel.ccInstallStatus.subtitle,
            icon: "shippingbox",
            iconTint: .blue
        ) {
            HStack(spacing: 8) {
                if viewModel.isDownloadingSetup {
                    ProgressView(value: viewModel.setupDownloadProgress)
                        .progressViewStyle(.linear)
                        .frame(width: 120)
                    Button("Cancel", role: .destructive) {
                        viewModel.cancelDownload()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                } else {
                    SettingsStatusChip(
                        icon: viewModel.ccInstallStatus.statusIcon,
                        text: viewModel.ccInstallStatus.statusText,
                        tint: viewModel.ccInstallStatus.statusTint
                    )

                    Button("Download") {
                        viewModel.showDownloadOnlyConfirmAlert = true
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
    }
}

struct AutoUpdateRow: View {
    @ObservedObject var viewModel: GeneralSettingsViewModel

    var body: some View {
        SettingRow(
            title: "Automatically Check for Updates",
            subtitle: viewModel.automaticallyChecksForUpdates
                ? "Checks GitHub Releases on launch"
                : "Check manually when needed",
            icon: "arrow.triangle.2.circlepath",
            iconTint: .blue
        ) {
            HStack(spacing: 8) {
                CheckForUpdatesView()
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Toggle("", isOn: Binding(
                    get: { viewModel.automaticallyChecksForUpdates },
                    set: { viewModel.updateAutomaticallyChecksForUpdates($0) }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
            }
        }
    }
}

struct ConcurrentDownloadsSettingRow: View {
    @ObservedObject var viewModel: GeneralSettingsViewModel

    var body: some View {
        SettingRow(
            title: "Concurrent Downloads",
            subtitle: "Maximum parallel connections (1–10, recommended: 3)",
            icon: "square.stack.3d.up",
            iconTint: .teal
        ) {
            HStack(spacing: 6) {
                Text("\(viewModel.maxConcurrentDownloads)")
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .frame(minWidth: 20, alignment: .trailing)
                Stepper(
                    "",
                    value: $viewModel.maxConcurrentDownloads,
                    in: 1...10
                )
                .labelsHidden()
            }
        }
    }
}

struct DeleteCompletedTasksRow: View {
    @ObservedObject var viewModel: GeneralSettingsViewModel

    var body: some View {
        SettingRow(
            title: "Delete Local Files with Task",
            subtitle: viewModel.deleteCompletedTasksWithFiles
                ? "Removing a download task also deletes its installer"
                : "Removing a task keeps the downloaded installer on disk",
            icon: "trash",
            iconTint: viewModel.deleteCompletedTasksWithFiles ? .red : .secondary
        ) {
            Toggle("", isOn: $viewModel.deleteCompletedTasksWithFiles)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
    }
}
