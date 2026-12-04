import SwiftUI

struct LevelMeterView: View {
    let rmsL: Float
    let rmsR: Float
    let peakL: Float
    let peakR: Float
    let limiterActive: Bool
    let clipPrevented: Bool
    var compact: Bool = false

    private func dbNormalized(_ linear: Float) -> CGFloat {
        let db = linear <= 1e-5 ? -60.0 : max(-60.0, min(0.0, 20.0 * Double(log10f(linear))))
        return CGFloat((db + 60.0) / 60.0)
    }

    private func formatPeakDB(_ linear: Float) -> String {
        if linear <= 1e-4 { return "−∞ dB" }
        let db = max(-60.0, min(0.0, 20.0 * Double(log10f(linear))))
        return String(format: "%+.1f dB", db)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            HStack {
                Text("УРОВЕНЬ СИГНАЛА")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(SonoraTheme.textMuted)
                Spacer()
                if clipPrevented {
                    Text("ЗАЩИТА")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(SonoraTheme.coralWarning))
                } else if limiterActive {
                    Text("ЛИМИТЕР")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(SonoraTheme.amberGlow)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(SonoraTheme.amberGlow.opacity(0.18)))
                } else {
                    Text(formatPeakDB(max(peakL, peakR)))
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(SonoraTheme.textSecondary)
                }
            }

            VStack(spacing: 4) {
                meterRow(channel: "L", rms: rmsL, peak: peakL)
                meterRow(channel: "R", rms: rmsR, peak: peakR)
            }
        }
    }

    private func meterRow(channel: String, rms: Float, peak: Float) -> some View {
        HStack(spacing: 6) {
            Text(channel)
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundStyle(SonoraTheme.textMuted)
                .frame(width: 10)

            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let rmsW = w * dbNormalized(rms)
                let peakX = w * dbNormalized(peak)

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.07))

                    Capsule()
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: SonoraTheme.brightTurquoise, location: 0.0),
                                    .init(color: SonoraTheme.electricBlue, location: 0.58),
                                    .init(color: SonoraTheme.violet, location: 0.84),
                                    .init(color: SonoraTheme.coralWarning, location: 0.98)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, rmsW))

                    if peak > 0.002 {
                        Capsule()
                            .fill(peak > 0.92 ? SonoraTheme.coralWarning : Color.white.opacity(0.9))
                            .frame(width: 2.5)
                            .offset(x: max(0, min(w - 2.5, peakX - 1.25)))
                    }
                }
            }
            .frame(height: compact ? 5 : 6)
        }
    }
}
