// ViPERDriver/Connection/ViPERSharedRingAtomics.c

#include "ViPERSharedRingAtomics.h"
#include <stddef.h>

_Static_assert(__atomic_always_lock_free(sizeof(uint64_t), 0),
               "shared ring positions must use lock-free atomics");

uint64_t viper_shm_load_write_pos(const ViPERSharedRing *ring) {
    return __atomic_load_n(&ring->writePos, __ATOMIC_ACQUIRE);
}

uint64_t viper_shm_load_read_pos(const ViPERSharedRing *ring) {
    return __atomic_load_n(&ring->readPos, __ATOMIC_ACQUIRE);
}

void viper_shm_store_read_pos(ViPERSharedRing *ring, uint64_t value) {
    __atomic_store_n(&ring->readPos, value, __ATOMIC_RELEASE);
}

void viper_shm_store_write_pos(ViPERSharedRing *ring, uint64_t value) {
    __atomic_store_n(&ring->writePos, value, __ATOMIC_RELEASE);
}

bool viper_shm_header_valid(const ViPERSharedRing *ring) {
    return ring != NULL && ring->magic == VIPER_SHM_MAGIC && ring->version == VIPER_SHM_VERSION;
}

void viper_shm_init_header(ViPERSharedRing *ring) {
    ring->magic = VIPER_SHM_MAGIC;
    ring->version = VIPER_SHM_VERSION;
    __atomic_store_n(&ring->writePos, 0, __ATOMIC_RELAXED);
    __atomic_store_n(&ring->readPos, 0, __ATOMIC_RELAXED);
}

uint64_t viper_shm_used_samples(uint64_t write_pos, uint64_t read_pos) {
    const uint64_t capacity = VIPER_SHM_RING_SAMPLES;
    write_pos %= capacity;
    read_pos %= capacity;
    return write_pos >= read_pos ? write_pos - read_pos : capacity - read_pos + write_pos;
}

uint64_t viper_shm_available_write_samples(uint64_t write_pos, uint64_t read_pos) {
    return VIPER_SHM_RING_SAMPLES - viper_shm_used_samples(write_pos, read_pos) - 1;
}

uint64_t viper_shm_advance_pos(uint64_t position, uint64_t count) {
    const uint64_t capacity = VIPER_SHM_RING_SAMPLES;
    position %= capacity;
    count %= capacity;
    return position >= capacity - count ? position - (capacity - count) : position + count;
}

uint32_t viper_shm_write_frames(ViPERSharedRing *ring, const float *source, uint32_t frames) {
    if (ring == NULL || source == NULL || frames == 0) return 0;
    if (frames > VIPER_SHM_RING_FRAMES) return 0;

    const uint32_t sample_count = frames * VIPER_SHM_CHANNELS;
    uint64_t write_pos = viper_shm_load_write_pos(ring);
    uint64_t read_pos = viper_shm_load_read_pos(ring);
    if (sample_count > viper_shm_available_write_samples(write_pos, read_pos)) return 0;

    read_pos = viper_shm_load_read_pos(ring);
    if (sample_count > viper_shm_available_write_samples(write_pos, read_pos)) return 0;

    for (uint32_t i = 0; i < sample_count; ++i) {
        ring->samples[viper_shm_advance_pos(write_pos, i)] = source[i];
    }
    viper_shm_store_write_pos(ring, viper_shm_advance_pos(write_pos, sample_count));
    return frames;
}

uint32_t viper_shm_read_frames(ViPERSharedRing *ring, float *destination, uint32_t max_frames) {
    if (ring == NULL || destination == NULL || max_frames == 0) return 0;

    const uint64_t write_pos = viper_shm_load_write_pos(ring);
    const uint64_t read_pos = viper_shm_load_read_pos(ring);
    const uint64_t available_frames =
        viper_shm_used_samples(write_pos, read_pos) / VIPER_SHM_CHANNELS;
    const uint32_t frames = available_frames < max_frames
        ? (uint32_t)available_frames
        : max_frames;
    const uint32_t sample_count = frames * VIPER_SHM_CHANNELS;

    for (uint32_t i = 0; i < sample_count; ++i) {
        destination[i] = ring->samples[viper_shm_advance_pos(read_pos, i)];
    }
    if (frames > 0) {
        viper_shm_store_read_pos(ring, viper_shm_advance_pos(read_pos, sample_count));
    }
    return frames;
}
