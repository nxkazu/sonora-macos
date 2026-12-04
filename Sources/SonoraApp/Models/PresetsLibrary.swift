import Foundation

enum PresetsLibrary {
    static let builtInEQPresets: [EQPreset] = [
        EQPreset(id: "bass_boost", name: "Усиление басов", bands: [7.5, 6.5, 4.5, 2.0, 0.0, -0.5, 0.5, 1.0, 1.5, 1.0], isCustom: false),
        EQPreset(id: "deep_bass", name: "Глубокий бас", bands: [9.0, 7.5, 4.0, 1.0, -1.0, -0.5, 0.5, 1.5, 2.0, 1.5], isCustom: false),
        EQPreset(id: "powerful", name: "Мощный звук", bands: [6.0, 5.0, 3.0, 0.5, -1.0, 1.0, 3.0, 4.5, 5.0, 4.0], isCustom: false),
        EQPreset(id: "clear_vocal", name: "Чистый вокал", bands: [-1.5, -1.0, -0.5, -1.5, 1.5, 3.5, 5.0, 4.0, 2.0, 1.0], isCustom: false),
        EQPreset(id: "pop", name: "Поп", bands: [2.5, 3.5, 2.0, 0.0, -1.0, 0.5, 2.5, 3.5, 3.0, 2.0], isCustom: false),
        EQPreset(id: "hiphop", name: "Хип-хоп", bands: [7.0, 6.0, 3.5, 1.0, -1.5, 0.0, 2.0, 3.0, 3.5, 2.5], isCustom: false),
        EQPreset(id: "electronic", name: "Электроника", bands: [6.5, 5.5, 2.5, -1.0, -1.5, 0.5, 2.5, 4.5, 5.5, 4.5], isCustom: false),
        EQPreset(id: "rock", name: "Рок", bands: [4.5, 3.5, 1.5, -1.5, -2.0, 1.0, 3.5, 4.5, 4.0, 3.0], isCustom: false),
        EQPreset(id: "classical", name: "Классика", bands: [2.0, 1.5, 0.5, 0.0, -0.5, 0.0, 1.0, 2.5, 3.5, 4.0], isCustom: false),
        EQPreset(id: "studio", name: "Студия", bands: [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], isCustom: false),
        EQPreset(id: "balanced", name: "Сбалансированный", bands: [1.5, 2.0, 1.0, 0.0, -0.5, 0.0, 0.8, 1.5, 1.8, 1.2], isCustom: false)
    ]

    static let builtInSoundModes: [SoundModePreset] = [
        SoundModePreset(
            id: "monster_bass",
            title: "MONSTER BASS",
            subtitle: "Максимальный акцент на низких частотах",
            badge: "СУБ-ЭНЕРГИЯ",
            accentHex: "#8B5CF6",
            secondaryHex: "#EC4899",
            symbolName: "waveform.path.ecg",
            settings: SonoraSettings(
                masterEnabled: true, outputGainDB: -1.0,
                bassEnabled: true, bassBoost: 92, deepBass: 88, subBass: 84, bassPunch: 78, bassWarmth: 62,
                eqEnabled: true, eqBands: [8.5, 7.0, 4.5, 1.5, -1.5, -0.5, 1.0, 2.0, 2.5, 1.5], selectedEQPresetID: "deep_bass",
                loudnessEnabled: true, loudnessIntensity: 35,
                levelingEnabled: false, levelingMode: .balanced, levelingIntensity: 40, levelingAttackMs: 12, levelingReleaseMs: 180, clipProtection: true,
                spatialAudioEnabled: false,
                stereoWidthEnabled: true, stereoWidth: 32,
                spatialDepthEnabled: false, spatialDepth: 20,
                clarityEnabled: true, clarity: 22,
                trebleBoostEnabled: false, trebleBoost: 15,
                warmthEnabled: true, warmth: 38,
                exciterEnabled: true, exciter: 24,
                limiterEnabled: true, limiterIntensity: 68,
                activeSoundModeID: "monster_bass"
            ),
            isCustom: false
        ),
        SoundModePreset(
            id: "deep_sound",
            title: "DEEP SOUND",
            subtitle: "Глубокий и насыщенный бархатный бас",
            badge: "ГЛУБИНА",
            accentHex: "#6366F1",
            secondaryHex: "#38BDF8",
            symbolName: "drop.fill",
            settings: SonoraSettings(
                masterEnabled: true, outputGainDB: -0.5,
                bassEnabled: true, bassBoost: 68, deepBass: 78, subBass: 64, bassPunch: 48, bassWarmth: 58,
                eqEnabled: true, eqBands: [6.5, 5.5, 3.5, 1.5, 0.0, -0.5, 0.5, 1.5, 2.0, 2.0], selectedEQPresetID: "bass_boost",
                loudnessEnabled: true, loudnessIntensity: 42,
                levelingEnabled: false, levelingMode: .gentle, levelingIntensity: 30, levelingAttackMs: 18, levelingReleaseMs: 220, clipProtection: true,
                spatialAudioEnabled: true,
                stereoWidthEnabled: true, stereoWidth: 44,
                spatialDepthEnabled: true, spatialDepth: 36,
                clarityEnabled: true, clarity: 24,
                trebleBoostEnabled: false, trebleBoost: 18,
                warmthEnabled: true, warmth: 48,
                exciterEnabled: false, exciter: 16,
                limiterEnabled: true, limiterIntensity: 55,
                activeSoundModeID: "deep_sound"
            ),
            isCustom: false
        ),
        SoundModePreset(
            id: "club_mode",
            title: "CLUB MODE",
            subtitle: "Энергичное клубное звучание с плотным ударом",
            badge: "ДРАЙВ",
            accentHex: "#3B82F6",
            secondaryHex: "#A855F7",
            symbolName: "sparkles",
            settings: SonoraSettings(
                masterEnabled: true, outputGainDB: -0.5,
                bassEnabled: true, bassBoost: 76, deepBass: 66, subBass: 58, bassPunch: 86, bassWarmth: 36,
                eqEnabled: true, eqBands: [6.5, 5.5, 2.5, -1.0, -1.5, 0.5, 2.5, 4.5, 5.5, 4.5], selectedEQPresetID: "electronic",
                loudnessEnabled: false, loudnessIntensity: 30,
                levelingEnabled: true, levelingMode: .balanced, levelingIntensity: 48, levelingAttackMs: 8, levelingReleaseMs: 140, clipProtection: true,
                spatialAudioEnabled: true,
                stereoWidthEnabled: true, stereoWidth: 62,
                spatialDepthEnabled: true, spatialDepth: 38,
                clarityEnabled: true, clarity: 38,
                trebleBoostEnabled: true, trebleBoost: 42,
                warmthEnabled: false, warmth: 18,
                exciterEnabled: true, exciter: 48,
                limiterEnabled: true, limiterIntensity: 62,
                activeSoundModeID: "club_mode"
            ),
            isCustom: false
        ),
        SoundModePreset(
            id: "crystal_clear",
            title: "CRYSTAL CLEAR",
            subtitle: "Предельная чистота вокала и микродетализация",
            badge: "ДЕТАЛИЗАЦИЯ",
            accentHex: "#06B6D4",
            secondaryHex: "#3B82F6",
            symbolName: "diamond.fill",
            settings: SonoraSettings(
                masterEnabled: true, outputGainDB: 0.0,
                bassEnabled: true, bassBoost: 16, deepBass: 14, subBass: 10, bassPunch: 22, bassWarmth: 10,
                eqEnabled: true, eqBands: [-1.0, -0.5, -0.5, -1.5, 1.5, 3.5, 5.0, 4.5, 3.5, 3.0], selectedEQPresetID: "clear_vocal",
                loudnessEnabled: false, loudnessIntensity: 25,
                levelingEnabled: true, levelingMode: .gentle, levelingIntensity: 32, levelingAttackMs: 18, levelingReleaseMs: 240, clipProtection: true,
                spatialAudioEnabled: false,
                stereoWidthEnabled: true, stereoWidth: 34,
                spatialDepthEnabled: false, spatialDepth: 15,
                clarityEnabled: true, clarity: 78,
                trebleBoostEnabled: true, trebleBoost: 56,
                warmthEnabled: false, warmth: 8,
                exciterEnabled: true, exciter: 44,
                limiterEnabled: true, limiterIntensity: 40,
                activeSoundModeID: "crystal_clear"
            ),
            isCustom: false
        ),
        SoundModePreset(
            id: "cinema",
            title: "CINEMA",
            subtitle: "Объёмная сцена и кинотеатральный суб-бас",
            badge: "3D СЦЕНА",
            accentHex: "#2563EB",
            secondaryHex: "#2DD4BF",
            symbolName: "film.fill",
            settings: SonoraSettings(
                masterEnabled: true, outputGainDB: 0.0,
                bassEnabled: true, bassBoost: 54, deepBass: 72, subBass: 78, bassPunch: 56, bassWarmth: 42,
                eqEnabled: true, eqBands: [5.5, 4.5, 2.0, -0.5, 0.5, 2.5, 3.5, 3.0, 2.5, 3.0], selectedEQPresetID: "powerful",
                loudnessEnabled: true, loudnessIntensity: 48,
                levelingEnabled: true, levelingMode: .balanced, levelingIntensity: 62, levelingAttackMs: 10, levelingReleaseMs: 210, clipProtection: true,
                spatialAudioEnabled: true,
                stereoWidthEnabled: true, stereoWidth: 74,
                spatialDepthEnabled: true, spatialDepth: 76,
                clarityEnabled: true, clarity: 54,
                trebleBoostEnabled: true, trebleBoost: 28,
                warmthEnabled: true, warmth: 32,
                exciterEnabled: true, exciter: 22,
                limiterEnabled: true, limiterIntensity: 58,
                activeSoundModeID: "cinema"
            ),
            isCustom: false
        ),
        SoundModePreset(
            id: "night_mode",
            title: "NIGHT MODE",
            subtitle: "Комфортное, мягкое и ровное звучание ночью",
            badge: "КОМФОРТ",
            accentHex: "#7C3AED",
            secondaryHex: "#38BDF8",
            symbolName: "moon.stars.fill",
            settings: SonoraSettings(
                masterEnabled: true, outputGainDB: -2.0,
                bassEnabled: true, bassBoost: 24, deepBass: 18, subBass: 8, bassPunch: 12, bassWarmth: 44,
                eqEnabled: true, eqBands: [-2.0, 1.0, 1.5, 0.5, 0.0, 1.5, 2.0, 0.5, -1.5, -2.5], selectedEQPresetID: "balanced",
                loudnessEnabled: true, loudnessIntensity: 78,
                levelingEnabled: true, levelingMode: .strong, levelingIntensity: 82, levelingAttackMs: 5, levelingReleaseMs: 140, clipProtection: true,
                spatialAudioEnabled: false,
                stereoWidthEnabled: false, stereoWidth: 20,
                spatialDepthEnabled: false, spatialDepth: 15,
                clarityEnabled: true, clarity: 42,
                trebleBoostEnabled: false, trebleBoost: 0,
                warmthEnabled: true, warmth: 52,
                exciterEnabled: false, exciter: 0,
                limiterEnabled: true, limiterIntensity: 75,
                activeSoundModeID: "night_mode"
            ),
            isCustom: false
        ),
        SoundModePreset(
            id: "studio",
            title: "STUDIO",
            subtitle: "Нейтральное референсное звучание без окраски",
            badge: "РЕФЕРЕНС",
            accentHex: "#64748B",
            secondaryHex: "#38BDF8",
            symbolName: "slider.vertical.3",
            settings: .studioNeutral,
            isCustom: false
        ),
        SoundModePreset(
            id: "daily",
            title: "DAILY",
            subtitle: "Универсальный живой звук на каждый день",
            badge: "БАЛАНС",
            accentHex: "#14B8A6",
            secondaryHex: "#6366F1",
            symbolName: "sun.max.fill",
            settings: SonoraSettings(
                masterEnabled: true, outputGainDB: 0.0,
                bassEnabled: true, bassBoost: 34, deepBass: 30, subBass: 22, bassPunch: 28, bassWarmth: 24,
                eqEnabled: true, eqBands: [1.8, 2.2, 1.0, 0.0, -0.5, 0.2, 1.0, 1.8, 2.0, 1.4], selectedEQPresetID: "balanced",
                loudnessEnabled: true, loudnessIntensity: 32,
                levelingEnabled: false, levelingMode: .gentle, levelingIntensity: 38, levelingAttackMs: 16, levelingReleaseMs: 220, clipProtection: true,
                spatialAudioEnabled: false,
                stereoWidthEnabled: true, stereoWidth: 26,
                spatialDepthEnabled: false, spatialDepth: 18,
                clarityEnabled: true, clarity: 28,
                trebleBoostEnabled: true, trebleBoost: 16,
                warmthEnabled: true, warmth: 18,
                exciterEnabled: false, exciter: 12,
                limiterEnabled: true, limiterIntensity: 45,
                activeSoundModeID: "daily"
            ),
            isCustom: false
        )
    ]
}

final class SonoraPersistence {
    private let defaults = UserDefaults.standard
    private let settingsKey = "sonora.v1.settings"
    private let customEQKey = "sonora.v1.customEQ"
    private let customModesKey = "sonora.v1.customModes"
    private let routingModeKey = "sonora.v1.routingMode"
    private let outputDeviceUIDKey = "sonora.v1.outputDeviceUID"
    private let inputDeviceUIDKey = "sonora.v1.inputDeviceUID"
    private let visualizerStyleKey = "sonora.v1.visualizerStyle"

    func loadSettings() -> SonoraSettings {
        guard let data = defaults.data(forKey: settingsKey),
              let decoded = try? JSONDecoder().decode(SonoraSettings.self, from: data) else {
            return PresetsLibrary.builtInSoundModes.last?.settings ?? SonoraSettings()
        }
        return decoded
    }

    func saveSettings(_ settings: SonoraSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: settingsKey)
        }
    }

    func loadCustomEQPresets() -> [EQPreset] {
        guard let data = defaults.data(forKey: customEQKey),
              let decoded = try? JSONDecoder().decode([EQPreset].self, from: data) else {
            return []
        }
        return decoded
    }

    func saveCustomEQPresets(_ presets: [EQPreset]) {
        if let data = try? JSONEncoder().encode(presets) {
            defaults.set(data, forKey: customEQKey)
        }
    }

    func loadCustomSoundModes() -> [SoundModePreset] {
        guard let data = defaults.data(forKey: customModesKey),
              let decoded = try? JSONDecoder().decode([SoundModePreset].self, from: data) else {
            return []
        }
        return decoded
    }

    func saveCustomSoundModes(_ modes: [SoundModePreset]) {
        if let data = try? JSONEncoder().encode(modes) {
            defaults.set(data, forKey: customModesKey)
        }
    }

    func loadRoutingMode() -> AudioRoutingMode {
        guard let raw = defaults.string(forKey: routingModeKey),
              let mode = AudioRoutingMode(rawValue: raw) else {
            return .inAppStudio
        }
        return mode
    }

    func saveRoutingMode(_ mode: AudioRoutingMode) {
        defaults.set(mode.rawValue, forKey: routingModeKey)
    }

    func loadPreferredOutputUID() -> String? {
        defaults.string(forKey: outputDeviceUIDKey)
    }

    func savePreferredOutputUID(_ uid: String?) {
        defaults.set(uid, forKey: outputDeviceUIDKey)
    }

    func loadPreferredInputUID() -> String? {
        defaults.string(forKey: inputDeviceUIDKey)
    }

    func savePreferredInputUID(_ uid: String?) {
        defaults.set(uid, forKey: inputDeviceUIDKey)
    }

    func loadVisualizerStyle() -> Int {
        defaults.integer(forKey: visualizerStyleKey)
    }

    func saveVisualizerStyle(_ style: Int) {
        defaults.set(style, forKey: visualizerStyleKey)
    }
}
