import XCTest
import CSonoraDSP
import Foundation

final class SonoraDSPTests: XCTestCase {

    private func makeSine(freq: Double, sampleRate: Double, frames: Int, amplitude: Float = 0.25) -> [Float] {
        (0..<frames).map { i in
            amplitude * sinf(Float(2.0 * Double.pi * freq * Double(i) / sampleRate))
        }
    }

    private func rms(_ samples: [Float], skipFirst: Int = 2048) -> Float {
        guard samples.count > skipFirst else { return 0 }
        var sum: Double = 0
        let count = samples.count - skipFirst
        for i in skipFirst..<samples.count {
            let v = Double(samples[i])
            sum += v * v
        }
        return Float(sqrt(sum / Double(count)))
    }

    func testTenBandEQBoostsAndCutsTargetFrequencies() {
        let sr = 48000.0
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
        var warmL = [Float](repeating: 0, count: 4096)
        var warmR = [Float](repeating: 0, count: 4096)
        sonora_dsp_process_planar(dsp, silence, silence, &warmL, &warmR, 4096)

        let in1k = makeSine(freq: 1000.0, sampleRate: sr, frames: frames, amplitude: 0.15)
        var out1kL = [Float](repeating: 0, count: frames)
        var out1kR = [Float](repeating: 0, count: frames)
        sonora_dsp_process_planar(dsp, in1k, in1k, &out1kL, &out1kR, UInt32(frames))
        let gain1kDB = 20.0 * log10(Double(rms(out1kL) / rms(in1k)))
        XCTAssertGreaterThan(gain1kDB, 7.0)

        sonora_dsp_reset(dsp)
        let in125 = makeSine(freq: 125.0, sampleRate: sr, frames: frames, amplitude: 0.15)
        var out125L = [Float](repeating: 0, count: frames)
        var out125R = [Float](repeating: 0, count: frames)
        sonora_dsp_process_planar(dsp, in125, in125, &out125L, &out125R, UInt32(frames))
        let gain125DB = 20.0 * log10(Double(rms(out125L) / rms(in125)))
        XCTAssertLessThan(gain125DB, -7.0)
    }

    func testBassEngineSignificantlyEnhancesLowFrequencies() {
        let sr = 48000.0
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
        var outL = [Float](repeating: 0, count: frames)
        var outR = [Float](repeating: 0, count: frames)
        sonora_dsp_process_planar(dsp, inBass, inBass, &outL, &outR, UInt32(frames))

        let ratio = rms(outL) / rms(inBass)
        XCTAssertGreaterThan(ratio, 2.2)
    }

    func testLoudnessCompensationBoostsQuietSignalsMoreThanLoudSignals() {
        let sr = 48000.0
        let frames = 32768
        let dspQuiet = sonora_dsp_create(sr)!
        let dspLoud = sonora_dsp_create(sr)!
        defer { sonora_dsp_destroy(dspQuiet); sonora_dsp_destroy(dspLoud) }

        var params = sonora_dsp_default_params()
        params.masterEnabled = 1
        params.bassEnabled = 0
        params.eqEnabled = 0
        params.loudnessEnabled = 1
        params.loudnessIntensity = 1.0
        params.limiterEnabled = 0
        params.clipProtection = 0
        sonora_dsp_set_params(dspQuiet, &params)
        sonora_dsp_set_params(dspLoud, &params)

        let quietIn = makeSine(freq: 65.0, sampleRate: sr, frames: frames, amplitude: 0.015)
        let loudIn = makeSine(freq: 65.0, sampleRate: sr, frames: frames, amplitude: 0.45)
        var qOutL = [Float](repeating: 0, count: frames), qOutR = [Float](repeating: 0, count: frames)
        var lOutL = [Float](repeating: 0, count: frames), lOutR = [Float](repeating: 0, count: frames)

        sonora_dsp_process_planar(dspQuiet, quietIn, quietIn, &qOutL, &qOutR, UInt32(frames))
        sonora_dsp_process_planar(dspLoud, loudIn, loudIn, &lOutL, &lOutR, UInt32(frames))

        let quietGainDB = 20.0 * log10(Double(rms(qOutL, skipFirst: 16384) / rms(quietIn, skipFirst: 16384)))
        let loudGainDB = 20.0 * log10(Double(rms(lOutL, skipFirst: 16384) / rms(loudIn, skipFirst: 16384)))
        XCTAssertGreaterThan(quietGainDB, loudGainDB + 2.5)
    }

    func testLimiterPreventsClippingUnderExtremeBoost() {
        let sr = 48000.0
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
        XCTAssertLessThanOrEqual(maxPeak, 0.9995)
        XCTAssertTrue(outL.allSatisfy { $0.isFinite } && outR.allSatisfy { $0.isFinite })
    }
}
