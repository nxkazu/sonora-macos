import Foundation
import CoreAudio
import AudioToolbox
import CSonoraDSP

enum SystemTapError: LocalizedError {
    case unsupportedOS
    case tapCreationFailed(OSStatus)
    case aggregateCreationFailed(OSStatus)
    case ioStartFailed(OSStatus)

    var errorDescription: String? {
        switch self {
        case .unsupportedOS:
            return "Системный захват macOS требует macOS 14.2 или новее."
        case .tapCreationFailed(let status):
            return "Не удалось создать системный перехват звука (код \(status)). Проверьте разрешение «Запись экрана и системного аудио» в Системных настройках -> Конфиденциальность и безопасность."
        case .aggregateCreationFailed(let status):
            return "Не удалось собрать агрегатное аудиоустройство (код \(status)). Попробуйте другое устройство вывода или режим виртуального драйвера."
        case .ioStartFailed(let status):
            return "Не удалось запустить аудиопоток Core Audio (код \(status))."
        }
    }
}

final class SystemAudioTapEngine {
    private var tapID: AudioObjectID = kAudioObjectUnknown
    private var aggregateDeviceID: AudioDeviceID = kAudioObjectUnknown
    private var ioProcID: AudioDeviceIOProcID?
    private(set) var isRunning = false
    private(set) var activeSampleRate: Double = 48000.0

    func start(outputDevice: AudioDeviceInfo, dspRef: SonoraDSPRef) throws {
        stop()

        guard #available(macOS 14.2, *) else {
            throw SystemTapError.unsupportedOS
        }

        var excluded: [AudioObjectID] = []
        if let selfObj = CoreAudioDeviceManager.currentProcessAudioObjectID() {
            excluded.append(selfObj)
        }

        let tapDesc = CATapDescription(stereoGlobalTapButExcludeProcesses: excluded)
        tapDesc.name = "SONORA System Audio Tap"
        tapDesc.isPrivate = true
        tapDesc.muteBehavior = .mutedWhenTapped

        var createdTap = AudioObjectID(kAudioObjectUnknown)
        let tapStatus = AudioHardwareCreateProcessTap(tapDesc, &createdTap)
        guard tapStatus == noErr, createdTap != kAudioObjectUnknown else {
            throw SystemTapError.tapCreationFailed(tapStatus)
        }
        self.tapID = createdTap

        let tapUID = CoreAudioDeviceManager.stringProperty(createdTap, selector: kAudioTapPropertyUID) ?? tapDesc.uuid.uuidString

        let aggUID = "com.sonora.tap.aggregate.\(UUID().uuidString)"
        let description: [String: Any] = [
            kAudioAggregateDeviceNameKey: "SONORA Tap Output",
            kAudioAggregateDeviceUIDKey: aggUID,
            kAudioAggregateDeviceMainSubDeviceKey: outputDevice.uid,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [
                [
                    kAudioSubDeviceUIDKey: outputDevice.uid
                ]
            ],
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapUIDKey: tapUID,
                    kAudioSubTapDriftCompensationKey: true
                ]
            ]
        ]

        var aggDevice = AudioDeviceID(kAudioObjectUnknown)
        let aggStatus = AudioHardwareCreateAggregateDevice(description as CFDictionary, &aggDevice)
        guard aggStatus == noErr, aggDevice != kAudioObjectUnknown else {
            stop()
            throw SystemTapError.aggregateCreationFailed(aggStatus)
        }
        self.aggregateDeviceID = aggDevice

        let sr = CoreAudioDeviceManager.sampleRateProperty(aggDevice)
        self.activeSampleRate = sr
        sonora_dsp_set_sample_rate(dspRef, sr)
        sonora_dsp_reset(dspRef)

        var procID: AudioDeviceIOProcID?
        let createStatus = AudioDeviceCreateIOProcIDWithBlock(&procID, aggDevice, nil) { _, inInputData, _, outOutputData, _ in
            Self.renderCoreAudioIO(inInputData: inInputData, outOutputData: outOutputData, dspRef: dspRef)
        }

        guard createStatus == noErr, let validProc = procID else {
            stop()
            throw SystemTapError.ioStartFailed(createStatus)
        }
        self.ioProcID = validProc

        let startStatus = AudioDeviceStart(aggDevice, validProc)
        guard startStatus == noErr else {
            stop()
            throw SystemTapError.ioStartFailed(startStatus)
        }

        isRunning = true
    }

    func stop() {
        if aggregateDeviceID != kAudioObjectUnknown {
            if let proc = ioProcID {
                AudioDeviceStop(aggregateDeviceID, proc)
                AudioDeviceDestroyIOProcID(aggregateDeviceID, proc)
                ioProcID = nil
            }
            AudioHardwareDestroyAggregateDevice(aggregateDeviceID)
            aggregateDeviceID = kAudioObjectUnknown
        }

        if #available(macOS 14.2, *), tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = kAudioObjectUnknown
        }

        isRunning = false
    }

    deinit {
        stop()
    }

    static func renderCoreAudioIO(
        inInputData: UnsafePointer<AudioBufferList>,
        outOutputData: UnsafeMutablePointer<AudioBufferList>,
        dspRef: SonoraDSPRef
    ) {
        let inList = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inInputData))
        let outList = UnsafeMutableAudioBufferListPointer(outOutputData)
        guard !outList.isEmpty else { return }

        // Zero output first in case input is empty or mismatched
        for i in 0..<outList.count {
            if let dst = outList[i].mData {
                memset(dst, 0, Int(outList[i].mDataByteSize))
            }
        }
        guard !inList.isEmpty else { return }

        // Case 1: Interleaved stereo input & interleaved stereo output (most common HAL path)
        if inList.count == 1 && outList.count == 1,
           let inPtr = inList[0].mData?.assumingMemoryBound(to: Float.self),
           let outPtr = outList[0].mData?.assumingMemoryBound(to: Float.self),
           inList[0].mNumberChannels >= 2, outList[0].mNumberChannels >= 2 {
            let inCh = Int(inList[0].mNumberChannels)
            let outCh = Int(outList[0].mNumberChannels)
            let inFrames = Int(inList[0].mDataByteSize) / (MemoryLayout<Float>.size * inCh)
            let outFrames = Int(outList[0].mDataByteSize) / (MemoryLayout<Float>.size * outCh)
            let frames = min(inFrames, outFrames)
            if frames <= 0 { return }

            if inCh == 2 && outCh == 2 {
                sonora_dsp_process_interleaved(dspRef, inPtr, outPtr, UInt32(frames))
            } else {
                processArbitraryChannels(inPtr: inPtr, inCh: inCh, outPtr: outPtr, outCh: outCh, frames: frames, dspRef: dspRef)
            }
            return
        }

        // Case 2: Non-interleaved (planar) stereo input & output
        if inList.count >= 2 && outList.count >= 2,
           let inL = inList[0].mData?.assumingMemoryBound(to: Float.self),
           let inR = inList[1].mData?.assumingMemoryBound(to: Float.self),
           let outL = outList[0].mData?.assumingMemoryBound(to: Float.self),
           let outR = outList[1].mData?.assumingMemoryBound(to: Float.self) {
            let inFrames = Int(inList[0].mDataByteSize) / MemoryLayout<Float>.size
            let outFrames = Int(outList[0].mDataByteSize) / MemoryLayout<Float>.size
            let frames = min(inFrames, outFrames)
            if frames > 0 {
                sonora_dsp_process_planar(dspRef, inL, inR, outL, outR, UInt32(frames))
            }
            return
        }

        // Case 3: Mixed (e.g., mono/interleaved input -> planar output or planar input -> interleaved output)
        var tmpInL = [Float](repeating: 0, count: 4096)
        var tmpInR = [Float](repeating: 0, count: 4096)
        var tmpOutL = [Float](repeating: 0, count: 4096)
        var tmpOutR = [Float](repeating: 0, count: 4096)

        let inFrames: Int
        if inList.count == 1 {
            let ch = max(1, Int(inList[0].mNumberChannels))
            inFrames = Int(inList[0].mDataByteSize) / (MemoryLayout<Float>.size * ch)
        } else {
            inFrames = Int(inList[0].mDataByteSize) / MemoryLayout<Float>.size
        }

        let outFrames: Int
        if outList.count == 1 {
            let ch = max(1, Int(outList[0].mNumberChannels))
            outFrames = Int(outList[0].mDataByteSize) / (MemoryLayout<Float>.size * ch)
        } else {
            outFrames = Int(outList[0].mDataByteSize) / MemoryLayout<Float>.size
        }

        let frames = min(inFrames, min(outFrames, 4096))
        guard frames > 0 else { return }

        if inList.count == 1, let p = inList[0].mData?.assumingMemoryBound(to: Float.self) {
            let ch = max(1, Int(inList[0].mNumberChannels))
            for f in 0..<frames {
                tmpInL[f] = p[f * ch]
                tmpInR[f] = ch > 1 ? p[f * ch + 1] : p[f * ch]
            }
        } else if let pL = inList[0].mData?.assumingMemoryBound(to: Float.self) {
            let pR = (inList.count > 1 ? inList[1].mData?.assumingMemoryBound(to: Float.self) : nil) ?? pL
            for f in 0..<frames {
                tmpInL[f] = pL[f]
                tmpInR[f] = pR[f]
            }
        }

        sonora_dsp_process_planar(dspRef, &tmpInL, &tmpInR, &tmpOutL, &tmpOutR, UInt32(frames))

        if outList.count == 1, let p = outList[0].mData?.assumingMemoryBound(to: Float.self) {
            let ch = max(1, Int(outList[0].mNumberChannels))
            for f in 0..<frames {
                p[f * ch] = tmpOutL[f]
                if ch > 1 { p[f * ch + 1] = tmpOutR[f] }
            }
        } else if let pL = outList[0].mData?.assumingMemoryBound(to: Float.self) {
            let pR = outList.count > 1 ? outList[1].mData?.assumingMemoryBound(to: Float.self) : nil
            for f in 0..<frames {
                pL[f] = tmpOutL[f]
                pR?[f] = tmpOutR[f]
            }
        }
    }

    private static func processArbitraryChannels(
        inPtr: UnsafePointer<Float>,
        inCh: Int,
        outPtr: UnsafeMutablePointer<Float>,
        outCh: Int,
        frames: Int,
        dspRef: SonoraDSPRef
    ) {
        let chunk = 512
        var inL = [Float](repeating: 0, count: chunk)
        var inR = [Float](repeating: 0, count: chunk)
        var outL = [Float](repeating: 0, count: chunk)
        var outR = [Float](repeating: 0, count: chunk)

        var offset = 0
        while offset < frames {
            let n = min(chunk, frames - offset)
            for i in 0..<n {
                inL[i] = inPtr[(offset + i) * inCh]
                inR[i] = inPtr[(offset + i) * inCh + 1]
            }
            sonora_dsp_process_planar(dspRef, &inL, &inR, &outL, &outR, UInt32(n))
            for i in 0..<n {
                outPtr[(offset + i) * outCh] = outL[i]
                outPtr[(offset + i) * outCh + 1] = outR[i]
            }
            offset += n
        }
    }
}
