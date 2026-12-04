import SwiftUI

struct AnimatedToggle: View {
    @Binding var isOn: Bool
    var accent: Color = SonoraTheme.electricBlue
    var secondaryAccent: Color = SonoraTheme.brightTurquoise
    var size: ToggleScale = .regular

    enum ToggleScale {
        case compact
        case regular

        var width: CGFloat { self == .compact ? 38 : 46 }
        var height: CGFloat { self == .compact ? 22 : 26 }
        var knob: CGFloat { self == .compact ? 16 : 20 }
    }

    @State private var isHovering = false

    var body: some View {
        Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                isOn.toggle()
            }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule(style: .continuous)
                    .fill(
                        isOn
                        ? LinearGradient(colors: [SonoraTheme.violet.opacity(0.92), accent, secondaryAccent], startPoint: .leading, endPoint: .trailing)
                        : LinearGradient(colors: [Color(hex: "#1C2134"), Color(hex: "#141827")], startPoint: .leading, endPoint: .trailing)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(
                                isOn ? Color.white.opacity(0.32) : Color.white.opacity(isHovering ? 0.22 : 0.12),
                                lineWidth: 1
                            )
                    )
                    .shadow(color: isOn ? accent.opacity(0.45) : .clear, radius: 10, x: 0, y: 2)

                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.white, Color(hex: "#E2E8F0")],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: size.knob, height: size.knob)
                    .shadow(color: Color.black.opacity(0.35), radius: 3, x: 0, y: 1.5)
                    .padding(3)
            }
            .frame(width: size.width, height: size.height)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityAddTraits(.isButton)
    }
}
