import Foundation
import CoreAudio
import AudioToolbox

final class CoreAudioDeviceManager: ObservableObject, @unchecked Sendable {
    @Published private(set) var allDevices: [AudioDeviceInfo] = []
    @Published private(set) var physicalOutputDevices: [AudioDeviceInfo] = []
    @Published private(set) var virtualLoopbackDevices: [AudioDeviceInfo] = []
    @Published private(set) var inputDevices: [AudioDeviceInfo] = []
    @Published private(set) var defaultOutputDeviceID: AudioDeviceID = kAudioObjectUnknown
    @Published private(set) var isSonoraDriverInstalled: Bool = false

    var onDevicesChanged: (() -> Void)?

    private var devicesListenerBlock: AudioObjectPropertyListenerBlock?
    private var defaultOutListenerBlock: AudioObjectPropertyListenerBlock?

    init() {
        refresh()
        installListeners()
    }

    deinit {
        removeListeners()
    }

    func refresh() {
        let devices = Self.enumerateAllDevices()
        let defOut = Self.queryDefaultOutputDeviceID()
        let driverInstalled = FileManager.default.fileExists(atPath: "/Library/Audio/Plug-Ins/HAL/SonoraVirtualAudio.driver")

        let filtered = devices.filter { !$0.isAggregateOrTap }
        let physicalOut = filtered.filter { $0.hasOutput && !$0.isVirtual }
        let virtuals = filtered.filter { $0.hasInput && $0.hasOutput && $0.isVirtual }
        let inputs = filtered.filter { $0.hasInput }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.allDevices = filtered
            self.physicalOutputDevices = physicalOut
            self.virtualLoopbackDevices = virtuals
            self.inputDevices = inputs
            self.defaultOutputDeviceID = defOut
            self.isSonoraDriverInstalled = driverInstalled
            self.onDevicesChanged?()
        }
    }

    func refreshSync() {
        let devices = Self.enumerateAllDevices()
        let defOut = Self.queryDefaultOutputDeviceID()
        let driverInstalled = FileManager.default.fileExists(atPath: "/Library/Audio/Plug-Ins/HAL/SonoraVirtualAudio.driver")

        let filtered = devices.filter { !$0.isAggregateOrTap }
        self.allDevices = filtered
        self.physicalOutputDevices = filtered.filter { $0.hasOutput && !$0.isVirtual }
        self.virtualLoopbackDevices = filtered.filter { $0.hasInput && $0.hasOutput && $0.isVirtual }
        self.inputDevices = filtered.filter { $0.hasInput }
        self.defaultOutputDeviceID = defOut
        self.isSonoraDriverInstalled = driverInstalled
    }

    static func queryDefaultOutputDeviceID() -> AudioDeviceID {
        var deviceID = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID)
        return status == noErr ? deviceID : kAudioObjectUnknown
    }

    @discardableResult
    static func setDefaultOutputDevice(_ deviceID: AudioDeviceID) -> Bool {
        var id = deviceID
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            UInt32(MemoryLayout<AudioDeviceID>.size),
            &id
        )
        return status == noErr
    }

    static func currentProcessAudioObjectID() -> AudioObjectID? {
        var pid = getpid()
        var processObj = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            UInt32(MemoryLayout<pid_t>.size),
            &pid,
            &size,
            &processObj
        )
        if status == noErr && processObj != kAudioObjectUnknown {
            return processObj
        }
        return nil
    }

    static func bundledDriverURL() -> URL? {
        if let resURL = Bundle.main.resourceURL?.appendingPathComponent("Driver/SonoraVirtualAudio.driver"),
           FileManager.default.fileExists(atPath: resURL.path) {
            return resURL
        }
        let cwdURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("build/SonoraVirtualAudio.driver")
        if FileManager.default.fileExists(atPath: cwdURL.path) {
            return cwdURL
        }
        return nil
    }

    func installSonoraDriver() -> Result<String, Error> {
        guard let driverURL = Self.bundledDriverURL() else {
            return .failure(NSError(
                domain: "SONORA.Driver",
                code: 404,
                userInfo: [NSLocalizedDescriptionKey: "Файл драйвера SonoraVirtualAudio.driver не найден в пакете приложения. Запустите ./build.sh."]
            ))
        }
        let escaped = driverURL.path.replacingOccurrences(of: "'", with: "'\\''")
        let shellCmd = """
        rm -rf '/Library/Audio/Plug-Ins/HAL/SonoraVirtualAudio.driver' && \
        cp -R '\(escaped)' '/Library/Audio/Plug-Ins/HAL/SonoraVirtualAudio.driver' && \
        chown -R root:wheel '/Library/Audio/Plug-Ins/HAL/SonoraVirtualAudio.driver' && \
        chmod -R 755 '/Library/Audio/Plug-Ins/HAL/SonoraVirtualAudio.driver' && \
        (launchctl kickstart -kp system/com.apple.audio.coreaudiod || killall coreaudiod)
        """
        let result = runAdminShell(shellCmd)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            self?.refresh()
        }
        return result.map { _ in "Драйвер SONORA Virtual Audio установлен и аудиослужба перезапущена." }
    }

    func uninstallSonoraDriver() -> Result<String, Error> {
        let shellCmd = """
        rm -rf '/Library/Audio/Plug-Ins/HAL/SonoraVirtualAudio.driver' && \
        (launchctl kickstart -kp system/com.apple.audio.coreaudiod || killall coreaudiod)
        """
        let result = runAdminShell(shellCmd)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            self?.refresh()
        }
        return result.map { _ in "Драйвер SONORA Virtual Audio удалён." }
    }

    private func runAdminShell(_ command: String) -> Result<String, Error> {
        let escapedForAppleScript = command
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let scriptSource = "do shell script \"\(escapedForAppleScript)\" with administrator privileges"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", scriptSource]
        let errPipe = Pipe()
        let outPipe = Pipe()
        process.standardError = errPipe
        process.standardOutput = outPipe

        do {
            try process.run()
            process.waitUntilExit()
            if process.terminationStatus == 0 {
                let out = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                return .success(out)
            } else {
                let err = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "Операция отменена пользователем."
                return .failure(NSError(domain: "SONORA.Driver", code: Int(process.terminationStatus), userInfo: [NSLocalizedDescriptionKey: err.trimmingCharacters(in: .whitespacesAndNewlines)]))
            }
        } catch {
            return .failure(error)
        }
    }

    private func installListeners() {
        var devicesAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let devBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.refresh()
        }
        devicesListenerBlock = devBlock
        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &devicesAddr,
            DispatchQueue.main,
            devBlock
        )

        var defOutAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let defBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.refresh()
        }
        defaultOutListenerBlock = defBlock
        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &defOutAddr,
            DispatchQueue.main,
            defBlock
        )
    }

    private func removeListeners() {
        if let devBlock = devicesListenerBlock {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDevices,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, DispatchQueue.main, devBlock)
        }
        if let defBlock = defaultOutListenerBlock {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, DispatchQueue.main, defBlock)
        }
    }

    static func enumerateAllDevices() -> [AudioDeviceInfo] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize) == noErr,
              dataSize > 0 else {
            return []
        }

        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize, &ids) == noErr else {
            return []
        }

        return ids.compactMap { id in
            guard let uid = stringProperty(id, selector: kAudioDevicePropertyDeviceUID),
                  let name = stringProperty(id, selector: kAudioObjectPropertyName) else {
                return nil
            }
            let mfg = stringProperty(id, selector: kAudioObjectPropertyManufacturer) ?? ""
            let rate = sampleRateProperty(id)
            let transport = uint32Property(id, selector: kAudioDevicePropertyTransportType) ?? 0
            let inCh = channelCount(id, scope: kAudioDevicePropertyScopeInput)
            let outCh = channelCount(id, scope: kAudioDevicePropertyScopeOutput)
            return AudioDeviceInfo(
                id: id,
                uid: uid,
                name: name,
                manufacturer: mfg,
                sampleRate: rate,
                inputChannels: inCh,
                outputChannels: outCh,
                transportType: transport
            )
        }
    }

    static func stringProperty(_ objectID: AudioObjectID, selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfStr: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, &cfStr)
        guard status == noErr, let str = cfStr?.takeRetainedValue() else { return nil }
        return str as String
    }

    static func uint32Property(_ objectID: AudioObjectID, selector: AudioObjectPropertySelector) -> UInt32? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var val: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, &val)
        return status == noErr ? val : nil
    }

    static func sampleRateProperty(_ deviceID: AudioDeviceID) -> Double {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var rate: Float64 = 48000.0
        var size = UInt32(MemoryLayout<Float64>.size)
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &rate)
        return (status == noErr && rate > 8000) ? rate : 48000.0
    }

    static func channelCount(_ deviceID: AudioDeviceID, scope: AudioObjectPropertyScope) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr, size > 0 else {
            return 0
        }
        let rawPtr = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { rawPtr.deallocate() }
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, rawPtr) == noErr else {
            return 0
        }
        let bufferList = UnsafeMutableAudioBufferListPointer(rawPtr.assumingMemoryBound(to: AudioBufferList.self))
        return bufferList.reduce(0) { $0 + Int($1.mNumberChannels) }
    }
}
