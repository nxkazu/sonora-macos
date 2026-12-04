import SwiftUI

enum SonoraTheme {
    // Core Obsidian & Graphite Palette
    static let background = Color(hex: "#090A10")
    static let sidebarSurface = Color(hex: "#0D0F18")
    static let cardSurface = Color(hex: "#121523")
    static let cardElevated = Color(hex: "#171B2D")
    static let graphite = Color(hex: "#1E2235")

    // Signature Acoustic Accents
    static let violet = Color(hex: "#8B5CF6")
    static let deepViolet = Color(hex: "#6D28D9")
    static let electricBlue = Color(hex: "#3B82F6")
    static let skyBlue = Color(hex: "#38BDF8")
    static let turquoise = Color(hex: "#14B8A6")
    static let brightTurquoise = Color(hex: "#2DD4BF")
    static let coralWarning = Color(hex: "#F43F5E")
    static let amberGlow = Color(hex: "#F59E0B")

    // High-contrast Typography Colors
    static let textPrimary = Color(hex: "#F8FAFC")
    static let textSecondary = Color(hex: "#9EAAC2")
    static let textMuted = Color(hex: "#6B7894")

    // Signature Gradients
    static let brandGradient = LinearGradient(
        colors: [violet, electricBlue, brightTurquoise],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let bassGradient = LinearGradient(
        colors: [Color(hex: "#A855F7"), violet, electricBlue],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let spectrumGradient = LinearGradient(
        colors: [violet, electricBlue, brightTurquoise],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let glassBorderGradient = LinearGradient(
        colors: [
            Color.white.opacity(0.20),
            electricBlue.opacity(0.14),
            Color.white.opacity(0.05)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let activeBorderGradient = LinearGradient(
        colors: [
            violet.opacity(0.65),
            electricBlue.opacity(0.55),
            brightTurquoise.opacity(0.55)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (15, 18, 30)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }
}

struct LiquidGlassCard: ViewModifier {
    var cornerRadius: CGFloat = 18
    var isActive: Bool = false
    var accent: Color = SonoraTheme.electricBlue
    var padding: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(SonoraTheme.cardSurface.opacity(isActive ? 0.84 : 0.72))
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial.opacity(0.28))
                    if isActive {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [accent.opacity(0.14), Color.clear, SonoraTheme.brightTurquoise.opacity(0.05)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        isActive
                        ? LinearGradient(colors: [accent.opacity(0.60), SonoraTheme.brightTurquoise.opacity(0.32), Color.white.opacity(0.10)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        : SonoraTheme.glassBorderGradient,
                        lineWidth: isActive ? 1.15 : 0.85
                    )
            )
            .shadow(color: Color.black.opacity(0.42), radius: 18, x: 0, y: 10)
            .shadow(color: isActive ? accent.opacity(0.16) : .clear, radius: 18, x: 0, y: 4)
    }
}

extension View {
    func liquidGlassCard(
        cornerRadius: CGFloat = 18,
        isActive: Bool = false,
        accent: Color = SonoraTheme.electricBlue,
        padding: CGFloat = 18
    ) -> some View {
        modifier(LiquidGlassCard(cornerRadius: cornerRadius, isActive: isActive, accent: accent, padding: padding))
    }
}

struct SonoraPillButtonStyle: ButtonStyle {
    var isPrimary: Bool = false
    var accent: Color = SonoraTheme.electricBlue

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(isPrimary ? Color.white : SonoraTheme.textPrimary)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Group {
                    if isPrimary {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [SonoraTheme.violet, accent],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                    } else {
                        Capsule()
                            .fill(SonoraTheme.cardElevated.opacity(configuration.isPressed ? 0.95 : 0.78))
                    }
                }
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        isPrimary ? Color.white.opacity(0.28) : Color.white.opacity(0.14),
                        lineWidth: 0.9
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}
