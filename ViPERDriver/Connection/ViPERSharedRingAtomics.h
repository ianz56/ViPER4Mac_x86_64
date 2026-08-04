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

#ifdef __cplusplus
}
#endif
