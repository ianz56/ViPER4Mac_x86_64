// ViPERDriver/Driver/ViPERIOHandler.h

#pragma once
#include "Connection/AppLifecycleMonitor.h"
#include "Connection/SharedRingWriter.h"
#include <aspl/IORequestHandler.hpp>
#include <atomic>
#include <cstdint>

class ViPERIOHandler : public aspl::IORequestHandler {
public:
    ViPERIOHandler();
    ~ViPERIOHandler() override;

    void OnProcessMixedOutput(
        const std::shared_ptr<aspl::Stream> &stream,
        Float64 zeroTimestamp,
        Float64 timestamp,
        Float32 *frames,
        UInt32 frameCount,
        UInt32 channelCount
    ) override;

    void OnWriteMixedOutput(
        const std::shared_ptr<aspl::Stream> &stream,
        Float64 zeroTimestamp,
        Float64 timestamp,
        const void *bytes,
        UInt32 bytesCount
    ) override;

private:
    SharedRingWriter ringWriter_;
    AppLifecycleMonitor lifecycle_;
    std::atomic<uint64_t> writeCount_{0};
};
