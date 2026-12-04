import SwiftUI

struct SonoraEmblemView: View {
    var size: CGFloat = 38
    var isActive: Bool = true
    var bassPulse: Double = 0.0

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "#131629"), Color(hex: "#0A0C16")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: isActive
                                ? [SonoraTheme.violet.opacity(0.8), SonoraTheme.electricBlue.opacity(0.75), SonoraTheme.brightTurquoise.opacity(0.75)]
                                : [Color.white.opacity(0.18), Color.white.opacity(0.06)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.25
                        )
                )
                .shadow(color: isActive ? SonoraTheme.violet.opacity(0.32 + bassPulse * 0.25) : .clear, radius: 12, x: 0, y: 4)

            Canvas { context, canvasSize in
                let w = canvasSize.width
                let h = canvasSize.height
                let midY = h * 0.5
                let bars = 5
                let barWidth = w * 0.085
                let spacing = w * 0.065
                let totalW = CGFloat(bars) * barWidth + CGFloat(bars - 1) * spacing
                let startX = (w - totalW) * 0.5
                let heights: [CGFloat] = [0.28, 0.56, 0.78, 0.52, 0.30]
                let pulseBoost = isActive ? CGFloat(bassPulse) * 0.16 : 0.0

                for i in 0..<bars {
                    let frac = min(0.84, heights[i] + (i == 2 ? pulseBoost : pulseBoost * 0.5))
                    let barH = h * frac
                    let x = startX + CGFloat(i) * (barWidth + spacing)
                    let rect = CGRect(x: x, y: midY - barH * 0.5, width: barWidth, height: barH)
                    let path = Path(roundedRect: rect, cornerRadius: barWidth * 0.5)

                    let t = Double(i) / Double(bars - 1)
                    let color: Color = isActive
                        ? (t < 0.5 ? SonoraTheme.violet : (t < 0.8 ? SonoraTheme.electricBlue : SonoraTheme.brightTurquoise))
                        : SonoraTheme.textMuted.opacity(0.55)

                    context.fill(path, with: .color(color))
                }
            }
            .padding(size * 0.14)
        }
        .frame(width: size, height: size)
    }
}

struct SonoraBrandLockup: View {
    var isActive: Bool = true
    var bassPulse: Double = 0.0
    var compact: Bool = false

    var body: some View {
        HStack(spacing: compact ? 10 : 13) {
            SonoraEmblemView(size: compact ? 34 : 42, isActive: isActive, bassPulse: bassPulse)
            VStack(alignment: .leading, spacing: 2) {
                Text("SONORA")
                    .font(.system(size: compact ? 16 : 20, weight: .bold, design: .rounded))
                    .tracking(compact ? 2.4 : 3.2)
                    .foregroundStyle(SonoraTheme.textPrimary)
                Text("AUDIO EXPERIENCE")
                    .font(.system(size: compact ? 8.5 : 9.5, weight: .semibold, design: .rounded))
                    .tracking(2.2)
                    .foregroundStyle(isActive ? SonoraTheme.brightTurquoise : SonoraTheme.textMuted)
            }
        }
    }
}
