import SwiftUI

struct ContentView: View {
    @StateObject private var networkManager = globalNetworkManager
    @State private var showDownloadManager = false
    @State private var searchText = ""
    @StorageValue(\.apiVersion) private var currentApiVersion
    @Binding var showSettingsView: Bool

    private var filteredProducts: [UniqueProduct] {
        if searchText.isEmpty { return globalUniqueProducts }
        return globalUniqueProducts.filter {
            $0.displayName.localizedCaseInsensitiveContains(searchText) ||
            $0.id.localizedCaseInsensitiveContains(searchText)
        }
    }

    private func openSettings() {
        showSettingsView = true
    }

    private func refreshData() {
        Task {
            await networkManager.fetchProducts()
        }
    }

    var body: some View {
        MainContentView(
            loadingState: networkManager.loadingState,
            filteredProducts: filteredProducts,
            searchText: searchText,
            onRetry: { networkManager.retryFetchData() },
            onOpenDownloadManager: { showDownloadManager = true }
        )
        .background(Color(nsColor: .windowBackgroundColor))
        .animation(.easeInOut(duration: 0.2), value: networkManager.loadingState)
        .navigationTitle("Adobe Downloader")
        .sheet(isPresented: $showDownloadManager) {
            DownloadManagerView()
        }
        .toolbar {
            ToolbarView(
                currentApiVersion: $currentApiVersion,
                showDownloadManager: $showDownloadManager,
                isRefreshing: networkManager.isFetchingProducts,
                downloadTasksCount: networkManager.downloadTasks.count,
                onRefresh: refreshData,
                openSettings: openSettings
            )
        }
        .searchable(text: $searchText, placement: .toolbar, prompt: "Search apps")
        .onChange(of: currentApiVersion) { _ in
            refreshData()
        }
        .task {
            await networkManager.fetchProducts(forceRefresh: false)
        }
    }
}
