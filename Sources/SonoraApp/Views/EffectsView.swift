import SwiftUI

struct EffectsView: View {
    @ObservedObject var controller: AudioEngineController

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                // Header
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Аудиоэффекты")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(SonoraTheme.textPrimary)
                        Text("7 независимых студийных DSP-модулей с плавным переключением без щелчков")
                            .font(.system(size: 12.5))
                            .foregroundStyle(SonoraTheme.textSecondary)
                    }
                    Spacer()

                    // Master Spatial Audio quick pill
                    HStack(spacing: 10) {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .foregroundStyle(controller.settings.spatialAudioEnabled ? SonoraTheme.brightTurquoise : SonoraTheme.textMuted)
                        Text("Пространственный звук")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(SonoraTheme.textPrimary)
                        AnimatedToggle(
                            isOn: Binding(
                                get: { controller.settings.spatialAudioEnabled },
                                set: { controller.settings.spatialAudioEnabled = $0; controller.settings.activeSoundModeID = nil }
                            ),
                            accent: SonoraTheme.brightTurquoise,
                            size: .compact
                        )
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(SonoraTheme.cardSurface.opacity(0.85)))
                    .overlay(Capsule().strokeBorder(controller.settings.spatialAudioEnabled ? SonoraTheme.brightTurquoise.opacity(0.45) : Color.white.opacity(0.1), lineWidth: 1))
                }

                // 7 Independent Audio Effects in 2-column grid
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 16) {
                    effectModuleCard(
                        title: "Ширина стерео",
                        englishTag: "Stereo Width",
                        description: "Mid/Side расширение звуковой сцены с моно-стабилизацией басов ниже 125 Гц",
                        icon: "arrow.left.and.right.circle.fill",
                        accent: SonoraTheme.electricBlue,
                        secondaryAccent: SonoraTheme.brightTurquoise,
                        isOn: Binding(
                            get: { controller.settings.stereoWidthEnabled },
                            set: { controller.settings.stereoWidthEnabled = $0; controller.settings.activeSoundModeID = nil }
                        ),
                        value: Binding(
                            get: { controller.settings.stereoWidth },
                            set: { controller.settings.stereoWidth = $0; controller.settings.activeSoundModeID = nil }
                        ),
                        defaultValue: 35,
                        liveBadge: nil
                    )

                    effectModuleCard(
                        title: "Пространственная глубина",
                        englishTag: "Spatial Depth",
                        description: "4-канальные ранние отражения и диффузоры Шрёдера для объёмного 3D-звучания",
                        icon: "cube.transparent.fill",
                        accent: SonoraTheme.brightTurquoise,
                        secondaryAccent: SonoraTheme.electricBlue,
                        isOn: Binding(
                            get: { controller.settings.spatialDepthEnabled },
                            set: { controller.settings.spatialDepthEnabled = $0; controller.settings.activeSoundModeID = nil }
                        ),
                        value: Binding(
                            get: { controller.settings.spatialDepth },
                            set: { controller.settings.spatialDepth = $0; controller.settings.activeSoundModeID = nil }
                        ),
                        defaultValue: 30,
                        liveBadge: nil
                    )

                    effectModuleCard(
                        title: "Чёткость",
                        englishTag: "Clarity",
                        description: "Артикуляция вокала (2.9 кГц) и очистка мутности в нижней середине (330 Гц)",
                        icon: "sparkles",
                        accent: SonoraTheme.skyBlue,
                        secondaryAccent: SonoraTheme.brightTurquoise,
                        isOn: Binding(
                            get: { controller.settings.clarityEnabled },
                            set: { controller.settings.clarityEnabled = $0; controller.settings.activeSoundModeID = nil }
                        ),
                        value: Binding(
                            get: { controller.settings.clarity },
                            set: { controller.settings.clarity = $0; controller.settings.activeSoundModeID = nil }
                        ),
                        defaultValue: 26,
                        liveBadge: nil
                    )

                    effectModuleCard(
                        title: "Усиление высоких",
                        englishTag: "Treble Boost",
                        description: "Шёлковый воздушный фильтр на 9.5 кГц для блеска тарелок и деталей без резкости",
                        icon: "sun.max.fill",
                        accent: Color(hex: "#22D3EE"),
                        secondaryAccent: SonoraTheme.electricBlue,
                        isOn: Binding(
                            get: { controller.settings.trebleBoostEnabled },
                            set: { controller.settings.trebleBoostEnabled = $0; controller.settings.activeSoundModeID = nil }
                        ),
                        value: Binding(
                            get: { controller.settings.trebleBoost },
                            set: { controller.settings.trebleBoost = $0; controller.settings.activeSoundModeID = nil }
                        ),
                        defaultValue: 20,
                        liveBadge: nil
                    )

                    effectModuleCard(
                        title: "Теплота звучания",
                        englishTag: "Warmth",
                        description: "Аналоговый телесный окрас (210 Гц), мягкие чётные гармоники и шёлковый верх",
                        icon: "flame.fill",
                        accent: Color(hex: "#A855F7"),
                        secondaryAccent: SonoraTheme.violet,
                        isOn: Binding(
                            get: { controller.settings.warmthEnabled },
                            set: { controller.settings.warmthEnabled = $0; controller.settings.activeSoundModeID = nil }
                        ),
                        value: Binding(
                            get: { controller.settings.warmth },
                            set: { controller.settings.warmth = $0; controller.settings.activeSoundModeID = nil }
                        ),
                        defaultValue: 22,
                        liveBadge: nil
                    )

                    effectModuleCard(
                        title: "Эксайтер",
                        englishTag: "Exciter",
                        description: "Гармоническое обогащение верхних частот (>3.2 кГц) для оживления сжатого аудио",
                        icon: "bolt.fill",
                        accent: SonoraTheme.violet,
                        secondaryAccent: SonoraTheme.brightTurquoise,
                        isOn: Binding(
                            get: { controller.settings.exciterEnabled },
                            set: { controller.settings.exciterEnabled = $0; controller.settings.activeSoundModeID = nil }
                        ),
                        value: Binding(
                            get: { controller.settings.exciter },
                            set: { controller.settings.exciter = $0; controller.settings.activeSoundModeID = nil }
                        ),
                        defaultValue: 20,
                        liveBadge: nil
                    )
                }

                // Full-width Lookahead Limiter card (7th effect — critical output protection!)
                effectModuleCard(
                    title: "Лимитер — защита от перегрузки",
                    englishTag: "Lookahead True-Peak Limiter",
                    description: "Прецизионный лимитер с опережением 2.5 мс гарантирует отсутствие клиппинга и защищает динамики MacBook даже на экстремальном басе",
                    icon: "shield.lefthalf.filled",
                    accent: controller.telemetry.limiterActive ? SonoraTheme.amberGlow : SonoraTheme.turquoise,
                    secondaryAccent: SonoraTheme.brightTurquoise,
                    isOn: Binding(
                        get: { controller.settings.limiterEnabled },
                        set: { controller.settings.limiterEnabled = $0; controller.settings.activeSoundModeID = nil }
                    ),
                    value: Binding(
                        get: { controller.settings.limiterIntensity },
                        set: { controller.settings.limiterIntensity = $0; controller.settings.activeSoundModeID = nil }
                    ),
                    defaultValue: 45,
                    liveBadge: controller.telemetry.limiterGainReductionDB > 0.1
                        ? String(format: "АКТИВЕН −%.1f dB", controller.telemetry.limiterGainReductionDB)
                        : "ПИКИ В НОРМЕ"
                )
            }
            .padding(24)
        }
    }

    private func effectModuleCard(
        title: String,
        englishTag: String,
        description: String,
        icon: String,
        accent: Color,
        secondaryAccent: Color,
        isOn: Binding<Bool>,
        value: Binding<Double>,
        defaultValue: Double,
        liveBadge: String?
    ) -> some View {
        let active = controller.settings.masterEnabled && isOn.wrappedValue

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(active ? accent.opacity(0.22) : Color.white.opacity(0.06))
                        .frame(width: 38, height: 38)
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(active ? accent : SonoraTheme.textMuted)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.system(size: 14.5, weight: .bold))
                            .foregroundStyle(SonoraTheme.textPrimary)
                        if let liveBadge, active {
                            Text(liveBadge)
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(SonoraTheme.amberGlow)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(SonoraTheme.amberGlow.opacity(0.16)))
                        }
                    }
                    Text(englishTag)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(active ? accent.opacity(0.95) : SonoraTheme.textMuted)
                }

                Spacer()

                AnimatedToggle(isOn: isOn, accent: accent, secondaryAccent: secondaryAccent, size: .compact)
            }

            Text(description)
                .font(.system(size: 11.5))
                .foregroundStyle(SonoraTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            PrecisionSlider(
                title: "Уровень эффекта",
                value: value,
                range: 0...100,
                defaultValue: defaultValue,
                accent: accent,
                secondaryAccent: secondaryAccent,
                isDisabled: !active
            )
        }
        .liquidGlassCard(cornerRadius: 18, isActive: active, accent: accent, padding: 17)
    }
}
