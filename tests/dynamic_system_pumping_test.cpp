#include "viper/effects/DynamicSystem.h"
#include "viper/effects/SoftwareLimiter.h"

#include <algorithm>
#include <cassert>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <vector>

namespace {

constexpr uint32_t kSampleRate = 48000;
constexpr double kPi = 3.14159265358979323846;

struct PresetConfig {
    const char *name;
    bool enabled;
    uint32_t xLow;
    uint32_t xHigh;
    uint32_t yLow;
    uint32_t yHigh;
    uint32_t sideGainLow;
    uint32_t sideGainHigh;
    int strengthPct;
};

struct SignalStats {
    double preLimiterPeak;
    double postLimiterPeak;
    double inputRms;
    double outputRms;
    double minLimiterGain;
    double meanLimiterGain;
    double postTransientDropDb;
    double lateRecoveryDropDb;
};

double computeRmsRange(const std::vector<float> &mono, size_t startFrame, size_t endFrame) {
    double sumSq = 0.0;
    const size_t count = endFrame - startFrame;
    for (size_t i = startFrame; i < endFrame; ++i) {
        const double v = mono[i];
        sumSq += v * v;
    }
    return count > 0 ? std::sqrt(sumSq / static_cast<double>(count)) : 0.0;
}

double toDb(double ratio) {
    return ratio > 1e-12 ? 20.0 * std::log10(ratio) : -120.0;
}

void configureDynamicSystem(DynamicSystem &ds, const PresetConfig &cfg) {
    ds.SetSamplingRate(kSampleRate);
    ds.SetEnable(cfg.enabled);
    if (!cfg.enabled) {
        return;
    }
    ds.SetXCoeffs(cfg.xLow, cfg.xHigh);
    ds.SetYCoeffs(cfg.yLow, cfg.yHigh);
    ds.SetSideGain(
        static_cast<float>(cfg.sideGainLow) / 100.0f,
        static_cast<float>(cfg.sideGainHigh) / 100.0f
    );
    const int strengthParam = cfg.strengthPct * 20 + 100;
    ds.SetBassGain(static_cast<float>(strengthParam) / 100.0f);
}

SignalStats runPipeline(
    const PresetConfig &cfg,
    const std::vector<float> &inputStereo,
    bool enableLimiter,
    size_t preWindowStart,
    size_t preWindowEnd,
    size_t postWindowStart,
    size_t postWindowEnd,
    size_t lateWindowStart,
    size_t lateWindowEnd
) {
    const uint32_t frames = static_cast<uint32_t>(inputStereo.size() / 2);
    std::vector<float> buffer = inputStereo;

    DynamicSystem ds;
    configureDynamicSystem(ds, cfg);
    ds.Process(buffer.data(), frames);

    SoftwareLimiter limiterL;
    SoftwareLimiter limiterR;

    std::vector<float> leftOut(frames, 0.0f);
    double prePeak = 0.0;
    double postPeak = 0.0;
    double inSumSq = 0.0;
    double outSumSq = 0.0;
    double minGain = 1.0;
    double sumGain = 0.0;

    for (uint32_t i = 0; i < frames; ++i) {
        const double inL = inputStereo[2 * i];
        const double dsL = buffer[2 * i];
        const double dsR = buffer[2 * i + 1];
        prePeak = std::max(prePeak, std::max(std::abs(dsL), std::abs(dsR)));
        inSumSq += inL * inL;

        float outL = static_cast<float>(dsL);
        if (enableLimiter) {
            outL = limiterL.Process(outL);
            (void)limiterR.Process(static_cast<float>(dsR));
            const double absIn = std::abs(dsL);
            if (i >= 256 && absIn > 1e-6) {
                // Estimate effective limiter gain from delayed lookahead output vs input.
                const double delayedIn = std::abs(buffer[2 * (i - 256)]);
                if (delayedIn > 1e-4) {
                    const double instGain = std::min(1.0, std::abs(outL) / delayedIn);
                    minGain = std::min(minGain, instGain);
                    sumGain += instGain;
                } else {
                    sumGain += 1.0;
                }
            } else {
                sumGain += 1.0;
            }
        } else {
            sumGain += 1.0;
        }
        leftOut[i] = outL;
        postPeak = std::max(postPeak, static_cast<double>(std::abs(outL)));
        outSumSq += static_cast<double>(outL) * static_cast<double>(outL);
    }

    const double preRms = computeRmsRange(leftOut, preWindowStart, preWindowEnd);
    const double postRms = computeRmsRange(leftOut, postWindowStart, postWindowEnd);
    const double lateRms = computeRmsRange(leftOut, lateWindowStart, lateWindowEnd);

    SignalStats stats{};
    stats.preLimiterPeak = prePeak;
    stats.postLimiterPeak = postPeak;
    stats.inputRms = std::sqrt(inSumSq / frames);
    stats.outputRms = std::sqrt(outSumSq / frames);
    stats.minLimiterGain = minGain;
    stats.meanLimiterGain = sumGain / frames;
    stats.postTransientDropDb = toDb(postRms / preRms);
    stats.lateRecoveryDropDb = toDb(lateRms / preRms);
    return stats;
}

std::vector<float> makeMidrangeSignal(uint32_t frames) {
    std::vector<float> out(frames * 2);
    for (uint32_t i = 0; i < frames; ++i) {
        const double t = static_cast<double>(i) / kSampleRate;
        const float s = static_cast<float>(
            0.35 * std::sin(2.0 * kPi * 1000.0 * t) +
            0.15 * std::sin(2.0 * kPi * 2500.0 * t)
        );
        out[2 * i] = s;
        out[2 * i + 1] = s;
    }
    return out;
}

std::vector<float> makeLowSineSignal(uint32_t frames, double freqHz) {
    std::vector<float> out(frames * 2);
    for (uint32_t i = 0; i < frames; ++i) {
        const double t = static_cast<double>(i) / kSampleRate;
        const float s = static_cast<float>(0.50 * std::sin(2.0 * kPi * freqHz * t));
        out[2 * i] = s;
        out[2 * i + 1] = s;
    }
    return out;
}

std::vector<float> makeKickAndCarrierSignal(uint32_t frames) {
    std::vector<float> out(frames * 2);
    for (uint32_t i = 0; i < frames; ++i) {
        const double t = static_cast<double>(i) / kSampleRate;
        double s = 0.25 * std::sin(2.0 * kPi * 1000.0 * t);
        if (t >= 0.50 && t < 0.70) {
            const double env = std::sin(kPi * (t - 0.50) / 0.20);
            s += 0.65 * env * std::sin(2.0 * kPi * 55.0 * (t - 0.50));
        }
        out[2 * i] = static_cast<float>(s);
        out[2 * i + 1] = static_cast<float>(s);
    }
    return out;
}

std::vector<float> makeMixedMusicSignal(uint32_t frames) {
    std::vector<float> out(frames * 2);
    for (uint32_t i = 0; i < frames; ++i) {
        const double t = static_cast<double>(i) / kSampleRate;
        double s = 0.16 * std::sin(2.0 * kPi * 1000.0 * t) +
                   0.10 * std::sin(2.0 * kPi * 2500.0 * t);
        for (double beatStart : {0.40, 1.20}) {
            const double dt = t - beatStart;
            if (dt >= 0.0 && dt < 0.25) {
                const double env = dt < 0.05 ? std::sin(kPi * dt / 0.25)
                                             : std::exp(-(dt - 0.05) * 14.0);
                s += 0.50 * env * (
                    0.70 * std::sin(2.0 * kPi * 50.0 * t) +
                    0.30 * std::sin(2.0 * kPi * 85.0 * t)
                );
            }
        }
        out[2 * i] = static_cast<float>(s);
        out[2 * i + 1] = static_cast<float>(s);
    }
    return out;
}

}  // namespace

int main() {
    const std::vector<PresetConfig> presets = {
        {"OFF", false, 0, 0, 0, 0, 0, 0, 50},
        {"Common Earphone (v2) / Default", true, 100, 5600, 40, 80, 50, 50, 50},
        {"Common Headphone (v2)", true, 300, 5600, 60, 105, 10, 50, 50},
        {"Low-End Headphone (v2)", true, 600, 5400, 60, 105, 10, 20, 50},
        {"Unknown Type I", true, 1000, 6200, 60, 100, 0, 0, 50},
    };

    const uint32_t frames1s = kSampleRate;
    const uint32_t frames2s = kSampleRate * 2;
    const auto midrange = makeMidrangeSignal(frames1s);
    const auto sine55 = makeLowSineSignal(frames1s, 55.0);
    const auto kickCarrier = makeKickAndCarrierSignal(frames2s);
    const auto mixedMusic = makeMixedMusicSignal(frames2s);

    std::puts("=== Dynamic System Offline DSP Report (48 kHz, Strength=50%) ===");

    std::puts("\n[1] Steady midrange (1 kHz + 2.5 kHz, 1.0s)");
    for (const auto &p : presets) {
        const auto s = runPipeline(
            p, midrange, true,
            kSampleRate * 20 / 100, kSampleRate * 40 / 100,
            kSampleRate * 60 / 100, kSampleRate * 80 / 100,
            kSampleRate * 80 / 100, kSampleRate * 95 / 100
        );
        std::printf(
            "  %-30s prePeak=%.3f postPeak=%.3f rmsDelta=%+.2fdB minLimGain=%.3f\n",
            p.name, s.preLimiterPeak, s.postLimiterPeak,
            toDb(s.outputRms / s.inputRms), s.minLimiterGain
        );
        assert(std::abs(toDb(s.outputRms / s.inputRms)) < 0.25);
        assert(std::abs(s.postTransientDropDb) < 0.05);
    }

    std::puts("\n[2] Low-frequency 55 Hz sine (amp=0.50, 1.0s)");
    double ear55PrePeak = 0.0;
    double head55PrePeak = 0.0;
    for (const auto &p : presets) {
        const auto s = runPipeline(
            p, sine55, true,
            kSampleRate * 20 / 100, kSampleRate * 40 / 100,
            kSampleRate * 60 / 100, kSampleRate * 80 / 100,
            kSampleRate * 80 / 100, kSampleRate * 95 / 100
        );
        std::printf(
            "  %-30s prePeak=%.3f postPeak=%.3f preLimGain=%+.2fdB minLimGain=%.3f\n",
            p.name, s.preLimiterPeak, s.postLimiterPeak,
            toDb(s.preLimiterPeak / 0.50), s.minLimiterGain
        );
        assert(s.postLimiterPeak <= 1.0);
        if (p.xLow == 100) ear55PrePeak = s.preLimiterPeak;
        if (p.xLow == 300) head55PrePeak = s.preLimiterPeak;
    }
    assert(ear55PrePeak > head55PrePeak);

    std::puts("\n[3] Kick transient + 1 kHz carrier (no limiter vs with SoftwareLimiter)");
    double earNoLimDrop = 0.0;
    double earWithLimDrop = 0.0;
    double headWithLimDrop = 0.0;
    double lowEndWithLimDrop = 0.0;
    for (const auto &p : presets) {
        const auto noLim = runPipeline(
            p, kickCarrier, false,
            kSampleRate * 30 / 100, kSampleRate * 45 / 100,
            kSampleRate * 72 / 100, kSampleRate * 85 / 100,
            kSampleRate * 90 / 100, kSampleRate * 105 / 100
        );
        const auto withLim = runPipeline(
            p, kickCarrier, true,
            kSampleRate * 30 / 100, kSampleRate * 45 / 100,
            kSampleRate * 72 / 100, kSampleRate * 85 / 100,
            kSampleRate * 90 / 100, kSampleRate * 105 / 100
        );
        std::printf(
            "  %-30s prePeak=%.3f noLimPostDrop=%+.2fdB | limMinGain=%.3f (%+.2fdB) limPost720=%+.2fdB limLate900=%+.2fdB\n",
            p.name, withLim.preLimiterPeak, noLim.postTransientDropDb,
            withLim.minLimiterGain, toDb(withLim.minLimiterGain),
            withLim.postTransientDropDb, withLim.lateRecoveryDropDb
        );
        assert(std::abs(noLim.postTransientDropDb) < 0.05);
        assert(withLim.postLimiterPeak <= 1.0);
        if (p.xLow == 100) {
            earNoLimDrop = noLim.postTransientDropDb;
            earWithLimDrop = withLim.postTransientDropDb;
        } else if (p.xLow == 300) {
            headWithLimDrop = withLim.postTransientDropDb;
        } else if (p.xLow == 600) {
            lowEndWithLimDrop = withLim.postTransientDropDb;
        }
    }
    // Confirm DynamicBass itself is LTI (no pumping without limiter) and SoftwareLimiter causes
    // much deeper broadband ducking on Common Earphone (v2) than Common/Low-End Headphone (v2).
    assert(std::abs(earNoLimDrop) < 0.05);
    assert(earWithLimDrop < headWithLimDrop);
    assert(headWithLimDrop < lowEndWithLimDrop);

    std::puts("\n[4] Mixed music-like signal (steady mids + 50/85 Hz bass pulses)");
    for (const auto &p : presets) {
        const auto s = runPipeline(
            p, mixedMusic, true,
            kSampleRate * 20 / 100, kSampleRate * 35 / 100,
            kSampleRate * 66 / 100, kSampleRate * 78 / 100,
            kSampleRate * 85 / 100, kSampleRate * 100 / 100
        );
        std::printf(
            "  %-30s prePeak=%.3f postPeak=%.3f minLimGain=%.3f (%+.2fdB) postBeatDrop=%+.2fdB late=%+.2fdB\n",
            p.name, s.preLimiterPeak, s.postLimiterPeak,
            s.minLimiterGain, toDb(s.minLimiterGain),
            s.postTransientDropDb, s.lateRecoveryDropDb
        );
        assert(s.postLimiterPeak <= 1.0);
    }

    std::puts("\ndynamic system pumping regression tests passed");
    return 0;
}
