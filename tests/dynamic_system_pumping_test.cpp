#include "viper/effects/DynamicSystem.h"
#include "viper/effects/SoftwareLimiter.h"

#include <algorithm>
#include <array>
#include <cassert>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <vector>

namespace {

constexpr double kPi = 3.14159265358979323846;

// Exact copy of the pinned 29226d78 SoftwareLimiter algorithm for offline A/B comparison.
class ReferencePinnedLimiter {
public:
    ReferencePinnedLimiter() { Reset(); }

    void Reset() {
        std::memset(arr256_, 0, sizeof(arr256_));
        std::memset(arr512_, 0, sizeof(arr512_));
        ready_ = false;
        writeIndex_ = 0;
        gainEnvelope_ = 1.0f;
        smoothedGain_ = 1.0f;
        targetGain_ = 1.0f;
    }

    float Process(float sample) {
        if (!std::isfinite(sample)) sample = 0.0f;
        float peakVal = std::abs(sample);
        bool aboveGate = peakVal >= gate_;
        if (aboveGate && !ready_) {
            std::memset(arr512_, 0, sizeof(arr512_));
            ready_ = true;
        }
        if (ready_) {
            uint32_t idx = writeIndex_;
            for (uint32_t level = 8; level > 0; --level) {
                int offset = 2 << (level & 0xff);
                uint32_t sibling = idx ^ 1;
                arr512_[512 + idx - offset] = peakVal;
                if (peakVal < arr512_[512 + sibling - offset]) {
                    peakVal = arr512_[512 + sibling - offset];
                }
                idx /= 2;
            }
        }
        float newTargetGain = targetGain_;
        if (ready_ && peakVal > gate_) {
            newTargetGain = gate_ / peakVal;
        } else if (ready_ && peakVal <= gate_) {
            ready_ = false;
        }
        uint32_t wi = writeIndex_;
        arr256_[wi] = sample;
        wi = (wi + 1) % 256;
        writeIndex_ = wi;
        float delayed = arr256_[wi];

        float envelope = gainEnvelope_ * 0.9999f + 0.0001f;
        float smoothed = newTargetGain * 0.0999f + smoothedGain_ * 0.8999f;
        smoothedGain_ = smoothed;
        float gain = std::min(envelope, smoothed);
        gainEnvelope_ = gain;

        float out = delayed * gain;
        if (std::abs(out) >= gate_) {
            gain = gate_ / std::abs(delayed);
            gainEnvelope_ = gain;
            out = delayed * gain;
        }
        return out;
    }

private:
    float gate_ = 0.999999f;
    float targetGain_ = 1.0f;
    float gainEnvelope_ = 1.0f;
    float smoothedGain_ = 1.0f;
    float arr256_[256]{};
    float arr512_[512]{};
    uint32_t writeIndex_ = 0;
    bool ready_ = false;
};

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

struct RecoveryMetrics {
    double preLimiterPeak;
    double postLimiterPeak;
    double minLimiterGain;
    double immediateDropDb;
    double rec50Db;
    double rec100Db;
    double rec200Db;
    double rec400Db;
    double rec800Db;
};

double computeRms(const std::vector<float> &mono, size_t startFrame, size_t endFrame) {
    double sumSq = 0.0;
    const size_t n = endFrame - startFrame;
    for (size_t i = startFrame; i < endFrame; ++i) {
        const double v = mono[i];
        sumSq += v * v;
    }
    return n > 0 ? std::sqrt(sumSq / static_cast<double>(n)) : 0.0;
}

double toDb(double ratio) {
    return ratio > 1e-12 ? 20.0 * std::log10(ratio) : -120.0;
}

void configureDynamicSystem(DynamicSystem &ds, const PresetConfig &cfg, uint32_t sampleRate) {
    ds.SetSamplingRate(sampleRate);
    ds.SetEnable(cfg.enabled);
    if (!cfg.enabled) return;
    ds.SetXCoeffs(cfg.xLow, cfg.xHigh);
    ds.SetYCoeffs(cfg.yLow, cfg.yHigh);
    ds.SetSideGain(
        static_cast<float>(cfg.sideGainLow) / 100.0f,
        static_cast<float>(cfg.sideGainHigh) / 100.0f
    );
    const int strengthParam = cfg.strengthPct * 20 + 100;
    ds.SetBassGain(static_cast<float>(strengthParam) / 100.0f);
}

std::vector<float> makeKickAndCarrier(uint32_t sr, double totalSec, const std::vector<double> &kickTimes) {
    const uint32_t frames = static_cast<uint32_t>(totalSec * sr);
    std::vector<float> out(frames * 2);
    for (uint32_t i = 0; i < frames; ++i) {
        const double t = static_cast<double>(i) / sr;
        double s = 0.25 * std::sin(2.0 * kPi * 1000.0 * t);
        for (double kt : kickTimes) {
            const double dt = t - kt;
            if (dt >= 0.0 && dt < 0.20) {
                const double env = std::sin(kPi * dt / 0.20);
                s += 0.65 * env * std::sin(2.0 * kPi * 55.0 * dt);
            }
        }
        out[2 * i] = static_cast<float>(s);
        out[2 * i + 1] = static_cast<float>(s);
    }
    return out;
}

std::vector<float> makeBassSweepBurst(uint32_t sr) {
    // 40-100 Hz bass transient + steady 1.5 kHz carrier
    const uint32_t frames = sr * 2;
    std::vector<float> out(frames * 2);
    double phase = 0.0;
    for (uint32_t i = 0; i < frames; ++i) {
        const double t = static_cast<double>(i) / sr;
        double s = 0.22 * std::sin(2.0 * kPi * 1500.0 * t);
        if (t >= 0.40 && t < 0.70) {
            const double u = (t - 0.40) / 0.30;
            const double freq = 100.0 - 60.0 * u;
            phase += 2.0 * kPi * freq / sr;
            const double env = std::sin(kPi * u);
            s += 0.60 * env * std::sin(phase);
        }
        out[2 * i] = static_cast<float>(s);
        out[2 * i + 1] = static_cast<float>(s);
    }
    return out;
}

std::vector<float> makeMixedMusic(uint32_t sr) {
    const uint32_t frames = sr * 2;
    std::vector<float> out(frames * 2);
    for (uint32_t i = 0; i < frames; ++i) {
        const double t = static_cast<double>(i) / sr;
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

template <typename LimiterT>
RecoveryMetrics measureKickRecovery(
    const PresetConfig &cfg,
    const std::vector<float> &inputStereo,
    uint32_t sr,
    uint32_t delaySamples,
    double kickEndSec,
    bool useLimiter,
    LimiterT &limiterL,
    LimiterT &limiterR
) {
    const uint32_t frames = static_cast<uint32_t>(inputStereo.size() / 2);
    std::vector<float> buffer = inputStereo;

    DynamicSystem ds;
    configureDynamicSystem(ds, cfg, sr);
    ds.Process(buffer.data(), frames);

    std::vector<float> leftOut(frames, 0.0f);
    double prePeak = 0.0;
    double postPeak = 0.0;
    double minGain = 1.0;

    for (uint32_t i = 0; i < frames; ++i) {
        const float dsL = buffer[2 * i];
        const float dsR = buffer[2 * i + 1];
        prePeak = std::max(prePeak, static_cast<double>(std::max(std::abs(dsL), std::abs(dsR))));

        float outL = dsL;
        if (useLimiter) {
            outL = limiterL.Process(dsL);
            (void)limiterR.Process(dsR);
            if (i >= delaySamples) {
                const double delayedIn = std::abs(buffer[2 * (i - delaySamples)]);
                if (delayedIn > 0.05) {
                    minGain = std::min(minGain, std::min(1.0, static_cast<double>(std::abs(outL)) / delayedIn));
                }
            }
        }
        leftOut[i] = outL;
        postPeak = std::max(postPeak, static_cast<double>(std::abs(outL)));
    }

    const size_t shift = useLimiter ? delaySamples : 0;
    auto windowDb = [&](double tStart, double durSec, double refRms) -> double {
        const size_t s0 = static_cast<size_t>(tStart * sr) + shift;
        const size_t s1 = std::min(static_cast<size_t>(frames), s0 + static_cast<size_t>(durSec * sr));
        return toDb(computeRms(leftOut, s0, s1) / refRms);
    };

    const size_t pre0 = static_cast<size_t>(0.30 * sr) + shift;
    const size_t pre1 = static_cast<size_t>(0.45 * sr) + shift;
    const double preRms = computeRms(leftOut, pre0, pre1);

    RecoveryMetrics m{};
    m.preLimiterPeak = prePeak;
    m.postLimiterPeak = postPeak;
    m.minLimiterGain = minGain;
    m.immediateDropDb = windowDb(kickEndSec + 0.005, 0.025, preRms);
    m.rec50Db = windowDb(kickEndSec + 0.050, 0.030, preRms);
    m.rec100Db = windowDb(kickEndSec + 0.100, 0.030, preRms);
    m.rec200Db = windowDb(kickEndSec + 0.200, 0.030, preRms);
    m.rec400Db = windowDb(kickEndSec + 0.400, 0.030, preRms);
    m.rec800Db = windowDb(kickEndSec + 0.800, 0.030, preRms);
    return m;
}

double measureSineThdPct(uint32_t sr, double freqHz, float releaseTauSec) {
    DynamicSystem ds;
    PresetConfig ear{"Common Earphone (v2)", true, 100, 5600, 40, 80, 50, 50, 50};
    configureDynamicSystem(ds, ear, sr);

    std::vector<float> buf(sr * 2);
    for (uint32_t i = 0; i < sr; ++i) {
        const float s = static_cast<float>(0.60 * std::sin(2.0 * kPi * freqHz * i / sr));
        buf[2 * i] = s;
        buf[2 * i + 1] = s;
    }
    ds.Process(buf.data(), sr);

    SoftwareLimiter lim;
    lim.SetSamplingRate(sr);
    lim.SetReleaseTauSec(releaseTauSec);

    std::vector<float> out(sr);
    for (uint32_t i = 0; i < sr; ++i) {
        out[i] = lim.Process(buf[2 * i]);
        assert(std::abs(out[i]) <= 1.0f);
    }

    const size_t start = sr / 2;
    const size_t len = sr - start;
    double sinSum = 0.0;
    double cosSum = 0.0;
    double totSq = 0.0;
    for (size_t k = 0; k < len; ++k) {
        const double v = out[start + k];
        const double ang = 2.0 * kPi * freqHz * static_cast<double>(start + k) / sr;
        sinSum += v * std::sin(ang);
        cosSum += v * std::cos(ang);
        totSq += v * v;
    }
    const double eFund = 2.0 * (sinSum * sinSum + cosSum * cosSum) / static_cast<double>(len * len);
    const double eTot = totSq / static_cast<double>(len);
    return 100.0 * std::sqrt(std::max(0.0, eTot - eFund) / eFund);
}

void testPeakAndSilenceTransitions() {
    // 1. Sudden peak (2.5 spike in 1 kHz carrier), sustained peak, silence-to-signal, signal-to-silence
    SoftwareLimiter limL;
    SoftwareLimiter limR;
    limL.SetSamplingRate(48000);
    limR.SetSamplingRate(48000);

    double maxOutL = 0.0;
    double maxOutR = 0.0;
    for (int i = 0; i < 4000; ++i) {
        float inL = 0.0f;
        float inR = 0.0f;
        if (i >= 300 && i < 1500) {
            inL = 0.25f * std::sin(2.0f * static_cast<float>(kPi) * 1000.0f * i / 48000.0f);
            inR = 0.15f * std::sin(2.0f * static_cast<float>(kPi) * 1000.0f * i / 48000.0f);
        }
        if (i == 600) inL = 3.0f;  // Sudden asymmetric transient on L only
        if (i >= 1800 && i < 2400) {
            inL = 2.2f * std::sin(2.0f * static_cast<float>(kPi) * 80.0f * i / 48000.0f);
            inR = 1.4f * std::sin(2.0f * static_cast<float>(kPi) * 80.0f * i / 48000.0f);
        }
        const float outL = limL.Process(inL);
        const float outR = limR.Process(inR);
        assert(std::isfinite(outL) && std::isfinite(outR));
        assert(std::abs(outL) <= 1.0f);
        assert(std::abs(outR) <= 1.0f);
        maxOutL = std::max(maxOutL, static_cast<double>(std::abs(outL)));
        maxOutR = std::max(maxOutR, static_cast<double>(std::abs(outR)));
        if (i >= 3900) {
            assert(std::abs(outL) == 0.0f && std::abs(outR) == 0.0f);
        }
    }
    assert(maxOutL > 0.99 && maxOutL <= 1.0);
    assert(maxOutR > 0.99 && maxOutR <= 1.0);

    // 2. Non-finite input guard and Reset() sample-rate preservation
    SoftwareLimiter nanLim;
    nanLim.SetSamplingRate(96000);
    nanLim.SetReleaseTauSec(0.080f);
    nanLim.Reset();
    const float recovered = nanLim.Process(NAN);
    assert(std::isfinite(recovered) && recovered == 0.0f);
}

}  // namespace

int main() {
    const std::vector<PresetConfig> presets = {
        {"OFF", false, 0, 0, 0, 0, 0, 0, 50},
        {"Common Earphone (v2)", true, 100, 5600, 40, 80, 50, 50, 50},
        {"Common Headphone (v2)", true, 300, 5600, 60, 105, 10, 50, 50},
        {"Low-End Headphone (v2)", true, 600, 5400, 60, 105, 10, 20, 50},
        {"Unknown Type I", true, 1000, 6200, 60, 100, 0, 0, 50},
    };

    const uint32_t kSr = 48000;
    const auto kickCarrier = makeKickAndCarrier(kSr, 2.0, {0.50});
    const auto bassSweep = makeBassSweepBurst(kSr);
    const auto repeatedKicks = makeKickAndCarrier(kSr, 2.5, {0.40, 0.90, 1.40, 1.90});
    const auto mixedMusic = makeMixedMusic(kSr);

    std::puts("=== [1] Preset Comparison: Kick + 1 kHz Carrier (48 kHz, Strength=50%) ===");
    for (const auto &p : presets) {
        ReferencePinnedLimiter refL, refR;
        SoftwareLimiter optL, optR;
        optL.SetSamplingRate(kSr);
        optR.SetSamplingRate(kSr);

        const auto noLim = measureKickRecovery(p, kickCarrier, kSr, 0, 0.70, false, optL, optR);
        optL.Reset();
        optR.Reset();
        const auto pinned = measureKickRecovery(p, kickCarrier, kSr, 255, 0.70, true, refL, refR);
        const auto opt = measureKickRecovery(p, kickCarrier, kSr, 256, 0.70, true, optL, optR);

        std::printf(
            "  %-22s prePk=%.3f noLim=%+.2fdB | Pinned: min=%.2fdB rec50/100/200/400/800=[%+.2f %+.2f %+.2f %+.2f %+.2f]"
            " | Opt80ms: min=%.2fdB pk=%.4f rec=[%+.2f %+.2f %+.2f %+.2f %+.2f]\n",
            p.name, opt.preLimiterPeak, noLim.immediateDropDb,
            toDb(pinned.minLimiterGain), pinned.rec50Db, pinned.rec100Db, pinned.rec200Db, pinned.rec400Db, pinned.rec800Db,
            toDb(opt.minLimiterGain), opt.postLimiterPeak, opt.rec50Db, opt.rec100Db, opt.rec200Db, opt.rec400Db, opt.rec800Db
        );
        assert(noLim.immediateDropDb >= -0.05 && std::abs(noLim.rec100Db) < 0.05);
        assert(opt.postLimiterPeak <= 1.0);
        if (p.xLow == 100) {
            assert(opt.rec100Db > pinned.rec100Db + 1.0);
            assert(opt.rec200Db > pinned.rec200Db + 1.0);
            assert(std::abs(opt.rec400Db) < 0.05);
        }
    }

    std::puts("\n=== [2] Release-Time Comparison on Common Earphone (v2) (48 kHz) ===");
    for (float tauSec : {0.050f, 0.080f, 0.120f, 0.150f}) {
        SoftwareLimiter optL, optR;
        optL.SetSamplingRate(kSr);
        optR.SetSamplingRate(kSr);
        optL.SetReleaseTauSec(tauSec);
        optR.SetReleaseTauSec(tauSec);
        const auto m = measureKickRecovery(presets[1], kickCarrier, kSr, 256, 0.70, true, optL, optR);
        const double thd55 = measureSineThdPct(kSr, 55.0, tauSec);
        const double thd40 = measureSineThdPct(kSr, 40.0, tauSec);
        std::printf(
            "  tau=%3dms | min=%.2fdB pk=%.4f imm=%+.2fdB rec50/100/200/400=[%+.2f %+.2f %+.2f %+.2f] | THD@55Hz=%.2f%% THD@40Hz=%.2f%%\n",
            static_cast<int>(tauSec * 1000.0f), toDb(m.minLimiterGain), m.postLimiterPeak,
            m.immediateDropDb, m.rec50Db, m.rec100Db, m.rec200Db, m.rec400Db, thd55, thd40
        );
        assert(m.postLimiterPeak <= 1.0);
    }

    std::puts("\n=== [3] Sample-Rate Consistency (80 ms tau across 44.1/48/88.2/96 kHz, Common Earphone v2) ===");
    double rec100Min = 0.0, rec100Max = -100.0;
    for (uint32_t sr : {44100u, 48000u, 88200u, 96000u}) {
        const auto sig = makeKickAndCarrier(sr, 2.0, {0.50});
        SoftwareLimiter optL, optR;
        optL.SetSamplingRate(sr);
        optR.SetSamplingRate(sr);
        const auto m = measureKickRecovery(presets[1], sig, sr, 256, 0.70, true, optL, optR);
        std::printf(
            "  sr=%5uHz | min=%.2fdB pk=%.4f rec50/100/200/400=[%+.2f %+.2f %+.2f %+.2f]\n",
            sr, toDb(m.minLimiterGain), m.postLimiterPeak, m.rec50Db, m.rec100Db, m.rec200Db, m.rec400Db
        );
        assert(m.postLimiterPeak <= 1.0);
        rec100Min = (sr == 44100u) ? m.rec100Db : std::min(rec100Min, m.rec100Db);
        rec100Max = (sr == 44100u) ? m.rec100Db : std::max(rec100Max, m.rec100Db);
    }
    assert((rec100Max - rec100Min) < 0.15);

    std::puts("\n=== [4] 40-100 Hz Sweep, Repeated 120 BPM Kicks, & Mixed Music (Common Earphone v2) ===");
    {
        ReferencePinnedLimiter refL, refR;
        SoftwareLimiter optL, optR;
        optL.SetSamplingRate(kSr);
        optR.SetSamplingRate(kSr);
        const auto swP = measureKickRecovery(presets[1], bassSweep, kSr, 255, 0.70, true, refL, refR);
        const auto swO = measureKickRecovery(presets[1], bassSweep, kSr, 256, 0.70, true, optL, optR);
        std::printf(
            "  40-100Hz sweep | Pinned rec100/200=[%+.2f %+.2f] | Opt80ms rec100/200=[%+.2f %+.2f] pk=%.4f\n",
            swP.rec100Db, swP.rec200Db, swO.rec100Db, swO.rec200Db, swO.postLimiterPeak
        );
        assert(swO.postLimiterPeak <= 1.0 && swO.rec100Db > swP.rec100Db);

        refL.Reset(); refR.Reset(); optL.Reset(); optR.Reset();
        const auto repP = measureKickRecovery(presets[1], repeatedKicks, kSr, 255, 1.60, true, refL, refR);
        const auto repO = measureKickRecovery(presets[1], repeatedKicks, kSr, 256, 1.60, true, optL, optR);
        std::printf(
            "  120 BPM kicks  | Pinned rec200=[%+.2f] | Opt80ms rec200=[%+.2f] pk=%.4f\n",
            repP.rec200Db, repO.rec200Db, repO.postLimiterPeak
        );
        assert(repO.postLimiterPeak <= 1.0 && repO.rec200Db > repP.rec200Db);

        refL.Reset(); refR.Reset(); optL.Reset(); optR.Reset();
        const auto mixP = measureKickRecovery(presets[1], mixedMusic, kSr, 255, 0.65, true, refL, refR);
        const auto mixO = measureKickRecovery(presets[1], mixedMusic, kSr, 256, 0.65, true, optL, optR);
        std::printf(
            "  Mixed music    | Pinned rec100/200=[%+.2f %+.2f] | Opt80ms rec100/200=[%+.2f %+.2f] pk=%.4f\n",
            mixP.rec100Db, mixP.rec200Db, mixO.rec100Db, mixO.rec200Db, mixO.postLimiterPeak
        );
        assert(mixO.postLimiterPeak <= 1.0 && mixO.rec100Db > mixP.rec100Db);
    }

    testPeakAndSilenceTransitions();
    std::puts("\ndynamic system pumping and limiter optimization regression tests passed");
    return 0;
}
