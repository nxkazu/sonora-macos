import SwiftUI

struct OverviewStageView: View {
    @ObservedObject var controller: AudioEngineController

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                // Top Brand & Master Power Header
                headerBar

                // Massive WOW Interactive Real-time Audio Visualizer
                SpectrumVisualizerView(controller: controller, height: 256)

                // Quick In-App Studio Transport (instant sound audition or active file playback)
                StudioTransportBar(controller: controller)

                // 5 Core Audio Enhancement Modules (symmetric 5-column deck — zero orphans!)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Основные модули обработки")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(SonoraTheme.textPrimary)
                        Spacer()
                        Text("\(controller.settings.activeModuleCount) активн.")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(SonoraTheme.brightTurquoise)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 3.5)
                            .background(Capsule().fill(SonoraTheme.brightTurquoise.opacity(0.12)))
                    }

                    HStack(spacing: 11) {
                        coreModuleCard(
                            title: "Усиление басов",
                            detail: controller.settings.bassEnabled
                                ? "Бас \(Int(controller.settings.bassBoost))% · Суб \(Int(controller.settings.subBass))%"
                                : "Выключено",
                            icon: "speaker.wave.3.fill",
                            accent: SonoraTheme.violet,
                            isOn: Binding(
                                get: { controller.settings.bassEnabled },
                                set: { controller.settings.bassEnabled = $0; controller.settings.activeSoundModeID = nil }
                            ),
                            destination: .bass
                        )

                        coreModuleCard(
                            title: "Эквалайзер",
                            detail: controller.settings.eqEnabled
                                ? (controller.allEQPresets.first(where: { $0.id == controller.settings.selectedEQPresetID })?.name ?? "10 полос")
                                : "Выключено",
                            icon: "slider.vertical.3",
                            accent: SonoraTheme.electricBlue,
                            isOn: Binding(
                                get: { controller.settings.eqEnabled },
                                set: { controller.settings.eqEnabled = $0; controller.settings.activeSoundModeID = nil }
                            ),
                            destination: .equalizer
                        )

                        coreModuleCard(
                            title: "Тонкомпенсация",
                            detail: controller.settings.loudnessEnabled
                                ? "ISO · \(Int(controller.settings.loudnessIntensity))% (+\(String(format: "%.1f", controller.telemetry.loudnessCompensationDB)) dB)"
                                : "Тихая громкость",
                            icon: "ear.and.waveform",
                            accent: SonoraTheme.skyBlue,
                            isOn: Binding(
                                get: { controller.settings.loudnessEnabled },
                                set: { controller.settings.loudnessEnabled = $0; controller.settings.activeSoundModeID = nil }
                            ),
                            destination: .dynamics
                        )

                        coreModuleCard(
                            title: "Выравнивание",
                            detail: controller.settings.levelingEnabled
                                ? "\(controller.settings.levelingMode.title)"
                                : "Компрессор",
                            icon: "dial.medium.fill",
                            accent: SonoraTheme.turquoise,
                            isOn: Binding(
                                get: { controller.settings.levelingEnabled },
                                set: { controller.settings.levelingEnabled = $0; controller.settings.activeSoundModeID = nil }
                            ),
                            destination: .dynamics
                        )

                        coreModuleCard(
                            title: "3D Пространство",
                            detail: controller.settings.spatialAudioEnabled
                                ? "Объём · \(Int(controller.settings.stereoWidth))%"
                                : "Сцена Spatial",
                            icon: "dot.radiowaves.left.and.right",
                            accent: SonoraTheme.brightTurquoise,
                            isOn: Binding(
                                get: { controller.settings.spatialAudioEnabled },
                                set: { controller.settings.spatialAudioEnabled = $0; controller.settings.activeSoundModeID = nil }
                            ),
                            destination: .effects
                        )
                    }
                }

                // Quick Sound Modes Ribbon
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Быстрое переключение режимов")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(SonoraTheme.textPrimary)
                        Spacer()
                        Button {
                            withAnimation(.easeInOut(duration: 0.22)) {
                                controller.selectedSection = .modes
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text("Все режимы")
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .bold))
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(SonoraTheme.skyBlue)
                        }
                        .buttonStyle(.plain)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 9) {
                            ForEach(controller.allSoundModes) { mode in
                                let isSelected = controller.settings.activeSoundModeID == mode.id
                                let accent = Color(hex: mode.accentHex)
                                Button {
                                    controller.applySoundMode(mode)
                                } label: {
                                    HStack(spacing: 7) {
                                        Image(systemName: mode.symbolName)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(isSelected ? .white : accent)
                                        Text(mode.title)
                                            .font(.system(size: 11.5, weight: .bold, design: .rounded))
                                            .foregroundStyle(isSelected ? .white : SonoraTheme.textPrimary)
                                    }
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 8.5)
                                    .background(
                                        Capsule()
                                            .fill(
                                                isSelected
                                                ? LinearGradient(colors: [accent, Color(hex: mode.secondaryHex)], startPoint: .leading, endPoint: .trailing)
                                                : LinearGradient(colors: [SonoraTheme.cardSurface.opacity(0.85), SonoraTheme.cardElevated.opacity(0.7)], startPoint: .leading, endPoint: .trailing)
                                            )
                                    )
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(isSelected ? Color.white.opacity(0.35) : Color.white.opacity(0.10), lineWidth: 0.9)
                                    )
                                    .shadow(color: isSelected ? accent.opacity(0.4) : .clear, radius: 10, x: 0, y: 3)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 18)
        }
    }

    private var headerBar: some View {
        HStack(spacing: 16) {
            SonoraBrandLockup(
                isActive: controller.settings.masterEnabled,
                bassPulse: Double(controller.telemetry.bassPulse)
            )

            Spacer()

            // Live Processing Activity Status Pill
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    controller.selectedSection = .audioSettings
                }
            } label: {
                HStack(spacing: 8) {
                    Circle()
                        .fill(controller.engineStatus.isRunning && controller.settings.masterEnabled
                              ? SonoraTheme.brightTurquoise
                              : (controller.engineStatus.isRunning ? SonoraTheme.amberGlow : SonoraTheme.textMuted))
                        .frame(width: 8, height: 8)
                        .shadow(color: controller.settings.masterEnabled ? SonoraTheme.brightTurquoise : .clear, radius: 6)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(controller.settings.masterEnabled ? "ОБРАБОТКА АКТИВНА" : "ОБХОД (BYPASS)")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .tracking(1.1)
                            .foregroundStyle(controller.settings.masterEnabled ? SonoraTheme.brightTurquoise : SonoraTheme.amberGlow)
                        Text(controller.routingMode.shortTitle + " · " + (controller.selectedOutputDevice?.name ?? "Выход Mac"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(SonoraTheme.textSecondary)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(SonoraTheme.cardSurface.opacity(0.85)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.9))
            }
            .buttonStyle(.plain)

            // Prominent Master Power Toggle Button
            Button {
                controller.toggleMaster()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "power")
                        .font(.system(size: 14, weight: .bold))
                    Text(controller.settings.masterEnabled ? "Включено" : "Выключено")
                        .font(.system(size: 13, weight: .bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .background(
                    Capsule()
                        .fill(
                            controller.settings.masterEnabled
                            ? LinearGradient(colors: [SonoraTheme.violet, SonoraTheme.electricBlue, SonoraTheme.turquoise], startPoint: .leading, endPoint: .trailing)
                            : LinearGradient(colors: [Color(hex: "#202437"), Color(hex: "#161927")], startPoint: .leading, endPoint: .trailing)
                        )
                )
                .overlay(
                    Capsule()
                        .strokeBorder(controller.settings.masterEnabled ? Color.white.opacity(0.32) : Color.white.opacity(0.14), lineWidth: 1)
                )
                .shadow(color: controller.settings.masterEnabled ? SonoraTheme.electricBlue.opacity(0.45) : .clear, radius: 14, x: 0, y: 4)
            }
            .buttonStyle(.plain)
        }
    }

    private func coreModuleCard(
        title: String,
        detail: String,
        icon: String,
        accent: Color,
        isOn: Binding<Bool>,
        destination: SidebarSection
    ) -> some View {
        let active = controller.settings.masterEnabled && isOn.wrappedValue

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(active ? accent.opacity(0.22) : Color.white.opacity(0.06))
                        .frame(width: 32, height: 32)
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(active ? accent : SonoraTheme.textMuted)
                }

                Spacer()

                AnimatedToggle(isOn: isOn, accent: accent, size: .compact)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(SonoraTheme.textPrimary)
                    .lineLimit(1)
                Text(detail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(active ? SonoraTheme.textSecondary : SonoraTheme.textMuted)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlassCard(cornerRadius: 16, isActive: active, accent: accent, padding: 13)
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.22)) {
                controller.selectedSection = destination
            }
        }
    }
}
