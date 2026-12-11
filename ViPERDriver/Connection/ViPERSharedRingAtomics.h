// ViPERDriver/Connection/ViPERSharedRingAtomics.h
// C atomic accessors shared by driver and Swift app (via bridging header)

#pragma once

#include "ViPERSharedRing.h"
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

uint64_t viper_shm_load_write_pos(const ViPERSharedRing *ring);
uint64_t viper_shm_load_read_pos(const ViPERSharedRing *ring);
void viper_shm_store_read_pos(ViPERSharedRing *ring, uint64_t value);
void viper_shm_store_write_pos(ViPERSharedRing *ring, uint64_t value);

bool viper_shm_header_valid(const ViPERSharedRing *ring);
void viper_shm_init_header(ViPERSharedRing *ring);
uint64_t viper_shm_used_samples(uint64_t write_pos, uint64_t read_pos);
uint64_t viper_shm_available_write_samples(uint64_t write_pos, uint64_t read_pos);
uint64_t viper_shm_advance_pos(uint64_t position, uint64_t count);
uint32_t viper_shm_write_frames(ViPERSharedRing *ring, const float *source, uint32_t frames);
uint32_t viper_shm_read_frames(ViPERSharedRing *ring, float *destination, uint32_t max_frames);

#ifdef __cplusplus
}
#endif
