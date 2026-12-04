import Foundation
import CoreAudio
import AudioToolbox
import CSonoraDSP

enum VirtualBridgeError: LocalizedError {
    case aggregateCreationFailed(OSStatus)
    case ioStartFailed(OSStatus)

    var errorDescription: String? {
        switch self {
        case .aggregateCreationFailed(let status):
            return "Не удалось создать аудиомост виртуального драйвера (код \(status))."
        case .ioStartFailed(let status):
            return "Не удалось запустить аудиопоток виртуального моста (код \(status))."
        }
    }
}

final class VirtualDriverBridgeEngine {
    private var aggregateDeviceID: AudioDeviceID = kAudioObjectUnknown
    private var ioProcID: AudioDeviceIOProcID?
    private var previousSystemOutputID: AudioDeviceID?
    private(set) var isRunning = false
    private(set) var activeSampleRate: Double = 48000.0

    func start(
        virtualInputDevice: AudioDeviceInfo,
        physicalOutputDevice: AudioDeviceInfo,
        autoRouteSystemOutput: Bool,
        dspRef: SonoraDSPRef
    ) throws {
        stop()

        let aggUID = "com.sonora.aggregate.bridge.\(UUID().uuidString)"
        let description: [String: Any] = [
            kAudioAggregateDeviceNameKey: "SONORA Driver Bridge",
            kAudioAggregateDeviceUIDKey: aggUID,
            kAudioAggregateDeviceMainSubDeviceKey: physicalOutputDevice.uid,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceSubDeviceListKey: [
                [
                    kAudioSubDeviceUIDKey: physicalOutputDevice.uid,
                    kAudioSubDeviceDriftCompensationKey: false
                ],
                [
                    kAudioSubDeviceUIDKey: virtualInputDevice.uid,
                    kAudioSubDeviceDriftCompensationKey: true
                ]
            ]
        ]

        var aggID = AudioDeviceID(kAudioObjectUnknown)
        let status = AudioHardwareCreateAggregateDevice(description as CFDictionary, &aggID)
        guard status == noErr, aggID != kAudioObjectUnknown else {
            throw VirtualBridgeError.aggregateCreationFailed(status)
        }
        self.aggregateDeviceID = aggID

        let sr = CoreAudioDeviceManager.sampleRateProperty(aggID)
        self.activeSampleRate = sr
        sonora_dsp_set_sample_rate(dspRef, sr)
        sonora_dsp_reset(dspRef)

        var procID: AudioDeviceIOProcID?
        let createStatus = AudioDeviceCreateIOProcIDWithBlock(&procID, aggID, nil) { _, inInputData, _, outOutputData, _ in
            SystemAudioTapEngine.renderCoreAudioIO(inInputData: inInputData, outOutputData: outOutputData, dspRef: dspRef)
        }
        guard createStatus == noErr, let validProc = procID else {
            stop()
            throw VirtualBridgeError.ioStartFailed(createStatus)
        }
        self.ioProcID = validProc

        let startStatus = AudioDeviceStart(aggID, validProc)
        guard startStatus == noErr else {
            stop()
            throw VirtualBridgeError.ioStartFailed(startStatus)
        }

        if autoRouteSystemOutput {
            let currentDefault = CoreAudioDeviceManager.queryDefaultOutputDeviceID()
            if currentDefault != virtualInputDevice.id && currentDefault != kAudioObjectUnknown {
                previousSystemOutputID = currentDefault
            }
            CoreAudioDeviceManager.setDefaultOutputDevice(virtualInputDevice.id)
        }

        isRunning = true
    }

    func stop() {
        if let prev = previousSystemOutputID, prev != kAudioObjectUnknown {
            CoreAudioDeviceManager.setDefaultOutputDevice(prev)
            previousSystemOutputID = nil
        }

        if aggregateDeviceID != kAudioObjectUnknown {
            if let proc = ioProcID {
                AudioDeviceStop(aggregateDeviceID, proc)
                AudioDeviceDestroyIOProcID(aggregateDeviceID, proc)
                ioProcID = nil
            }
            AudioHardwareDestroyAggregateDevice(aggregateDeviceID)
            aggregateDeviceID = kAudioObjectUnknown
        }

        isRunning = false
    }

    deinit {
        stop()
    }
}
