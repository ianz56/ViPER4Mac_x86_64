// ViPERDriver/Connection/ViPERSharedRingCpp.h
// C++ internal header — only include from .cpp files

#pragma once

#include "ViPERSharedRing.h"
#include "ViPERSharedRingAtomics.h"
#include <atomic>

static_assert(sizeof(std::atomic<uint64_t>) == sizeof(_Atomic uint64_t),
              "std::atomic and _Atomic uint64_t size mismatch");
static_assert(alignof(std::atomic<uint64_t>) == alignof(_Atomic uint64_t),
              "std::atomic and _Atomic uint64_t alignment mismatch");

inline std::atomic<uint64_t>& atomicWritePos(ViPERSharedRing* ring) {
    return reinterpret_cast<std::atomic<uint64_t>&>(ring->writePos);
}

inline std::atomic<uint64_t>& atomicReadPos(ViPERSharedRing* ring) {
    return reinterpret_cast<std::atomic<uint64_t>&>(ring->readPos);
}

inline const std::atomic<uint64_t>& atomicWritePos(const ViPERSharedRing* ring) {
    return reinterpret_cast<const std::atomic<uint64_t>&>(ring->writePos);
}

inline const std::atomic<uint64_t>& atomicReadPos(const ViPERSharedRing* ring) {
    return reinterpret_cast<const std::atomic<uint64_t>&>(ring->readPos);
}
