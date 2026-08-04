// ViPERDriver/Connection/LoopbackBuffer.h

#pragma once

#include "TPCircularBuffer.h"
#include <atomic>
#include <cstdint>

class LoopbackBuffer {
public:
    explicit LoopbackBuffer(uint32_t capacityBytes);
    ~LoopbackBuffer();

    void produce(const void* bytes, uint32_t bytesCount);
    bool consume(void* bytes, uint32_t bytesCount);

private:
    TPCircularBuffer ring_;
    std::atomic<uint64_t> underrunCount_{0};
};