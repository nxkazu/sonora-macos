import SwiftUI

struct BassBoostView: View {
    @ObservedObject var controller: AudioEngineController

    private var bassActive: Bool {
        controller.settings.masterEnabled && controller.settings.bassEnabled
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                // Header
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Усиление басов")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(SonoraTheme.textPrimary)
                        Text("5-ступенчатый DSP-процессор низких частот с субгармоническим синтезом и защитой динамиков")
                            .font(.system(size: 12.5))
                            .foregroundStyle(SonoraTheme.textSecondary)
                    }

                    Spacer()

                    HStack(spacing: 12) {
                        Button("Сброс баса") {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.84)) {
                                controller.settings.bassBoost = 0
                                controller.settings.deepBass = 0
                                controller.settings.subBass = 0
                                controller.settings.bassPunch = 0
                                controller.settings.bassWarmth = 0
                                controller.settings.activeSoundModeID = nil
                            }
                        }
                        .buttonStyle(SonoraPillButtonStyle())

                        AnimatedToggle(
                            isOn: Binding(
                                get: { controller.settings.bassEnabled },
                                set: { controller.settings.bassEnabled = $0; controller.settings.activeSoundModeID = nil }
                            ),
                            accent: SonoraTheme.violet,
                            secondaryAccent: SonoraTheme.electricBlue
                        )
                    }
                }

                // Live Low-Frequency Bass Wave Visualizer
                bassWaveVisualizer

                // 5 Real Bass DSP Controls
                VStack(spacing: 16) {
                    PrecisionSlider(
                        title: "Усиление басов (Bass Boost)",
                        subtitle: "Основная плотность баса (96 Гц) + психоакустические обертоны для MacBook",
                        value: Binding(
                            get: { controller.settings.bassBoost },
                            set: { controller.settings.bassBoost = $0; controller.settings.activeSoundModeID = nil }
                        ),
                        range: 0...100,
                        defaultValue: 30,
                        accent: SonoraTheme.violet,
                        secondaryAccent: SonoraTheme.electricBlue,
                        isDisabled: !bassActive
                    )

                    Divider().overlay(Color.white.opacity(0.06))

                    PrecisionSlider(
                        title: "Глубокий бас (Deep Bass)",
                        subtitle: "Резонансное расширение глубины в области 58 Гц",
                        value: Binding(
                            get: { controller.settings.deepBass },
                            set: { controller.settings.deepBass = $0; controller.settings.activeSoundModeID = nil }
                        ),
                        range: 0...100,
                        defaultValue: 25,
                        accent: Color(hex: "#7C3AED"),
                        secondaryAccent: SonoraTheme.skyBlue,
                        isDisabled: !bassActive
                    )

                    Divider().overlay(Color.white.opacity(0.06))

                    PrecisionSlider(
                        title: "Суб-бас (Sub Bass)",
                        subtitle: "Синтезатор субгармоник октавой ниже + подъём 38 Гц с фильтром инфразвука 23 Гц",
                        value: Binding(
                            get: { controller.settings.subBass },
                            set: { controller.settings.subBass = $0; controller.settings.activeSoundModeID = nil }
                        ),
                        range: 0...100,
                        defaultValue: 20,
                        accent: Color(hex: "#9333EA"),
                        secondaryAccent: SonoraTheme.violet,
                        isDisabled: !bassActive
                    )

                    Divider().overlay(Color.white.opacity(0.06))

                    PrecisionSlider(
                        title: "Ударность баса (Bass Punch)",
                        subtitle: "Динамический транзиент-шейпер атаки кика и бас-гитары (70–185 Гц)",
                        value: Binding(
                            get: { controller.settings.bassPunch },
                            set: { controller.settings.bassPunch = $0; controller.settings.activeSoundModeID = nil }
                        ),
                        range: 0...100,
                        defaultValue: 25,
                        accent: SonoraTheme.electricBlue,
                        secondaryAccent: SonoraTheme.brightTurquoise,
                        isDisabled: !bassActive
                    )

                    Divider().overlay(Color.white.opacity(0.06))

                    PrecisionSlider(
                        title: "Теплота баса (Bass Warmth)",
                        subtitle: "Аналоговое ламповое насыщение чётными гармониками ниже 230 Гц",
                        value: Binding(
                            get: { controller.settings.bassWarmth },
                            set: { controller.settings.bassWarmth = $0; controller.settings.activeSoundModeID = nil }
                        ),
                        range: 0...100,
                        defaultValue: 20,
                        accent: Color(hex: "#C084FC"),
                        secondaryAccent: SonoraTheme.electricBlue,
                        isDisabled: !bassActive
                    )
                }
                .liquidGlassCard(cornerRadius: 20, isActive: bassActive, accent: SonoraTheme.violet, padding: 20)

                // Quick Bass Presets Bar
                HStack(spacing: 10) {
                    Text("Быстрая калибровка баса:")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(SonoraTheme.textSecondary)

                    bassQuickPreset("Аккуратный", boost: 28, deep: 24, sub: 16, punch: 25, warmth: 20)
                    bassQuickPreset("Клубный удар", boost: 68, deep: 60, sub: 52, punch: 84, warmth: 35)
                    bassQuickPreset("Глубокий саб", boost: 74, deep: 86, sub: 88, punch: 48, warmth: 58)
                    bassQuickPreset("Экстремальный", boost: 95, deep: 92, sub: 90, punch: 82, warmth: 66)
                }
            }
            .padding(24)
        }
    }

    private var bassWaveVisualizer: some View {
        let tel = controller.telemetry
        let intensity = controller.settings.combinedBassIntensity
        let pulse = Double(tel.bassPulse)

        return ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "#120D22"), Color(hex: "#090A12")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    let midY = size.height * 0.52
                    let drive = bassActive ? (0.28 + intensity * 1.15 + pulse * 0.85) : 0.12

                    // Resonant violet subwoofer aura
                    let auraCenter = CGPoint(x: size.width * 0.5, y: midY)
                    context.fill(
                        Path(CGRect(origin: .zero, size: size)),
                        with: .radialGradient(
                            Gradient(colors: [
                                SonoraTheme.violet.opacity(bassActive ? min(0.45, 0.14 + intensity * 0.20 + pulse * 0.22) : 0.04),
                                SonoraTheme.electricBlue.opacity(bassActive ? 0.08 : 0.02),
                                Color.clear
                            ]),
                            center: auraCenter,
                            startRadius: 10,
                            endRadius: size.width * 0.48
                        )
                    )

                    // Multi-layer low-frequency wave ribbons responding to actual 120 Hz LPF bassWave + settings
                    let waveConfigs: [(color: Color, freq: Double, speed: Double, amp: Double, width: CGFloat)] = [
                        (SonoraTheme.violet, 1.5, 2.4, 0.34, 3.2),
                        (Color(hex: "#A855F7"), 2.2, -1.9, 0.25, 2.2),
                        (SonoraTheme.electricBlue, 3.0, 3.1, 0.18, 1.8)
                    ]

                    let pts = tel.bassWave
                    let hasLiveWave = pts.contains { abs($0) > 0.002 }

                    for (layerIdx, cfg) in waveConfigs.enumerated() {
                        var path = Path()
                        let steps = 96
                        for i in 0...steps {
                            let u = Double(i) / Double(steps)
                            let x = CGFloat(u) * size.width
                            let env = sin(u * .pi)
                            let synthSine = sin(u * .pi * 2.0 * cfg.freq + time * cfg.speed)
                            let liveIdx = min(pts.count - 1, Int(u * Double(pts.count - 1)))
                            let liveSample = hasLiveWave ? Double(pts[liveIdx]) * (1.0 + intensity * 0.85) : 0.0

                            let combined = (synthSine * 0.45 * drive + liveSample * (layerIdx == 0 ? 1.15 : 0.72)) * env
                            let y = midY + CGFloat(combined) * size.height * CGFloat(cfg.amp)
                            if i == 0 {
                                path.move(to: CGPoint(x: x, y: y))
                            } else {
                                path.addLine(to: CGPoint(x: x, y: y))
                            }
                        }

                        context.stroke(
                            path,
                            with: .linearGradient(
                                Gradient(colors: [
                                    cfg.color.opacity(0.2),
                                    cfg.color.opacity(bassActive ? 0.95 : 0.35),
                                    SonoraTheme.brightTurquoise.opacity(bassActive ? 0.85 : 0.25),
                                    cfg.color.opacity(0.2)
                                ]),
                                startPoint: CGPoint(x: 0, y: midY),
                                endPoint: CGPoint(x: size.width, y: midY)
                            ),
                            style: StrokeStyle(lineWidth: cfg.width, lineCap: .round, lineJoin: .round)
                        )
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

            VStack {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "waveform.path.ecg")
                            .foregroundStyle(SonoraTheme.violet)
                        Text("НИЗКОЧАСТОТНАЯ ВОЛНА (<120 Гц)")
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .tracking(1.1)
                            .foregroundStyle(SonoraTheme.textSecondary)
                    }
                    Spacer()
                    Text("ИНТЕНСИВНОСТЬ \(Int(round(intensity * 100)))%")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(bassActive ? Color(hex: "#C4B5FD") : SonoraTheme.textMuted)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(SonoraTheme.violet.opacity(bassActive ? 0.22 : 0.08)))
                }
                .padding(16)
                Spacer()
            }
        }
        .frame(height: 185)
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(
                    bassActive
                    ? LinearGradient(colors: [SonoraTheme.violet.opacity(0.65), SonoraTheme.electricBlue.opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    : SonoraTheme.glassBorderGradient,
                    lineWidth: 1.1
                )
        )
        .shadow(color: bassActive ? SonoraTheme.violet.opacity(0.18 + intensity * 0.22) : .clear, radius: 22, x: 0, y: 8)
    }

    private func bassQuickPreset(_ name: String, boost: Double, deep: Double, sub: Double, punch: Double, warmth: Double) -> some View {
        Button(name) {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                controller.settings.bassEnabled = true
                controller.settings.bassBoost = boost
                controller.settings.deepBass = deep
                controller.settings.subBass = sub
                controller.settings.bassPunch = punch
                controller.settings.bassWarmth = warmth
                controller.settings.activeSoundModeID = nil
            }
        }
        .buttonStyle(SonoraPillButtonStyle())
    }
}
