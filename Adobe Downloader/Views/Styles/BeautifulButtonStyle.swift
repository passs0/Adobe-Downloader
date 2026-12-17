import SwiftUI

public struct BeautifulButtonStyle: ButtonStyle {
    var baseColor: Color
    @State private var isHovering = false
    @Environment(\.isEnabled) private var isEnabled

    public func makeBody(configuration: Configuration) -> some View {
        let activeOpacity: Double = !isEnabled ? 0.45 : (configuration.isPressed ? 0.78 : (isHovering ? 0.92 : 1.0))

        configuration.label
            .padding(.vertical, 5)
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(baseColor.opacity(activeOpacity))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
            )
            .onHover { hovering in
                isHovering = hovering
            }
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.12), value: isHovering)
    }
}