// ViPERDriver/Connection/ViPERSharedRing.h
// Shared-memory layout shared by the Swift app, C helpers, and C++ driver.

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
    uint64_t writePos;
    uint64_t readPos;
    float samples[VIPER_SHM_RING_SAMPLES];
} ViPERSharedRing;

#define VIPER_SHM_SIZE sizeof(ViPERSharedRing)
