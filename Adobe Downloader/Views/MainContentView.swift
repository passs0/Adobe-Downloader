import SwiftUI

private enum GridMetrics {
    static let minCardWidth: CGFloat = 196
    static let spacing: CGFloat = 14
    static let horizontalPadding: CGFloat = 32
    static let maxColumns: Int = 5

    static func columns(for width: CGFloat, spacing: CGFloat = spacing) -> [GridItem] {
        let available = max(width - horizontalPadding, minCardWidth)
        let rawCount = Int((available + spacing) / (minCardWidth + spacing))
        let count = max(1, min(maxColumns, rawCount))
        return Array(
            repeating: GridItem(.flexible(minimum: minCardWidth), spacing: spacing),
            count: count
        )
    }
}

struct MainContentView: View {
    let loadingState: LoadingState
    let filteredProducts: [UniqueProduct]
    let searchText: String
    let onRetry: () -> Void
    let onOpenDownloadManager: () -> Void

    @ObservedObject private var networkManager = globalNetworkManager

    var body: some View {
        VStack(spacing: 0) {
            ActiveDownloadsBanner(
                tasks: networkManager.downloadTasks,
                onTap: onOpenDownloadManager
            )

            if let message = networkManager.catalogRefreshError {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("Couldn’t refresh catalog: \(message)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    Button("Retry", action: onRetry)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(networkManager.isFetchingProducts)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(.bar)
                Divider()
            }

            ZStack {
                switch loadingState {
                case .idle, .loading:
                    LoadingSkeletonView()

                case .failed(let error):
                    LoadingFailedView(error: error, onRetry: onRetry)

                case .success:
                    if filteredProducts.isEmpty {
                        EmptyStateView(searchText: searchText)
                    } else {
                        FeedLayout(
                            products: filteredProducts,
                            searchText: searchText
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct EmptyStateView: View {
    let searchText: String

    var body: some View {
        Group {
            if #available(macOS 14.0, *) {
                ContentUnavailableView(
                    primaryMessage,
                    systemImage: iconName,
                    description: Text(secondaryMessage)
                )
            } else {
                VStack(spacing: 10) {
                    Image(systemName: iconName)
                        .font(.system(size: 36, weight: .light))
                        .foregroundStyle(.secondary)
                    Text(primaryMessage)
                        .font(.headline)
                    Text(secondaryMessage)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(40)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var iconName: String {
        searchText.isEmpty ? "tray" : "magnifyingglass"
    }

    private var primaryMessage: String {
        searchText.isEmpty ? "No Apps Available" : "No Results for “\(searchText)”"
    }

    private var secondaryMessage: String {
        searchText.isEmpty
            ? "Refresh the catalog or try a different feed version in the toolbar."
            : "Try a different app name or clear your search."
    }
}

private struct ActiveDownloadsBanner: View {
    let tasks: [NewDownloadTask]
    let onTap: () -> Void

    @State private var displaySpeed: Double = 0
    @State private var displayRemaining: TimeInterval?
    @State private var displayCount: Int = 0

    private var activeTasks: [NewDownloadTask] {
        tasks.filter { $0.status.isActive }
    }

    var body: some View {
        if activeTasks.isEmpty {
            EmptyView()
        } else {
            Button(action: onTap) {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Color.accentColor)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(displayCount == 1 ? "1 Download in Progress" : "\(displayCount) Downloads in Progress")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)

                        HStack(spacing: 6) {
                            if displaySpeed > 0 {
                                Text(DownloadFormatters.speed(displaySpeed))
                                    .monospacedDigit()
                                    .foregroundStyle(Color.accentColor)

                                if displayRemaining != nil {
                                    let remaining = DownloadFormatters.remainingTime(seconds: displayRemaining)
                                    if !remaining.isEmpty {
                                        Text("·")
                                            .foregroundStyle(.tertiary)
                                        Text("\(remaining) remaining")
                                            .monospacedDigit()
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            } else {
                                Text(activeTasks.contains(where: { $0.isValidatingDownload })
                                     ? "Verifying files…" : "Waiting…")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .font(.caption)
                    }

                    Spacer()

                    HStack(spacing: 3) {
                        Text("Show")
                            .font(.caption.weight(.medium))
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(Color.accentColor)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .background(.bar)
            .overlay(Divider(), alignment: .bottom)
            .transition(.move(edge: .top).combined(with: .opacity))
            .onAppear { updateDisplayValues() }
            .onChange(of: tasks.count) { _ in updateDisplayValues() }
            .onReceive(Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()) { _ in
                if !activeTasks.isEmpty {
                    updateDisplayValues()
                }
            }
        }
    }

    private func updateDisplayValues() {
        let summary = DownloadTaskSummary(tasks: tasks)
        displayCount = summary.activeCount
        displaySpeed = summary.speed
        displayRemaining = summary.remainingSeconds
    }
}

private struct FeedLayout: View {
    let products: [UniqueProduct]
    let searchText: String

    var body: some View {
        GeometryReader { geo in
            let columns = GridMetrics.columns(for: geo.size.width)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    SectionHeaderView(
                        title: searchText.isEmpty ? "All Apps" : "Search Results",
                        count: products.count
                    )

                    LazyVGrid(columns: columns, spacing: GridMetrics.spacing) {
                        ForEach(products, id: \.id) { product in
                            AppCardView(uniqueProduct: product)
                                .id(product.id)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                FeedFooterView(count: products.count, searchText: searchText)
            }
        }
    }
}

private struct SectionHeaderView: View {
    let title: String
    let count: Int?

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.headline)
            if let count {
                Text("\(count)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }
}

private struct FeedFooterView: View {
    let count: Int
    let searchText: String

    var body: some View {
        HStack {
            Text(footerText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 7)
        .background(.bar)
        .overlay(Divider(), alignment: .top)
    }

    private var footerText: String {
        if searchText.isEmpty {
            return count == 1 ? "1 app" : "\(count) apps"
        }
        return count == 1
            ? "1 result for “\(searchText)”"
            : "\(count) results for “\(searchText)”"
    }
}

private struct LoadingSkeletonView: View {
    var body: some View {
        GeometryReader { geo in
            let columns = GridMetrics.columns(for: geo.size.width, spacing: 14)
            let skeletonCount = max(4, columns.count * 2)

            VStack(spacing: 14) {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Loading Adobe apps…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 20)

                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(0..<skeletonCount, id: \.self) { idx in
                            SkeletonCard(delay: Double(idx) * 0.08)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .opacity(0.7)
                }
                .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }
}

private struct SkeletonCard: View {
    let delay: Double
    @State private var shimmer = false

    var body: some View {
        VStack(alignment: .center, spacing: 10) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.secondary.opacity(0.14))
                .frame(width: 64, height: 64)
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.secondary.opacity(0.14))
                .frame(height: 13)
                .frame(maxWidth: 130)
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.secondary.opacity(0.08))
                .frame(height: 10)
                .frame(maxWidth: 96)
            Spacer(minLength: 0)
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.secondary.opacity(0.14))
                .frame(height: 26)
        }
        .padding(14)
        .frame(height: 204)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 0.5)
        )
        .opacity(shimmer ? 0.55 : 1.0)
        .animation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true), value: shimmer)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                shimmer = true
            }
        }
    }
}

private struct LoadingFailedView: View {
    let error: Error
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 36))
                .foregroundStyle(.orange)

            VStack(spacing: 6) {
                Text("Couldn’t Load Apps")
                    .font(.headline)
                Text(error.localizedDescription)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
                    .textSelection(.enabled)
                Text("Check your internet connection or switch the catalog feed in the toolbar.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
            }

            Button("Try Again", action: onRetry)
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }
}

struct AppearAnimationModifier: ViewModifier {
    let delay: Double
    @State private var opacity: Double = 0

    init(delay: Double = 0) {
        self.delay = delay
    }

    func body(content: Content) -> some View {
        content
            .opacity(opacity)
            .onAppear {
                withAnimation(.easeOut(duration: 0.25).delay(delay)) {
                    opacity = 1
                }
            }
    }
}
