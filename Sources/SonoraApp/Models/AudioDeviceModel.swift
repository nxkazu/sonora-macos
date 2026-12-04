import Foundation
import CoreAudio

struct AudioDeviceInfo: Identifiable, Hashable {
    let id: AudioDeviceID
    let uid: String
    let name: String
    let manufacturer: String
    let sampleRate: Double
    let inputChannels: Int
    let outputChannels: Int
    let transportType: UInt32

    var hasInput: Bool { inputChannels > 0 }
    var hasOutput: Bool { outputChannels > 0 }

    var isVirtual: Bool {
        transportType == kAudioDeviceTransportTypeVirtual ||
        transportType == kAudioDeviceTransportTypeAggregate ||
        name.localizedCaseInsensitiveContains("SONORA") ||
        name.localizedCaseInsensitiveContains("BlackHole")
    }

    var isSonoraVirtual: Bool {
        uid == "com.sonora.audio.virtual.2ch" || name.localizedCaseInsensitiveContains("SONORA Virtual")
    }

    var isBlackHole: Bool {
        name.localizedCaseInsensitiveContains("BlackHole")
    }

    var isAggregateOrTap: Bool {
        transportType == kAudioDeviceTransportTypeAggregate ||
        uid.contains("com.sonora.aggregate") ||
        uid.contains("com.sonora.tap")
    }

    var transportLabel: String {
        switch transportType {
        case kAudioDeviceTransportTypeBuiltIn: return "Встроенное"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return "Bluetooth"
        case kAudioDeviceTransportTypeUSB: return "USB Аудио"
        case kAudioDeviceTransportTypeVirtual: return "Виртуальное"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: return "HDMI / DP"
        case kAudioDeviceTransportTypeAirPlay: return "AirPlay"
        default: return "Аудиоустройство"
        }
    }

    var iconName: String {
        switch transportType {
        case kAudioDeviceTransportTypeBuiltIn: return "laptopcomputer"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return "headphones"
        case kAudioDeviceTransportTypeUSB: return "cable.connector"
        case kAudioDeviceTransportTypeVirtual: return "waveform.badge.magnifyingglass"
        case kAudioDeviceTransportTypeAirPlay: return "airplayaudio"
        default: return "hifispeaker.fill"
        }
    }
}

enum AudioRoutingMode: String, CaseIterable, Identifiable, Codable {
    case systemTap = "system_tap"
    case virtualDriver = "virtual_driver"
    case inAppStudio = "in_app_studio"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .systemTap: return "Системный захват macOS"
        case .virtualDriver: return "Виртуальный драйвер"
        case .inAppStudio: return "Встроенная студия"
        }
    }

    var shortTitle: String {
        switch self {
        case .systemTap: return "Весь Mac (Tap)"
        case .virtualDriver: return "Драйвер HAL"
        case .inAppStudio: return "Студия In-App"
        }
    }

    var subtitle: String {
        switch self {
        case .systemTap:
            return "Глобальная обработка всего звука macOS без установки драйвера (Core Audio Process Tap, macOS 14.2+). Требует разрешения «Запись системного аудио»."
        case .virtualDriver:
            return "Классический виртуальный аудиомост через SONORA Virtual Audio или BlackHole 2ch -> DSP -> выбранный физический выход."
        case .inAppStudio:
            return "Мгновенная работа без драйвера и системных прав: встроенный аудиоплеер файлов, студийный генератор треков и сквозная обработка входа."
        }
    }

    var badge: String {
        switch self {
        case .systemTap: return "БЕЗ ДРАЙВЕРА"
        case .virtualDriver: return "HAL МОСТ"
        case .inAppStudio: return "МГНОВЕННО"
        }
    }
}

enum StudioSourceMode: String, CaseIterable, Identifiable {
    case demoSynth = "demo_synth"
    case filePlayer = "file_player"
    case liveInput = "live_input"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .demoSynth: return "Студийный синтезатор"
        case .filePlayer: return "Аудиоплеер файлов"
        case .liveInput: return "Живой аудиовход"
        }
    }

    var iconName: String {
        switch self {
        case .demoSynth: return "pianokeys.inverse"
        case .filePlayer: return "music.note.list"
        case .liveInput: return "mic.fill"
        }
    }
}

enum SynthDemoTrack: Int, CaseIterable, Identifiable {
    case deepGroove = 0
    case vocalAcoustic = 1
    case cinemaSub = 2
    case bassSweep = 3
    case pinkNoise = 4

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .deepGroove: return "Deep Sub-Bass Groove"
        case .vocalAcoustic: return "Вокал и акустика"
        case .cinemaSub: return "Кинотеатр и суб-бас"
        case .bassSweep: return "Тест баса 28–160 Гц"
        case .pinkNoise: return "Эталонный розовый шум"
        }
    }

    var subtitle: String {
        switch self {
        case .deepGroove: return "122 BPM · 808 кик, глубокий суб-бас, стерео-пэды и хай-хэты"
        case .vocalAcoustic: return "Формантный вокал, акустический перебор и тёплый контрабас"
        case .cinemaSub: return "Широкие оркестровые струнные, тайко-удары и суб-гул 36 Гц"
        case .bassSweep: return "Плавный логарифмический сдвиг низких частот для теста саба"
        case .pinkNoise: return "Калибровочный розовый шум для точной настройки 10-полосного EQ"
        }
    }
}

enum AudioEngineStatus: Equatable {
    case idle
    case starting
    case running(String)
    case permissionRequired(String)
    case error(String)

    var isRunning: Bool {
        if case .running = self { return true }
        return false
    }

    var label: String {
        switch self {
        case .idle: return "Остановлено"
        case .starting: return "Запуск аудиопотока..."
        case .running(let detail): return detail
        case .permissionRequired(let msg): return msg
        case .error(let msg): return msg
        }
    }
}
