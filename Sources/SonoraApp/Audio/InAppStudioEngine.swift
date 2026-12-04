import Foundation
import AVFoundation
import CoreAudio
import AudioToolbox
import os
import CSonoraDSP

struct LoadedAudioTrack {
    let url: URL
    let title: String
    let sampleRate: Double
    let duration: Double
    let left: [Float]
    let right: [Float]

    var frameCount: Int { left.count }
}

final class InAppStudioEngine: @unchecked Sendable {
    private var avEngine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private let liveInputBridge = VirtualDriverBridgeEngine()
    private var synthRef: SonoraSynthRef?

    private var lock = os_unfair_lock()
    private var currentSource: StudioSourceMode = .demoSynth
    private var isPlayingState: Bool = false
    private var isLoopingState: Bool = true
    private var loadedTrack: LoadedAudioTrack?
    private var playheadFrame: Int = 0
    private var outputSampleRate: Double = 48000.0
    private var synthGain: Float = 0.78

    // Pre-allocated audio-thread scratch buffers (zero allocation during render)
    private let maxScratchFrames = 4096
    private let scratchInL: UnsafeMutablePointer<Float>
    private let scratchInR: UnsafeMutablePointer<Float>
    private let scratchOutL: UnsafeMutablePointer<Float>
    private let scratchOutR: UnsafeMutablePointer<Float>

    private(set) var isRunning = false
    var activeSampleRate: Double { outputSampleRate }

    init() {
        scratchInL = .allocate(capacity: maxScratchFrames)
        scratchInR = .allocate(capacity: maxScratchFrames)
        scratchOutL = .allocate(capacity: maxScratchFrames)
        scratchOutR = .allocate(capacity: maxScratchFrames)
        scratchInL.initialize(repeating: 0, count: maxScratchFrames)
        scratchInR.initialize(repeating: 0, count: maxScratchFrames)
        scratchOutL.initialize(repeating: 0, count: maxScratchFrames)
        scratchOutR.initialize(repeating: 0, count: maxScratchFrames)
        synthRef = sonora_synth_create(48000.0)
    }

    deinit {
        stop()
        if let s = synthRef {
            sonora_synth_destroy(s)
            synthRef = nil
        }
        scratchInL.deallocate()
        scratchInR.deallocate()
        scratchOutL.deallocate()
        scratchOutR.deallocate()
    }

    func setSourceMode(_ mode: StudioSourceMode) {
        os_unfair_lock_lock(&lock)
        currentSource = mode
        os_unfair_lock_unlock(&lock)
    }

    func setSynthTrack(_ track: SynthDemoTrack) {
        if let s = synthRef {
            sonora_synth_set_preset(s, Int32(track.rawValue))
        }
    }

    func setPlaying(_ playing: Bool) {
        os_unfair_lock_lock(&lock)
        isPlayingState = playing
        os_unfair_lock_unlock(&lock)
    }

    func setLooping(_ looping: Bool) {
        os_unfair_lock_lock(&lock)
        isLoopingState = looping
        os_unfair_lock_unlock(&lock)
    }

    func seek(toSeconds seconds: Double) {
        os_unfair_lock_lock(&lock)
        if let track = loadedTrack, track.frameCount > 0 {
            let target = Int(max(0.0, min(track.duration, seconds)) * track.sampleRate)
            playheadFrame = max(0, min(track.frameCount - 1, target))
        }
        os_unfair_lock_unlock(&lock)
    }

    func currentPlaybackPosition() -> (position: Double, duration: Double, isPlaying: Bool) {
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }
        if let track = loadedTrack, track.sampleRate > 0 {
            return (Double(playheadFrame) / track.sampleRate, track.duration, isPlayingState)
        }
        return (0, 0, isPlayingState)
    }

    func loadTrack(from url: URL, targetSampleRate: Double) throws -> LoadedAudioTrack {
        let file = try AVAudioFile(forReading: url)
        let inFormat = file.processingFormat
        let rate = targetSampleRate > 8000 ? targetSampleRate : inFormat.sampleRate
        guard let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 2, interleaved: false) else {
            throw NSError(domain: "SONORA.Player", code: -1, userInfo: [NSLocalizedDescriptionKey: "Неподдерживаемый формат аудио."])
        }

        let totalInputFrames = AVAudioFrameCount(file.length)
        guard let inputBuffer = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: totalInputFrames) else {
            throw NSError(domain: "SONORA.Player", code: -2, userInfo: [NSLocalizedDescriptionKey: "Не удалось выделить буфер для аудиофайла."])
        }
        try file.read(into: inputBuffer)

        let ratio = rate / inFormat.sampleRate
        let outCapacity = AVAudioFrameCount(Double(inputBuffer.frameLength) * ratio) + 1024
        guard let outBuffer = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: outCapacity) else {
            throw NSError(domain: "SONORA.Player", code: -3, userInfo: [NSLocalizedDescriptionKey: "Ошибка конвертации аудиофайла."])
        }

        if let converter = AVAudioConverter(from: inFormat, to: outFormat) {
            var provided = false
            var convError: NSError?
            converter.convert(to: outBuffer, error: &convError) { _, outStatus in
                if provided {
                    outStatus.pointee = .endOfStream
                    return nil
                }
                provided = true
                outStatus.pointee = .haveData
                return inputBuffer
            }
            if let err = convError {
                throw err
            }
        }

        let frames = Int(outBuffer.frameLength)
        var left = [Float](repeating: 0, count: frames)
        var right = [Float](repeating: 0, count: frames)
        if let ch = outBuffer.floatChannelData {
            left.withUnsafeMutableBufferPointer { dst in
                dst.baseAddress?.update(from: ch[0], count: frames)
            }
            let srcR = outFormat.channelCount > 1 ? ch[1] : ch[0]
            right.withUnsafeMutableBufferPointer { dst in
                dst.baseAddress?.update(from: srcR, count: frames)
            }
        }

        let title = url.deletingPathExtension().lastPathComponent
        let track = LoadedAudioTrack(
            url: url,
            title: title,
            sampleRate: rate,
            duration: Double(frames) / rate,
            left: left,
            right: right
        )

        os_unfair_lock_lock(&lock)
        self.loadedTrack = track
        self.playheadFrame = 0
        self.currentSource = .filePlayer
        self.isPlayingState = true
        os_unfair_lock_unlock(&lock)

        return track
    }

    func start(
        sourceMode: StudioSourceMode,
        outputDevice: AudioDeviceInfo?,
        liveInputDevice: AudioDeviceInfo?,
        dspRef: SonoraDSPRef
    ) throws {
        stop()

        os_unfair_lock_lock(&lock)
        currentSource = sourceMode
        os_unfair_lock_unlock(&lock)

        if sourceMode == .liveInput {
            guard let inDev = liveInputDevice, let outDev = outputDevice else {
                throw NSError(domain: "SONORA.Studio", code: -10, userInfo: [NSLocalizedDescriptionKey: "Выберите входное и выходное аудиоустройство."])
            }
            try liveInputBridge.start(
                virtualInputDevice: inDev,
                physicalOutputDevice: outDev,
                autoRouteSystemOutput: false,
                dspRef: dspRef
            )
            outputSampleRate = liveInputBridge.activeSampleRate
            isRunning = true
            return
        }

        let engine = AVAudioEngine()

        if let outDev = outputDevice, let audioUnit = engine.outputNode.audioUnit {
            var devID = outDev.id
            AudioUnitSetProperty(
                audioUnit,
                kAudioOutputUnitProperty_CurrentDevice,
                kAudioUnitScope_Global,
                0,
                &devID,
                UInt32(MemoryLayout<AudioDeviceID>.size)
            )
        }

        let hwFormat = engine.outputNode.outputFormat(forBus: 0)
        let sr = hwFormat.sampleRate > 8000 ? hwFormat.sampleRate : (outputDevice?.sampleRate ?? 48000.0)
        outputSampleRate = sr
        sonora_dsp_set_sample_rate(dspRef, sr)
        sonora_dsp_reset(dspRef)
        if let s = synthRef {
            sonora_synth_set_sample_rate(s, sr)
            sonora_synth_set_gain(s, synthGain)
        }

        guard let renderFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sr, channels: 2, interleaved: false) else {
            throw NSError(domain: "SONORA.Studio", code: -11, userInfo: [NSLocalizedDescriptionKey: "Не удалось настроить стереоформат воспроизведения."])
        }

        let srcNode = AVAudioSourceNode(format: renderFormat) { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self else { return noErr }
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard abl.count >= 2,
                  let dstL = abl[0].mData?.assumingMemoryBound(to: Float.self),
                  let dstR = abl[1].mData?.assumingMemoryBound(to: Float.self) else {
                return noErr
            }

            let frames = Int(frameCount)
            var offset = 0
            while offset < frames {
                let n = min(self.maxScratchFrames, frames - offset)
                self.fillRawStudioChunk(inL: self.scratchInL, inR: self.scratchInR, count: n)
                sonora_dsp_process_planar(dspRef, self.scratchInL, self.scratchInR, self.scratchOutL, self.scratchOutR, UInt32(n))
                memcpy(dstL.advanced(by: offset), self.scratchOutL, n * MemoryLayout<Float>.size)
                memcpy(dstR.advanced(by: offset), self.scratchOutR, n * MemoryLayout<Float>.size)
                offset += n
            }
            return noErr
        }

        engine.attach(srcNode)
        engine.connect(srcNode, to: engine.mainMixerNode, format: renderFormat)
        engine.mainMixerNode.outputVolume = 1.0
        engine.prepare()
        try engine.start()

        self.avEngine = engine
        self.sourceNode = srcNode
        self.isRunning = true
    }

    func stop() {
        liveInputBridge.stop()
        if let engine = avEngine {
            engine.stop()
            if let node = sourceNode {
                engine.detach(node)
            }
        }
        sourceNode = nil
        avEngine = nil
        isRunning = false
    }

    private func fillRawStudioChunk(inL: UnsafeMutablePointer<Float>, inR: UnsafeMutablePointer<Float>, count: Int) {
        os_unfair_lock_lock(&lock)
        let mode = currentSource
        let playing = isPlayingState
        let looping = isLoopingState
        let track = loadedTrack
        var head = playheadFrame
        os_unfair_lock_unlock(&lock)

        if !playing {
            memset(inL, 0, count * MemoryLayout<Float>.size)
            memset(inR, 0, count * MemoryLayout<Float>.size)
            return
        }

        if mode == .demoSynth {
            if let s = synthRef {
                sonora_synth_render(s, inL, inR, UInt32(count))
            } else {
                memset(inL, 0, count * MemoryLayout<Float>.size)
                memset(inR, 0, count * MemoryLayout<Float>.size)
            }
            return
        }

        if mode == .filePlayer, let track, track.frameCount > 0 {
            let total = track.frameCount
            var written = 0
            var reachedEnd = false
            while written < count {
                if head >= total {
                    if looping {
                        head = 0
                    } else {
                        memset(inL.advanced(by: written), 0, (count - written) * MemoryLayout<Float>.size)
                        memset(inR.advanced(by: written), 0, (count - written) * MemoryLayout<Float>.size)
                        reachedEnd = true
                        break
                    }
                }
                let avail = min(count - written, total - head)
                track.left.withUnsafeBufferPointer { buf in
                    if let base = buf.baseAddress {
                        memcpy(inL.advanced(by: written), base.advanced(by: head), avail * MemoryLayout<Float>.size)
                    }
                }
                track.right.withUnsafeBufferPointer { buf in
                    if let base = buf.baseAddress {
                        memcpy(inR.advanced(by: written), base.advanced(by: head), avail * MemoryLayout<Float>.size)
                    }
                }
                head += avail
                written += avail
            }
            os_unfair_lock_lock(&lock)
            playheadFrame = head
            if reachedEnd { isPlayingState = false }
            os_unfair_lock_unlock(&lock)
            return
        }

        memset(inL, 0, count * MemoryLayout<Float>.size)
        memset(inR, 0, count * MemoryLayout<Float>.size)
    }
}
