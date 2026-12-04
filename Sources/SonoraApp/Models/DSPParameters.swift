import Foundation
import CSonoraDSP

enum LevelingMode: Int, CaseIterable, Codable, Identifiable {
    case gentle = 0
    case balanced = 1
    case strong = 2

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .gentle: return "Мягкий"
        case .balanced: return "Сбалансированный"
        case .strong: return "Сильный"
        }
    }

    var description: String {
        switch self {
        case .gentle: return "Деликатное выравнивание с сохранением полной динамики музыки"
        case .balanced: return "Универсальный баланс для треков, подкастов и видео"
        case .strong: return "Плотная стабилизация громкости — идеально для фильмов и ночи"
        }
    }

    var defaultAttackMs: Double {
        switch self {
        case .gentle: return 22.0
        case .balanced: return 12.0
        case .strong: return 5.0
        }
    }

    var defaultReleaseMs: Double {
        switch self {
        case .gentle: return 260.0
        case .balanced: return 180.0
        case .strong: return 120.0
        }
    }
}

struct SonoraSettings: Codable, Equatable {
    static let eqBandLabels: [String] = [
        "31 Гц", "62 Гц", "125 Гц", "250 Гц", "500 Гц",
        "1 кГц", "2 кГц", "4 кГц", "8 кГц", "16 кГц"
    ]

    static let eqBandShortLabels: [String] = [
        "31", "62", "125", "250", "500",
        "1K", "2K", "4K", "8K", "16K"
    ]

    static let eqFrequencies: [Double] = [
        31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000
    ]

    var masterEnabled: Bool = true
    var outputGainDB: Double = 0.0

    // Bass Boost (0...100)
    var bassEnabled: Bool = true
    var bassBoost: Double = 32.0
    var deepBass: Double = 28.0
    var subBass: Double = 22.0
    var bassPunch: Double = 24.0
    var bassWarmth: Double = 18.0

    // 10-Band EQ (-12...+12 dB)
    var eqEnabled: Bool = true
    var eqBands: [Double] = [1.5, 2.0, 1.0, 0.0, -0.5, 0.0, 0.8, 1.5, 1.8, 1.2]
    var selectedEQPresetID: String? = "balanced"

    // Loudness Compensation
    var loudnessEnabled: Bool = false
    var loudnessIntensity: Double = 45.0

    // Volume Leveling
    var levelingEnabled: Bool = false
    var levelingMode: LevelingMode = .balanced
    var levelingIntensity: Double = 55.0
    var levelingAttackMs: Double = 12.0
    var levelingReleaseMs: Double = 180.0
    var clipProtection: Bool = true

    // Spatial Audio
    var spatialAudioEnabled: Bool = false

    // 7 Additional Effects (0...100)
    var stereoWidthEnabled: Bool = false
    var stereoWidth: Double = 38.0

    var spatialDepthEnabled: Bool = false
    var spatialDepth: Double = 34.0

    var clarityEnabled: Bool = true
    var clarity: Double = 26.0

    var trebleBoostEnabled: Bool = false
    var trebleBoost: Double = 22.0

    var warmthEnabled: Bool = false
    var warmth: Double = 24.0

    var exciterEnabled: Bool = false
    var exciter: Double = 20.0

    var limiterEnabled: Bool = true
    var limiterIntensity: Double = 45.0

    var activeSoundModeID: String? = "daily"

    static let studioNeutral = SonoraSettings(
        masterEnabled: true,
        outputGainDB: 0.0,
        bassEnabled: false,
        bassBoost: 0,
        deepBass: 0,
        subBass: 0,
        bassPunch: 0,
        bassWarmth: 0,
        eqEnabled: false,
        eqBands: Array(repeating: 0.0, count: 10),
        selectedEQPresetID: "studio",
        loudnessEnabled: false,
        loudnessIntensity: 0,
        levelingEnabled: false,
        levelingMode: .gentle,
        levelingIntensity: 0,
        levelingAttackMs: 20,
        levelingReleaseMs: 240,
        clipProtection: true,
        spatialAudioEnabled: false,
        stereoWidthEnabled: false,
        stereoWidth: 0,
        spatialDepthEnabled: false,
        spatialDepth: 0,
        clarityEnabled: false,
        clarity: 0,
        trebleBoostEnabled: false,
        trebleBoost: 0,
        warmthEnabled: false,
        warmth: 0,
        exciterEnabled: false,
        exciter: 0,
        limiterEnabled: true,
        limiterIntensity: 25,
        activeSoundModeID: "studio"
    )

    var combinedBassIntensity: Double {
        guard masterEnabled && bassEnabled else { return 0.0 }
        return (bassBoost * 0.30 + deepBass * 0.25 + subBass * 0.25 + bassPunch * 0.12 + bassWarmth * 0.08) / 100.0
    }

    var activeModuleCount: Int {
        guard masterEnabled else { return 0 }
        let flags = [
            bassEnabled, eqEnabled, loudnessEnabled, levelingEnabled,
            spatialAudioEnabled, stereoWidthEnabled, spatialDepthEnabled,
            clarityEnabled, trebleBoostEnabled, warmthEnabled, exciterEnabled, limiterEnabled
        ]
        return flags.filter { $0 }.count
    }

    func toCParams() -> SonoraDSPParams {
        var p = sonora_dsp_default_params()
        p.masterEnabled = masterEnabled ? 1 : 0
        p.outputGainDB = Float(outputGainDB)

        p.bassEnabled = bassEnabled ? 1 : 0
        p.bassBoost = Float(bassBoost / 100.0)
        p.deepBass = Float(deepBass / 100.0)
        p.subBass = Float(subBass / 100.0)
        p.bassPunch = Float(bassPunch / 100.0)
        p.bassWarmth = Float(bassWarmth / 100.0)

        p.eqEnabled = eqEnabled ? 1 : 0
        let safeBands = eqBands.count == 10 ? eqBands : Array(repeating: 0.0, count: 10)
        p.eqBands = (
            Float(safeBands[0]), Float(safeBands[1]), Float(safeBands[2]), Float(safeBands[3]), Float(safeBands[4]),
            Float(safeBands[5]), Float(safeBands[6]), Float(safeBands[7]), Float(safeBands[8]), Float(safeBands[9])
        )

        p.loudnessEnabled = loudnessEnabled ? 1 : 0
        p.loudnessIntensity = Float(loudnessIntensity / 100.0)

        p.levelingEnabled = levelingEnabled ? 1 : 0
        p.levelingMode = Int32(levelingMode.rawValue)
        p.levelingIntensity = Float(levelingIntensity / 100.0)
        p.levelingAttackMs = Float(levelingAttackMs)
        p.levelingReleaseMs = Float(levelingReleaseMs)
        p.clipProtection = clipProtection ? 1 : 0

        p.spatialAudioEnabled = spatialAudioEnabled ? 1 : 0

        p.stereoWidthEnabled = stereoWidthEnabled ? 1 : 0
        p.stereoWidth = Float(stereoWidth / 100.0)

        p.spatialDepthEnabled = spatialDepthEnabled ? 1 : 0
        p.spatialDepth = Float(spatialDepth / 100.0)

        p.clarityEnabled = clarityEnabled ? 1 : 0
        p.clarity = Float(clarity / 100.0)

        p.trebleBoostEnabled = trebleBoostEnabled ? 1 : 0
        p.trebleBoost = Float(trebleBoost / 100.0)

        p.warmthEnabled = warmthEnabled ? 1 : 0
        p.warmth = Float(warmth / 100.0)

        p.exciterEnabled = exciterEnabled ? 1 : 0
        p.exciter = Float(exciter / 100.0)

        p.limiterEnabled = limiterEnabled ? 1 : 0
        p.limiterIntensity = Float(limiterIntensity / 100.0)
        return p
    }
}

struct EQPreset: Identifiable, Codable, Equatable {
    let id: String
    var name: String
    var bands: [Double]
    var isCustom: Bool
}

struct SoundModePreset: Identifiable, Codable, Equatable {
    let id: String
    var title: String
    var subtitle: String
    var badge: String
    var accentHex: String
    var secondaryHex: String
    var symbolName: String
    var settings: SonoraSettings
    var isCustom: Bool
}

struct TelemetrySnapshot {
    var inputRmsL: Float = 0
    var inputRmsR: Float = 0
    var outputRmsL: Float = 0
    var outputRmsR: Float = 0
    var outputPeakL: Float = 0
    var outputPeakR: Float = 0

    var lowEnergy: Float = 0
    var midEnergy: Float = 0
    var highEnergy: Float = 0
    var bassPulse: Float = 0

    var compressorGainReductionDB: Float = 0
    var limiterGainReductionDB: Float = 0
    var loudnessCompensationDB: Float = 0
    var limiterActive: Bool = false
    var clipPrevented: Bool = false

    var spectrum: [Float] = Array(repeating: 0, count: Int(SONORA_SPECTRUM_BINS))
    var bassWave: [Float] = Array(repeating: 0, count: Int(SONORA_BASS_WAVE_POINTS))

    static let empty = TelemetrySnapshot()

    init() {}

    init(from c: SonoraDSPTelemetry) {
        self.inputRmsL = c.inputRmsL
        self.inputRmsR = c.inputRmsR
        self.outputRmsL = c.outputRmsL
        self.outputRmsR = c.outputRmsR
        self.outputPeakL = c.outputPeakL
        self.outputPeakR = c.outputPeakR
        self.lowEnergy = c.lowEnergy
        self.midEnergy = c.midEnergy
        self.highEnergy = c.highEnergy
        self.bassPulse = c.bassPulse
        self.compressorGainReductionDB = c.compressorGainReductionDB
        self.limiterGainReductionDB = c.limiterGainReductionDB
        self.loudnessCompensationDB = c.loudnessCompensationDB
        self.limiterActive = c.limiterActive != 0
        self.clipPrevented = c.clipPrevented != 0

        var spec = [Float](repeating: 0, count: Int(SONORA_SPECTRUM_BINS))
        withUnsafeBytes(of: c.spectrum) { raw in
            let floats = raw.bindMemory(to: Float.self)
            for i in 0..<min(spec.count, floats.count) {
                spec[i] = floats[i]
            }
        }
        self.spectrum = spec

        var wave = [Float](repeating: 0, count: Int(SONORA_BASS_WAVE_POINTS))
        withUnsafeBytes(of: c.bassWave) { raw in
            let floats = raw.bindMemory(to: Float.self)
            for i in 0..<min(wave.count, floats.count) {
                wave[i] = floats[i]
            }
        }
        self.bassWave = wave
    }

    var outputPeakDB_L: Float { linearToDB(outputPeakL) }
    var outputPeakDB_R: Float { linearToDB(outputPeakR) }

    private func linearToDB(_ lin: Float) -> Float {
        lin <= 1e-5 ? -60.0 : max(-60.0, min(0.0, 20.0 * log10f(lin)))
    }
}
