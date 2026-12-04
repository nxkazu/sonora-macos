import SwiftUI

struct SoundModesView: View {
    @ObservedObject var controller: AudioEngineController
    @State private var showingCreateSheet = false
    @State private var newModeTitle = ""
    @State private var newModeSubtitle = ""

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Режимы звучания")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(SonoraTheme.textPrimary)
                        Text("Мгновенное переключение всего звукового тракта: басы, 10-полосный эквалайзер, динамика и 3D-эффекты")
                            .font(.system(size: 12.5))
                            .foregroundStyle(SonoraTheme.textSecondary)
                    }

                    Spacer()

                    Button {
                        newModeTitle = ""
                        newModeSubtitle = ""
                        showingCreateSheet = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus.circle.fill")
                            Text("Создать свой режим")
                        }
                    }
                    .buttonStyle(SonoraPillButtonStyle(isPrimary: true, accent: SonoraTheme.electricBlue))
                }

                // 8 Built-in Signature Mode Cards + User Custom Modes
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 16) {
                    ForEach(controller.allSoundModes) { mode in
                        modeCard(mode)
                    }
                }
            }
            .padding(24)
        }
        .sheet(isPresented: $showingCreateSheet) {
            createModeSheet
        }
    }

    private func modeCard(_ mode: SoundModePreset) -> some View {
        let isSelected = controller.settings.activeSoundModeID == mode.id
        let primary = Color(hex: mode.accentHex)
        let secondary = Color(hex: mode.secondaryHex)

        return Button {
            controller.applySoundMode(mode)
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [primary.opacity(isSelected ? 0.95 : 0.25), secondary.opacity(isSelected ? 0.85 : 0.14)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 42, height: 42)
                        Image(systemName: mode.symbolName)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(isSelected ? .white : primary)
                    }

                    Spacer()

                    HStack(spacing: 8) {
                        Text(mode.badge)
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .tracking(1.0)
                            .foregroundStyle(isSelected ? .white : primary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(isSelected ? primary.opacity(0.55) : primary.opacity(0.14)))

                        if mode.isCustom {
                            Button {
                                controller.deleteCustomSoundMode(mode)
                            } label: {
                                Image(systemName: "trash.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(SonoraTheme.coralWarning.opacity(0.9))
                                    .padding(6)
                                    .background(Circle().fill(Color.white.opacity(0.08)))
                            }
                            .buttonStyle(.plain)
                            .help("Удалить пользовательский режим")
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(mode.title)
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(SonoraTheme.textPrimary)
                    Text(mode.subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(SonoraTheme.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                // Mini acoustic profile bars showing real DSP signature of this mode
                HStack(spacing: 12) {
                    miniSignatureBar(label: "Бас", value: mode.settings.bassEnabled ? mode.settings.bassBoost / 100.0 : 0.05, color: SonoraTheme.violet)
                    miniSignatureBar(label: "Вокал", value: mode.settings.clarityEnabled ? mode.settings.clarity / 100.0 : 0.12, color: SonoraTheme.skyBlue)
                    miniSignatureBar(label: "Объём", value: (mode.settings.spatialAudioEnabled || mode.settings.spatialDepthEnabled) ? max(0.35, mode.settings.spatialDepth / 100.0) : 0.08, color: SonoraTheme.brightTurquoise)
                    miniSignatureBar(label: "Динамика", value: mode.settings.levelingEnabled ? mode.settings.levelingIntensity / 100.0 : 0.10, color: SonoraTheme.electricBlue)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(SonoraTheme.cardSurface.opacity(isSelected ? 0.92 : 0.74))
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [primary.opacity(isSelected ? 0.24 : 0.06), Color.clear, secondary.opacity(isSelected ? 0.14 : 0.02)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(
                        isSelected
                        ? LinearGradient(colors: [primary, secondary], startPoint: .topLeading, endPoint: .bottomTrailing)
                        : SonoraTheme.glassBorderGradient,
                        lineWidth: isSelected ? 1.6 : 0.9
                    )
            )
            .shadow(color: Color.black.opacity(0.42), radius: 16, x: 0, y: 8)
            .shadow(color: isSelected ? primary.opacity(0.28) : .clear, radius: 18, x: 0, y: 4)
        }
        .buttonStyle(.plain)
    }

    private func miniSignatureBar(label: String, value: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(SonoraTheme.textMuted)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(color)
                        .frame(width: max(4, geo.size.width * CGFloat(max(0, min(1, value)))))
                }
            }
            .frame(height: 4)
        }
    }

    private var createModeSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Создать собственный режим звучания")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(SonoraTheme.textPrimary)

            Text("Сохранит текущие параметры басов, 10-полосного эквалайзера, тонкомпенсации, компрессора и всех 7 эффектов.")
                .font(.system(size: 12.5))
                .foregroundStyle(SonoraTheme.textSecondary)

            TextField("Название режима (например: MY BASS, AIRPODS PRO)", text: $newModeTitle)
                .textFieldStyle(.roundedBorder)

            TextField("Краткое описание характера звука", text: $newModeSubtitle)
                .textFieldStyle(.roundedBorder)

            HStack {
                Spacer()
                Button("Отмена") {
                    showingCreateSheet = false
                }
                .buttonStyle(SonoraPillButtonStyle())

                Button("Сохранить режим") {
                    controller.saveCustomSoundMode(title: newModeTitle, subtitle: newModeSubtitle)
                    showingCreateSheet = false
                }
                .buttonStyle(SonoraPillButtonStyle(isPrimary: true))
                .disabled(newModeTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 420)
        .background(SonoraTheme.background)
    }
}
