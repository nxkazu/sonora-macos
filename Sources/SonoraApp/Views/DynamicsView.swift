import SwiftUI

struct DynamicsView: View {
    @ObservedObject var controller: AudioEngineController

    private var loudActive: Bool {
        controller.settings.masterEnabled && controller.settings.loudnessEnabled
    }

    private var levelActive: Bool {
        controller.settings.masterEnabled && controller.settings.levelingEnabled
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Тонкомпенсация и динамика")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(SonoraTheme.textPrimary)
                    Text("Психоакустическая коррекция восприятия на малой громкости и интеллектуальное выравнивание динамического диапазона")
                        .font(.system(size: 12.5))
                        .foregroundStyle(SonoraTheme.textSecondary)
                }

                // SECTION 5: Loudness Compensation
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .center) {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(loudActive ? SonoraTheme.skyBlue.opacity(0.22) : Color.white.opacity(0.06))
                                    .frame(width: 40, height: 40)
                                Image(systemName: "ear.and.waveform")
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(loudActive ? SonoraTheme.skyBlue : SonoraTheme.textMuted)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Тонкомпенсация (Loudness Compensation)")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(SonoraTheme.textPrimary)
                                Text("Адаптивная кривая ISO-226: усиливает басы и воздух на тихой громкости, мягко снижая коррекцию на пиках")
                                    .font(.system(size: 12))
                                    .foregroundStyle(SonoraTheme.textSecondary)
                            }
                        }
                        Spacer()
                        HStack(spacing: 12) {
                            if loudActive {
                                Text(String(format: "+%.1f dB НЧ", controller.telemetry.loudnessCompensationDB))
                                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(SonoraTheme.skyBlue)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(SonoraTheme.skyBlue.opacity(0.16)))
                            }
                            AnimatedToggle(
                                isOn: Binding(
                                    get: { controller.settings.loudnessEnabled },
                                    set: { controller.settings.loudnessEnabled = $0; controller.settings.activeSoundModeID = nil }
                                ),
                                accent: SonoraTheme.skyBlue,
                                secondaryAccent: SonoraTheme.brightTurquoise
                            )
                        }
                    }

                    // ISO-226 Contour Curve Visualization
                    loudnessContourCanvas

                    PrecisionSlider(
                        title: "Интенсивность тонкомпенсации",
                        subtitle: "Определяет глубину психоакустической компенсации низких (88 Гц) и высоких (9.2 кГц) частот",
                        value: Binding(
                            get: { controller.settings.loudnessIntensity },
                            set: { controller.settings.loudnessIntensity = $0; controller.settings.activeSoundModeID = nil }
                        ),
                        range: 0...100,
                        defaultValue: 45,
                        accent: SonoraTheme.skyBlue,
                        secondaryAccent: SonoraTheme.brightTurquoise,
                        isDisabled: !loudActive
                    )
                }
                .liquidGlassCard(cornerRadius: 20, isActive: loudActive, accent: SonoraTheme.skyBlue, padding: 20)

                // SECTION 6: Volume Leveling
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .center) {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(levelActive ? SonoraTheme.turquoise.opacity(0.22) : Color.white.opacity(0.06))
                                    .frame(width: 40, height: 40)
                                Image(systemName: "dial.medium.fill")
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(levelActive ? SonoraTheme.brightTurquoise : SonoraTheme.textMuted)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Выравнивание громкости (Volume Leveling)")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(SonoraTheme.textPrimary)
                                Text("Мягкий динамический компрессор с авто-выравниванием перепадов и защитой от клиппинга")
                                    .font(.system(size: 12))
                                    .foregroundStyle(SonoraTheme.textSecondary)
                            }
                        }
                        Spacer()
                        AnimatedToggle(
                            isOn: Binding(
                                get: { controller.settings.levelingEnabled },
                                set: { controller.settings.levelingEnabled = $0; controller.settings.activeSoundModeID = nil }
                            ),
                            accent: SonoraTheme.turquoise,
                            secondaryAccent: SonoraTheme.brightTurquoise
                        )
                    }

                    // 3 Modes: Gentle, Balanced, Strong
                    HStack(spacing: 12) {
                        ForEach(LevelingMode.allCases) { mode in
                            let selected = controller.settings.levelingMode == mode
                            Button {
                                controller.setLevelingMode(mode)
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text(mode.title)
                                            .font(.system(size: 13.5, weight: .bold))
                                            .foregroundStyle(selected ? .white : SonoraTheme.textPrimary)
                                        Spacer()
                                        if selected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(SonoraTheme.brightTurquoise)
                                                .font(.system(size: 13))
                                        }
                                    }
                                    Text(mode.description)
                                        .font(.system(size: 11))
                                        .foregroundStyle(selected ? Color.white.opacity(0.84) : SonoraTheme.textMuted)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .multilineTextAlignment(.leading)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(13)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(
                                            selected
                                            ? LinearGradient(colors: [SonoraTheme.turquoise.opacity(0.45), SonoraTheme.electricBlue.opacity(0.32)], startPoint: .topLeading, endPoint: .bottomTrailing)
                                            : LinearGradient(colors: [Color.white.opacity(0.04), Color.white.opacity(0.02)], startPoint: .topLeading, endPoint: .bottomTrailing)
                                        )
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(selected ? SonoraTheme.brightTurquoise.opacity(0.75) : Color.white.opacity(0.08), lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .opacity(levelActive ? 1.0 : 0.58)

                    // Real-time Gain Reduction Meter
                    gainReductionBar

                    PrecisionSlider(
                        title: "Интенсивность выравнивания",
                        subtitle: "Глубина компрессии и сглаживания резких скачков громкости",
                        value: Binding(
                            get: { controller.settings.levelingIntensity },
                            set: { controller.settings.levelingIntensity = $0; controller.settings.activeSoundModeID = nil }
                        ),
                        range: 0...100,
                        defaultValue: 55,
                        accent: SonoraTheme.turquoise,
                        secondaryAccent: SonoraTheme.brightTurquoise,
                        isDisabled: !levelActive
                    )

                    HStack(spacing: 18) {
                        PrecisionSlider(
                            title: "Время атаки",
                            subtitle: "Скорость реакции на громкий пик",
                            value: Binding(
                                get: { controller.settings.levelingAttackMs },
                                set: { controller.settings.levelingAttackMs = $0; controller.settings.activeSoundModeID = nil }
                            ),
                            range: 1...100,
                            defaultValue: controller.settings.levelingMode.defaultAttackMs,
                            unit: " мс",
                            accent: SonoraTheme.electricBlue,
                            secondaryAccent: SonoraTheme.brightTurquoise,
                            isDisabled: !levelActive
                        )

                        PrecisionSlider(
                            title: "Время восстановления",
                            subtitle: "Плавность возврата уровня",
                            value: Binding(
                                get: { controller.settings.levelingReleaseMs },
                                set: { controller.settings.levelingReleaseMs = $0; controller.settings.activeSoundModeID = nil }
                            ),
                            range: 30...1000,
                            defaultValue: controller.settings.levelingMode.defaultReleaseMs,
                            unit: " мс",
                            accent: SonoraTheme.violet,
                            secondaryAccent: SonoraTheme.electricBlue,
                            isDisabled: !levelActive
                        )
                    }

                    // Clip Protection row
                    HStack {
                        HStack(spacing: 10) {
                            Image(systemName: "shield.checkered")
                                .foregroundStyle(controller.settings.clipProtection ? SonoraTheme.brightTurquoise : SonoraTheme.textMuted)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Защита от клиппинга и перегрузки")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(SonoraTheme.textPrimary)
                                Text("Мягкое ограничение пиков предотвращает цифровые искажения даже при максимальной громкости")
                                    .font(.system(size: 11))
                                    .foregroundStyle(SonoraTheme.textMuted)
                            }
                        }
                        Spacer()
                        AnimatedToggle(
                            isOn: Binding(
                                get: { controller.settings.clipProtection },
                                set: { controller.settings.clipProtection = $0 }
                            ),
                            accent: SonoraTheme.brightTurquoise,
                            size: .compact
                        )
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.white.opacity(0.035)))
                }
                .liquidGlassCard(cornerRadius: 20, isActive: levelActive, accent: SonoraTheme.turquoise, padding: 20)
            }
            .padding(24)
        }
    }

    private var loudnessContourCanvas: some View {
        let curve = controller.loudnessCurvePoints
        return ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(hex: "#0A0C16"))

            Canvas { context, size in
                let padX: CGFloat = 14
                let padY: CGFloat = 14
                let w = size.width - padX * 2
                let h = size.height - padY * 2
                let zeroY = padY + h * 0.78

                var zeroLine = Path()
                zeroLine.move(to: CGPoint(x: padX, y: zeroY))
                zeroLine.addLine(to: CGPoint(x: padX + w, y: zeroY))
                context.stroke(zeroLine, with: .color(Color.white.opacity(0.14)), style: StrokeStyle(lineWidth: 0.9, dash: [4, 4]))

                guard curve.count > 1 else { return }
                var line = Path()
                var fill = Path()
                fill.move(to: CGPoint(x: padX, y: zeroY))

                for i in 0..<curve.count {
                    let u = CGFloat(i) / CGFloat(curve.count - 1)
                    let x = padX + u * w
                    let db = max(-3.0, min(11.0, Double(curve[i])))
                    let y = zeroY - CGFloat(db / 11.0) * (h * 0.74)
                    let pt = CGPoint(x: x, y: y)
                    if i == 0 { line.move(to: pt) } else { line.addLine(to: pt) }
                    fill.addLine(to: pt)
                }
                fill.addLine(to: CGPoint(x: padX + w, y: zeroY))
                fill.closeSubpath()

                context.fill(
                    fill,
                    with: .linearGradient(
                        Gradient(colors: [(loudActive ? SonoraTheme.skyBlue : SonoraTheme.textMuted).opacity(0.28), Color.clear]),
                        startPoint: CGPoint(x: 0, y: padY),
                        endPoint: CGPoint(x: 0, y: zeroY)
                    )
                )
                context.stroke(
                    line,
                    with: .linearGradient(
                        Gradient(colors: loudActive ? [SonoraTheme.violet, SonoraTheme.skyBlue, SonoraTheme.brightTurquoise] : [SonoraTheme.textMuted.opacity(0.4), SonoraTheme.textMuted.opacity(0.4)]),
                        startPoint: CGPoint(x: padX, y: 0),
                        endPoint: CGPoint(x: padX + w, y: 0)
                    ),
                    style: StrokeStyle(lineWidth: 2.3, lineCap: .round, lineJoin: .round)
                )
            }

            HStack {
                Text("20 Гц · Бас-контур")
                Spacer()
                Text("1 кГц · Баланс")
                Spacer()
                Text("20 кГц · Воздух")
            }
            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
            .foregroundStyle(SonoraTheme.textMuted)
            .padding(.horizontal, 14)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, 6)
        }
        .frame(height: 108)
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8))
    }

    private var gainReductionBar: some View {
        let gr = min(18.0, Double(controller.telemetry.compressorGainReductionDB))
        let frac = gr / 18.0

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("ПОДАВЛЕНИЕ ПИКОВ (GAIN REDUCTION)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(1.0)
                    .foregroundStyle(SonoraTheme.textMuted)
                Spacer()
                Text(gr > 0.05 ? String(format: "−%.1f dB", gr) : "0.0 dB")
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(gr > 0.5 ? SonoraTheme.brightTurquoise : SonoraTheme.textSecondary)
            }

            GeometryReader { geo in
                ZStack(alignment: .trailing) {
                    Capsule()
                        .fill(Color.white.opacity(0.07))
                    Capsule()
                        .fill(LinearGradient(colors: [SonoraTheme.violet, SonoraTheme.brightTurquoise], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(0, geo.size.width * CGFloat(frac)))
                }
            }
            .frame(height: 7)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.28)))
    }
}
