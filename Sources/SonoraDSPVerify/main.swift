import Foundation
import CSonoraDSP

var passed = 0
var failed = 0

func assertCheck(_ condition: Bool, _ name: String, _ detail: String = "") {
    if condition {
        passed += 1
        print("[PASS] \(name)\(detail.isEmpty ? "" : " — \(detail)")")
    } else {
        failed += 1
        print("[FAIL] \(name)\(detail.isEmpty ? "" : " — \(detail)")")
    }
}

func makeSine(freq: Double, sampleRate: Double, frames: Int, amplitude: Float = 0.25) -> [Float] {
    (0..<frames).map { i in
        amplitude * sinf(Float(2.0 * Double.pi * freq * Double(i) / sampleRate))
    }
}

func rms(_ samples: [Float], skipFirst: Int = 2048) -> Float {
    guard samples.count > skipFirst else { return 0 }
    var sum: Double = 0
    let count = samples.count - skipFirst
    for i in skipFirst..<samples.count {
        let v = Double(samples[i])
        sum += v * v
    }
    return Float(sqrt(sum / Double(count)))
}

let sr = 48000.0

// 1. 10-band EQ accuracy (+9 dB @ 1 kHz, -9 dB @ 125 Hz)
do {
    let frames = 16384
    let dsp = sonora_dsp_create(sr)!
    defer { sonora_dsp_destroy(dsp) }

    var params = sonora_dsp_default_params()
    params.masterEnabled = 1
    params.bassEnabled = 0
    params.eqEnabled = 1
    params.loudnessEnabled = 0
    params.levelingEnabled = 0
    params.limiterEnabled = 0
    params.clipProtection = 0
    params.eqBands.5 = 9.0
    params.eqBands.2 = -9.0
    sonora_dsp_set_params(dsp, &params)

    let silence = [Float](repeating: 0, count: 4096)
    var wL = [Float](repeating: 0, count: 4096), wR = [Float](repeating: 0, count: 4096)
    sonora_dsp_process_planar(dsp, silence, silence, &wL, &wR, 4096)

    let in1k = makeSine(freq: 1000.0, sampleRate: sr, frames: frames, amplitude: 0.15)
    var outL = [Float](repeating: 0, count: frames), outR = [Float](repeating: 0, count: frames)
    sonora_dsp_process_planar(dsp, in1k, in1k, &outL, &outR, UInt32(frames))
    let gain1kDB = 20.0 * log10(Double(rms(outL) / rms(in1k)))
    assertCheck(gain1kDB > 7.5 && gain1kDB < 10.5, "10-Band EQ Boost @ 1 kHz (+9 dB)", String(format: "%+.2f dB", gain1kDB))

    sonora_dsp_reset(dsp)
    let in125 = makeSine(freq: 125.0, sampleRate: sr, frames: frames, amplitude: 0.15)
    sonora_dsp_process_planar(dsp, in125, in125, &outL, &outR, UInt32(frames))
    let gain125DB = 20.0 * log10(Double(rms(outL) / rms(in125)))
    assertCheck(gain125DB < -7.5 && gain125DB > -10.5, "10-Band EQ Cut @ 125 Hz (-9 dB)", String(format: "%+.2f dB", gain125DB))
}

// 2. 5-Stage Bass Engine
do {
    let frames = 16384
    let dsp = sonora_dsp_create(sr)!
    defer { sonora_dsp_destroy(dsp) }

    var params = sonora_dsp_default_params()
    params.masterEnabled = 1
    params.bassEnabled = 1
    params.bassBoost = 0.85
    params.deepBass = 0.85
    params.subBass = 0.80
    params.bassPunch = 0.70
    params.bassWarmth = 0.50
    params.eqEnabled = 0
    params.limiterEnabled = 1
    sonora_dsp_set_params(dsp, &params)

    let inBass = makeSine(freq: 60.0, sampleRate: sr, frames: frames, amplitude: 0.10)
    var outL = [Float](repeating: 0, count: frames), outR = [Float](repeating: 0, count: frames)
    sonora_dsp_process_planar(dsp, inBass, inBass, &outL, &outR, UInt32(frames))
    let gainDB = 20.0 * log10(Double(rms(outL) / rms(inBass)))
    assertCheck(gainDB > 7.0, "5-Stage Bass Engine @ 60 Hz", String(format: "+%.2f dB gain", gainDB))
}

// 3. Dynamic ISO-226 Loudness Compensation
do {
    let frames = 32768
    let dspQ = sonora_dsp_create(sr)!
    let dspL = sonora_dsp_create(sr)!
    defer { sonora_dsp_destroy(dspQ); sonora_dsp_destroy(dspL) }

    var params = sonora_dsp_default_params()
    params.masterEnabled = 1
    params.bassEnabled = 0
    params.eqEnabled = 0
    params.loudnessEnabled = 1
    params.loudnessIntensity = 1.0
    params.limiterEnabled = 0
    params.clipProtection = 0
    sonora_dsp_set_params(dspQ, &params)
    sonora_dsp_set_params(dspL, &params)

    let quietIn = makeSine(freq: 65.0, sampleRate: sr, frames: frames, amplitude: 0.015)
    let loudIn = makeSine(freq: 65.0, sampleRate: sr, frames: frames, amplitude: 0.45)
    var qL = [Float](repeating: 0, count: frames), qR = [Float](repeating: 0, count: frames)
    var lL = [Float](repeating: 0, count: frames), lR = [Float](repeating: 0, count: frames)
    sonora_dsp_process_planar(dspQ, quietIn, quietIn, &qL, &qR, UInt32(frames))
    sonora_dsp_process_planar(dspL, loudIn, loudIn, &lL, &lR, UInt32(frames))

    let qDB = 20.0 * log10(Double(rms(qL, skipFirst: 16384) / rms(quietIn, skipFirst: 16384)))
    let lDB = 20.0 * log10(Double(rms(lL, skipFirst: 16384) / rms(loudIn, skipFirst: 16384)))
    assertCheck(qDB > lDB + 2.5, "Dynamic ISO-226 Loudness Compensation", String(format: "quiet +%.2f dB vs loud +%.2f dB", qDB, lDB))
}

// 4. Volume Leveling Compressor & GR telemetry
do {
    let frames = 16384
    let dsp = sonora_dsp_create(sr)!
    defer { sonora_dsp_destroy(dsp) }

    var params = sonora_dsp_default_params()
    params.masterEnabled = 1
    params.bassEnabled = 0
    params.eqEnabled = 0
    params.levelingEnabled = 1
    params.levelingMode = 2
    params.levelingIntensity = 1.0
    params.levelingAttackMs = 5.0
    params.levelingReleaseMs = 120.0
    sonora_dsp_set_params(dsp, &params)

    let loudIn = makeSine(freq: 440.0, sampleRate: sr, frames: frames, amplitude: 0.65)
    var outL = [Float](repeating: 0, count: frames), outR = [Float](repeating: 0, count: frames)
    sonora_dsp_process_planar(dsp, loudIn, loudIn, &outL, &outR, UInt32(frames))

    var tel = SonoraDSPTelemetry()
    sonora_dsp_get_telemetry(dsp, &tel)
    assertCheck(tel.compressorGainReductionDB > 5.0, "Volume Leveling Gain Reduction (Strong)", String(format: "-%.2f dB GR", tel.compressorGainReductionDB))
}

// 5. Lookahead True-Peak Limiter under Extreme Overload
do {
    let frames = 16384
    let dsp = sonora_dsp_create(sr)!
    defer { sonora_dsp_destroy(dsp) }

    var params = sonora_dsp_default_params()
    params.masterEnabled = 1
    params.outputGainDB = 6.0
    params.bassEnabled = 1
    params.bassBoost = 1.0
    params.deepBass = 1.0
    params.subBass = 1.0
    params.eqEnabled = 1
    params.eqBands = (12, 12, 12, 12, 12, 12, 12, 12, 12, 12)
    params.limiterEnabled = 1
    params.limiterIntensity = 0.8
    params.clipProtection = 1
    sonora_dsp_set_params(dsp, &params)

    let hotIn = makeSine(freq: 80.0, sampleRate: sr, frames: frames, amplitude: 0.90)
    var outL = [Float](repeating: 0, count: frames), outR = [Float](repeating: 0, count: frames)
    sonora_dsp_process_planar(dsp, hotIn, hotIn, &outL, &outR, UInt32(frames))

    let maxPeak = max(outL.map { abs($0) }.max() ?? 0, outR.map { abs($0) }.max() ?? 0)
    let finiteOK = outL.allSatisfy { $0.isFinite } && outR.allSatisfy { $0.isFinite }
    assertCheck(maxPeak <= 0.9995 && finiteOK, "Lookahead Limiter Overload Guard (+6 dB + Full Bass + +12 dB EQ)", String(format: "maxPeak=%.4f, finite=%@", maxPeak, finiteOK ? "YES" : "NO"))
}

// 6. Click-Free Bypass Transition + vDSP FFT Spectrum Telemetry
do {
    let dsp = sonora_dsp_create(sr)!
    let synth = sonora_synth_create(sr)!
    defer { sonora_dsp_destroy(dsp); sonora_synth_destroy(synth) }

    var params = sonora_dsp_default_params()
    params.masterEnabled = 1
    params.bassEnabled = 1
    params.bassBoost = 0.8
    sonora_dsp_set_params(dsp, &params)
    sonora_synth_set_preset(synth, 0)

    var rawL = [Float](repeating: 0, count: 4096), rawR = [Float](repeating: 0, count: 4096)
    var outL = [Float](repeating: 0, count: 4096), outR = [Float](repeating: 0, count: 4096)
    sonora_synth_render(synth, &rawL, &rawR, 4096)
    sonora_dsp_process_planar(dsp, rawL, rawR, &outL, &outR, 4096)
    let lastSample = outL[4095]

    params.masterEnabled = 0
    sonora_dsp_set_params(dsp, &params)
    sonora_synth_render(synth, &rawL, &rawR, 4096)
    sonora_dsp_process_planar(dsp, rawL, rawR, &outL, &outR, 4096)
    let jump = abs(outL[0] - lastSample)
    assertCheck(jump < 0.25, "Click-Free Master Bypass Crossfade", String(format: "boundary delta=%.4f", jump))

    var tel = SonoraDSPTelemetry()
    sonora_dsp_get_telemetry(dsp, &tel)
    assertCheck(tel.lowEnergy > 0.01 && tel.midEnergy > 0.005, "vDSP Real-time FFT Spectrum Telemetry", String(format: "low=%.3f mid=%.3f high=%.3f", tel.lowEnergy, tel.midEnergy, tel.highEnergy))
}

// 7. Full Effects Suite (Spatial Audio, Stereo Width, Depth, Clarity, Treble, Warmth, Exciter)
do {
    let frames = 8192
    let dsp = sonora_dsp_create(sr)!
    let synth = sonora_synth_create(sr)!
    defer { sonora_dsp_destroy(dsp); sonora_synth_destroy(synth) }
    sonora_synth_set_preset(synth, 1)

    var rawL = [Float](repeating: 0, count: frames), rawR = [Float](repeating: 0, count: frames)
    sonora_synth_render(synth, &rawL, &rawR, UInt32(frames))

    var params = sonora_dsp_default_params()
    params.masterEnabled = 1
    params.spatialAudioEnabled = 1
    params.stereoWidthEnabled = 1; params.stereoWidth = 0.8
    params.spatialDepthEnabled = 1; params.spatialDepth = 0.75
    params.clarityEnabled = 1; params.clarity = 0.7
    params.trebleBoostEnabled = 1; params.trebleBoost = 0.65
    params.warmthEnabled = 1; params.warmth = 0.6
    params.exciterEnabled = 1; params.exciter = 0.7
    params.limiterEnabled = 1; params.limiterIntensity = 0.6
    sonora_dsp_set_params(dsp, &params)

    var outL = [Float](repeating: 0, count: frames), outR = [Float](repeating: 0, count: frames)
    sonora_dsp_process_planar(dsp, rawL, rawR, &outL, &outR, UInt32(frames))

    let finiteOK = outL.allSatisfy { $0.isFinite } && outR.allSatisfy { $0.isFinite }
    let stereoDiff = zip(outL, outR).reduce(0.0) { $0 + Double(abs($1.0 - $1.1)) } / Double(frames)
    assertCheck(finiteOK && stereoDiff > 0.005, "All 7 Audio Effects + Spatial Imaging", String(format: "L/R spatial delta=%.4f, finite=%@", stereoDiff, finiteOK ? "YES" : "NO"))
}

// 8. Exact Mathematical EQ Curve Check
do {
    let bands: [Float] = [6, 0, 0, 0, 0, -6, 0, 0, 0, 6]
    var curve = [Float](repeating: 0, count: 128)
    sonora_dsp_compute_eq_curve(bands, sr, &curve, 128)
    let lowVal = curve[8]
    let midVal = curve[72]
    let hiVal = curve[120]
    assertCheck(lowVal > 2.5 && midVal < -3.0 && hiVal > 2.5, "Mathematical EQ Curve Computation", String(format: "low=%.1f dB, mid=%.1f dB, high=%.1f dB", lowVal, midVal, hiVal))
}

print("\nSONORA DSP Verification Summary: \(passed) passed, \(failed) failed.")
exit(failed == 0 ? 0 : 1)
