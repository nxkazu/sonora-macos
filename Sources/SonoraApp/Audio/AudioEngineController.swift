import Foundation
import SwiftUI
import AppKit
import Combine
import CoreAudio
import CSonoraDSP

enum SidebarSection: String, CaseIterable, Identifiable {
    case overview
    case bass
    case equalizer
    case dynamics
    case effects
    case modes
    case audioSettings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Обзор"
        case .bass: return "Усиление басов"
        case .equalizer: return "Эквалайзер"
        case .dynamics: return "Динамика"
        case .effects: return "Эффекты"
        case .modes: return "Режимы"
        case .audioSettings: return "Аудио и система"
        }
    }

    var iconName: String {
        switch self {
        case .overview: return "waveform.circle.fill"
        case .bass: return "speaker.wave.3.fill"
        case .equalizer: return "slider.vertical.3"
        case .dynamics: return "dial.medium.fill"
        case .effects: return "sparkles"
        case .modes: return "square.grid.2x2.fill"
        case .audioSettings: return "gearshape.fill"
        }
    }
}

enum VisualizerStyle: Int, CaseIterable, Identifiable {
    case harmonicSpectrum = 0
    case liquidWave = 1
    case orbitalPulse = 2

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .harmonicSpectrum: return "Спектр"
        case .liquidWave: return "Волна"
        case .orbitalPulse: return "Пульсар"
        }
    }
}

@MainActor
final class AudioEngineController: ObservableObject {
    @Published var selectedSection: SidebarSection = .overview
    @Published var settings: SonoraSettings {
        didSet {
            guard !isApplyingBulkUpdate else { return }
            syncParamsToDSP()
            recomputeCurves()
            scheduleSave()
        }
    }

    @Published var telemetry: TelemetrySnapshot = .empty
    @Published var eqCurvePoints: [Float] = Array(repeating: 0, count: 128)
    @Published var loudnessCurvePoints: [Float] = Array(repeating: 0, count: 96)

    @Published var routingMode: AudioRoutingMode {
        didSet {
            persistence.saveRoutingMode(routingMode)
        }
    }
    @Published var engineStatus: AudioEngineStatus = .idle

    @Published var selectedOutputDeviceUID: String = "" {
        didSet { persistence.savePreferredOutputUID(selectedOutputDeviceUID) }
    }
    @Published var selectedVirtualDeviceUID: String = ""
    @Published var selectedLiveInputUID: String = "" {
        didSet { persistence.savePreferredInputUID(selectedLiveInputUID) }
    }
    @Published var autoRouteVirtualSystemOutput: Bool = true

    // In-App Studio controls
    @Published var studioSource: StudioSourceMode = .demoSynth
    @Published var selectedSynthTrack: SynthDemoTrack = .deepGroove
    @Published var isStudioPlaying: Bool = false
    @Published var isLoopEnabled: Bool = true
    @Published var loadedTrackTitle: String?
    @Published var trackPosition: Double = 0
    @Published var trackDuration: Double = 0
    @Published var isLoadingFile: Bool = false

    // Presets
    @Published var customEQPresets: [EQPreset] = []
    @Published var customSoundModes: [SoundModePreset] = []

    // UI visual feedback
    @Published var visualizerStyle: VisualizerStyle = .harmonicSpectrum {
        didSet { persistence.saveVisualizerStyle(visualizerStyle.rawValue) }
    }
    @Published var presetMorphPulse: Int = 0
    @Published var driverFeedbackMessage: String?
    @Published var isDriverOperationBusy: Bool = false

    let deviceManager = CoreAudioDeviceManager()
    let launchAtLogin = LaunchAtLoginManager()

    private let persistence = SonoraPersistence()
    private let dspRef: SonoraDSPRef
    private let systemTapEngine = SystemAudioTapEngine()
    private let virtualBridgeEngine = VirtualDriverBridgeEngine()
    private let studioEngine = InAppStudioEngine()

    private var telemetryTimer: Timer?
    private var saveWorkItem: DispatchWorkItem?
    private var cancellables = Set<AnyCancellable>()
    private var isApplyingBulkUpdate = false
    private var activeSampleRate: Double = 48000.0

    var allEQPresets: [EQPreset] {
        PresetsLibrary.builtInEQPresets + customEQPresets
    }

    var allSoundModes: [SoundModePreset] {
        PresetsLibrary.builtInSoundModes + customSoundModes
    }

    var activeSoundMode: SoundModePreset? {
        allSoundModes.first { $0.id == settings.activeSoundModeID }
    }

    var selectedOutputDevice: AudioDeviceInfo? {
        deviceManager.physicalOutputDevices.first { $0.uid == selectedOutputDeviceUID }
            ?? deviceManager.physicalOutputDevices.first { $0.id == deviceManager.defaultOutputDeviceID }
            ?? deviceManager.physicalOutputDevices.first
    }

    var selectedVirtualDevice: AudioDeviceInfo? {
        deviceManager.virtualLoopbackDevices.first { $0.uid == selectedVirtualDeviceUID }
            ?? deviceManager.virtualLoopbackDevices.first { $0.isSonoraVirtual }
            ?? deviceManager.virtualLoopbackDevices.first { $0.isBlackHole }
            ?? deviceManager.virtualLoopbackDevices.first
    }

    var selectedLiveInputDevice: AudioDeviceInfo? {
        deviceManager.inputDevices.first { $0.uid == selectedLiveInputUID }
            ?? deviceManager.inputDevices.first
    }

    init() {
        self.dspRef = sonora_dsp_create(48000.0)
        self.settings = persistence.loadSettings()
        self.routingMode = persistence.loadRoutingMode()
        self.customEQPresets = persistence.loadCustomEQPresets()
        self.customSoundModes = persistence.loadCustomSoundModes()
        self.visualizerStyle = VisualizerStyle(rawValue: persistence.loadVisualizerStyle()) ?? .harmonicSpectrum

        deviceManager.refreshSync()
        resolveInitialDevices()

        deviceManager.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        launchAtLogin.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        deviceManager.onDevicesChanged = { [weak self] in
            Task { @MainActor in
                self?.resolveInitialDevices()
            }
        }

        syncParamsToDSP()
        recomputeCurves()
        startTelemetryTimer()

        // Start cleanly in In-App Studio idle-ready state if that's the saved mode, or wait for explicit start
        if routingMode == .inAppStudio {
            startEngine()
        }
    }

    deinit {
        telemetryTimer?.invalidate()
        systemTapEngine.stop()
        virtualBridgeEngine.stop()
        studioEngine.stop()
        sonora_dsp_destroy(dspRef)
    }

    func shutdownCleanly() {
        telemetryTimer?.invalidate()
        telemetryTimer = nil
        systemTapEngine.stop()
        virtualBridgeEngine.stop()
        studioEngine.stop()
        persistence.saveSettings(settings)
    }

    // MARK: - Device Selection

    private func resolveInitialDevices() {
        let savedOut = persistence.loadPreferredOutputUID()
        if selectedOutputDeviceUID.isEmpty {
            if let savedOut, deviceManager.physicalOutputDevices.contains(where: { $0.uid == savedOut }) {
                selectedOutputDeviceUID = savedOut
            } else if let def = deviceManager.physicalOutputDevices.first(where: { $0.id == deviceManager.defaultOutputDeviceID }) {
                selectedOutputDeviceUID = def.uid
            } else if let first = deviceManager.physicalOutputDevices.first {
                selectedOutputDeviceUID = first.uid
            }
        }

        if selectedVirtualDeviceUID.isEmpty || !deviceManager.virtualLoopbackDevices.contains(where: { $0.uid == selectedVirtualDeviceUID }) {
            if let sonora = deviceManager.virtualLoopbackDevices.first(where: { $0.isSonoraVirtual }) {
                selectedVirtualDeviceUID = sonora.uid
            } else if let bh = deviceManager.virtualLoopbackDevices.first(where: { $0.isBlackHole }) {
                selectedVirtualDeviceUID = bh.uid
            } else if let first = deviceManager.virtualLoopbackDevices.first {
                selectedVirtualDeviceUID = first.uid
            }
        }

        if selectedLiveInputUID.isEmpty {
            let savedIn = persistence.loadPreferredInputUID()
            if let savedIn, deviceManager.inputDevices.contains(where: { $0.uid == savedIn }) {
                selectedLiveInputUID = savedIn
            } else if let first = deviceManager.inputDevices.first {
                selectedLiveInputUID = first.uid
            }
        }
    }

    // MARK: - Routing & Engine Lifecycle

    func switchRoutingMode(_ mode: AudioRoutingMode) {
        stopEngine()
        routingMode = mode
        startEngine()
    }

    func selectOutputDevice(_ device: AudioDeviceInfo) {
        selectedOutputDeviceUID = device.uid
        if engineStatus.isRunning {
            startEngine()
        }
    }

    func selectVirtualDevice(_ device: AudioDeviceInfo) {
        selectedVirtualDeviceUID = device.uid
        if routingMode == .virtualDriver && engineStatus.isRunning {
            startEngine()
        }
    }

    func selectLiveInputDevice(_ device: AudioDeviceInfo) {
        selectedLiveInputUID = device.uid
        if routingMode == .inAppStudio && studioSource == .liveInput && engineStatus.isRunning {
            startEngine()
        }
    }

    func startEngine() {
        stopEngine()
        engineStatus = .starting

        switch routingMode {
        case .systemTap:
            guard let outDev = selectedOutputDevice else {
                engineStatus = .error("Не найдено физическое устройство вывода.")
                return
            }
            do {
                try systemTapEngine.start(outputDevice: outDev, dspRef: dspRef)
                activeSampleRate = systemTapEngine.activeSampleRate
                syncParamsToDSP()
                recomputeCurves()
                engineStatus = .running("Системный звук macOS -> \(outDev.name) (\(Int(activeSampleRate / 1000)) кГц)")
            } catch let err as SystemTapError {
                if case .tapCreationFailed = err {
                    engineStatus = .permissionRequired(err.localizedDescription)
                } else {
                    engineStatus = .error(err.localizedDescription)
                }
            } catch {
                engineStatus = .error(error.localizedDescription)
            }

        case .virtualDriver:
            guard let virtDev = selectedVirtualDevice else {
                engineStatus = .error("Виртуальный драйвер не установлен. Установите SONORA Virtual Audio ниже или выберите BlackHole 2ch.")
                return
            }
            guard let outDev = selectedOutputDevice else {
                engineStatus = .error("Выберите физическое устройство вывода (динамики или наушники).")
                return
            }
            do {
                try virtualBridgeEngine.start(
                    virtualInputDevice: virtDev,
                    physicalOutputDevice: outDev,
                    autoRouteSystemOutput: autoRouteVirtualSystemOutput,
                    dspRef: dspRef
                )
                activeSampleRate = virtualBridgeEngine.activeSampleRate
                syncParamsToDSP()
                recomputeCurves()
                engineStatus = .running("\(virtDev.name) -> \(outDev.name) (\(Int(activeSampleRate / 1000)) кГц)")
            } catch {
                engineStatus = .error(error.localizedDescription)
            }

        case .inAppStudio:
            do {
                try studioEngine.start(
                    sourceMode: studioSource,
                    outputDevice: selectedOutputDevice,
                    liveInputDevice: selectedLiveInputDevice,
                    dspRef: dspRef
                )
                activeSampleRate = studioEngine.activeSampleRate
                studioEngine.setSynthTrack(selectedSynthTrack)
                studioEngine.setLooping(isLoopEnabled)
                studioEngine.setPlaying(isStudioPlaying)
                syncParamsToDSP()
                recomputeCurves()
                let outName = selectedOutputDevice?.name ?? "Системный выход"
                engineStatus = .running("Студия In-App -> \(outName) (\(Int(activeSampleRate / 1000)) кГц)")
            } catch {
                engineStatus = .error(error.localizedDescription)
            }
        }
    }

    func stopEngine() {
        systemTapEngine.stop()
        virtualBridgeEngine.stop()
        studioEngine.stop()
        engineStatus = .idle
    }

    // MARK: - Studio Controls

    func setStudioSource(_ source: StudioSourceMode) {
        studioSource = source
        studioEngine.setSourceMode(source)
        if routingMode == .inAppStudio {
            startEngine()
        }
    }

    func selectSynthTrack(_ track: SynthDemoTrack) {
        selectedSynthTrack = track
        studioEngine.setSynthTrack(track)
        if routingMode != .inAppStudio {
            switchRoutingMode(.inAppStudio)
        }
        if studioSource != .demoSynth {
            setStudioSource(.demoSynth)
        }
        if !isStudioPlaying {
            toggleStudioPlayback()
        }
    }

    func toggleStudioPlayback() {
        if routingMode != .inAppStudio {
            routingMode = .inAppStudio
            startEngine()
        } else if !engineStatus.isRunning {
            startEngine()
        }
        isStudioPlaying.toggle()
        studioEngine.setPlaying(isStudioPlaying)
    }

    func seekStudio(to seconds: Double) {
        trackPosition = seconds
        studioEngine.seek(toSeconds: seconds)
    }

    func toggleLoop() {
        isLoopEnabled.toggle()
        studioEngine.setLooping(isLoopEnabled)
    }

    func pickAndLoadAudioFile() {
        let panel = NSOpenPanel()
        panel.title = "Выберите аудиофайл для воспроизведения в SONORA"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.audio, .mp3, .wav, .aiff, .mpeg4Audio]
        if panel.runModal() == .OK, let url = panel.url {
            loadAudioFile(url: url)
        }
    }

    func loadAudioFile(url: URL) {
        isLoadingFile = true
        let targetRate = activeSampleRate
        let engine = studioEngine
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let track = try engine.loadTrack(from: url, targetSampleRate: targetRate)
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.isLoadingFile = false
                    self.loadedTrackTitle = track.title
                    self.trackDuration = track.duration
                    self.trackPosition = 0
                    self.studioSource = .filePlayer
                    self.isStudioPlaying = true
                    if self.routingMode != .inAppStudio {
                        self.routingMode = .inAppStudio
                        self.startEngine()
                    } else if !self.engineStatus.isRunning {
                        self.startEngine()
                    }
                    self.studioEngine.setPlaying(true)
                }
            } catch {
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.isLoadingFile = false
                    self.engineStatus = .error("Не удалось открыть файл: \(error.localizedDescription)")
                }
            }
        }
    }

    // MARK: - Presets & Parameters

    func applySoundMode(_ mode: SoundModePreset) {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
            isApplyingBulkUpdate = true
            var newSettings = mode.settings
            newSettings.activeSoundModeID = mode.id
            self.settings = newSettings
            isApplyingBulkUpdate = false
            presetMorphPulse += 1
        }
        syncParamsToDSP()
        recomputeCurves()
        scheduleSave()
    }

    func applyEQPreset(_ preset: EQPreset) {
        withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
            isApplyingBulkUpdate = true
            settings.eqEnabled = true
            settings.eqBands = preset.bands
            settings.selectedEQPresetID = preset.id
            settings.activeSoundModeID = nil
            isApplyingBulkUpdate = false
            presetMorphPulse += 1
        }
        syncParamsToDSP()
        recomputeCurves()
        scheduleSave()
    }

    func setEQBand(_ index: Int, gainDB: Double) {
        guard index >= 0 && index < 10 else { return }
        let clamped = max(-12.0, min(12.0, gainDB))
        isApplyingBulkUpdate = true
        settings.eqBands[index] = clamped
        settings.selectedEQPresetID = nil
        settings.activeSoundModeID = nil
        isApplyingBulkUpdate = false
        syncParamsToDSP()
        recomputeCurves()
        scheduleSave()
    }

    func resetEQ() {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
            isApplyingBulkUpdate = true
            settings.eqBands = Array(repeating: 0.0, count: 10)
            settings.selectedEQPresetID = "studio"
            settings.activeSoundModeID = nil
            isApplyingBulkUpdate = false
        }
        syncParamsToDSP()
        recomputeCurves()
        scheduleSave()
    }

    func saveCustomEQPreset(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let preset = EQPreset(id: "custom_eq_\(UUID().uuidString)", name: trimmed, bands: settings.eqBands, isCustom: true)
        customEQPresets.append(preset)
        persistence.saveCustomEQPresets(customEQPresets)
        settings.selectedEQPresetID = preset.id
    }

    func deleteCustomEQPreset(_ preset: EQPreset) {
        customEQPresets.removeAll { $0.id == preset.id }
        persistence.saveCustomEQPresets(customEQPresets)
        if settings.selectedEQPresetID == preset.id {
            settings.selectedEQPresetID = nil
        }
    }

    func saveCustomSoundMode(title: String, subtitle: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let id = "custom_mode_\(UUID().uuidString)"
        var snapshot = settings
        snapshot.activeSoundModeID = id
        let mode = SoundModePreset(
            id: id,
            title: trimmed.uppercased(),
            subtitle: subtitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Пользовательский профиль звучания" : subtitle,
            badge: "СВОЙ ПРОФИЛЬ",
            accentHex: "#38BDF8",
            secondaryHex: "#8B5CF6",
            symbolName: "star.fill",
            settings: snapshot,
            isCustom: true
        )
        customSoundModes.append(mode)
        persistence.saveCustomSoundModes(customSoundModes)
        settings.activeSoundModeID = id
    }

    func deleteCustomSoundMode(_ mode: SoundModePreset) {
        customSoundModes.removeAll { $0.id == mode.id }
        persistence.saveCustomSoundModes(customSoundModes)
        if settings.activeSoundModeID == mode.id {
            settings.activeSoundModeID = nil
        }
    }

    func setLevelingMode(_ mode: LevelingMode) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            isApplyingBulkUpdate = true
            settings.levelingMode = mode
            settings.levelingAttackMs = mode.defaultAttackMs
            settings.levelingReleaseMs = mode.defaultReleaseMs
            settings.activeSoundModeID = nil
            isApplyingBulkUpdate = false
        }
        syncParamsToDSP()
        scheduleSave()
    }

    func toggleMaster() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
            settings.masterEnabled.toggle()
        }
    }

    func resetAll() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.82)) {
            isApplyingBulkUpdate = true
            settings = .studioNeutral
            isApplyingBulkUpdate = false
            presetMorphPulse += 1
        }
        syncParamsToDSP()
        recomputeCurves()
        scheduleSave()
    }

    // MARK: - Driver & Permissions Helpers

    func installDriver() {
        isDriverOperationBusy = true
        driverFeedbackMessage = nil
        let manager = deviceManager
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = manager.installSonoraDriver()
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isDriverOperationBusy = false
                switch result {
                case .success(let msg):
                    self.driverFeedbackMessage = msg
                case .failure(let err):
                    self.driverFeedbackMessage = "Ошибка установки: \(err.localizedDescription)"
                }
            }
        }
    }

    func uninstallDriver() {
        isDriverOperationBusy = true
        driverFeedbackMessage = nil
        if routingMode == .virtualDriver {
            stopEngine()
        }
        let manager = deviceManager
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = manager.uninstallSonoraDriver()
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isDriverOperationBusy = false
                switch result {
                case .success(let msg):
                    self.driverFeedbackMessage = msg
                case .failure(let err):
                    self.driverFeedbackMessage = "Ошибка удаления: \(err.localizedDescription)"
                }
            }
        }
    }

    func openSystemAudioPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    func openSoundSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Private DSP Sync & Telemetry

    private func syncParamsToDSP() {
        var cParams = settings.toCParams()
        sonora_dsp_set_params(dspRef, &cParams)
    }

    private func recomputeCurves() {
        var eqBands = settings.eqBands.map { Float($0) }
        if eqBands.count != 10 { eqBands = Array(repeating: 0, count: 10) }
        var eqOut = [Float](repeating: 0, count: 128)
        eqBands.withUnsafeBufferPointer { buf in
            if let base = buf.baseAddress {
                sonora_dsp_compute_eq_curve(base, activeSampleRate, &eqOut, UInt32(eqOut.count))
            }
        }
        eqCurvePoints = eqOut

        var loudOut = [Float](repeating: 0, count: 96)
        let dynFactor: Float = settings.loudnessEnabled ? 0.85 : 0.45
        sonora_dsp_compute_loudness_curve(Float(settings.loudnessIntensity / 100.0), dynFactor, activeSampleRate, &loudOut, UInt32(loudOut.count))
        loudnessCurvePoints = loudOut
    }

    private func scheduleSave() {
        saveWorkItem?.cancel()
        let snapshot = settings
        let work = DispatchWorkItem { [weak self] in
            self?.persistence.saveSettings(snapshot)
        }
        saveWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    private func startTelemetryTimer() {
        telemetryTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                var raw = SonoraDSPTelemetry()
                sonora_dsp_get_telemetry(self.dspRef, &raw)
                self.telemetry = TelemetrySnapshot(from: raw)

                if self.routingMode == .inAppStudio && self.studioSource == .filePlayer {
                    let pos = self.studioEngine.currentPlaybackPosition()
                    self.trackPosition = pos.position
                    self.trackDuration = pos.duration
                    if self.isStudioPlaying != pos.isPlaying {
                        self.isStudioPlaying = pos.isPlaying
                    }
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        telemetryTimer = timer
    }
}
