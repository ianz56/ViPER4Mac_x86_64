// ViPERDriver/Connection/SharedRingWriter.h

#pragma once

#include "ViPERSharedRingCpp.h"  // C++ internal header with std::atomic helpers
#include <atomic>
#include <cstdint>

class SharedRingWriter {
public:
    SharedRingWriter();
    ~SharedRingWriter();

    bool isMapped() const { return ring_ != nullptr; }

    void write(const void* bytes, uint32_t bytesCount);
    void drain();

private:
    ViPERSharedRing* ring_ = nullptr;
    std::atomic<uint64_t> overflowCount_{0};
};