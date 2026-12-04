#ifndef SONORA_DSP_H
#define SONORA_DSP_H

#include <stdint.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

#define SONORA_EQ_BAND_COUNT 10
#define SONORA_SPECTRUM_BINS 64
#define SONORA_BASS_WAVE_POINTS 64

typedef struct SonoraDSPParams {
    int32_t masterEnabled;
    float outputGainDB;

    int32_t bassEnabled;
    float bassBoost;
    float deepBass;
    float subBass;
    float bassPunch;
    float bassWarmth;

    int32_t eqEnabled;
    float eqBands[SONORA_EQ_BAND_COUNT];

    int32_t loudnessEnabled;
    float loudnessIntensity;

    int32_t levelingEnabled;
    int32_t levelingMode;
    float levelingIntensity;
    float levelingAttackMs;
    float levelingReleaseMs;
    int32_t clipProtection;

    int32_t spatialAudioEnabled;

    int32_t stereoWidthEnabled;
    float stereoWidth;

    int32_t spatialDepthEnabled;
    float spatialDepth;

    int32_t clarityEnabled;
    float clarity;

    int32_t trebleBoostEnabled;
    float trebleBoost;

    int32_t warmthEnabled;
    float warmth;

    int32_t exciterEnabled;
    float exciter;

    int32_t limiterEnabled;
    float limiterIntensity;
} SonoraDSPParams;

typedef struct SonoraDSPTelemetry {
    float inputRmsL;
    float inputRmsR;
    float outputRmsL;
    float outputRmsR;
    float outputPeakL;
    float outputPeakR;

    float lowEnergy;
    float midEnergy;
    float highEnergy;
    float bassPulse;

    float compressorGainReductionDB;
    float limiterGainReductionDB;
    float loudnessCompensationDB;
    int32_t limiterActive;
    int32_t clipPrevented;

    float spectrum[SONORA_SPECTRUM_BINS];
    float bassWave[SONORA_BASS_WAVE_POINTS];
} SonoraDSPTelemetry;

typedef void* SonoraDSPRef;
typedef void* SonoraSynthRef;

SonoraDSPParams sonora_dsp_default_params(void);

SonoraDSPRef sonora_dsp_create(double sampleRate);
void sonora_dsp_destroy(SonoraDSPRef ref);
void sonora_dsp_set_sample_rate(SonoraDSPRef ref, double sampleRate);
void sonora_dsp_reset(SonoraDSPRef ref);
void sonora_dsp_set_params(SonoraDSPRef ref, const SonoraDSPParams* params);

void sonora_dsp_process_interleaved(
    SonoraDSPRef ref,
    const float* inInterleaved,
    float* outInterleaved,
    uint32_t frameCount
);

void sonora_dsp_process_planar(
    SonoraDSPRef ref,
    const float* inL,
    const float* inR,
    float* outL,
    float* outR,
    uint32_t frameCount
);

void sonora_dsp_get_telemetry(SonoraDSPRef ref, SonoraDSPTelemetry* outTelemetry);

void sonora_dsp_compute_eq_curve(
    const float eqBands[SONORA_EQ_BAND_COUNT],
    double sampleRate,
    float* outMagnitudesDB,
    uint32_t pointCount
);

void sonora_dsp_compute_loudness_curve(
    float intensity,
    float dynamicFactor,
    double sampleRate,
    float* outMagnitudesDB,
    uint32_t pointCount
);

SonoraSynthRef sonora_synth_create(double sampleRate);
void sonora_synth_destroy(SonoraSynthRef ref);
void sonora_synth_set_sample_rate(SonoraSynthRef ref, double sampleRate);
void sonora_synth_set_preset(SonoraSynthRef ref, int32_t presetIndex);
void sonora_synth_set_gain(SonoraSynthRef ref, float gain);
void sonora_synth_reset(SonoraSynthRef ref);
void sonora_synth_render(
    SonoraSynthRef ref,
    float* outL,
    float* outR,
    uint32_t frameCount
);

#ifdef __cplusplus
}
#endif

#endif
