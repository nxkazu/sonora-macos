#include "SonoraDSP.h"

#include <Accelerate/Accelerate.h>
#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstring>
#include <vector>

namespace {

constexpr double kPi = 3.14159265358979323846;
constexpr double kTwoPi = 6.28318530717958647692;
constexpr int kFFTLog2N = 11;
constexpr int kFFTSize = 1 << kFFTLog2N;
constexpr int kRingMask = (1 << 13) - 1;
constexpr int kRingSize = 1 << 13;

constexpr double kEQFrequencies[SONORA_EQ_BAND_COUNT] = {
    31.0, 62.0, 125.0, 250.0, 500.0,
    1000.0, 2000.0, 4000.0, 8000.0, 16000.0
};

inline float clampf(float x, float lo, float hi) {
    return x < lo ? lo : (x > hi ? hi : x);
}

inline double clampd(double x, double lo, double hi) {
    return x < lo ? lo : (x > hi ? hi : x);
}

inline float sanitize(float x) {
    if (!std::isfinite(x)) return 0.0f;
    if (std::fabs(x) < 1e-24f) return 0.0f;
    return x;
}

inline double dbToLinear(double db) {
    return std::pow(10.0, db * 0.05);
}

inline float linearToDB(float lin) {
    if (lin <= 1e-6f) return -120.0f;
    return 20.0f * std::log10(lin);
}

struct SmoothValue {
    double current = 0.0;
    double target = 0.0;
    double coeff = 0.002;

    void setTimeMs(double ms, double sampleRate) {
        double samples = std::max(1.0, (ms * 0.001) * sampleRate);
        coeff = 1.0 - std::exp(-1.0 / samples);
    }

    void snap(double v) {
        current = v;
        target = v;
    }

    inline double next() {
        current += (target - current) * coeff;
        if (std::fabs(target - current) < 1e-9) current = target;
        return current;
    }
};

struct BiquadCoeffs {
    double b0 = 1.0, b1 = 0.0, b2 = 0.0;
    double a1 = 0.0, a2 = 0.0;

    static BiquadCoeffs identity() {
        return {1.0, 0.0, 0.0, 0.0, 0.0};
    }

    static BiquadCoeffs peaking(double fs, double f0, double q, double gainDB) {
        if (std::fabs(gainDB) < 0.01) return identity();
        f0 = clampd(f0, 10.0, fs * 0.45);
        double A = std::pow(10.0, gainDB / 40.0);
        double w0 = kTwoPi * f0 / fs;
        double cosW0 = std::cos(w0);
        double sinW0 = std::sin(w0);
        double alpha = sinW0 / (2.0 * std::max(0.1, q));

        double b0 = 1.0 + alpha * A;
        double b1 = -2.0 * cosW0;
        double b2 = 1.0 - alpha * A;
        double a0 = 1.0 + alpha / A;
        double a1 = -2.0 * cosW0;
        double a2 = 1.0 - alpha / A;
        double invA0 = 1.0 / a0;
        return {b0 * invA0, b1 * invA0, b2 * invA0, a1 * invA0, a2 * invA0};
    }

    static BiquadCoeffs lowShelf(double fs, double f0, double slope, double gainDB) {
        if (std::fabs(gainDB) < 0.01) return identity();
        f0 = clampd(f0, 10.0, fs * 0.45);
        double A = std::pow(10.0, gainDB / 40.0);
        double w0 = kTwoPi * f0 / fs;
        double cosW0 = std::cos(w0);
        double sinW0 = std::sin(w0);
        double alpha = sinW0 * 0.5 * std::sqrt(std::max(0.01, (A + 1.0 / A) * (1.0 / slope - 1.0) + 2.0));
        double twoSqrtAAlpha = 2.0 * std::sqrt(A) * alpha;

        double b0 = A * ((A + 1.0) - (A - 1.0) * cosW0 + twoSqrtAAlpha);
        double b1 = 2.0 * A * ((A - 1.0) - (A + 1.0) * cosW0);
        double b2 = A * ((A + 1.0) - (A - 1.0) * cosW0 - twoSqrtAAlpha);
        double a0 = (A + 1.0) + (A - 1.0) * cosW0 + twoSqrtAAlpha;
        double a1 = -2.0 * ((A - 1.0) + (A + 1.0) * cosW0);
        double a2 = (A + 1.0) + (A - 1.0) * cosW0 - twoSqrtAAlpha;
        double invA0 = 1.0 / a0;
        return {b0 * invA0, b1 * invA0, b2 * invA0, a1 * invA0, a2 * invA0};
    }

    static BiquadCoeffs highShelf(double fs, double f0, double slope, double gainDB) {
        if (std::fabs(gainDB) < 0.01) return identity();
        f0 = clampd(f0, 10.0, fs * 0.45);
        double A = std::pow(10.0, gainDB / 40.0);
        double w0 = kTwoPi * f0 / fs;
        double cosW0 = std::cos(w0);
        double sinW0 = std::sin(w0);
        double alpha = sinW0 * 0.5 * std::sqrt(std::max(0.01, (A + 1.0 / A) * (1.0 / slope - 1.0) + 2.0));
        double twoSqrtAAlpha = 2.0 * std::sqrt(A) * alpha;

        double b0 = A * ((A + 1.0) + (A - 1.0) * cosW0 + twoSqrtAAlpha);
        double b1 = -2.0 * A * ((A - 1.0) + (A + 1.0) * cosW0);
        double b2 = A * ((A + 1.0) + (A - 1.0) * cosW0 - twoSqrtAAlpha);
        double a0 = (A + 1.0) - (A - 1.0) * cosW0 + twoSqrtAAlpha;
        double a1 = 2.0 * ((A - 1.0) - (A + 1.0) * cosW0);
        double a2 = (A + 1.0) - (A - 1.0) * cosW0 - twoSqrtAAlpha;
        double invA0 = 1.0 / a0;
        return {b0 * invA0, b1 * invA0, b2 * invA0, a1 * invA0, a2 * invA0};
    }

    static BiquadCoeffs lowPass(double fs, double f0, double q) {
        f0 = clampd(f0, 10.0, fs * 0.45);
        double w0 = kTwoPi * f0 / fs;
        double cosW0 = std::cos(w0);
        double alpha = std::sin(w0) / (2.0 * std::max(0.1, q));
        double b0 = (1.0 - cosW0) * 0.5;
        double b1 = 1.0 - cosW0;
        double b2 = (1.0 - cosW0) * 0.5;
        double a0 = 1.0 + alpha;
        double a1 = -2.0 * cosW0;
        double a2 = 1.0 - alpha;
        double invA0 = 1.0 / a0;
        return {b0 * invA0, b1 * invA0, b2 * invA0, a1 * invA0, a2 * invA0};
    }

    static BiquadCoeffs highPass(double fs, double f0, double q) {
        f0 = clampd(f0, 5.0, fs * 0.45);
        double w0 = kTwoPi * f0 / fs;
        double cosW0 = std::cos(w0);
        double alpha = std::sin(w0) / (2.0 * std::max(0.1, q));
        double b0 = (1.0 + cosW0) * 0.5;
        double b1 = -(1.0 + cosW0);
        double b2 = (1.0 + cosW0) * 0.5;
        double a0 = 1.0 + alpha;
        double a1 = -2.0 * cosW0;
        double a2 = 1.0 - alpha;
        double invA0 = 1.0 / a0;
        return {b0 * invA0, b1 * invA0, b2 * invA0, a1 * invA0, a2 * invA0};
    }

    static BiquadCoeffs bandPass(double fs, double f0, double q) {
        f0 = clampd(f0, 10.0, fs * 0.45);
        double w0 = kTwoPi * f0 / fs;
        double cosW0 = std::cos(w0);
        double alpha = std::sin(w0) / (2.0 * std::max(0.1, q));
        double b0 = alpha;
        double b1 = 0.0;
        double b2 = -alpha;
        double a0 = 1.0 + alpha;
        double a1 = -2.0 * cosW0;
        double a2 = 1.0 - alpha;
        double invA0 = 1.0 / a0;
        return {b0 * invA0, b1 * invA0, b2 * invA0, a1 * invA0, a2 * invA0};
    }

    double magnitudeDB(double fs, double freq) const {
        double w = kTwoPi * freq / fs;
        double cosW = std::cos(w);
        double cos2W = std::cos(2.0 * w);
        double sinW = std::sin(w);
        double sin2W = std::sin(2.0 * w);

        double numRe = b0 + b1 * cosW + b2 * cos2W;
        double numIm = -(b1 * sinW + b2 * sin2W);
        double denRe = 1.0 + a1 * cosW + a2 * cos2W;
        double denIm = -(a1 * sinW + a2 * sin2W);

        double numMag2 = numRe * numRe + numIm * numIm;
        double denMag2 = std::max(1e-18, denRe * denRe + denIm * denIm);
        return 10.0 * std::log10(std::max(1e-12, numMag2 / denMag2));
    }
};

struct StereoBiquad {
    BiquadCoeffs c;
    double z1L = 0.0, z2L = 0.0;
    double z1R = 0.0, z2R = 0.0;

    void reset() {
        z1L = z2L = z1R = z2R = 0.0;
    }

    inline void process(double& l, double& r) {
        double outL = c.b0 * l + z1L;
        z1L = c.b1 * l - c.a1 * outL + z2L;
        z2L = c.b2 * l - c.a2 * outL;

        double outR = c.b0 * r + z1R;
        z1R = c.b1 * r - c.a1 * outR + z2R;
        z2R = c.b2 * r - c.a2 * outR;

        l = outL;
        r = outR;
    }

    inline double processMono(double x) {
        double out = c.b0 * x + z1L;
        z1L = c.b1 * x - c.a1 * out + z2L;
        z2L = c.b2 * x - c.a2 * out;
        return out;
    }
};

struct SchroederAllPass {
    std::vector<float> buffer;
    size_t writeIndex = 0;
    size_t delaySamples = 64;
    float feedback = 0.5f;

    void init(size_t maxSamples, size_t delay, float fb) {
        buffer.assign(maxSamples, 0.0f);
        delaySamples = std::min(delay, maxSamples - 1);
        feedback = fb;
        writeIndex = 0;
    }

    void reset() {
        std::fill(buffer.begin(), buffer.end(), 0.0f);
        writeIndex = 0;
    }

    inline float process(float x) {
        size_t readIndex = (writeIndex + buffer.size() - delaySamples) % buffer.size();
        float delayed = buffer[readIndex];
        float out = -x + delayed;
        buffer[writeIndex] = x + delayed * feedback;
        if (++writeIndex >= buffer.size()) writeIndex = 0;
        return out;
    }
};

class SonoraDSPProcessor {
public:
    explicit SonoraDSPProcessor(double sr) : sampleRate_(sr > 8000.0 ? sr : 48000.0) {
        SonoraDSPParams defaults = sonora_dsp_default_params();
        paramSlots_[0] = defaults;
        paramSlots_[1] = defaults;
        activeSlot_.store(0, std::memory_order_relaxed);
        params_ = defaults;

        fftSetup_ = vDSP_create_fftsetup(kFFTLog2N, kFFTRadix2);
        hannWindow_.resize(kFFTSize);
        vDSP_hann_window(hannWindow_.data(), kFFTSize, vDSP_HANN_NORM);
        fftReal_.resize(kFFTSize / 2);
        fftImag_.resize(kFFTSize / 2);
        fftTime_.resize(kFFTSize);
        fftMag_.resize(kFFTSize / 2);
        smoothedSpectrum_.fill(0.0f);

        configureSampleRate(sampleRate_);
        snapSmoothersToParams();
    }

    ~SonoraDSPProcessor() {
        if (fftSetup_) {
            vDSP_destroy_fftsetup(fftSetup_);
        }
    }

    void configureSampleRate(double sr) {
        sampleRate_ = clampd(sr, 22050.0, 192000.0);

        auto configureAllSmoothers = [&](double ms) {
            masterMix_.setTimeMs(ms, sampleRate_);
            outputGainLin_.setTimeMs(ms, sampleRate_);
            bassMix_.setTimeMs(ms, sampleRate_);
            bassBoost_.setTimeMs(ms, sampleRate_);
            deepBass_.setTimeMs(ms, sampleRate_);
            subBass_.setTimeMs(ms, sampleRate_);
            bassPunch_.setTimeMs(ms, sampleRate_);
            bassWarmth_.setTimeMs(ms, sampleRate_);
            eqMix_.setTimeMs(ms, sampleRate_);
            for (auto& b : eqBandSmooth_) b.setTimeMs(ms, sampleRate_);
            loudnessMix_.setTimeMs(ms, sampleRate_);
            loudnessIntensity_.setTimeMs(ms, sampleRate_);
            levelingMix_.setTimeMs(ms, sampleRate_);
            levelingIntensity_.setTimeMs(ms, sampleRate_);
            spatialMix_.setTimeMs(ms, sampleRate_);
            widthMix_.setTimeMs(ms, sampleRate_);
            stereoWidth_.setTimeMs(ms, sampleRate_);
            depthMix_.setTimeMs(ms, sampleRate_);
            spatialDepth_.setTimeMs(ms, sampleRate_);
            clarityMix_.setTimeMs(ms, sampleRate_);
            clarity_.setTimeMs(ms, sampleRate_);
            trebleMix_.setTimeMs(ms, sampleRate_);
            trebleBoost_.setTimeMs(ms, sampleRate_);
            warmthMix_.setTimeMs(ms, sampleRate_);
            warmth_.setTimeMs(ms, sampleRate_);
            exciterMix_.setTimeMs(ms, sampleRate_);
            exciter_.setTimeMs(ms, sampleRate_);
            limiterMix_.setTimeMs(ms, sampleRate_);
            limiterIntensity_.setTimeMs(ms, sampleRate_);
        };
        configureAllSmoothers(18.0);

        dcBlock_.c = BiquadCoeffs::highPass(sampleRate_, 18.0, 0.707);
        subOscBand_.c = BiquadCoeffs::bandPass(sampleRate_, 88.0, 1.35);
        subOscLPF_.c = BiquadCoeffs::lowPass(sampleRate_, 56.0, 0.78);
        subProtectHPF_.c = BiquadCoeffs::highPass(sampleRate_, 23.0, 0.707);
        harmLPF_.c = BiquadCoeffs::lowPass(sampleRate_, 115.0, 0.75);
        harmBandHPF_.c = BiquadCoeffs::highPass(sampleRate_, 95.0, 0.75);
        harmBandLPF_.c = BiquadCoeffs::lowPass(sampleRate_, 290.0, 0.75);
        punchBand_.c = BiquadCoeffs::bandPass(sampleRate_, 110.0, 1.0);
        warmBassLPF_.c = BiquadCoeffs::lowPass(sampleRate_, 230.0, 0.707);
        warmBassDC_.c = BiquadCoeffs::highPass(sampleRate_, 24.0, 0.707);
        widthLowLPF_.c = BiquadCoeffs::lowPass(sampleRate_, 125.0, 0.707);
        exciterHPF_.c = BiquadCoeffs::highPass(sampleRate_, 3200.0, 0.85);
        exciterPostHPF_.c = BiquadCoeffs::highPass(sampleRate_, 3600.0, 0.75);
        spatialAirLPF_.c = BiquadCoeffs::lowPass(sampleRate_, 4800.0, 0.707);
        bassWaveLPF_.c = BiquadCoeffs::lowPass(sampleRate_, 120.0, 0.707);

        size_t maxDelay = static_cast<size_t>(sampleRate_ * 0.08) + 64;
        spatialBufL_.assign(maxDelay, 0.0f);
        spatialBufR_.assign(maxDelay, 0.0f);
        spatialWriteIdx_ = 0;

        tapDelay1_ = std::max<size_t>(16, static_cast<size_t>(sampleRate_ * 0.0073));
        tapDelay2_ = std::max<size_t>(32, static_cast<size_t>(sampleRate_ * 0.0137));
        tapDelay3_ = std::max<size_t>(64, static_cast<size_t>(sampleRate_ * 0.0211));
        tapDelay4_ = std::max<size_t>(96, static_cast<size_t>(sampleRate_ * 0.0319));

        apL1_.init(static_cast<size_t>(sampleRate_ * 0.02) + 32, static_cast<size_t>(sampleRate_ * 0.0047), 0.48f);
        apR1_.init(static_cast<size_t>(sampleRate_ * 0.02) + 32, static_cast<size_t>(sampleRate_ * 0.0053), 0.48f);
        apL2_.init(static_cast<size_t>(sampleRate_ * 0.03) + 32, static_cast<size_t>(sampleRate_ * 0.0113), 0.42f);
        apR2_.init(static_cast<size_t>(sampleRate_ * 0.03) + 32, static_cast<size_t>(sampleRate_ * 0.0127), 0.42f);

        limiterLookaheadSamples_ = std::max<size_t>(32, static_cast<size_t>(sampleRate_ * 0.0025));
        limiterBufL_.assign(limiterLookaheadSamples_ + 4, 0.0f);
        limiterBufR_.assign(limiterLookaheadSamples_ + 4, 0.0f);
        dryDelayL_.assign(limiterLookaheadSamples_ + 4, 0.0f);
        dryDelayR_.assign(limiterLookaheadSamples_ + 4, 0.0f);
        limiterWriteIdx_ = 0;

        punchFastAttack_ = 1.0 - std::exp(-1.0 / (0.0025 * sampleRate_));
        punchFastRelease_ = 1.0 - std::exp(-1.0 / (0.024 * sampleRate_));
        punchSlowAttack_ = 1.0 - std::exp(-1.0 / (0.038 * sampleRate_));
        punchSlowRelease_ = 1.0 - std::exp(-1.0 / (0.145 * sampleRate_));
        loudnessEnvCoeff_ = 1.0 - std::exp(-1.0 / (0.28 * sampleRate_));
        limiterRelCoeff_ = 1.0 - std::exp(-1.0 / (0.065 * sampleRate_));
        meterDecayCoeff_ = 1.0 - std::exp(-1.0 / (0.08 * sampleRate_));

        rebuildDynamicFilters();
        resetState();
    }

    void resetState() {
        dcBlock_.reset();
        subOscBand_.reset();
        subOscLPF_.reset();
        subProtectHPF_.reset();
        subShelf_.reset();
        deepBassBell_.reset();
        bassBoostShelf_.reset();
        harmLPF_.reset();
        harmBandHPF_.reset();
        harmBandLPF_.reset();
        punchBand_.reset();
        punchPresence_.reset();
        warmBassLPF_.reset();
        warmBassDC_.reset();
        for (auto& f : eqFilters_) f.reset();
        loudLowShelf_.reset();
        loudHighShelf_.reset();
        loudMidScoop_.reset();
        widthLowLPF_.reset();
        clarityBell_.reset();
        clarityMud_.reset();
        trebleShelf_.reset();
        warmthBody_.reset();
        warmthSilk_.reset();
        exciterHPF_.reset();
        exciterPostHPF_.reset();
        spatialAirLPF_.reset();
        bassWaveLPF_.reset();

        std::fill(spatialBufL_.begin(), spatialBufL_.end(), 0.0f);
        std::fill(spatialBufR_.begin(), spatialBufR_.end(), 0.0f);
        spatialWriteIdx_ = 0;
        apL1_.reset();
        apR1_.reset();
        apL2_.reset();
        apR2_.reset();

        std::fill(limiterBufL_.begin(), limiterBufL_.end(), 0.0f);
        std::fill(limiterBufR_.begin(), limiterBufR_.end(), 0.0f);
        std::fill(dryDelayL_.begin(), dryDelayL_.end(), 0.0f);
        std::fill(dryDelayR_.begin(), dryDelayR_.end(), 0.0f);
        limiterWriteIdx_ = 0;

        subFlipSign_ = 1.0;
        subPrevSample_ = 0.0;
        subEnv_ = 0.0;
        punchEnvFast_ = 0.0;
        punchEnvSlow_ = 0.0;
        loudnessRmsPower_ = 0.01;
        compEnv_ = 0.0;
        compGainSmooth_ = 1.0;
        limiterGainSmooth_ = 1.0;

        ringWritePos_.store(0, std::memory_order_relaxed);
        std::fill(ringMono_.begin(), ringMono_.end(), 0.0f);
        std::fill(ringBass_.begin(), ringBass_.end(), 0.0f);
    }

    void setParams(const SonoraDSPParams& raw) {
        SonoraDSPParams p = raw;
        p.outputGainDB = clampf(p.outputGainDB, -18.0f, 6.0f);
        p.bassBoost = clampf(p.bassBoost, 0.0f, 1.0f);
        p.deepBass = clampf(p.deepBass, 0.0f, 1.0f);
        p.subBass = clampf(p.subBass, 0.0f, 1.0f);
        p.bassPunch = clampf(p.bassPunch, 0.0f, 1.0f);
        p.bassWarmth = clampf(p.bassWarmth, 0.0f, 1.0f);
        for (int i = 0; i < SONORA_EQ_BAND_COUNT; ++i) {
            p.eqBands[i] = clampf(p.eqBands[i], -12.0f, 12.0f);
        }
        p.loudnessIntensity = clampf(p.loudnessIntensity, 0.0f, 1.0f);
        p.levelingMode = std::max(0, std::min(2, p.levelingMode));
        p.levelingIntensity = clampf(p.levelingIntensity, 0.0f, 1.0f);
        p.levelingAttackMs = clampf(p.levelingAttackMs, 1.0f, 100.0f);
        p.levelingReleaseMs = clampf(p.levelingReleaseMs, 30.0f, 1000.0f);
        p.stereoWidth = clampf(p.stereoWidth, 0.0f, 1.0f);
        p.spatialDepth = clampf(p.spatialDepth, 0.0f, 1.0f);
        p.clarity = clampf(p.clarity, 0.0f, 1.0f);
        p.trebleBoost = clampf(p.trebleBoost, 0.0f, 1.0f);
        p.warmth = clampf(p.warmth, 0.0f, 1.0f);
        p.exciter = clampf(p.exciter, 0.0f, 1.0f);
        p.limiterIntensity = clampf(p.limiterIntensity, 0.0f, 1.0f);

        uint32_t nextSlot = 1u - activeSlot_.load(std::memory_order_relaxed);
        paramSlots_[nextSlot] = p;
        activeSlot_.store(nextSlot, std::memory_order_release);
        paramVersion_.fetch_add(1, std::memory_order_release);
    }

    void processPlanar(const float* inL, const float* inR, float* outL, float* outR, uint32_t frameCount) {
        if (frameCount == 0 || !inL || !outL) return;
        const float* srcR = inR ? inR : inL;
        float* dstR = outR ? outR : outL;

        pullLatestParams();

        float blockInSqL = 0.0f, blockInSqR = 0.0f;
        float blockOutSqL = 0.0f, blockOutSqR = 0.0f;
        float blockPeakL = 0.0f, blockPeakR = 0.0f;
        float maxCompGR = 0.0f;
        float maxLimGR = 0.0f;
        int clipTriggered = 0;

        const double compAttackCoeff = 1.0 - std::exp(-1.0 / (std::max(1.0, static_cast<double>(params_.levelingAttackMs)) * 0.001 * sampleRate_));
        const double compReleaseCoeff = 1.0 - std::exp(-1.0 / (std::max(30.0, static_cast<double>(params_.levelingReleaseMs)) * 0.001 * sampleRate_));

        double compThreshDB = -24.0;
        double compRatio = 3.5;
        double compKneeDB = 6.0;
        double compMakeupScale = 0.45;
        if (params_.levelingMode == 0) {
            compThreshDB = -19.0;
            compRatio = 2.0;
            compKneeDB = 8.0;
            compMakeupScale = 0.30;
        } else if (params_.levelingMode == 2) {
            compThreshDB = -30.0;
            compRatio = 6.0;
            compKneeDB = 4.0;
            compMakeupScale = 0.62;
        }

        uint32_t ringPos = ringWritePos_.load(std::memory_order_relaxed);

        for (uint32_t i = 0; i < frameCount; ++i) {
            if ((controlCounter_ & 31u) == 0u) {
                rebuildDynamicFilters();
            }
            ++controlCounter_;

            float rawL = sanitize(inL[i]);
            float rawR = sanitize(srcR[i]);

            blockInSqL += rawL * rawL;
            blockInSqR += rawR * rawR;

            const double masterMix = masterMix_.next();
            const double outGain = outputGainLin_.next();

            const double bassMix = bassMix_.next();
            const double vBassBoost = bassBoost_.next();
            const double vDeepBass = deepBass_.next();
            const double vSubBass = subBass_.next();
            const double vBassPunch = bassPunch_.next();
            const double vBassWarmth = bassWarmth_.next();

            const double eqMix = eqMix_.next();
            for (int b = 0; b < SONORA_EQ_BAND_COUNT; ++b) {
                (void)eqBandSmooth_[b].next();
            }

            const double loudMix = loudnessMix_.next();
            (void)loudnessIntensity_.next();

            const double levelMix = levelingMix_.next();
            const double vLevelInt = levelingIntensity_.next();

            const double spatialMix = spatialMix_.next();
            const double widthMix = widthMix_.next();
            const double vStereoWidth = stereoWidth_.next();
            const double depthMix = depthMix_.next();
            const double vSpatialDepth = spatialDepth_.next();

            const double clarityMix = clarityMix_.next();
            (void)clarity_.next();

            const double trebleMix = trebleMix_.next();
            (void)trebleBoost_.next();

            const double warmthMix = warmthMix_.next();
            const double vWarmth = warmth_.next();

            const double exciterMix = exciterMix_.next();
            const double vExciter = exciter_.next();

            const double limiterMix = limiterMix_.next();
            const double vLimInt = limiterIntensity_.next();

            double l = static_cast<double>(rawL);
            double r = static_cast<double>(rawR);

            // 1. DC Blocker
            dcBlock_.process(l, r);

            // Update input RMS for dynamic Loudness Compensation
            double instPower = 0.5 * (l * l + r * r);
            loudnessRmsPower_ += (instPower - loudnessRmsPower_) * loudnessEnvCoeff_;

            // 2. Bass Boost Engine (5 independent DSP stages)
            if (bassMix > 1e-4) {
                double bL = l;
                double bR = r;

                // 2a. Sub-Bass harmonic octave synthesizer + 38 Hz sub shelf
                if (vSubBass > 1e-4) {
                    double monoIn = 0.5 * (bL + bR);
                    double subBand = subOscBand_.processMono(monoIn);
                    double absSub = std::fabs(subBand);
                    subEnv_ += (absSub - subEnv_) * (absSub > subEnv_ ? 0.012 : 0.0018);

                    if (subPrevSample_ <= 0.0 && subBand > 0.0) {
                        subFlipSign_ = -subFlipSign_;
                    }
                    subPrevSample_ = subBand;

                    double subSynthRaw = subFlipSign_ * subEnv_ * 1.45;
                    double subSynth = subOscLPF_.processMono(subSynthRaw);
                    double subAdd = subSynth * (vSubBass * 0.42);
                    bL += subAdd;
                    bR += subAdd;

                    subShelf_.process(bL, bR);
                }

                // 2b. Deep Bass (58 Hz resonant weight)
                if (vDeepBass > 1e-4) {
                    deepBassBell_.process(bL, bR);
                }

                // 2c. Bass Boost (95 Hz shelf + psychoacoustic upper-bass harmonics)
                if (vBassBoost > 1e-4) {
                    double hL = bL, hR = bR;
                    harmLPF_.process(hL, hR);
                    double satL = std::tanh(hL * 2.4) - hL;
                    double satR = std::tanh(hR * 2.4) - hR;
                    harmBandHPF_.process(satL, satR);
                    harmBandLPF_.process(satL, satR);

                    bassBoostShelf_.process(bL, bR);
                    double harmBlend = vBassBoost * 0.34;
                    bL += satL * harmBlend;
                    bR += satR * harmBlend;
                }

                // 2d. Bass Punch (70-185 Hz transient envelope shaper + 115 Hz presence)
                if (vBassPunch > 1e-4) {
                    double pL = bL, pR = bR;
                    punchBand_.process(pL, pR);
                    double pAmp = 0.5 * (std::fabs(pL) + std::fabs(pR));
                    punchEnvFast_ += (pAmp - punchEnvFast_) * (pAmp > punchEnvFast_ ? punchFastAttack_ : punchFastRelease_);
                    punchEnvSlow_ += (pAmp - punchEnvSlow_) * (pAmp > punchEnvSlow_ ? punchSlowAttack_ : punchSlowRelease_);
                    double transient = std::max(0.0, punchEnvFast_ - punchEnvSlow_ * 1.04);
                    double punchBoost = clampd(transient * 7.5 * vBassPunch, 0.0, 1.35);
                    bL += pL * punchBoost;
                    bR += pR * punchBoost;
                    punchPresence_.process(bL, bR);
                }

                // 2e. Bass Warmth (analog even-harmonic saturation <230 Hz)
                if (vBassWarmth > 1e-4) {
                    double wL = bL, wR = bR;
                    warmBassLPF_.process(wL, wR);
                    double drive = 1.0 + vBassWarmth * 2.8;
                    double warmL = std::tanh(wL * drive + 0.18 * vBassWarmth * wL * wL) / drive;
                    double warmR = std::tanh(wR * drive + 0.18 * vBassWarmth * wR * wR) / drive;
                    double deltaL = warmL - wL;
                    double deltaR = warmR - wR;
                    warmBassDC_.process(deltaL, deltaR);
                    bL += deltaL * (0.95 * vBassWarmth) + wL * (0.14 * vBassWarmth);
                    bR += deltaR * (0.95 * vBassWarmth) + wR * (0.14 * vBassWarmth);
                }

                // Protect drivers from subsonic rumble below 23 Hz
                subProtectHPF_.process(bL, bR);

                l = l + (bL - l) * bassMix;
                r = r + (bR - r) * bassMix;
            }

            // 3. 10-Band Precision Equalizer
            if (eqMix > 1e-4) {
                double eL = l;
                double eR = r;
                for (int b = 0; b < SONORA_EQ_BAND_COUNT; ++b) {
                    eqFilters_[b].process(eL, eR);
                }
                l = l + (eL - l) * eqMix;
                r = r + (eR - r) * eqMix;
            }

            // 4. Loudness Compensation (Dynamic ISO-226 Contour)
            if (loudMix > 1e-4) {
                double ldL = l;
                double ldR = r;
                loudLowShelf_.process(ldL, ldR);
                loudHighShelf_.process(ldL, ldR);
                loudMidScoop_.process(ldL, ldR);
                l = l + (ldL - l) * loudMix;
                r = r + (ldR - r) * loudMix;
            }

            // 5. Volume Leveling (Dynamic Soft-Knee Compressor / AGC)
            if (levelMix > 1e-4 && vLevelInt > 1e-4) {
                double det = std::max(std::fabs(l), std::fabs(r));
                double rmsLike = std::sqrt(0.5 * (l * l + r * r));
                double levelIn = 0.65 * rmsLike + 0.35 * det;

                double envCoeff = (levelIn > compEnv_) ? compAttackCoeff : compReleaseCoeff;
                compEnv_ += (levelIn - compEnv_) * envCoeff;

                double envDB = 20.0 * std::log10(std::max(1e-6, compEnv_));
                double effectiveRatio = 1.0 + (compRatio - 1.0) * vLevelInt;
                double overDB = envDB - compThreshDB;

                double grDB = 0.0;
                double halfKnee = compKneeDB * 0.5;
                if (overDB > halfKnee) {
                    grDB = overDB * (1.0 - 1.0 / effectiveRatio);
                } else if (overDB > -halfKnee) {
                    double x = overDB + halfKnee;
                    grDB = (1.0 - 1.0 / effectiveRatio) * (x * x) / (2.0 * compKneeDB);
                }

                // Gentle gated upward makeup gain for steady listening loudness
                double gateFactor = clampd((envDB + 54.0) / 14.0, 0.0, 1.0);
                double makeupDB = std::max(0.0, (-compThreshDB - 12.0) * compMakeupScale * vLevelInt) * gateFactor;

                double targetGain = dbToLinear(-grDB + makeupDB);
                compGainSmooth_ += (targetGain - compGainSmooth_) * 0.008;

                double cL = l * compGainSmooth_;
                double cR = r * compGainSmooth_;

                if (params_.clipProtection) {
                    if (std::fabs(cL) > 0.94 || std::fabs(cR) > 0.94) {
                        cL = 0.94 * std::tanh(cL / 0.94);
                        cR = 0.94 * std::tanh(cR / 0.94);
                        clipTriggered = 1;
                    }
                }

                l = l + (cL - l) * levelMix;
                r = r + (cR - r) * levelMix;

                float grF = static_cast<float>(grDB * levelMix);
                if (grF > maxCompGR) maxCompGR = grF;
            } else {
                compGainSmooth_ += (1.0 - compGainSmooth_) * 0.005;
            }

            // 6. Clarity (Vocal articulation + mud removal)
            if (clarityMix > 1e-4) {
                double clL = l, clR = r;
                clarityMud_.process(clL, clR);
                clarityBell_.process(clL, clR);
                l = l + (clL - l) * clarityMix;
                r = r + (clR - r) * clarityMix;
            }

            // 7. Warmth (Analog body + even harmonic sheen)
            if (warmthMix > 1e-4 && vWarmth > 1e-4) {
                double wmL = l, wmR = r;
                warmthBody_.process(wmL, wmR);
                double drive = 1.0 + vWarmth * 1.4;
                wmL = std::tanh(wmL * drive + 0.08 * vWarmth * wmL * wmL) / (drive * 0.97);
                wmR = std::tanh(wmR * drive + 0.08 * vWarmth * wmR * wmR) / (drive * 0.97);
                warmthSilk_.process(wmL, wmR);
                l = l + (wmL - l) * warmthMix;
                r = r + (wmR - r) * warmthMix;
            }

            // 8. Treble Boost (Silky upper air shelf)
            if (trebleMix > 1e-4) {
                double trL = l, trR = r;
                trebleShelf_.process(trL, trR);
                l = l + (trL - l) * trebleMix;
                r = r + (trR - r) * trebleMix;
            }

            // 9. Harmonic Exciter (High-frequency harmonic generator)
            if (exciterMix > 1e-4 && vExciter > 1e-4) {
                double exL = l, exR = r;
                exciterHPF_.process(exL, exR);
                double satL = std::tanh(exL * 2.8 + 0.42 * exL * exL);
                double satR = std::tanh(exR * 2.8 + 0.42 * exR * exR);
                exciterPostHPF_.process(satL, satR);
                double blend = vExciter * 0.28 * exciterMix;
                l += satL * blend;
                r += satR * blend;
            }

            // 10. Stereo Width (Bass-mono-safe Mid/Side expansion)
            double effectiveWidth = widthMix * vStereoWidth + spatialMix * 0.28 * (1.0 - widthMix * 0.5);
            if (effectiveWidth > 1e-4) {
                double lowL = l, lowR = r;
                widthLowLPF_.process(lowL, lowR);
                double hiL = l - lowL;
                double hiR = r - lowR;

                double mid = 0.5 * (hiL + hiR);
                double side = 0.5 * (hiL - hiR);
                double sideGain = 1.0 + effectiveWidth * 1.12;
                double midGain = 1.0 - effectiveWidth * 0.10;

                l = lowL + (mid * midGain + side * sideGain);
                r = lowR + (mid * midGain - side * sideGain);
            }

            // 11. Spatial Depth & Spatial Audio (Early-reflection diffuser stage)
            double effectiveDepth = std::max(depthMix * vSpatialDepth, spatialMix * 0.48);
            {
                spatialBufL_[spatialWriteIdx_] = static_cast<float>(l);
                spatialBufR_[spatialWriteIdx_] = static_cast<float>(r);

                if (effectiveDepth > 1e-4) {
                    const size_t sz = spatialBufL_.size();
                    auto readTap = [&](const std::vector<float>& buf, size_t delay) -> double {
                        size_t idx = (spatialWriteIdx_ + sz - delay) % sz;
                        return static_cast<double>(buf[idx]);
                    };

                    double erL = 0.40 * readTap(spatialBufR_, tapDelay1_)
                               + 0.30 * readTap(spatialBufL_, tapDelay2_)
                               - 0.22 * readTap(spatialBufR_, tapDelay3_)
                               + 0.16 * readTap(spatialBufL_, tapDelay4_);

                    double erR = 0.40 * readTap(spatialBufL_, tapDelay1_ + 7)
                               + 0.30 * readTap(spatialBufR_, tapDelay2_ + 11)
                               - 0.22 * readTap(spatialBufL_, tapDelay3_ + 13)
                               + 0.16 * readTap(spatialBufR_, tapDelay4_ + 17);

                    spatialAirLPF_.process(erL, erR);
                    float diffL = apL2_.process(apL1_.process(static_cast<float>(erL)));
                    float diffR = apR2_.process(apR1_.process(static_cast<float>(erR)));

                    double wet = effectiveDepth * 0.32;
                    l = l * (1.0 - wet * 0.15) + static_cast<double>(diffL) * wet;
                    r = r * (1.0 - wet * 0.15) + static_cast<double>(diffR) * wet;
                }

                if (++spatialWriteIdx_ >= spatialBufL_.size()) spatialWriteIdx_ = 0;
            }

            // Apply master output trim
            l *= outGain;
            r *= outGain;

            // 12. Lookahead True-Peak Limiter + Latency-Compensated Master Bypass Crossfade
            const size_t limBufSize = limiterBufL_.size();
            size_t readIdx = (limiterWriteIdx_ + limBufSize - limiterLookaheadSamples_) % limBufSize;

            limiterBufL_[limiterWriteIdx_] = static_cast<float>(l);
            limiterBufR_[limiterWriteIdx_] = static_cast<float>(r);
            dryDelayL_[limiterWriteIdx_] = rawL;
            dryDelayR_[limiterWriteIdx_] = rawR;

            float delayedWetL = limiterBufL_[readIdx];
            float delayedWetR = limiterBufR_[readIdx];
            float delayedDryL = dryDelayL_[readIdx];
            float delayedDryR = dryDelayR_[readIdx];

            if (++limiterWriteIdx_ >= limBufSize) limiterWriteIdx_ = 0;

            bool limitOn = (limiterMix > 1e-4) || (params_.clipProtection != 0);
            if (limitOn) {
                double ceiling = (limiterMix > 1e-4) ? (0.96 - 0.14 * vLimInt * limiterMix) : 0.975;
                double peakAhead = std::max(std::fabs(l), std::fabs(r));
                double peakNow = std::max(std::fabs(static_cast<double>(delayedWetL)), std::fabs(static_cast<double>(delayedWetR)));
                double peak = std::max(peakAhead, peakNow);

                double desiredGain = (peak > ceiling) ? (ceiling / peak) : 1.0;
                if (desiredGain < limiterGainSmooth_) {
                    limiterGainSmooth_ = desiredGain;
                } else {
                    limiterGainSmooth_ += (desiredGain - limiterGainSmooth_) * limiterRelCoeff_;
                }

                if (limiterGainSmooth_ < 0.995) {
                    float limGR = -20.0f * std::log10(std::max(1e-4f, static_cast<float>(limiterGainSmooth_)));
                    if (limGR > maxLimGR) maxLimGR = limGR;
                }

                delayedWetL *= static_cast<float>(limiterGainSmooth_);
                delayedWetR *= static_cast<float>(limiterGainSmooth_);

                // Final safety soft-ceiling guard
                if (std::fabs(delayedWetL) > 0.99f) {
                    delayedWetL = 0.99f * std::tanh(delayedWetL / 0.99f);
                    clipTriggered = 1;
                }
                if (std::fabs(delayedWetR) > 0.99f) {
                    delayedWetR = 0.99f * std::tanh(delayedWetR / 0.99f);
                    clipTriggered = 1;
                }
            } else {
                limiterGainSmooth_ += (1.0 - limiterGainSmooth_) * limiterRelCoeff_;
            }

            // Smooth click-free crossfade between latency-aligned dry and processed signal
            float finalL = sanitize(delayedDryL + static_cast<float>(masterMix) * (delayedWetL - delayedDryL));
            float finalR = sanitize(delayedDryR + static_cast<float>(masterMix) * (delayedWetR - delayedDryR));

            // Hard absolute protection against > 1.0f digital full scale
            if (finalL > 0.999f) { finalL = 0.999f; clipTriggered = 1; }
            else if (finalL < -0.999f) { finalL = -0.999f; clipTriggered = 1; }
            if (finalR > 0.999f) { finalR = 0.999f; clipTriggered = 1; }
            else if (finalR < -0.999f) { finalR = -0.999f; clipTriggered = 1; }

            outL[i] = finalL;
            dstR[i] = finalR;

            blockOutSqL += finalL * finalL;
            blockOutSqR += finalR * finalR;
            float aL = std::fabs(finalL);
            float aR = std::fabs(finalR);
            if (aL > blockPeakL) blockPeakL = aL;
            if (aR > blockPeakR) blockPeakR = aR;

            float monoOut = 0.5f * (finalL + finalR);
            float bassWaveSample = static_cast<float>(bassWaveLPF_.processMono(static_cast<double>(monoOut)));
            ringMono_[ringPos & kRingMask] = monoOut;
            ringBass_[ringPos & kRingMask] = bassWaveSample;
            ++ringPos;
        }

        ringWritePos_.store(ringPos, std::memory_order_release);

        float invN = 1.0f / static_cast<float>(frameCount);
        float inRmsL = std::sqrt(blockInSqL * invN);
        float inRmsR = std::sqrt(blockInSqR * invN);
        float outRmsL = std::sqrt(blockOutSqL * invN);
        float outRmsR = std::sqrt(blockOutSqR * invN);

        auto smoothAtomic = [](std::atomic<float>& slot, float val, float atk, float rel) {
            float prev = slot.load(std::memory_order_relaxed);
            float c = val > prev ? atk : rel;
            slot.store(prev + (val - prev) * c, std::memory_order_relaxed);
        };

        smoothAtomic(telInRmsL_, inRmsL, 0.45f, 0.18f);
        smoothAtomic(telInRmsR_, inRmsR, 0.45f, 0.18f);
        smoothAtomic(telOutRmsL_, outRmsL, 0.45f, 0.18f);
        smoothAtomic(telOutRmsR_, outRmsR, 0.45f, 0.18f);
        smoothAtomic(telOutPeakL_, blockPeakL, 0.85f, 0.15f);
        smoothAtomic(telOutPeakR_, blockPeakR, 0.85f, 0.15f);
        smoothAtomic(telCompGR_, maxCompGR, 0.6f, 0.18f);
        smoothAtomic(telLimGR_, maxLimGR, 0.85f, 0.14f);
        telLimActive_.store(maxLimGR > 0.25f ? 1 : 0, std::memory_order_relaxed);
        if (clipTriggered) {
            telClipHold_.store(18, std::memory_order_relaxed);
        } else {
            int hold = telClipHold_.load(std::memory_order_relaxed);
            if (hold > 0) telClipHold_.store(hold - 1, std::memory_order_relaxed);
        }
    }

    void processInterleaved(const float* inBuf, float* outBuf, uint32_t frameCount) {
        if (frameCount == 0 || !inBuf || !outBuf) return;
        constexpr uint32_t kChunk = 512;
        float tmpInL[kChunk], tmpInR[kChunk], tmpOutL[kChunk], tmpOutR[kChunk];
        uint32_t offset = 0;
        while (offset < frameCount) {
            uint32_t n = std::min(kChunk, frameCount - offset);
            for (uint32_t i = 0; i < n; ++i) {
                tmpInL[i] = inBuf[(offset + i) * 2];
                tmpInR[i] = inBuf[(offset + i) * 2 + 1];
            }
            processPlanar(tmpInL, tmpInR, tmpOutL, tmpOutR, n);
            for (uint32_t i = 0; i < n; ++i) {
                outBuf[(offset + i) * 2] = tmpOutL[i];
                outBuf[(offset + i) * 2 + 1] = tmpOutR[i];
            }
            offset += n;
        }
    }

    void getTelemetry(SonoraDSPTelemetry* out) {
        if (!out) return;
        std::memset(out, 0, sizeof(SonoraDSPTelemetry));

        out->inputRmsL = telInRmsL_.load(std::memory_order_relaxed);
        out->inputRmsR = telInRmsR_.load(std::memory_order_relaxed);
        out->outputRmsL = telOutRmsL_.load(std::memory_order_relaxed);
        out->outputRmsR = telOutRmsR_.load(std::memory_order_relaxed);
        out->outputPeakL = telOutPeakL_.load(std::memory_order_relaxed);
        out->outputPeakR = telOutPeakR_.load(std::memory_order_relaxed);
        out->compressorGainReductionDB = telCompGR_.load(std::memory_order_relaxed);
        out->limiterGainReductionDB = telLimGR_.load(std::memory_order_relaxed);
        out->loudnessCompensationDB = telLoudnessDB_.load(std::memory_order_relaxed);
        out->limiterActive = telLimActive_.load(std::memory_order_relaxed);
        out->clipPrevented = telClipHold_.load(std::memory_order_relaxed) > 0 ? 1 : 0;

        uint32_t writePos = ringWritePos_.load(std::memory_order_acquire);
        uint32_t start = writePos - static_cast<uint32_t>(kFFTSize);

        float maxAbs = 0.0f;
        for (int i = 0; i < kFFTSize; ++i) {
            float s = ringMono_[(start + static_cast<uint32_t>(i)) & kRingMask];
            if (std::fabs(s) > maxAbs) maxAbs = std::fabs(s);
            fftTime_[i] = s * hannWindow_[i];
        }

        // Sub-bass oscilloscope waveform (64 evenly decimated points over ~35 ms window)
        uint32_t bassSpan = static_cast<uint32_t>(std::max(128.0, sampleRate_ * 0.038));
        uint32_t bassStart = writePos - bassSpan;
        for (int i = 0; i < SONORA_BASS_WAVE_POINTS; ++i) {
            uint32_t idx = bassStart + (bassSpan * static_cast<uint32_t>(i)) / SONORA_BASS_WAVE_POINTS;
            out->bassWave[i] = clampf(ringBass_[idx & kRingMask] * 1.35f, -1.0f, 1.0f);
        }

        if (maxAbs < 1e-6f || !fftSetup_) {
            for (int b = 0; b < SONORA_SPECTRUM_BINS; ++b) {
                smoothedSpectrum_[b] *= 0.84f;
                out->spectrum[b] = smoothedSpectrum_[b];
            }
            smoothedLow_ *= 0.84f;
            smoothedMid_ *= 0.84f;
            smoothedHigh_ *= 0.84f;
            smoothedBassPulse_ *= 0.82f;
            out->lowEnergy = smoothedLow_;
            out->midEnergy = smoothedMid_;
            out->highEnergy = smoothedHigh_;
            out->bassPulse = smoothedBassPulse_;
            return;
        }

        DSPSplitComplex split { fftReal_.data(), fftImag_.data() };
        vDSP_ctoz(reinterpret_cast<const DSPComplex*>(fftTime_.data()), 2, &split, 1, kFFTSize / 2);
        vDSP_fft_zrip(fftSetup_, &split, 1, kFFTLog2N, FFT_FORWARD);

        vDSP_zvmags(&split, 1, fftMag_.data(), 1, kFFTSize / 2);
        float scale = 1.0f / static_cast<float>(kFFTSize * kFFTSize);
        vDSP_vsmul(fftMag_.data(), 1, &scale, fftMag_.data(), 1, kFFTSize / 2);

        const double minFreq = 24.0;
        const double maxFreq = std::min(19500.0, sampleRate_ * 0.46);
        const double binHz = sampleRate_ / static_cast<double>(kFFTSize);

        float lowSum = 0.0f, midSum = 0.0f, highSum = 0.0f;
        int lowCnt = 0, midCnt = 0, highCnt = 0;
        float subPeak = 0.0f;

        for (int b = 0; b < SONORA_SPECTRUM_BINS; ++b) {
            double t0 = static_cast<double>(b) / static_cast<double>(SONORA_SPECTRUM_BINS);
            double t1 = static_cast<double>(b + 1) / static_cast<double>(SONORA_SPECTRUM_BINS);
            double f0 = minFreq * std::pow(maxFreq / minFreq, t0);
            double f1 = minFreq * std::pow(maxFreq / minFreq, t1);
            double fCenter = std::sqrt(f0 * f1);

            int k0 = std::max(1, static_cast<int>(std::floor(f0 / binHz)));
            int k1 = std::min((kFFTSize / 2) - 1, std::max(k0, static_cast<int>(std::ceil(f1 / binHz))));

            float peakPower = 0.0f;
            for (int k = k0; k <= k1; ++k) {
                if (fftMag_[k] > peakPower) peakPower = fftMag_[k];
            }

            // Slight perceptual tilt (+3 dB/octave above 500 Hz) so full spectrum looks balanced and musical
            float db = 10.0f * std::log10(std::max(1e-12f, peakPower));
            float tilt = static_cast<float>(std::log2(std::max(1.0, fCenter / 300.0))) * 2.2f;
            float norm = clampf((db + 74.0f + tilt) / 68.0f, 0.0f, 1.0f);
            norm = std::pow(norm, 1.12f);

            float prev = smoothedSpectrum_[b];
            float coeff = (norm > prev) ? 0.58f : 0.20f;
            float sm = prev + (norm - prev) * coeff;
            smoothedSpectrum_[b] = sm;
            out->spectrum[b] = sm;

            if (fCenter < 240.0) {
                lowSum += sm;
                ++lowCnt;
                if (fCenter < 130.0 && sm > subPeak) subPeak = sm;
            } else if (fCenter < 3600.0) {
                midSum += sm;
                ++midCnt;
            } else {
                highSum += sm;
                ++highCnt;
            }
        }

        float lowE = lowCnt > 0 ? (lowSum / static_cast<float>(lowCnt)) : 0.0f;
        float midE = midCnt > 0 ? (midSum / static_cast<float>(midCnt)) : 0.0f;
        float highE = highCnt > 0 ? (highSum / static_cast<float>(highCnt)) : 0.0f;

        smoothedLow_ += (lowE - smoothedLow_) * (lowE > smoothedLow_ ? 0.55f : 0.22f);
        smoothedMid_ += (midE - smoothedMid_) * (midE > smoothedMid_ ? 0.50f : 0.22f);
        smoothedHigh_ += (highE - smoothedHigh_) * (highE > smoothedHigh_ ? 0.50f : 0.22f);
        smoothedBassPulse_ += (subPeak - smoothedBassPulse_) * (subPeak > smoothedBassPulse_ ? 0.72f : 0.16f);

        out->lowEnergy = smoothedLow_;
        out->midEnergy = smoothedMid_;
        out->highEnergy = smoothedHigh_;
        out->bassPulse = smoothedBassPulse_;
    }

private:
    void pullLatestParams() {
        uint32_t ver = paramVersion_.load(std::memory_order_acquire);
        if (ver == appliedVersion_) return;
        uint32_t slot = activeSlot_.load(std::memory_order_acquire);
        params_ = paramSlots_[slot];
        appliedVersion_ = ver;

        masterMix_.target = params_.masterEnabled ? 1.0 : 0.0;
        outputGainLin_.target = dbToLinear(static_cast<double>(params_.outputGainDB));

        bassMix_.target = params_.bassEnabled ? 1.0 : 0.0;
        bassBoost_.target = params_.bassBoost;
        deepBass_.target = params_.deepBass;
        subBass_.target = params_.subBass;
        bassPunch_.target = params_.bassPunch;
        bassWarmth_.target = params_.bassWarmth;

        eqMix_.target = params_.eqEnabled ? 1.0 : 0.0;
        for (int i = 0; i < SONORA_EQ_BAND_COUNT; ++i) {
            eqBandSmooth_[i].target = params_.eqBands[i];
        }

        loudnessMix_.target = params_.loudnessEnabled ? 1.0 : 0.0;
        loudnessIntensity_.target = params_.loudnessIntensity;

        levelingMix_.target = params_.levelingEnabled ? 1.0 : 0.0;
        levelingIntensity_.target = params_.levelingIntensity;

        spatialMix_.target = params_.spatialAudioEnabled ? 1.0 : 0.0;
        widthMix_.target = params_.stereoWidthEnabled ? 1.0 : 0.0;
        stereoWidth_.target = params_.stereoWidth;
        depthMix_.target = params_.spatialDepthEnabled ? 1.0 : 0.0;
        spatialDepth_.target = params_.spatialDepth;

        clarityMix_.target = params_.clarityEnabled ? 1.0 : 0.0;
        clarity_.target = params_.clarity;
        trebleMix_.target = params_.trebleBoostEnabled ? 1.0 : 0.0;
        trebleBoost_.target = params_.trebleBoost;
        warmthMix_.target = params_.warmthEnabled ? 1.0 : 0.0;
        warmth_.target = params_.warmth;
        exciterMix_.target = params_.exciterEnabled ? 1.0 : 0.0;
        exciter_.target = params_.exciter;
        limiterMix_.target = params_.limiterEnabled ? 1.0 : 0.0;
        limiterIntensity_.target = params_.limiterIntensity;
    }

    void snapSmoothersToParams() {
        appliedVersion_ = UINT32_MAX;
        pullLatestParams();
        masterMix_.snap(masterMix_.target);
        outputGainLin_.snap(outputGainLin_.target);
        bassMix_.snap(bassMix_.target);
        bassBoost_.snap(bassBoost_.target);
        deepBass_.snap(deepBass_.target);
        subBass_.snap(subBass_.target);
        bassPunch_.snap(bassPunch_.target);
        bassWarmth_.snap(bassWarmth_.target);
        eqMix_.snap(eqMix_.target);
        for (auto& b : eqBandSmooth_) b.snap(b.target);
        loudnessMix_.snap(loudnessMix_.target);
        loudnessIntensity_.snap(loudnessIntensity_.target);
        levelingMix_.snap(levelingMix_.target);
        levelingIntensity_.snap(levelingIntensity_.target);
        spatialMix_.snap(spatialMix_.target);
        widthMix_.snap(widthMix_.target);
        stereoWidth_.snap(stereoWidth_.target);
        depthMix_.snap(depthMix_.target);
        spatialDepth_.snap(spatialDepth_.target);
        clarityMix_.snap(clarityMix_.target);
        clarity_.snap(clarity_.target);
        trebleMix_.snap(trebleMix_.target);
        trebleBoost_.snap(trebleBoost_.target);
        warmthMix_.snap(warmthMix_.target);
        warmth_.snap(warmth_.target);
        exciterMix_.snap(exciterMix_.target);
        exciter_.snap(exciter_.target);
        limiterMix_.snap(limiterMix_.target);
        limiterIntensity_.snap(limiterIntensity_.target);
        rebuildDynamicFilters();
    }

    void rebuildDynamicFilters() {
        // Bass filters
        subShelf_.c = BiquadCoeffs::peaking(sampleRate_, 38.0, 0.95, subBass_.current * 8.5);
        deepBassBell_.c = BiquadCoeffs::peaking(sampleRate_, 58.0, 0.85, deepBass_.current * 9.5);
        bassBoostShelf_.c = BiquadCoeffs::lowShelf(sampleRate_, 96.0, 0.72, bassBoost_.current * 9.0);
        punchPresence_.c = BiquadCoeffs::peaking(sampleRate_, 115.0, 1.35, bassPunch_.current * 3.8);

        // 10-band EQ
        for (int i = 0; i < SONORA_EQ_BAND_COUNT; ++i) {
            double q = (i == 0 || i == SONORA_EQ_BAND_COUNT - 1) ? 1.18 : 1.414;
            eqFilters_[i].c = BiquadCoeffs::peaking(sampleRate_, kEQFrequencies[i], q, eqBandSmooth_[i].current);
        }

        // Dynamic ISO-226 Loudness Compensation based on live input RMS level
        double rmsDB = 10.0 * std::log10(std::max(1e-8, loudnessRmsPower_));
        double dynFactor = clampd((-6.0 - rmsDB) / 34.0, 0.22, 1.0);
        double loudLowDB = loudnessIntensity_.current * dynFactor * 10.0;
        double loudHighDB = loudnessIntensity_.current * dynFactor * 5.2;
        double loudMidDB = -loudnessIntensity_.current * dynFactor * 1.4;

        loudLowShelf_.c = BiquadCoeffs::lowShelf(sampleRate_, 88.0, 0.65, loudLowDB);
        loudHighShelf_.c = BiquadCoeffs::highShelf(sampleRate_, 9200.0, 0.65, loudHighDB);
        loudMidScoop_.c = BiquadCoeffs::peaking(sampleRate_, 1650.0, 0.9, loudMidDB);
        telLoudnessDB_.store(static_cast<float>(loudLowDB * loudnessMix_.current), std::memory_order_relaxed);

        // Effects filters
        clarityBell_.c = BiquadCoeffs::peaking(sampleRate_, 2900.0, 1.05, clarity_.current * 5.8);
        clarityMud_.c = BiquadCoeffs::peaking(sampleRate_, 330.0, 1.0, -clarity_.current * 2.8);
        trebleShelf_.c = BiquadCoeffs::highShelf(sampleRate_, 9500.0, 0.72, trebleBoost_.current * 8.2);
        warmthBody_.c = BiquadCoeffs::peaking(sampleRate_, 210.0, 0.85, warmth_.current * 3.6);
        warmthSilk_.c = BiquadCoeffs::highShelf(sampleRate_, 12500.0, 0.7, -warmth_.current * 1.8);
    }

    double sampleRate_ = 48000.0;
    uint32_t controlCounter_ = 0;

    SonoraDSPParams paramSlots_[2];
    std::atomic<uint32_t> activeSlot_{0};
    std::atomic<uint32_t> paramVersion_{0};
    uint32_t appliedVersion_ = 0;
    SonoraDSPParams params_;

    SmoothValue masterMix_, outputGainLin_;
    SmoothValue bassMix_, bassBoost_, deepBass_, subBass_, bassPunch_, bassWarmth_;
    SmoothValue eqMix_;
    std::array<SmoothValue, SONORA_EQ_BAND_COUNT> eqBandSmooth_;
    SmoothValue loudnessMix_, loudnessIntensity_;
    SmoothValue levelingMix_, levelingIntensity_;
    SmoothValue spatialMix_, widthMix_, stereoWidth_, depthMix_, spatialDepth_;
    SmoothValue clarityMix_, clarity_;
    SmoothValue trebleMix_, trebleBoost_;
    SmoothValue warmthMix_, warmth_;
    SmoothValue exciterMix_, exciter_;
    SmoothValue limiterMix_, limiterIntensity_;

    StereoBiquad dcBlock_;
    StereoBiquad subOscBand_, subOscLPF_, subProtectHPF_;
    StereoBiquad subShelf_, deepBassBell_, bassBoostShelf_;
    StereoBiquad harmLPF_, harmBandHPF_, harmBandLPF_;
    StereoBiquad punchBand_, punchPresence_;
    StereoBiquad warmBassLPF_, warmBassDC_;
    std::array<StereoBiquad, SONORA_EQ_BAND_COUNT> eqFilters_;
    StereoBiquad loudLowShelf_, loudHighShelf_, loudMidScoop_;
    StereoBiquad widthLowLPF_;
    StereoBiquad clarityBell_, clarityMud_;
    StereoBiquad trebleShelf_;
    StereoBiquad warmthBody_, warmthSilk_;
    StereoBiquad exciterHPF_, exciterPostHPF_;
    StereoBiquad spatialAirLPF_;
    StereoBiquad bassWaveLPF_;

    double subFlipSign_ = 1.0;
    double subPrevSample_ = 0.0;
    double subEnv_ = 0.0;

    double punchFastAttack_ = 0.01, punchFastRelease_ = 0.001;
    double punchSlowAttack_ = 0.001, punchSlowRelease_ = 0.0002;
    double punchEnvFast_ = 0.0, punchEnvSlow_ = 0.0;

    double loudnessEnvCoeff_ = 0.0001;
    double loudnessRmsPower_ = 0.01;

    double compEnv_ = 0.0;
    double compGainSmooth_ = 1.0;

    std::vector<float> spatialBufL_, spatialBufR_;
    size_t spatialWriteIdx_ = 0;
    size_t tapDelay1_ = 350, tapDelay2_ = 650, tapDelay3_ = 1000, tapDelay4_ = 1500;
    SchroederAllPass apL1_, apR1_, apL2_, apR2_;

    size_t limiterLookaheadSamples_ = 120;
    std::vector<float> limiterBufL_, limiterBufR_;
    std::vector<float> dryDelayL_, dryDelayR_;
    size_t limiterWriteIdx_ = 0;
    double limiterGainSmooth_ = 1.0;
    double limiterRelCoeff_ = 0.0005;
    double meterDecayCoeff_ = 0.001;

    std::array<float, kRingSize> ringMono_{};
    std::array<float, kRingSize> ringBass_{};
    std::atomic<uint32_t> ringWritePos_{0};

    std::atomic<float> telInRmsL_{0.0f}, telInRmsR_{0.0f};
    std::atomic<float> telOutRmsL_{0.0f}, telOutRmsR_{0.0f};
    std::atomic<float> telOutPeakL_{0.0f}, telOutPeakR_{0.0f};
    std::atomic<float> telCompGR_{0.0f}, telLimGR_{0.0f}, telLoudnessDB_{0.0f};
    std::atomic<int32_t> telLimActive_{0}, telClipHold_{0};

    FFTSetup fftSetup_ = nullptr;
    std::vector<float> hannWindow_;
    std::vector<float> fftReal_, fftImag_, fftTime_, fftMag_;
    std::array<float, SONORA_SPECTRUM_BINS> smoothedSpectrum_{};
    float smoothedLow_ = 0.0f, smoothedMid_ = 0.0f, smoothedHigh_ = 0.0f, smoothedBassPulse_ = 0.0f;
};

// Built-in Multi-Track Studio Synth Generator for Instant Driverless Auditioning
class SonoraAcousticSynth {
public:
    explicit SonoraAcousticSynth(double sr) : sampleRate_(sr > 8000.0 ? sr : 48000.0) {
        reset();
    }

    void setSampleRate(double sr) {
        sampleRate_ = clampd(sr, 22050.0, 192000.0);
    }

    void setPreset(int32_t preset) {
        preset_.store(std::max(0, std::min(4, preset)), std::memory_order_relaxed);
    }

    void setGain(float gain) {
        gain_.store(clampf(gain, 0.0f, 1.5f), std::memory_order_relaxed);
    }

    void reset() {
        sampleCounter_ = 0;
        subPhase_ = 0.0;
        kickPhase_ = 0.0;
        chordPhase1_ = chordPhase2_ = chordPhase3_ = chordPhase4_ = 0.0;
        leadPhase_ = 0.0;
        sweepPhase_ = 0.0;
        rngState_ = 0x9E3779B9u;
        pink0_ = pink1_ = pink2_ = pink3_ = pink4_ = pink5_ = pink6_ = 0.0;
        hiHatLP_ = 0.0;
    }

    void render(float* outL, float* outR, uint32_t frameCount) {
        if (!outL || !outR || frameCount == 0) return;
        const int preset = preset_.load(std::memory_order_relaxed);
        const float masterGain = gain_.load(std::memory_order_relaxed);
        const double dt = 1.0 / sampleRate_;

        for (uint32_t i = 0; i < frameCount; ++i) {
            double t = static_cast<double>(sampleCounter_) * dt;
            double l = 0.0, r = 0.0;

            if (preset == 0) {
                // 0: Deep Electronic Bass Groove (122 BPM) - rich sub, punchy kick, stereo pad, crisp hats
                const double bpm = 122.0;
                const double beatDur = 60.0 / bpm;
                const double beatPos = std::fmod(t, beatDur) / beatDur;
                const int barStep = static_cast<int>(std::floor(t / (beatDur * 0.5))) % 16;

                // Punchy 808/909 Kick on every beat
                double kickEnv = std::exp(-beatPos * 7.8);
                double kickFreq = 44.0 + 118.0 * std::exp(-beatPos * 26.0);
                kickPhase_ += kTwoPi * kickFreq * dt;
                double kick = std::sin(kickPhase_) * kickEnv * 0.44;
                if (beatPos < 0.015) kick += std::sin(beatPos * 1200.0) * (1.0 - beatPos / 0.015) * 0.14;

                // Rolling Sub Bassline (F1 -> Ab1 -> Bb1 -> C2)
                static constexpr double kBassNotes[4] = {43.65, 51.91, 58.27, 49.00};
                int chordIdx = (barStep / 4) % 4;
                double subFreq = kBassNotes[chordIdx];
                double subGate = (beatPos > 0.12) ? std::exp(-(beatPos - 0.12) * 2.2) : 0.15;
                subPhase_ += kTwoPi * subFreq * dt;
                double sub = (std::sin(subPhase_) * 0.72 + std::sin(subPhase_ * 2.0) * 0.22 + std::sin(subPhase_ * 3.0) * 0.06) * subGate * 0.30;

                // Warm Stereo Lush Chords (minor 9th voicing)
                static constexpr double kChords[4][4] = {
                    {174.61, 207.65, 261.63, 329.63},
                    {207.65, 246.94, 311.13, 392.00},
                    {233.08, 277.18, 349.23, 440.00},
                    {196.00, 233.08, 293.66, 369.99}
                };
                double padEnv = 0.65 + 0.35 * std::sin(kTwoPi * t * 0.45);
                chordPhase1_ += kTwoPi * kChords[chordIdx][0] * dt;
                chordPhase2_ += kTwoPi * kChords[chordIdx][1] * dt;
                chordPhase3_ += kTwoPi * kChords[chordIdx][2] * dt;
                chordPhase4_ += kTwoPi * kChords[chordIdx][3] * dt;

                double padL = (std::sin(chordPhase1_) + 0.6 * std::sin(chordPhase2_ + 0.4) + 0.45 * std::sin(chordPhase3_ * 2.0)) * 0.068 * padEnv;
                double padR = (std::sin(chordPhase1_ + 0.5) + 0.6 * std::sin(chordPhase4_) + 0.45 * std::sin(chordPhase2_ * 2.0 + 0.8)) * 0.068 * padEnv;

                // Crisp Off-Beat Hi-Hat & Air Shimmer
                double eighthPos = std::fmod(t + beatDur * 0.5, beatDur) / beatDur;
                double hatEnv = std::exp(-eighthPos * 28.0);
                double n = nextNoise();
                double hpNoise = n - hiHatLP_;
                hiHatLP_ += (n - hiHatLP_) * 0.32;
                double hat = hpNoise * hatEnv * 0.14;

                l = kick + sub + padL + hat * 0.85;
                r = kick + sub + padR + hat * 1.05;
            } else if (preset == 1) {
                // 1: Warm Vocal & Acoustic Reference (focus on midrange clarity + gentle warmth + airy pluck)
                const double barT = std::fmod(t, 8.0);
                int idx = static_cast<int>(barT / 2.0) % 4;
                static constexpr double kRoot[4] = {130.81, 110.0, 87.31, 98.0};
                static constexpr double kMel[8] = {523.25, 587.33, 659.25, 783.99, 659.25, 587.33, 523.25, 493.88};
                int melIdx = static_cast<int>(std::fmod(t * 2.0, 8.0));
                double melBeat = std::fmod(t * 2.0, 1.0);
                double melEnv = std::sin(std::min(1.0, melBeat * 8.0) * kPi * 0.5) * std::exp(-melBeat * 2.4);

                double vibrato = 1.0 + 0.005 * std::sin(kTwoPi * 5.2 * t);
                leadPhase_ += kTwoPi * kMel[melIdx] * vibrato * dt;
                // Formant-like vocal timbre (fundamental + 2nd + 3rd + 4th harmonic shaped like vowel "Ah")
                double vocal = (std::sin(leadPhase_) * 0.55
                              + std::sin(leadPhase_ * 2.0) * 0.38
                              + std::sin(leadPhase_ * 3.0) * 0.20
                              + std::sin(leadPhase_ * 5.0) * 0.07) * melEnv * 0.24;

                subPhase_ += kTwoPi * kRoot[idx] * dt;
                double warmBass = (std::sin(subPhase_) * 0.75 + std::sin(subPhase_ * 2.0) * 0.25) * 0.22;

                chordPhase1_ += kTwoPi * (kRoot[idx] * 2.0) * dt;
                chordPhase2_ += kTwoPi * (kRoot[idx] * 2.5) * dt;
                chordPhase3_ += kTwoPi * (kRoot[idx] * 3.0) * dt;
                double pluckEnv = std::exp(-std::fmod(t * 4.0, 1.0) * 5.5);
                double gtrL = (std::sin(chordPhase1_) + 0.5 * std::sin(chordPhase2_)) * pluckEnv * 0.14;
                double gtrR = (std::sin(chordPhase2_) + 0.5 * std::sin(chordPhase3_)) * pluckEnv * 0.14;

                l = vocal + warmBass + gtrL;
                r = vocal + warmBass + gtrR;
            } else if (preset == 2) {
                // 2: Cinema Wide Atmos & Deep Sub Swell
                double swell = 0.45 + 0.55 * (0.5 - 0.5 * std::cos(kTwoPi * t / 6.0));
                subPhase_ += kTwoPi * (36.71 + 4.0 * std::sin(kTwoPi * t / 12.0)) * dt;
                double subRumble = (std::sin(subPhase_) * 0.78 + std::sin(subPhase_ * 1.5) * 0.18) * swell * 0.38;

                chordPhase1_ += kTwoPi * 146.83 * dt;
                chordPhase2_ += kTwoPi * 220.00 * dt;
                chordPhase3_ += kTwoPi * 261.63 * dt;
                chordPhase4_ += kTwoPi * 329.63 * dt;

                double strL = (std::sin(chordPhase1_) + 0.65 * std::sin(chordPhase2_ + 0.3) + 0.45 * std::sin(chordPhase3_ * 2.0)) * swell * 0.11;
                double strR = (std::sin(chordPhase1_ + 0.9) + 0.65 * std::sin(chordPhase4_) + 0.45 * std::sin(chordPhase2_ * 2.0 + 1.2)) * swell * 0.11;

                // Deep cinematic taiko hit every 3 seconds
                double hitT = std::fmod(t, 3.0);
                double hitEnv = std::exp(-hitT * 3.8);
                kickPhase_ += kTwoPi * (48.0 + 70.0 * std::exp(-hitT * 14.0)) * dt;
                double taiko = std::sin(kickPhase_) * hitEnv * 0.34;

                l = subRumble + strL + taiko;
                r = subRumble + strR + taiko * 0.96;
            } else if (preset == 3) {
                // 3: Sub-Bass & Bass Sweep Test (28 Hz -> 160 Hz log sweep with gentle rhythmic pulse)
                double sweepPos = std::fmod(t, 6.0) / 6.0;
                double freq = 28.0 * std::pow(160.0 / 28.0, sweepPos);
                sweepPhase_ += kTwoPi * freq * dt;
                double pulse = 0.72 + 0.28 * std::sin(kTwoPi * t * 2.0);
                double tone = (std::sin(sweepPhase_) * 0.85 + std::sin(sweepPhase_ * 2.0) * 0.12) * pulse * 0.42;
                l = tone;
                r = tone;
            } else {
                // 4: Calibrated Stereo Pink Noise (Paul Kellet filter)
                auto nextPink = [&]() -> double {
                    double w = nextNoise() * 0.16;
                    pink0_ = 0.99886 * pink0_ + w * 0.0555179;
                    pink1_ = 0.99332 * pink1_ + w * 0.0750759;
                    pink2_ = 0.96900 * pink2_ + w * 0.1538520;
                    pink3_ = 0.86650 * pink3_ + w * 0.3104856;
                    pink4_ = 0.55000 * pink4_ + w * 0.5329522;
                    pink5_ = -0.7616 * pink5_ - w * 0.0168980;
                    double out = pink0_ + pink1_ + pink2_ + pink3_ + pink4_ + pink5_ + pink6_ + w * 0.5362;
                    pink6_ = w * 0.115926;
                    return out * 0.16;
                };
                l = nextPink();
                r = nextPink();
            }

            outL[i] = static_cast<float>(l) * masterGain;
            outR[i] = static_cast<float>(r) * masterGain;
            ++sampleCounter_;
        }
    }

private:
    inline double nextNoise() {
        rngState_ ^= rngState_ << 13;
        rngState_ ^= rngState_ >> 17;
        rngState_ ^= rngState_ << 5;
        return (static_cast<double>(rngState_) / static_cast<double>(UINT32_MAX)) * 2.0 - 1.0;
    }

    double sampleRate_ = 48000.0;
    std::atomic<int32_t> preset_{0};
    std::atomic<float> gain_{0.75f};
    uint64_t sampleCounter_ = 0;

    double subPhase_ = 0.0;
    double kickPhase_ = 0.0;
    double chordPhase1_ = 0.0, chordPhase2_ = 0.0, chordPhase3_ = 0.0, chordPhase4_ = 0.0;
    double leadPhase_ = 0.0;
    double sweepPhase_ = 0.0;
    uint32_t rngState_ = 0x9E3779B9u;
    double pink0_ = 0, pink1_ = 0, pink2_ = 0, pink3_ = 0, pink4_ = 0, pink5_ = 0, pink6_ = 0;
    double hiHatLP_ = 0.0;
};

} // namespace

extern "C" {

SonoraDSPParams sonora_dsp_default_params(void) {
    SonoraDSPParams p;
    std::memset(&p, 0, sizeof(SonoraDSPParams));
    p.masterEnabled = 1;
    p.outputGainDB = 0.0f;

    p.bassEnabled = 1;
    p.bassBoost = 0.25f;
    p.deepBass = 0.20f;
    p.subBass = 0.15f;
    p.bassPunch = 0.18f;
    p.bassWarmth = 0.15f;

    p.eqEnabled = 1;
    for (int i = 0; i < SONORA_EQ_BAND_COUNT; ++i) p.eqBands[i] = 0.0f;

    p.loudnessEnabled = 0;
    p.loudnessIntensity = 0.45f;

    p.levelingEnabled = 0;
    p.levelingMode = 1;
    p.levelingIntensity = 0.50f;
    p.levelingAttackMs = 12.0f;
    p.levelingReleaseMs = 180.0f;
    p.clipProtection = 1;

    p.spatialAudioEnabled = 0;

    p.stereoWidthEnabled = 0;
    p.stereoWidth = 0.35f;

    p.spatialDepthEnabled = 0;
    p.spatialDepth = 0.30f;

    p.clarityEnabled = 0;
    p.clarity = 0.25f;

    p.trebleBoostEnabled = 0;
    p.trebleBoost = 0.20f;

    p.warmthEnabled = 0;
    p.warmth = 0.20f;

    p.exciterEnabled = 0;
    p.exciter = 0.18f;

    p.limiterEnabled = 1;
    p.limiterIntensity = 0.40f;
    return p;
}

SonoraDSPRef sonora_dsp_create(double sampleRate) {
    return new SonoraDSPProcessor(sampleRate);
}

void sonora_dsp_destroy(SonoraDSPRef ref) {
    delete static_cast<SonoraDSPProcessor*>(ref);
}

void sonora_dsp_set_sample_rate(SonoraDSPRef ref, double sampleRate) {
    if (!ref) return;
    static_cast<SonoraDSPProcessor*>(ref)->configureSampleRate(sampleRate);
}

void sonora_dsp_reset(SonoraDSPRef ref) {
    if (!ref) return;
    static_cast<SonoraDSPProcessor*>(ref)->resetState();
}

void sonora_dsp_set_params(SonoraDSPRef ref, const SonoraDSPParams* params) {
    if (!ref || !params) return;
    static_cast<SonoraDSPProcessor*>(ref)->setParams(*params);
}

void sonora_dsp_process_interleaved(
    SonoraDSPRef ref,
    const float* inInterleaved,
    float* outInterleaved,
    uint32_t frameCount
) {
    if (!ref) return;
    static_cast<SonoraDSPProcessor*>(ref)->processInterleaved(inInterleaved, outInterleaved, frameCount);
}

void sonora_dsp_process_planar(
    SonoraDSPRef ref,
    const float* inL,
    const float* inR,
    float* outL,
    float* outR,
    uint32_t frameCount
) {
    if (!ref) return;
    static_cast<SonoraDSPProcessor*>(ref)->processPlanar(inL, inR, outL, outR, frameCount);
}

void sonora_dsp_get_telemetry(SonoraDSPRef ref, SonoraDSPTelemetry* outTelemetry) {
    if (!ref) return;
    static_cast<SonoraDSPProcessor*>(ref)->getTelemetry(outTelemetry);
}

void sonora_dsp_compute_eq_curve(
    const float eqBands[SONORA_EQ_BAND_COUNT],
    double sampleRate,
    float* outMagnitudesDB,
    uint32_t pointCount
) {
    if (!eqBands || !outMagnitudesDB || pointCount == 0) return;
    double fs = clampd(sampleRate, 22050.0, 192000.0);

    BiquadCoeffs filters[SONORA_EQ_BAND_COUNT];
    for (int i = 0; i < SONORA_EQ_BAND_COUNT; ++i) {
        double q = (i == 0 || i == SONORA_EQ_BAND_COUNT - 1) ? 1.18 : 1.414;
        filters[i] = BiquadCoeffs::peaking(fs, kEQFrequencies[i], q, clampd(eqBands[i], -12.0, 12.0));
    }

    const double minF = 20.0;
    const double maxF = 20000.0;
    for (uint32_t p = 0; p < pointCount; ++p) {
        double t = pointCount > 1 ? static_cast<double>(p) / static_cast<double>(pointCount - 1) : 0.0;
        double freq = minF * std::pow(maxF / minF, t);
        double totalDB = 0.0;
        for (int i = 0; i < SONORA_EQ_BAND_COUNT; ++i) {
            totalDB += filters[i].magnitudeDB(fs, freq);
        }
        outMagnitudesDB[p] = static_cast<float>(clampd(totalDB, -16.0, 16.0));
    }
}

void sonora_dsp_compute_loudness_curve(
    float intensity,
    float dynamicFactor,
    double sampleRate,
    float* outMagnitudesDB,
    uint32_t pointCount
) {
    if (!outMagnitudesDB || pointCount == 0) return;
    double fs = clampd(sampleRate, 22050.0, 192000.0);
    double k = clampd(intensity, 0.0, 1.0) * clampd(dynamicFactor, 0.0, 1.0);

    BiquadCoeffs low = BiquadCoeffs::lowShelf(fs, 88.0, 0.65, k * 10.0);
    BiquadCoeffs high = BiquadCoeffs::highShelf(fs, 9200.0, 0.65, k * 5.2);
    BiquadCoeffs mid = BiquadCoeffs::peaking(fs, 1650.0, 0.9, -k * 1.4);

    const double minF = 20.0;
    const double maxF = 20000.0;
    for (uint32_t p = 0; p < pointCount; ++p) {
        double t = pointCount > 1 ? static_cast<double>(p) / static_cast<double>(pointCount - 1) : 0.0;
        double freq = minF * std::pow(maxF / minF, t);
        double db = low.magnitudeDB(fs, freq) + high.magnitudeDB(fs, freq) + mid.magnitudeDB(fs, freq);
        outMagnitudesDB[p] = static_cast<float>(clampd(db, -6.0, 14.0));
    }
}

SonoraSynthRef sonora_synth_create(double sampleRate) {
    return new SonoraAcousticSynth(sampleRate);
}

void sonora_synth_destroy(SonoraSynthRef ref) {
    delete static_cast<SonoraAcousticSynth*>(ref);
}

void sonora_synth_set_sample_rate(SonoraSynthRef ref, double sampleRate) {
    if (!ref) return;
    static_cast<SonoraAcousticSynth*>(ref)->setSampleRate(sampleRate);
}

void sonora_synth_set_preset(SonoraSynthRef ref, int32_t presetIndex) {
    if (!ref) return;
    static_cast<SonoraAcousticSynth*>(ref)->setPreset(presetIndex);
}

void sonora_synth_set_gain(SonoraSynthRef ref, float gain) {
    if (!ref) return;
    static_cast<SonoraAcousticSynth*>(ref)->setGain(gain);
}

void sonora_synth_reset(SonoraSynthRef ref) {
    if (!ref) return;
    static_cast<SonoraAcousticSynth*>(ref)->reset();
}

void sonora_synth_render(
    SonoraSynthRef ref,
    float* outL,
    float* outR,
    uint32_t frameCount
) {
    if (!ref) return;
    static_cast<SonoraAcousticSynth*>(ref)->render(outL, outR, frameCount);
}

} // extern "C"
