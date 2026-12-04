import SwiftUI

struct StudioTransportBar: View {
    @ObservedObject var controller: AudioEngineController

    private func formatTime(_ sec: Double) -> String {
        guard sec.isFinite && sec >= 0 else { return "0:00" }
        let total = Int(sec)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                // Play / Pause primary control
                Button {
                    controller.toggleStudioPlayback()
                } label: {
                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [SonoraTheme.violet, SonoraTheme.electricBlue],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 36, height: 36)
                            .shadow(color: SonoraTheme.electricBlue.opacity(0.42), radius: 8, x: 0, y: 2)
                        Image(systemName: controller.isStudioPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .offset(x: controller.isStudioPlaying ? 0 : 1)
                    }
                }
                .buttonStyle(.plain)
                .help(controller.isStudioPlaying ? "Пауза" : "Воспроизвести в студии SONORA")

                // Source picker & track title
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(controller.studioSource == .filePlayer
                             ? (controller.loadedTrackTitle ?? "Перетащите аудиофайл или выберите трек")
                             : (controller.studioSource == .demoSynth ? controller.selectedSynthTrack.title : (controller.selectedLiveInputDevice?.name ?? "Живой вход")))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(SonoraTheme.textPrimary)
                            .lineLimit(1)

                        Text(controller.routingMode == .inAppStudio ? "СТУДИЯ IN-APP" : "ПРОСЛУШИВАНИЕ")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .tracking(0.8)
                            .foregroundStyle(SonoraTheme.brightTurquoise)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(SonoraTheme.brightTurquoise.opacity(0.14)))
                    }

                    Text(controller.studioSource == .demoSynth
                         ? controller.selectedSynthTrack.subtitle
                         : (controller.studioSource == .filePlayer
                            ? "Локальное воспроизведение с полной DSP-обработкой без установки драйвера"
                            : "Сквозная обработка сигнала в реальном времени"))
                        .font(.system(size: 11))
                        .foregroundStyle(SonoraTheme.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                // Quick synth demo selector
                Menu {
                    Section("Студийный генератор (без файлов)") {
                        ForEach(SynthDemoTrack.allCases) { track in
                            Button {
                                controller.selectSynthTrack(track)
                            } label: {
                                HStack {
                                    Text(track.title)
                                    if controller.studioSource == .demoSynth && controller.selectedSynthTrack == track {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    }
                    Divider()
                    Button("Открыть аудиофайл (MP3, WAV, FLAC, M4A)...") {
                        controller.pickAndLoadAudioFile()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "music.note")
                        Text("Демо-треки")
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(SonoraTheme.textPrimary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.white.opacity(0.07)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Button {
                    controller.pickAndLoadAudioFile()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "folder.badge.plus")
                        Text("Открыть файл")
                    }
                }
                .buttonStyle(SonoraPillButtonStyle())
            }

            if controller.studioSource == .filePlayer && controller.trackDuration > 0 {
                HStack(spacing: 10) {
                    Text(formatTime(controller.trackPosition))
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(SonoraTheme.textSecondary)
                        .frame(width: 38, alignment: .trailing)

                    Slider(
                        value: Binding(
                            get: { controller.trackPosition },
                            set: { controller.seekStudio(to: $0) }
                        ),
                        in: 0...max(0.1, controller.trackDuration)
                    )
                    .tint(SonoraTheme.brightTurquoise)

                    Text(formatTime(controller.trackDuration))
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(SonoraTheme.textSecondary)
                        .frame(width: 38, alignment: .leading)

                    Button {
                        controller.toggleLoop()
                    } label: {
                        Image(systemName: "repeat")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(controller.isLoopEnabled ? SonoraTheme.brightTurquoise : SonoraTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                    .help("Повтор трека")
                }
            }
        }
        .liquidGlassCard(cornerRadius: 16, isActive: controller.isStudioPlaying, accent: SonoraTheme.electricBlue, padding: 13)
    }
}
