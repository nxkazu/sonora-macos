import SwiftUI

struct AudioRoutingSettingsView: View {
    @ObservedObject var controller: AudioEngineController
    @State private var confirmResetAll = false

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                // Header
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Аудиоустройства и система")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(SonoraTheme.textPrimary)
                        Text("Честная маршрутизация системного звука macOS, управление виртуальным драйвером и параметры запуска")
                            .font(.system(size: 12.5))
                            .foregroundStyle(SonoraTheme.textSecondary)
                    }
                    Spacer()
                    Button {
                        controller.deviceManager.refresh()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.clockwise")
                            Text("Обновить устройства")
                        }
                    }
                    .buttonStyle(SonoraPillButtonStyle())
                }

                // Engine Status Banner
                statusBanner

                // 3 Routing Mode Cards
                VStack(alignment: .leading, spacing: 12) {
                    Text("Режим маршрутизации аудио")
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundStyle(SonoraTheme.textPrimary)

                    HStack(spacing: 14) {
                        ForEach(AudioRoutingMode.allCases) { mode in
                            let selected = controller.routingMode == mode
                            Button {
                                controller.switchRoutingMode(mode)
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(mode.badge)
                                            .font(.system(size: 9, weight: .bold, design: .rounded))
                                            .tracking(0.9)
                                            .foregroundStyle(selected ? .white : SonoraTheme.brightTurquoise)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Capsule().fill(selected ? SonoraTheme.electricBlue.opacity(0.65) : SonoraTheme.brightTurquoise.opacity(0.14)))
                                        Spacer()
                                        if selected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(SonoraTheme.brightTurquoise)
                                        }
                                    }

                                    Text(mode.title)
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(SonoraTheme.textPrimary)

                                    Text(mode.subtitle)
                                        .font(.system(size: 11))
                                        .foregroundStyle(SonoraTheme.textSecondary)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                .padding(15)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(SonoraTheme.cardSurface.opacity(selected ? 0.92 : 0.72))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(selected ? SonoraTheme.activeBorderGradient : SonoraTheme.glassBorderGradient, lineWidth: selected ? 1.4 : 0.9)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Output Device & Mode-Specific Configuration
                VStack(alignment: .leading, spacing: 16) {
                    Text("Устройство вывода звука")
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundStyle(SonoraTheme.textPrimary)

                    if controller.deviceManager.physicalOutputDevices.isEmpty {
                        Text("Физические устройства вывода не обнаружены.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(SonoraTheme.textMuted)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 10)], spacing: 10) {
                            ForEach(controller.deviceManager.physicalOutputDevices) { device in
                                let selected = controller.selectedOutputDevice?.uid == device.uid
                                Button {
                                    controller.selectOutputDevice(device)
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: device.iconName)
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundStyle(selected ? SonoraTheme.brightTurquoise : SonoraTheme.textSecondary)
                                            .frame(width: 24)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(device.name)
                                                .font(.system(size: 12.5, weight: .semibold))
                                                .foregroundStyle(SonoraTheme.textPrimary)
                                                .lineLimit(1)
                                            Text("\(device.transportLabel) · \(Int(device.sampleRate / 1000)) кГц · \(device.outputChannels) кан.")
                                                .font(.system(size: 10.5))
                                                .foregroundStyle(SonoraTheme.textMuted)
                                        }
                                        Spacer()
                                        if selected {
                                            Circle()
                                                .fill(SonoraTheme.brightTurquoise)
                                                .frame(width: 8, height: 8)
                                        }
                                    }
                                    .padding(11)
                                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(selected ? SonoraTheme.electricBlue.opacity(0.18) : Color.white.opacity(0.035)))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(selected ? SonoraTheme.electricBlue.opacity(0.55) : Color.white.opacity(0.07), lineWidth: 0.9))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Divider().overlay(Color.white.opacity(0.06))

                    // Mode-specific controls
                    if controller.routingMode == .systemTap {
                        systemTapExplanation
                    } else if controller.routingMode == .virtualDriver {
                        virtualDriverPanel
                    } else {
                        inAppStudioPanel
                    }
                }
                .liquidGlassCard(cornerRadius: 20, isActive: controller.engineStatus.isRunning, accent: SonoraTheme.electricBlue, padding: 20)

                // System Preferences, Output Gain & Reset All
                VStack(alignment: .leading, spacing: 16) {
                    Text("Параметры приложения и сброс")
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundStyle(SonoraTheme.textPrimary)

                    PrecisionSlider(
                        title: "Выходное усиление (Master Trim)",
                        subtitle: "Точная калибровка выходного уровня перед лимитером (−12 .. +6 dB)",
                        value: Binding(
                            get: { controller.settings.outputGainDB },
                            set: { controller.settings.outputGainDB = $0 }
                        ),
                        range: -12...6,
                        defaultValue: 0,
                        unit: " dB",
                        decimals: 1,
                        accent: SonoraTheme.electricBlue,
                        secondaryAccent: SonoraTheme.brightTurquoise
                    )

                    Divider().overlay(Color.white.opacity(0.06))

                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Запускать SONORA вместе с macOS")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(SonoraTheme.textPrimary)
                            Text(controller.launchAtLogin.statusMessage ?? "Автоматический старт приложения и иконки в строке меню при входе в систему")
                                .font(.system(size: 11.5))
                                .foregroundStyle(SonoraTheme.textSecondary)
                        }
                        Spacer()
                        AnimatedToggle(
                            isOn: Binding(
                                get: { controller.launchAtLogin.isEnabled },
                                set: { controller.launchAtLogin.setEnabled($0) }
                            ),
                            accent: SonoraTheme.electricBlue,
                            size: .compact
                        )
                    }

                    Divider().overlay(Color.white.opacity(0.06))

                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Сбросить все настройки звука (Reset All)")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(SonoraTheme.textPrimary)
                            Text("Возвращает эквалайзер, басы, тонкомпенсацию, компрессор и эффекты в нейтральное состояние STUDIO")
                                .font(.system(size: 11.5))
                                .foregroundStyle(SonoraTheme.textSecondary)
                        }
                        Spacer()
                        Button {
                            confirmResetAll = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.counterclockwise")
                                Text("Сбросить всё")
                            }
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background(Capsule().fill(SonoraTheme.coralWarning.opacity(0.85)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .liquidGlassCard(cornerRadius: 20, isActive: false, padding: 20)
            }
            .padding(24)
        }
        .alert("Сбросить все настройки SONORA?", isPresented: $confirmResetAll) {
            Button("Отмена", role: .cancel) {}
            Button("Сбросить всё", role: .destructive) {
                controller.resetAll()
            }
        } message: {
            Text("Все параметры басов, эквалайзера и аудиоэффектов вернутся в нейтральный студийный профиль. Сохранённые пользовательские пресеты останутся.")
        }
    }

    private var statusBanner: some View {
        let isErr: Bool = {
            if case .error = controller.engineStatus { return true }
            if case .permissionRequired = controller.engineStatus { return true }
            return false
        }()

        return HStack(spacing: 12) {
            Circle()
                .fill(controller.engineStatus.isRunning ? SonoraTheme.brightTurquoise : (isErr ? SonoraTheme.coralWarning : SonoraTheme.amberGlow))
                .frame(width: 10, height: 10)
                .shadow(color: controller.engineStatus.isRunning ? SonoraTheme.brightTurquoise : .clear, radius: 6)

            VStack(alignment: .leading, spacing: 2) {
                Text(controller.engineStatus.isRunning ? "Аудиопоток активен" : (isErr ? "Требуется действие" : "Аудиопоток остановлен"))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(SonoraTheme.textPrimary)
                Text(controller.engineStatus.label)
                    .font(.system(size: 11.5))
                    .foregroundStyle(SonoraTheme.textSecondary)
            }

            Spacer()

            if case .permissionRequired = controller.engineStatus {
                Button("Открыть разрешения macOS") {
                    controller.openSystemAudioPrivacySettings()
                }
                .buttonStyle(SonoraPillButtonStyle(isPrimary: true, accent: SonoraTheme.amberGlow))
            }

            Button(controller.engineStatus.isRunning ? "Остановить" : "Запустить") {
                if controller.engineStatus.isRunning {
                    controller.stopEngine()
                } else {
                    controller.startEngine()
                }
            }
            .buttonStyle(SonoraPillButtonStyle(isPrimary: !controller.engineStatus.isRunning))
        }
        .liquidGlassCard(cornerRadius: 16, isActive: controller.engineStatus.isRunning, accent: isErr ? SonoraTheme.coralWarning : SonoraTheme.brightTurquoise, padding: 14)
    }

    private var systemTapExplanation: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Глобальный захват звука macOS 14.2+ (Core Audio Process Tap)", systemImage: "checkmark.shield.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(SonoraTheme.brightTurquoise)

            Text("В этом режиме SONORA использует официальный API Apple Core Audio Process Tap (CATapDescription): перехватывает звук всех приложений macOS (Apple Music, Яндекс Музыка, браузер, фильмы), глушит необработанный вывод, применяет DSP и направляет результат напрямую в выбранное устройство вывода — без установки стороннего драйвера.")
                .font(.system(size: 11.5))
                .foregroundStyle(SonoraTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button("Открыть «Запись экрана и системного аудио»") {
                    controller.openSystemAudioPrivacySettings()
                }
                .buttonStyle(SonoraPillButtonStyle())

                Button("Перезапустить захват") {
                    controller.startEngine()
                }
                .buttonStyle(SonoraPillButtonStyle(isPrimary: true))
            }
        }
    }

    private var virtualDriverPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Виртуальный аудиодрайвер (Core Audio HAL)")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(SonoraTheme.textPrimary)
                    Text(controller.deviceManager.isSonoraDriverInstalled
                         ? "Драйвер SONORA Virtual Audio установлен в /Library/Audio/Plug-Ins/HAL"
                         : "Собственный драйвер SONORA Virtual Audio ещё не установлен (можно использовать и уже установленный BlackHole 2ch)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(SonoraTheme.textSecondary)
                }
                Spacer()
                if controller.isDriverOperationBusy {
                    ProgressView().scaleEffect(0.75)
                } else if controller.deviceManager.isSonoraDriverInstalled {
                    Button("Удалить драйвер") {
                        controller.uninstallDriver()
                    }
                    .buttonStyle(SonoraPillButtonStyle())
                } else {
                    Button("Установить SONORA Driver") {
                        controller.installDriver()
                    }
                    .buttonStyle(SonoraPillButtonStyle(isPrimary: true, accent: SonoraTheme.violet))
                }
            }

            if let msg = controller.driverFeedbackMessage {
                Text(msg)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(SonoraTheme.brightTurquoise)
            }

            if !controller.deviceManager.virtualLoopbackDevices.isEmpty {
                HStack(spacing: 10) {
                    Text("Виртуальный мост:")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(SonoraTheme.textSecondary)
                    ForEach(controller.deviceManager.virtualLoopbackDevices) { dev in
                        let selected = controller.selectedVirtualDevice?.uid == dev.uid
                        Button(dev.name) {
                            controller.selectVirtualDevice(dev)
                        }
                        .buttonStyle(SonoraPillButtonStyle(isPrimary: selected, accent: SonoraTheme.violet))
                    }
                }
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Автоматически назначать виртуальное устройство выходом macOS")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(SonoraTheme.textPrimary)
                    Text("При остановке или закрытии SONORA автоматически вернёт ваш предыдущий системный выход")
                        .font(.system(size: 11))
                        .foregroundStyle(SonoraTheme.textMuted)
                }
                Spacer()
                AnimatedToggle(isOn: $controller.autoRouteVirtualSystemOutput, accent: SonoraTheme.violet, size: .compact)
            }
        }
    }

    private var inAppStudioPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Источник сигнала Встроенной студии (работает без драйвера и разрешений)")
                .font(.system(size: 13.5, weight: .bold))
                .foregroundStyle(SonoraTheme.textPrimary)

            HStack(spacing: 10) {
                ForEach(StudioSourceMode.allCases) { src in
                    let selected = controller.studioSource == src
                    Button {
                        controller.setStudioSource(src)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: src.iconName)
                            Text(src.title)
                        }
                    }
                    .buttonStyle(SonoraPillButtonStyle(isPrimary: selected, accent: SonoraTheme.electricBlue))
                }
            }

            if controller.studioSource == .liveInput && !controller.deviceManager.inputDevices.isEmpty {
                HStack(spacing: 8) {
                    Text("Аудиовход:")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(SonoraTheme.textSecondary)
                    Picker("", selection: Binding(
                        get: { controller.selectedLiveInputDevice?.uid ?? "" },
                        set: { uid in
                            if let dev = controller.deviceManager.inputDevices.first(where: { $0.uid == uid }) {
                                controller.selectLiveInputDevice(dev)
                            }
                        }
                    )) {
                        ForEach(controller.deviceManager.inputDevices) { dev in
                            Text(dev.name).tag(dev.uid)
                        }
                    }
                    .frame(maxWidth: 280)
                }
            } else if controller.studioSource == .filePlayer {
                HStack(spacing: 12) {
                    Button {
                        controller.pickAndLoadAudioFile()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "folder.badge.plus")
                            Text("Выбрать аудиофайл (MP3, WAV, FLAC, M4A)")
                        }
                    }
                    .buttonStyle(SonoraPillButtonStyle(isPrimary: true))

                    if let title = controller.loadedTrackTitle {
                        Text("Загружен: \(title)")
                            .font(.system(size: 12))
                            .foregroundStyle(SonoraTheme.brightTurquoise)
                    }
                }
            } else {
                Text("Выберите любой из 5 встроенных студийных генераторов на главном экране или нажмите Play — и сразу услышите реальную работу басов, эквалайзера и эффектов.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(SonoraTheme.textSecondary)
            }
        }
    }
}
