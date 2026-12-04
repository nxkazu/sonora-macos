import SwiftUI
import UniformTypeIdentifiers

struct MainShellView: View {
    @ObservedObject var controller: AudioEngineController
    @State private var isDropTargeted = false
    @State private var morphFlashOpacity: Double = 0.0

    var body: some View {
        ZStack {
            // Deep obsidian base + live subtle bass-reactive ambient aurora
            ambientBackdrop

            HStack(spacing: 0) {
                sidebar
                    .frame(width: 248)

                // Crisp vertical glass divider
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.12), Color.white.opacity(0.05), Color.white.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 1)

                // Expansive main stage
                ZStack {
                    activeStageView
                        .id(controller.selectedSection)
                        .transition(.opacity.combined(with: .scale(scale: 0.992)))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(.easeOut(duration: 0.20), value: controller.selectedSection)
            }

            // Preset switching luminous morph ripple overlay
            if morphFlashOpacity > 0.001 {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(
                        LinearGradient(
                            colors: [SonoraTheme.violet, SonoraTheme.electricBlue, SonoraTheme.brightTurquoise],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 3
                    )
                    .opacity(morphFlashOpacity)
                    .allowsHitTesting(false)
            }

            // Drag & Drop audio file overlay
            if isDropTargeted {
                ZStack {
                    Color.black.opacity(0.68)
                    VStack(spacing: 12) {
                        Image(systemName: "waveform.badge.plus")
                            .font(.system(size: 44, weight: .semibold))
                            .foregroundStyle(SonoraTheme.brightTurquoise)
                        Text("Отпустите аудиофайл для воспроизведения в SONORA")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                        Text("MP3 · WAV · FLAC · M4A · AIFF · AAC")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(SonoraTheme.textSecondary)
                    }
                    .padding(32)
                    .liquidGlassCard(cornerRadius: 22, isActive: true, accent: SonoraTheme.brightTurquoise)
                }
                .allowsHitTesting(false)
            }
        }
        .background(SonoraTheme.background)
        .preferredColorScheme(.dark)
        .onChange(of: controller.presetMorphPulse) { _, _ in
            morphFlashOpacity = 0.72
            withAnimation(.easeOut(duration: 0.55)) {
                morphFlashOpacity = 0.0
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            guard let first = providers.first else { return false }
            first.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                    Task { @MainActor in
                        controller.loadAudioFile(url: url)
                    }
                }
            }
            return true
        }
    }

    private var ambientBackdrop: some View {
        let bass = controller.settings.masterEnabled ? Double(controller.telemetry.bassPulse) : 0.0
        let bassSetting = controller.settings.combinedBassIntensity

        return ZStack {
            SonoraTheme.background
            RadialGradient(
                colors: [
                    SonoraTheme.violet.opacity(0.11 + bass * 0.14 + bassSetting * 0.06),
                    Color.clear
                ],
                center: .topLeading,
                startRadius: 20,
                endRadius: 640
            )
            RadialGradient(
                colors: [
                    SonoraTheme.electricBlue.opacity(0.09 + Double(controller.telemetry.midEnergy) * 0.09),
                    Color.clear
                ],
                center: .bottomTrailing,
                startRadius: 30,
                endRadius: 580
            )
            RadialGradient(
                colors: [
                    SonoraTheme.turquoise.opacity(0.06 + Double(controller.telemetry.highEnergy) * 0.08),
                    Color.clear
                ],
                center: .topTrailing,
                startRadius: 10,
                endRadius: 480
            )
        }
        .ignoresSafeArea()
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Clean spacing below macOS traffic lights + Active Sound Mode & Master Pill
            VStack(alignment: .leading, spacing: 10) {
                if controller.selectedSection != .overview {
                    SonoraBrandLockup(
                        isActive: controller.settings.masterEnabled,
                        bassPulse: Double(controller.telemetry.bassPulse),
                        compact: true
                    )
                    .padding(.horizontal, 2)
                    .transition(.opacity)
                } else {
                    HStack(spacing: 8) {
                        Text("ПАНЕЛЬ УПРАВЛЕНИЯ")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(1.6)
                            .foregroundStyle(SonoraTheme.textMuted)
                        Spacer()
                    }
                    .padding(.horizontal, 2)
                }

                HStack(spacing: 8) {
                    Circle()
                        .fill(controller.settings.masterEnabled ? SonoraTheme.brightTurquoise : SonoraTheme.textMuted)
                        .frame(width: 7, height: 7)
                        .shadow(color: controller.settings.masterEnabled ? SonoraTheme.brightTurquoise : .clear, radius: 5)
                    Text(controller.activeSoundMode?.title ?? "СВОЯ НАСТРОЙКА")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(SonoraTheme.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    Button {
                        controller.toggleMaster()
                    } label: {
                        Image(systemName: "power")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(controller.settings.masterEnabled ? SonoraTheme.brightTurquoise : SonoraTheme.textMuted)
                            .padding(6)
                            .background(Circle().fill(controller.settings.masterEnabled ? SonoraTheme.brightTurquoise.opacity(0.16) : Color.white.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                    .help(controller.settings.masterEnabled ? "Выключить всю обработку" : "Включить обработку")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.045)))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8))
            }
            .padding(.top, 18)
            .padding(.horizontal, 14)

            // Section Navigation List
            VStack(spacing: 4) {
                ForEach(SidebarSection.allCases) { section in
                    sidebarNavButton(section)
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            // Bottom Metering & Quick Output Switcher
            VStack(alignment: .leading, spacing: 12) {
                LevelMeterView(
                    rmsL: controller.telemetry.outputRmsL,
                    rmsR: controller.telemetry.outputRmsR,
                    peakL: controller.telemetry.outputPeakL,
                    peakR: controller.telemetry.outputPeakR,
                    limiterActive: controller.telemetry.limiterActive,
                    clipPrevented: controller.telemetry.clipPrevented
                )

                Divider().overlay(Color.white.opacity(0.08))

                // Output Device Quick Picker
                VStack(alignment: .leading, spacing: 4) {
                    Text(controller.routingMode.shortTitle.uppercased())
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(1.0)
                        .foregroundStyle(SonoraTheme.brightTurquoise)

                    Menu {
                        Section("Устройство вывода") {
                            ForEach(controller.deviceManager.physicalOutputDevices) { dev in
                                Button {
                                    controller.selectOutputDevice(dev)
                                } label: {
                                    HStack {
                                        Text(dev.name)
                                        if controller.selectedOutputDevice?.uid == dev.uid {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        }
                        Divider()
                        Section("Режим маршрутизации") {
                            ForEach(AudioRoutingMode.allCases) { mode in
                                Button {
                                    controller.switchRoutingMode(mode)
                                } label: {
                                    HStack {
                                        Text(mode.title)
                                        if controller.routingMode == mode {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: controller.selectedOutputDevice?.iconName ?? "hifispeaker.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(SonoraTheme.skyBlue)
                            Text(controller.selectedOutputDevice?.name ?? "Системный выход")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(SonoraTheme.textPrimary)
                                .lineLimit(1)
                            Spacer()
                        }
                    }
                    .menuStyle(.borderlessButton)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.06)))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8))
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(0.28)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.8))
            .padding(.horizontal, 12)
            .padding(.bottom, 14)
        }
        .background(
            ZStack {
                SonoraTheme.sidebarSurface.opacity(0.88)
                Rectangle().fill(.ultraThinMaterial.opacity(0.22))
            }
        )
    }

    private func sidebarNavButton(_ section: SidebarSection) -> some View {
        let selected = controller.selectedSection == section
        let isModuleLive = sectionActivityState(section)

        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                controller.selectedSection = section
            }
        } label: {
            HStack(spacing: 11) {
                Image(systemName: section.iconName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(selected ? SonoraTheme.brightTurquoise : SonoraTheme.textSecondary)
                    .frame(width: 20)

                Text(section.title)
                    .font(.system(size: 13, weight: selected ? .bold : .medium))
                    .foregroundStyle(selected ? .white : SonoraTheme.textSecondary)

                Spacer()

                if let activeColor = isModuleLive {
                    Circle()
                        .fill(activeColor)
                        .frame(width: 6.5, height: 6.5)
                        .shadow(color: activeColor.opacity(0.8), radius: 4)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9.5)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        selected
                        ? LinearGradient(
                            colors: [SonoraTheme.violet.opacity(0.26), SonoraTheme.electricBlue.opacity(0.22)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        : LinearGradient(colors: [Color.clear, Color.clear], startPoint: .leading, endPoint: .trailing)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(selected ? SonoraTheme.electricBlue.opacity(0.45) : Color.clear, lineWidth: 0.9)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func sectionActivityState(_ section: SidebarSection) -> Color? {
        guard controller.settings.masterEnabled else { return nil }
        switch section {
        case .overview:
            return controller.engineStatus.isRunning ? SonoraTheme.brightTurquoise : nil
        case .bass:
            return controller.settings.bassEnabled ? SonoraTheme.violet : nil
        case .equalizer:
            return controller.settings.eqEnabled ? SonoraTheme.electricBlue : nil
        case .dynamics:
            return (controller.settings.loudnessEnabled || controller.settings.levelingEnabled) ? SonoraTheme.skyBlue : nil
        case .effects:
            let anyFx = controller.settings.spatialAudioEnabled || controller.settings.stereoWidthEnabled ||
                        controller.settings.spatialDepthEnabled || controller.settings.clarityEnabled ||
                        controller.settings.trebleBoostEnabled || controller.settings.warmthEnabled ||
                        controller.settings.exciterEnabled || controller.settings.limiterEnabled
            return anyFx ? SonoraTheme.brightTurquoise : nil
        case .modes:
            return controller.settings.activeSoundModeID != nil ? SonoraTheme.violet : nil
        case .audioSettings:
            return controller.engineStatus.isRunning ? SonoraTheme.turquoise : SonoraTheme.amberGlow
        }
    }

    @ViewBuilder
    private var activeStageView: some View {
        switch controller.selectedSection {
        case .overview:
            OverviewStageView(controller: controller)
        case .bass:
            BassBoostView(controller: controller)
        case .equalizer:
            EqualizerView(controller: controller)
        case .dynamics:
            DynamicsView(controller: controller)
        case .effects:
            EffectsView(controller: controller)
        case .modes:
            SoundModesView(controller: controller)
        case .audioSettings:
            AudioRoutingSettingsView(controller: controller)
        }
    }
}
