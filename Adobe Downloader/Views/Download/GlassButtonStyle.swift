import SwiftUI

struct GlassButtonStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        let base = configuration.label
            .font(.system(size: 12, weight: .medium))
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
            .foregroundStyle(tint)

        Group {
            #if compiler(>=6.2)
            if #available(macOS 26, *) {
                base
                    .glassEffect(.regular.tint(tint.opacity(0.18)).interactive(), in: .rect(cornerRadius: 8))
            } else {
                base
                    .background(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(tint.opacity(configuration.isPressed ? 0.22 : 0.10))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(tint.opacity(0.22), lineWidth: 0.5)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            #else
            base
                .background(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(tint.opacity(configuration.isPressed ? 0.22 : 0.10))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(tint.opacity(0.22), lineWidth: 0.5)
                )
                .clipShape(RoundedRectangle(cornerRadius: 8))
            #endif
        }
        .scaleEffect(configuration.isPressed ? 0.96 : 1)
        .animation(.easeInOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct GlassIconButtonStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        let base = configuration.label
            .font(.system(size: 13, weight: .medium))
            .frame(width: 30, height: 30)
            .foregroundStyle(tint)

        Group {
            #if compiler(>=6.2)
            if #available(macOS 26, *) {
                base
                    .glassEffect(.regular.tint(tint.opacity(0.18)).interactive(), in: .circle)
            } else {
                base
                    .background(.ultraThinMaterial)
                    .overlay(
                        Circle().fill(tint.opacity(configuration.isPressed ? 0.22 : 0.10))
                    )
                    .overlay(
                        Circle().strokeBorder(tint.opacity(0.22), lineWidth: 0.5)
                    )
                    .clipShape(Circle())
            }
            #else
            base
                .background(.ultraThinMaterial)
                .overlay(
                    Circle().fill(tint.opacity(configuration.isPressed ? 0.22 : 0.10))
                )
                .overlay(
                    Circle().strokeBorder(tint.opacity(0.22), lineWidth: 0.5)
                )
                .clipShape(Circle())
            #endif
        }
        .scaleEffect(configuration.isPressed ? 0.92 : 1)
        .animation(.easeInOut(duration: 0.12), value: configuration.isPressed)
    }
}
