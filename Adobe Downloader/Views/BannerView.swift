import SwiftUI

struct BannerView: View {
    @StorageValue(\.interfaceLanguage) private var interfaceLanguage
    var body: some View {
        let _ = interfaceLanguage
        HStack {
            Spacer()
            
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal")
                    Text(AppLocalized("Adobe Downloader 完全开源免费"))
                    Link("GitHub", destination: URL(string: "https://github.com/passs0/Adobe-Downloader")!)
                }
                
                HStack(spacing: 6) {
                    Image(systemName: "seal")
                    Text(AppLocalized("开源免费"))
                    Link("GitHub", destination: URL(string: "https://github.com/passs0/Adobe-Downloader")!)
                }
                
                Link("GitHub", destination: URL(string: "https://github.com/passs0/Adobe-Downloader")!)
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.secondary)
            
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Divider()
                .opacity(0.6)
        }
    }
}
