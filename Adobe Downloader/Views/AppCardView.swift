//
//  Adobe Downloader
//
//  Created by X1a0He on 2024/10/30.
//

import SwiftUI
import Combine

private enum AppCardConstants {
    static let cardMinWidth: CGFloat = 200
    static let cardIdealWidth: CGFloat = 220
    static let cardMinHeight: CGFloat = 220
    static let iconSize: CGFloat = 72
    static let cornerRadius: CGFloat = 14
    static let buttonHeight: CGFloat = 30
    static let titleFontSize: CGFloat = 14
    static let buttonFontSize: CGFloat = 13
}

private struct AppCardMetrics {
    let uniqueVersionCount: Int
    let latestDependenciesCount: Int
    let latestMinOSVersion: String
    let latestModulesCount: Int
    let isArchitectureCompatible: Bool
    let minOSMajor: Int?
    let minOSDisplayFormatted: String
    let requiresHighOS: Bool
    let shouldHideVersionMetric: Bool
}

@MainActor
private enum AppCardMetricsCache {
    private static var storage: [String: AppCardMetrics] = [:]
    private static var generation: UUID?

    static func metrics(for uniqueProduct: UniqueProduct) -> AppCardMetrics {
        let snapshot = CatalogStore.shared.snapshot
        if generation != snapshot?.generation {
            generation = snapshot?.generation
            storage.removeAll()
        }
        let architecture = snapshot?.context.architecture ?? .currentSelection
        if let metrics = storage[uniqueProduct.id] {
            return metrics
        }

        let products = (snapshot?.ccm.products ?? []).filter { $0.id == uniqueProduct.id }
        let visibleMatches = products.compactMap { product -> (Product, Product.Platform)? in
            if isManifestInstallerProduct(uniqueProduct.id),
               let match = installerPlatformMatch(product: product, selectedVersion: product.version, targetArchitecture: architecture) {
                return (product, match.platform)
            }

            guard let platform = HDPIMParityDecisionEngine.shared.preferredPlatform(for: product, targetArchitecture: architecture) else {
                return nil
            }
            return (product, platform)
        }
        let latestVisibleMatch = visibleMatches.sorted {
            AppStatics.compareVersions($0.0.version, $1.0.version) > 0
        }.first
        let rawMinOS = latestVisibleMatch?.1.range.first?.min ?? ""
        let minOSParts = rawMinOS.split(whereSeparator: { $0 == "-" || $0 == "." }).map(String.init)
        let minOSDisplayFormatted: String
        switch minOSParts.count {
        case 0:
            minOSDisplayFormatted = ""
        case 1:
            minOSDisplayFormatted = minOSParts[0]
        default:
            minOSDisplayFormatted = "\(minOSParts[0]).\(minOSParts[1])"
        }
        let minOSMajor = Int(minOSParts.first ?? "")
        let uniqueVersionCount = Set(visibleMatches.map(\.0.version)).count
        let metrics = AppCardMetrics(
            uniqueVersionCount: uniqueVersionCount,
            latestDependenciesCount: latestVisibleMatch?.1.languageSet.first?.dependencies.count ?? 0,
            latestMinOSVersion: rawMinOS.replacingOccurrences(of: "-", with: ""),
            latestModulesCount: latestVisibleMatch?.1.modules.count ?? 0,
            isArchitectureCompatible: !visibleMatches.isEmpty,
            minOSMajor: minOSMajor,
            minOSDisplayFormatted: minOSDisplayFormatted,
            requiresHighOS: (minOSMajor ?? 0) >= 14,
            shouldHideVersionMetric: uniqueVersionCount > 1
        )
        storage[uniqueProduct.id] = metrics
        return metrics
    }
}

@MainActor
private enum AppCardInstallStateCache {
    private static var productsBySapCode: [String: [HDPIMInstalledProductForUninstall]]?
	private static var loadedRevision: Int?

    static func products(for sapCode: String, revision: Int, force: Bool = false) -> [HDPIMInstalledProductForUninstall] {
        if productsBySapCode == nil || force || loadedRevision != revision {
            productsBySapCode = Dictionary(grouping: HDPIMUninstaller.installedProducts(), by: \.sapCode)
			loadedRevision = revision
        }
        return productsBySapCode?[sapCode] ?? []
    }
}

final class IconCache {
    static let shared = IconCache()
    private var cache = NSCache<NSString, NSImage>()

    func getIcon(for url: String) -> NSImage? {
        cache.object(forKey: url as NSString)
    }

    func setIcon(_ image: NSImage, for url: String) {
        cache.setObject(image, forKey: url as NSString)
    }
}

@MainActor
final class AppCardViewModel: ObservableObject {
    @Published var iconImage: NSImage?
    @Published var showError = false
    @Published var errorMessage = ""
    @Published var showVersionPicker = false
    @Published var selectedVersion = ""
    @Published var showLanguagePicker = false
    @Published var selectedLanguage = ""
    @Published var showExistingFileAlert = false
    @Published var existingFilePath: URL?
    @Published var pendingVersion = ""
    @Published var pendingLanguage = ""
    @Published var showRedownloadConfirm = false
    @Published var installedProducts: [HDPIMInstalledProductForUninstall] = []

    let uniqueProduct: UniqueProduct

    @Published var isDownloading = false
    private let userDefaults = UserDefaults.standard
    @Published private var metrics: AppCardMetrics
    private var didRefreshInstallState = false

    private var useDefaultDirectory: Bool {
        StorageData.shared.useDefaultDirectory
    }

    private var defaultDirectory: String {
        StorageData.shared.defaultDirectory
    }

    private var cancellables = Set<AnyCancellable>()

    init(uniqueProduct: UniqueProduct) {
        self.uniqueProduct = uniqueProduct
        self.metrics = AppCardMetricsCache.metrics(for: uniqueProduct)

        Task { @MainActor in
            setupObservers()
        }
    }

    @MainActor
    private func setupObservers() {
        globalNetworkManager.$catalogGeneration
            .dropFirst()
            .sink { [weak self] _ in
                guard let self else { return }
                self.metrics = AppCardMetricsCache.metrics(for: self.uniqueProduct)
            }
            .store(in: &cancellables)

        globalNetworkManager.$downloadTasks
            .receive(on: RunLoop.main)
            .sink { [weak self] tasks in
                guard let self = self else { return }
                let hasActiveTask = tasks.contains {
                    $0.productId == self.uniqueProduct.id && self.isTaskActive($0.status)
                }

                if hasActiveTask != self.isDownloading {
                    self.isDownloading = hasActiveTask
                }
            }
            .store(in: &cancellables)

        globalNetworkManager.objectWillChange
            .receive(on: RunLoop.main)
            .throttle(for: .milliseconds(250), scheduler: RunLoop.main, latest: true)
            .sink { [weak self] _ in
                self?.updateDownloadingStatus()
            }
            .store(in: &cancellables)

		globalNetworkManager.$installStateRevision
			.dropFirst()
			.removeDuplicates()
			.receive(on: RunLoop.main)
			.sink { [weak self] _ in
				self?.refreshInstallState(force: true)
			}
			.store(in: &cancellables)
    }

    private func isTaskActive(_ status: DownloadStatus) -> Bool {
        switch status {
        case .downloading, .preparing, .waiting, .retrying:
            return true
        case .paused:
            return false
        case .completed, .failed:
            return false
        }
    }

    @MainActor
    func updateDownloadingStatus() {
        let hasActiveTask = globalNetworkManager.downloadTasks.contains {
            $0.productId == uniqueProduct.id && isTaskActive($0.status)
        }

        if hasActiveTask != self.isDownloading {
            self.isDownloading = hasActiveTask
        }
    }

    func refreshInstallState(force: Bool = false, reloadCache: Bool = false) {
        if didRefreshInstallState && !force {
            return
        }
        didRefreshInstallState = true
        installedProducts = AppCardInstallStateCache.products(
			for: uniqueProduct.id,
			revision: globalNetworkManager.installStateRevision,
			force: reloadCache
		)
    }

    func getDestinationURL(version: String, language: String, platform: String) async throws -> URL {
        let installerName = installerOutputName(
            productId: uniqueProduct.id,
            version: version,
            language: language,
            platform: platform
        )

        if useDefaultDirectory && !defaultDirectory.isEmpty {
            return URL(fileURLWithPath: defaultDirectory)
                .appendingPathComponent(installerName)
        }

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.main.async {
                let panel = NSOpenPanel()
                panel.title = AppLocalized("选择保存位置")
                panel.canCreateDirectories = true
                panel.canChooseDirectories = true
                panel.canChooseFiles = false
                panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first

                if panel.runModal() == .OK, let selectedURL = panel.url {
                    continuation.resume(returning: selectedURL.appendingPathComponent(installerName))
                } else {
                    continuation.resume(throwing: NetworkError.cancelled)
                }
            }
        }
    }

    func handleError(_ error: Error) {
        Task { @MainActor in
            if case NetworkError.cancelled = error { return }
            errorMessage = error.localizedDescription
            showError = true
        }
    }

    func loadIcon() {
        if iconImage != nil { return }

        if let bestIcon = globalProducts.first(where: { $0.id == uniqueProduct.id })?.getBestIcon(),
           let iconURL = URL(string: bestIcon.value) {
            if let cachedImage = IconCache.shared.getIcon(for: bestIcon.value) {
                self.iconImage = cachedImage
                return
            }

            Task {
                do {
                    var request = URLRequest(url: iconURL)
                    request.timeoutInterval = 10

                    let (data, response) = try await URLSession.shared.data(for: request)

                    guard let httpResponse = response as? HTTPURLResponse,
                          (200...299).contains(httpResponse.statusCode) else {
                        throw URLError(.badServerResponse)
                    }

                    await MainActor.run {
                        if let image = NSImage(data: data) {
                            IconCache.shared.setIcon(image, for: bestIcon.value)
                            self.iconImage = image
                        }
                    }
                } catch {
                    await MainActor.run {
                        if let localImage = NSImage(named: uniqueProduct.id) {
                            self.iconImage = localImage
                        }
                    }
                }
            }
        } else {
            if let localImage = NSImage(named: uniqueProduct.id) {
                self.iconImage = localImage
            }
        }
    }

    func handleDownloadRequest(_ version: String, useDefaultLanguage: Bool, defaultLanguage: String) async {
        await MainActor.run {
            if useDefaultLanguage {
                Task {
                    await checkAndStartDownload(version: version, language: defaultLanguage)
                }
            } else {
                selectedVersion = version
                showLanguagePicker = true
            }
        }
    }

    func isProductInstalled(version: String) -> Bool {
        let platform = installerSelectedPlatformId(
            productId: uniqueProduct.id,
            version: version
        ) ?? "unknown"
        return globalNetworkManager.isProductInstalled(
            productId: uniqueProduct.id,
            version: version,
            platform: platform
        )
    }

    func checkAndStartDownload(version: String, language: String) async {
        if isProductInstalled(version: version) {
            await MainActor.run {
                errorMessage = AppLocalized("该产品版本已安装")
                showError = true
            }
            return
        }

        if let existingPath = globalNetworkManager.isVersionDownloaded(productId: uniqueProduct.id, version: version, language: language) {
            await MainActor.run {
                existingFilePath = existingPath
                pendingVersion = version
                pendingLanguage = language
                showExistingFileAlert = true
            }
        } else {
            if isManifestInstallerProduct(uniqueProduct.id) {
                await startInstallerDownload(version: version, language: language)
            } else {
                await MainActor.run {
                    selectedVersion = version
                    selectedLanguage = language
                    showVersionPicker = true
                }
            }
        }
    }

    func startInstallerDownload(version: String, language: String) async {
        do {
            guard let snapshot = CatalogStore.shared.snapshot,
                  let product = snapshot.product(id: uniqueProduct.id, version: version) else { throw NetworkError.productNotFound }
            let match = try CatalogSelection.productCandidate(product, architecture: snapshot.context.architecture, locale: language)
            let destinationURL = try await getDestinationURL(version: version, language: language, platform: match.platform.id)

            try await globalNetworkManager.startCustomDownload(
                productId: uniqueProduct.id,
                selectedVersion: version,
                language: language,
                destinationURL: destinationURL,
                customDependencies: [],
                catalogSnapshot: snapshot
            )
        } catch {
            handleError(error)
        }
    }

    func createCompletedTask(_ path: URL) async {
        let existingTask = globalNetworkManager.downloadTasks.first { task in
            return task.productId == uniqueProduct.id &&
                   task.productVersion == pendingVersion &&
                   task.language == pendingLanguage &&
                   task.directory == path
        }

        if existingTask != nil {
            return
        }

        await TaskPersistenceManager.shared.createExistingProgramTask(
            productId: uniqueProduct.id,
            version: pendingVersion,
            language: pendingLanguage,
            displayName: uniqueProduct.displayName,
            platform: installerSelectedPlatformId(
                productId: uniqueProduct.id,
                version: pendingVersion
            ) ?? "unknown",
            directory: path
        )

        let savedTasks = await TaskPersistenceManager.shared.loadTasks()
        await MainActor.run {
            globalNetworkManager.downloadTasks = savedTasks
            globalNetworkManager.updateDockBadge()
            globalNetworkManager.objectWillChange.send()
        }
    }

    var uniqueVersionCount: Int {
        metrics.uniqueVersionCount
    }

    var latestDependenciesCount: Int {
        metrics.latestDependenciesCount
    }

    var latestMinOSVersion: String {
        metrics.latestMinOSVersion
    }

    var latestModulesCount: Int {
        metrics.latestModulesCount
    }

    var hasValidIcon: Bool {
        iconImage != nil
    }

    var canDownload: Bool {
        !isDownloading
    }

    var downloadButtonTitle: String {
        if isDownloading {
            return "Downloading"
        }
        if isInstalled {
            return "Manage"
        }
        return "Download"
    }

    var downloadButtonIcon: String {
        if isDownloading {
            return "hourglass"
        }
        if isInstalled {
            return "slider.horizontal.3"
        }
        return "arrow.down.circle"
    }

    var isInstalled: Bool {
        !installedProducts.isEmpty
    }

    var installedVersionCount: Int {
        Set(installedProducts.map(\.version)).count
    }

    var activeDownloadTask: NewDownloadTask? {
        globalNetworkManager.downloadTasks.first { task in
            task.productId == uniqueProduct.id && isTaskActive(task.status)
        }
    }

    var isAnyVersionDownloaded: Bool {
        globalNetworkManager.downloadTasks.contains { task in
            guard task.productId == uniqueProduct.id else { return false }
            if case .completed = task.status { return true }
            return false
        }
    }

    var isArchitectureCompatible: Bool {
        metrics.isArchitectureCompatible
    }

    var minOSMajor: Int? {
        metrics.minOSMajor
    }

    var minOSDisplayFormatted: String {
        metrics.minOSDisplayFormatted
    }

    var requiresHighOS: Bool {
        metrics.requiresHighOS
    }

    var shouldHideVersionMetric: Bool {
        metrics.shouldHideVersionMetric
    }
}

struct AppCardView: View {
    @StateObject private var viewModel: AppCardViewModel
    @StorageValue(\.useDefaultLanguage) private var useDefaultLanguage
    @StorageValue(\.defaultLanguage) private var defaultLanguage
    @State private var isHovered = false

    init(uniqueProduct: UniqueProduct) {
        _viewModel = StateObject(wrappedValue: AppCardViewModel(uniqueProduct: uniqueProduct))
    }

    var body: some View {
        VStack(spacing: 0) {
            CardIconView(viewModel: viewModel)
                .frame(width: 64, height: 64)

            VStack(spacing: 4) {
                Text(viewModel.uniqueProduct.displayName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(.primary)

                DotBadgeRow(viewModel: viewModel)
            }
            .padding(.top, 12)
            .padding(.horizontal, 4)

            if let active = viewModel.activeDownloadTask {
                ActiveDownloadBar(task: active)
                    .padding(.top, 10)
            }

            DownloadActionButton(viewModel: viewModel)
                .padding(.top, 14)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 18)
        .frame(
            minWidth: 192,
            maxWidth: .infinity,
            alignment: .center
        )
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    isHovered ? Color.accentColor.opacity(0.45) : Color(nsColor: .separatorColor).opacity(0.5),
                    lineWidth: isHovered ? 1 : 0.5
                )
        )
        .shadow(color: Color.black.opacity(isHovered ? 0.08 : 0.02), radius: isHovered ? 6 : 2, x: 0, y: isHovered ? 2 : 1)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                self.isHovered = hovering
            }
        }
        .contentShape(Rectangle())
        .modifier(SheetModifier(viewModel: viewModel))
        .modifier(AlertModifier(viewModel: viewModel, confirmRedownload: true))
        .onAppear {
            viewModel.updateDownloadingStatus()
            viewModel.refreshInstallState()
        }
        .onChange(of: globalNetworkManager.downloadTasks.count) { _ in
            viewModel.updateDownloadingStatus()
        }
    }
}

private struct CardIconView: View {
    @ObservedObject var viewModel: AppCardViewModel
    @State private var opacity = 0.0

    var body: some View {
        Group {
            if let image = viewModel.iconImage {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .opacity(opacity)
                    .onAppear {
                        withAnimation(.easeIn(duration: 0.2)) {
                            opacity = 1.0
                        }
                    }
            } else {
                Image(systemName: "app.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(width: 60, height: 60)
        .shadow(color: Color.black.opacity(0.08), radius: 3, y: 1)
        .onAppear(perform: viewModel.loadIcon)
    }
}

private struct CardBadgeItem: Identifiable {
    let id: String
    let text: String
    let tint: Color?
}

private struct DotBadgeRow: View {
    @ObservedObject var viewModel: AppCardViewModel

    var body: some View {
        let badges = makeBadges()
        if badges.isEmpty {
            Text("Latest available")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        } else {
            HStack(spacing: 5) {
                ForEach(Array(badges.enumerated()), id: \.element.id) { index, badge in
                    if index > 0 {
                        Text("·")
                            .foregroundStyle(.tertiary)
                    }
                    HStack(spacing: 4) {
                        if let tint = badge.tint {
                            Circle()
                                .fill(tint)
                                .frame(width: 5, height: 5)
                        }
                        Text(badge.text)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .font(.caption)
            .lineLimit(1)
        }
    }

    private func makeBadges() -> [CardBadgeItem] {
        var list: [CardBadgeItem] = []
        if viewModel.isInstalled {
            let text = viewModel.installedVersionCount > 1
                ? "\(viewModel.installedVersionCount) Installed"
                : "Installed"
            list.append(CardBadgeItem(id: "installed", text: text, tint: .green))
        }
        if viewModel.isAnyVersionDownloaded && list.count < 2 {
            list.append(CardBadgeItem(id: "downloaded", text: "Downloaded", tint: .accentColor))
        }
        if !viewModel.isArchitectureCompatible && list.count < 2 {
            list.append(CardBadgeItem(id: "arch", text: "Intel Only", tint: .orange))
        }
        if viewModel.uniqueVersionCount > 1 && list.count < 2 {
            list.append(CardBadgeItem(id: "versions", text: "\(viewModel.uniqueVersionCount) versions", tint: nil))
        }
        if viewModel.requiresHighOS && list.count < 2 {
            let formatted = viewModel.minOSDisplayFormatted.replacingOccurrences(of: ".0", with: "")
            let label = formatted.isEmpty ? "Newer macOS" : "macOS \(formatted)+"
            list.append(CardBadgeItem(id: "os", text: label, tint: nil))
        }
        return list
    }
}

private struct ActiveDownloadBar: View {
    @ObservedObject var task: NewDownloadTask

    private var clampedProgress: Double {
        min(max(task.totalProgress, 0), 1)
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Text("\(Int(clampedProgress * 100))%")
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Color.accentColor)
                if task.totalSpeed > 0 {
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text(DownloadFormatters.speed(task.totalSpeed))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer(minLength: 0)
            }

            ProgressView(value: clampedProgress)
                .progressViewStyle(.linear)
        }
    }
}

private struct DownloadActionButton: View {
    @ObservedObject var viewModel: AppCardViewModel

    var body: some View {
        Group {
            if viewModel.isInstalled || viewModel.isDownloading {
                Button(action: { viewModel.showVersionPicker = true }) {
                    Text(viewModel.downloadButtonTitle)
                        .frame(minWidth: 92)
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            } else {
                Button(action: { viewModel.showVersionPicker = true }) {
                    Text(viewModel.downloadButtonTitle)
                        .frame(minWidth: 92)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
            }
        }
        .disabled(viewModel.isDownloading)
        .help(helpText)
    }

    private var helpText: String {
        if viewModel.isDownloading {
            return "Download in progress — open Downloads to view progress"
        }
        if viewModel.isInstalled {
            return "Manage installed versions or uninstall"
        }
        return "Choose a version to download"
    }
}

struct SheetModifier: ViewModifier {
    @ObservedObject var viewModel: AppCardViewModel
    @StorageValue(\.useDefaultLanguage) private var useDefaultLanguage
    @StorageValue(\.defaultLanguage) private var defaultLanguage

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $viewModel.showVersionPicker, onDismiss: {
                viewModel.refreshInstallState(force: true, reloadCache: true)
            }) {
                if findProduct(id: viewModel.uniqueProduct.id) != nil {
                    NavigationVersionPickerView(productId: viewModel.uniqueProduct.id) { version in
                        Task {
                            await viewModel.handleDownloadRequest(
                                version,
                                useDefaultLanguage: useDefaultLanguage,
                                defaultLanguage: defaultLanguage
                            )
                        }
                    }
                }
            }
            .sheet(isPresented: $viewModel.showLanguagePicker) {
                LanguagePickerView(languages: AppStatics.supportedLanguages) { language in
                    Task {
                        await viewModel.checkAndStartDownload(
                            version: viewModel.selectedVersion,
                            language: language
                        )
                    }
                }
            }
    }
}

struct AlertModifier: ViewModifier {
    @StorageValue(\.interfaceLanguage) private var interfaceLanguage
    @ObservedObject var viewModel: AppCardViewModel
    let confirmRedownload: Bool

    func body(content: Content) -> some View {
        let _ = interfaceLanguage
        content
            .sheet(isPresented: $viewModel.showExistingFileAlert) {
                if let path = viewModel.existingFilePath {
                    ExistingFileAlertView(
                        path: path,
                        onUseExisting: {
                            viewModel.showExistingFileAlert = false
                            if !viewModel.pendingVersion.isEmpty && !viewModel.pendingLanguage.isEmpty {
                                Task {
                                    if !globalNetworkManager.downloadTasks.contains(where: { task in
                                           task.productId == viewModel.uniqueProduct.id &&
                                           task.productVersion == viewModel.pendingVersion &&
                                           task.language == viewModel.pendingLanguage
                                       }) {
                                        await viewModel.createCompletedTask(path)
                                    }
                                }
                            }
                        },
                        onRedownload: {
                            viewModel.showExistingFileAlert = false
                            if !viewModel.pendingVersion.isEmpty && !viewModel.pendingLanguage.isEmpty {
                                if confirmRedownload {
                                    viewModel.showRedownloadConfirm = true
                                } else {
                                    Task {
                                        await startRedownload()
                                    }
                                }
                            }
                        },
                        onCancel: {
                            viewModel.showExistingFileAlert = false
                        },
                        iconImage: viewModel.iconImage
                    )
                }
            }
            .alert("Redownload Installer?", isPresented: $viewModel.showRedownloadConfirm) {
                Button("Cancel", role: .cancel) { }
                Button("Redownload") {
                    Task {
                        await startRedownload()
                    }
                }
            } message: {
                Text("This will overwrite the existing installer on disk.")
            }
            .alert("Download Error", isPresented: $viewModel.showError) {
                Button("OK", role: .cancel) { }
                Button("Retry") {
                    if !viewModel.selectedVersion.isEmpty {
                        Task {
                            await viewModel.checkAndStartDownload(
                                version: viewModel.selectedVersion,
                                language: viewModel.selectedLanguage
                            )
                        }
                    }
                }
            } message: {
                Text(viewModel.errorMessage)
            }
    }

    private func startRedownload() async {
        globalNetworkManager.downloadTasks.removeAll { task in
            task.productId == viewModel.uniqueProduct.id &&
            task.productVersion == viewModel.pendingVersion &&
            task.language == viewModel.pendingLanguage
        }

        if let existingPath = viewModel.existingFilePath {
            try? FileManager.default.removeItem(at: existingPath)
        }

        await MainActor.run {
            viewModel.selectedVersion = viewModel.pendingVersion
            viewModel.selectedLanguage = viewModel.pendingLanguage
            viewModel.showVersionPicker = true
        }
    }
}
