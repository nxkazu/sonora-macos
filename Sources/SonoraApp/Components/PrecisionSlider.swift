import SwiftUI

struct PrecisionSlider: View {
    let title: String
    var subtitle: String? = nil
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...100
    var defaultValue: Double = 0
    var unit: String = "%"
    var decimals: Int = 0
    var accent: Color = SonoraTheme.electricBlue
    var secondaryAccent: Color = SonoraTheme.brightTurquoise
    var isDisabled: Bool = false

    @State private var isDragging = false
    @State private var isHovering = false

    private var normalized: Double {
        let span = max(0.0001, range.upperBound - range.lowerBound)
        return max(0, min(1, (value - range.lowerBound) / span))
    }

    private var formattedValue: String {
        if decimals == 0 {
            return "\(Int(round(value)))\(unit)"
        }
        return String(format: "%.\(decimals)f%@", value, unit)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isDisabled ? SonoraTheme.textMuted : SonoraTheme.textPrimary)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(SonoraTheme.textMuted)
                            .lineLimit(1)
                    }
                }
                Spacer()
                Text(formattedValue)
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(isDisabled ? SonoraTheme.textMuted : (isDragging ? SonoraTheme.brightTurquoise : SonoraTheme.textPrimary))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(isDisabled ? Color.white.opacity(0.03) : accent.opacity(isDragging ? 0.25 : 0.14))
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(isDisabled ? Color.white.opacity(0.06) : accent.opacity(0.32), lineWidth: 0.75)
                    )
            }

            GeometryReader { geo in
                let trackWidth = max(1, geo.size.width)
                let fillWidth = max(0, min(trackWidth, CGFloat(normalized) * trackWidth))
                let knobSize: CGFloat = isDragging ? 18 : (isHovering ? 16 : 14)

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.08))
                        .frame(height: 6)

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: isDisabled
                                ? [SonoraTheme.textMuted.opacity(0.35), SonoraTheme.textMuted.opacity(0.25)]
                                : [SonoraTheme.violet, accent, secondaryAccent],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: fillWidth, height: 6)
                        .shadow(color: isDisabled ? .clear : accent.opacity(0.45), radius: 6, x: 0, y: 0)

                    Circle()
                        .fill(Color.white)
                        .frame(width: knobSize, height: knobSize)
                        .overlay(
                            Circle()
                                .strokeBorder(isDisabled ? SonoraTheme.textMuted : accent, lineWidth: 2)
                        )
                        .shadow(color: isDisabled ? .clear : accent.opacity(0.6), radius: isDragging ? 9 : 5, x: 0, y: 1)
                        .offset(x: max(0, min(trackWidth - knobSize, fillWidth - knobSize * 0.5)))
                }
                .frame(height: 22)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            guard !isDisabled else { return }
                            isDragging = true
                            let ratio = max(0, min(1, Double(gesture.location.x / trackWidth)))
                            value = range.lowerBound + ratio * (range.upperBound - range.lowerBound)
                        }
                        .onEnded { _ in
                            isDragging = false
                        }
                )
                .onTapGesture(count: 2) {
                    guard !isDisabled else { return }
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        value = defaultValue
                    }
                }
            }
            .frame(height: 22)
            .onHover { isHovering = $0 }
        }
        .opacity(isDisabled ? 0.62 : 1.0)
    }
}

struct EQVerticalFader: View {
    let label: String
    let value: Double
    let isDisabled: Bool
    let onChange: (Double) -> Void

    @State private var isDragging = false
    @State private var isHovering = false

    private var formattedDB: String {
        if abs(value) < 0.05 { return "0.0" }
        return String(format: "%+.1f", value)
    }

    var body: some View {
        VStack(spacing: 10) {
            Text(formattedDB)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(
                    isDisabled ? SonoraTheme.textMuted :
                    (value > 0.2 ? SonoraTheme.brightTurquoise : (value < -0.2 ? SonoraTheme.violet : SonoraTheme.textSecondary))
                )
                .frame(height: 18)

            GeometryReader { geo in
                let h = max(1, geo.size.height)
                let midY = h * 0.5
                let norm = max(-1.0, min(1.0, value / 12.0))
                let knobY = midY - CGFloat(norm) * (h * 0.5 - 10)
                let fillTop = min(midY, knobY)
                let fillHeight = abs(knobY - midY)

                ZStack {
                    // Subtle zero tick line
                    Rectangle()
                        .fill(Color.white.opacity(0.16))
                        .frame(width: 22, height: 1)
                        .position(x: geo.size.width * 0.5, y: midY)

                    // Recessed fader channel
                    Capsule()
                        .fill(Color.white.opacity(0.08))
                        .frame(width: 6, height: h)

                    // Bi-directional active gain fill from 0 dB center
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: isDisabled
                                ? [SonoraTheme.textMuted.opacity(0.35), SonoraTheme.textMuted.opacity(0.25)]
                                : (value >= 0
                                   ? [SonoraTheme.brightTurquoise, SonoraTheme.electricBlue]
                                   : [SonoraTheme.electricBlue, SonoraTheme.violet]),
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 6, height: max(2, fillHeight))
                        .position(x: geo.size.width * 0.5, y: fillTop + fillHeight * 0.5)
                        .shadow(color: isDisabled ? .clear : (value >= 0 ? SonoraTheme.brightTurquoise : SonoraTheme.violet).opacity(0.45), radius: 6)

                    // Tactile fader cap
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.white, Color(hex: "#CBD5E1")],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: isDragging || isHovering ? 24 : 20, height: 12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(isDisabled ? SonoraTheme.textMuted : (value >= 0 ? SonoraTheme.brightTurquoise : SonoraTheme.violet), lineWidth: 1.4)
                        )
                        .shadow(color: Color.black.opacity(0.45), radius: 5, x: 0, y: 2)
                        .position(x: geo.size.width * 0.5, y: knobY)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            guard !isDisabled else { return }
                            isDragging = true
                            let usable = max(1, h - 20)
                            let rel = (gesture.location.y - 10) / usable
                            let clamped = max(0, min(1, rel))
                            let db = (1.0 - clamped * 2.0) * 12.0
                            let snapped = abs(db) < 0.35 ? 0.0 : (db * 2.0).rounded() / 2.0
                            onChange(snapped)
                        }
                        .onEnded { _ in
                            isDragging = false
                        }
                )
                .onTapGesture(count: 2) {
                    guard !isDisabled else { return }
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.8)) {
                        onChange(0.0)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 185)
            .onHover { isHovering = $0 }

            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(SonoraTheme.textSecondary)
                .lineLimit(1)
        }
        .opacity(isDisabled ? 0.55 : 1.0)
    }
}
