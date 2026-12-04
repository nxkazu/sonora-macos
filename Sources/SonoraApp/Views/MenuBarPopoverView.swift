import SwiftUI
import AppKit

struct MenuBarPopoverView: View {
    @ObservedObject var controller: AudioEngineController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack {
                SonoraBrandLockup(
                    isActive: controller.settings.masterEnabled,
                    bassPulse: Double(controller.telemetry.bassPulse),
                    compact: true
                )
                Spacer()
                AnimatedToggle(
                    isOn: Binding(
                        get: { controller.settings.masterEnabled },
                        set: { controller.settings.masterEnabled = $0 }
                    ),
                    accent: SonoraTheme.electricBlue,
                    size: .compact
                )
            }

            // Mini Level Meter
            LevelMeterView(
                rmsL: controller.telemetry.outputRmsL,
                rmsR: controller.telemetry.outputRmsR,
                peakL: controller.telemetry.outputPeakL,
                peakR: controller.telemetry.outputPeakR,
                limiterActive: controller.telemetry.limiterActive,
                clipPrevented: controller.telemetry.clipPrevented,
                compact: true
            )
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.04)))

            // Quick 5 Core Module Switches
            VStack(spacing: 8) {
                quickRow("Усиление басов", icon: "speaker.wave.3.fill", accent: SonoraTheme.violet, isOn: Binding(
                    get: { controller.settings.bassEnabled },
                    set: { controller.settings.bassEnabled = $0; controller.settings.activeSoundModeID = nil }
                ))
                quickRow("Эквалайзер 10 полос", icon: "slider.vertical.3", accent: SonoraTheme.electricBlue, isOn: Binding(
                    get: { controller.settings.eqEnabled },
                    set: { controller.settings.eqEnabled = $0; controller.settings.activeSoundModeID = nil }
                ))
                quickRow("Тонкомпенсация", icon: "ear.and.waveform", accent: SonoraTheme.skyBlue, isOn: Binding(
                    get: { controller.settings.loudnessEnabled },
                    set: { controller.settings.loudnessEnabled = $0; controller.settings.activeSoundModeID = nil }
                ))
                quickRow("Выравнивание громкости", icon: "dial.medium.fill", accent: SonoraTheme.turquoise, isOn: Binding(
                    get: { controller.settings.levelingEnabled },
                    set: { controller.settings.levelingEnabled = $0; controller.settings.activeSoundModeID = nil }
                ))
                quickRow("Пространственный звук", icon: "dot.radiowaves.left.and.right", accent: SonoraTheme.brightTurquoise, isOn: Binding(
                    get: { controller.settings.spatialAudioEnabled },
                    set: { controller.settings.spatialAudioEnabled = $0; controller.settings.activeSoundModeID = nil }
                ))
            }

            Divider().overlay(Color.white.opacity(0.08))

            // Quick Mode Picker Grid
            VStack(alignment: .leading, spacing: 6) {
                Text("РЕЖИМ ЗВУЧАНИЯ")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(SonoraTheme.textMuted)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach(PresetsLibrary.builtInSoundModes) { mode in
                        let selected = controller.settings.activeSoundModeID == mode.id
                        Button {
                            controller.applySoundMode(mode)
                        } label: {
                            Text(mode.title)
                                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                .foregroundStyle(selected ? .white : SonoraTheme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(selected ? Color(hex: mode.accentHex).opacity(0.85) : Color.white.opacity(0.05))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Divider().overlay(Color.white.opacity(0.08))

            // Output Device Picker
            HStack {
                Image(systemName: controller.selectedOutputDevice?.iconName ?? "hifispeaker.fill")
                    .foregroundStyle(SonoraTheme.skyBlue)
                    .font(.system(size: 12))
                Picker("Выход", selection: Binding(
                    get: { controller.selectedOutputDevice?.uid ?? "" },
                    set: { uid in
                        if let dev = controller.deviceManager.physicalOutputDevices.first(where: { $0.uid == uid }) {
                            controller.selectOutputDevice(dev)
                        }
                    }
                )) {
                    ForEach(controller.deviceManager.physicalOutputDevices) { dev in
                        Text(dev.name).tag(dev.uid)
                    }
                }
                .labelsHidden()
            }

            // Bottom Actions
            HStack(spacing: 8) {
                Button {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    Text("Открыть SONORA")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SonoraPillButtonStyle(isPrimary: true))

                Button("Сброс") {
                    controller.resetAll()
                }
                .buttonStyle(SonoraPillButtonStyle())

                Button {
                    controller.shutdownCleanly()
                    NSApp.terminate(nil)
                } label: {
                    Image(systemName: "power")
                        .foregroundStyle(SonoraTheme.coralWarning)
                        .padding(7)
                        .background(Circle().fill(Color.white.opacity(0.06)))
                }
                .buttonStyle(.plain)
                .help("Завершить SONORA")
            }
        }
        .padding(16)
        .frame(width: 318)
        .background(SonoraTheme.background)
        .preferredColorScheme(.dark)
    }

    private func quickRow(_ title: String, icon: String, accent: Color, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isOn.wrappedValue && controller.settings.masterEnabled ? accent : SonoraTheme.textMuted)
                .frame(width: 18)
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(SonoraTheme.textPrimary)
            Spacer()
            AnimatedToggle(isOn: isOn, accent: accent, size: .compact)
        }
    }
}
