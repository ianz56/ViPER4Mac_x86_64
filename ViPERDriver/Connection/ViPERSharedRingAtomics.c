// ViPERDriver/Connection/ViPERSharedRingAtomics.c

#include "ViPERSharedRingAtomics.h"
#include <stdatomic.h>

uint64_t viper_shm_load_write_pos(const ViPERSharedRing *ring) {
    return atomic_load_explicit(&ring->writePos, memory_order_acquire);
}

uint64_t viper_shm_load_read_pos(const ViPERSharedRing *ring) {
    return atomic_load_explicit(&ring->readPos, memory_order_acquire);
}

void viper_shm_store_read_pos(ViPERSharedRing *ring, uint64_t value) {
    atomic_store_explicit(&ring->readPos, value, memory_order_release);
}

void viper_shm_store_write_pos(ViPERSharedRing *ring, uint64_t value) {
    atomic_store_explicit(&ring->writePos, value, memory_order_release);
}

bool viper_shm_header_valid(const ViPERSharedRing *ring) {
    return ring != NULL && ring->magic == VIPER_SHM_MAGIC && ring->version == VIPER_SHM_VERSION;
}

void viper_shm_init_header(ViPERSharedRing *ring) {
    ring->magic = VIPER_SHM_MAGIC;
    ring->version = VIPER_SHM_VERSION;
    atomic_store_explicit(&ring->writePos, 0, memory_order_relaxed);
    atomic_store_explicit(&ring->readPos, 0, memory_order_relaxed);
}
