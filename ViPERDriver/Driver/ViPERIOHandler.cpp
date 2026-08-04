// ViPERDriver/Driver/ViPERIOHandler.cpp

#include "ViPERIOHandler.h"
#include "Common/DriverConstants.h"
#include "Common/DriverLogger.h"

ViPERIOHandler::ViPERIOHandler() {
    lifecycle_.setOnAppGone([this] { ringWriter_.drain(); });
    lifecycle_.start();
}

ViPERIOHandler::~ViPERIOHandler() {
    lifecycle_.stop();
}

void ViPERIOHandler::OnProcessMixedOutput(
    const std::shared_ptr<aspl::Stream> & /*stream*/,
    Float64 /*zeroTimestamp*/,
    Float64 /*timestamp*/,
    Float32 * /*frames*/,
    UInt32 /*frameCount*/,
    UInt32 /*channelCount*/
) {
    // No-op: we only intercept the mixed output for SHM
}

void ViPERIOHandler::OnWriteMixedOutput(
    const std::shared_ptr<aspl::Stream> & /*stream*/,
    Float64 /*zeroTimestamp*/,
    Float64 /*timestamp*/,
    const void *bytes,
    UInt32 bytesCount
) {
    ringWriter_.write(bytes, bytesCount);

    uint64_t count = ++writeCount_;
    if (count % 5000 == 1) {
        const float *src = static_cast<const float *>(bytes);
        uint32_t sampleCount = bytesCount / sizeof(float);
        uint32_t frameCount = sampleCount / kViPERChannelCount;

        float maxVal = 0.0f;
        for (uint32_t i = 0; i < sampleCount; ++i) {
            float v = src[i] < 0 ? -src[i] : src[i];
            if (v > maxVal) maxVal = v;
        }

        LOG_DEBUG(
            "IOHandler",
            "WriteMixed: count=%llu bytes=%u frames=%u samples=%u "
            "shm=%s max=%.6f",
            count,
            bytesCount,
            frameCount,
            sampleCount,
            ringWriter_.isMapped() ? "yes" : "no",
            maxVal
        );
    }
}
