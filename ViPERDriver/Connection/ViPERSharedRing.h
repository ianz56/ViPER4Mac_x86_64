// ViPERDriver/Connection/ViPERSharedRing.h
// PURE C HEADER — safe for Swift bridging and C files

#pragma once

#include <stdint.h>

#define VIPER_SHM_PATH "/tmp/viper4mac_ring.bin"
#define VIPER_SHM_MAGIC 0x56504D52u  // "VPMR"
#define VIPER_SHM_VERSION 1u
#define VIPER_SHM_RING_FRAMES 16384
#define VIPER_SHM_CHANNELS 2
#define VIPER_SHM_RING_SAMPLES (VIPER_SHM_RING_FRAMES * VIPER_SHM_CHANNELS)

typedef struct {
    uint32_t magic;
    uint32_t version;
    _Atomic uint64_t writePos;
    _Atomic uint64_t readPos;
    float samples[VIPER_SHM_RING_SAMPLES];
} ViPERSharedRing;

#define VIPER_SHM_SIZE sizeof(ViPERSharedRing)
