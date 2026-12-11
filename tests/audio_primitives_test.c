#include "ViPERAudioMath.h"
#include "ViPERSharedRingAtomics.h"

#include <assert.h>
#include <math.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>

static void test_rate_conversion_frame_counts(void) {
    uint32_t required = 0;
    assert(viper_audio_required_input_frames(512, 48000.0, 44100.0, 8192, &required));
    assert(required == 558);
    assert(viper_audio_required_input_frames(512, 44100.0, 48000.0, 8192, &required));
    assert(required == 471);
    assert(viper_audio_required_input_frames(512, 48000.0, 48000.0, 8192, &required));
    assert(required == 512);

    assert(!viper_audio_required_input_frames(512, 0.0, 48000.0, 8192, &required));
    assert(!viper_audio_required_input_frames(512, 48000.0, NAN, 8192, &required));
    assert(!viper_audio_required_input_frames(8192, 96000.0, 8000.0, 8192, &required));
    assert(!viper_audio_required_input_frames(0, 48000.0, 44100.0, 8192, &required));
}

static void test_ring_wrap_and_partial_read(void) {
    ViPERSharedRing *ring = calloc(1, sizeof(*ring));
    assert(ring != NULL);
    viper_shm_init_header(ring);
    assert(viper_shm_header_valid(ring));

    const uint64_t capacity = VIPER_SHM_RING_SAMPLES;
    const uint64_t start = capacity - 4;
    viper_shm_store_read_pos(ring, start);
    viper_shm_store_write_pos(ring, start);

    const float input[] = {1, 2, 3, 4, 5, 6};
    assert(viper_shm_write_frames(ring, input, 3) == 3);
    assert(viper_shm_used_samples(
        viper_shm_load_write_pos(ring), viper_shm_load_read_pos(ring)
    ) == 6);
    assert(viper_shm_advance_pos(start, 6) == 2);

    float output[6] = {0};
    assert(viper_shm_read_frames(ring, output, 2) == 2);
    assert(output[0] == 1 && output[1] == 2 && output[2] == 3 && output[3] == 4);
    assert(viper_shm_read_frames(ring, output + 4, 2) == 1);
    assert(output[4] == 5 && output[5] == 6);
    assert(viper_shm_read_frames(ring, output, 1) == 0);

    free(ring);
}

static void test_ring_capacity_and_starvation(void) {
    ViPERSharedRing *ring = calloc(1, sizeof(*ring));
    assert(ring != NULL);
    viper_shm_init_header(ring);

    const uint32_t total_frames = VIPER_SHM_RING_FRAMES - 1;
    float *input = malloc((size_t)total_frames * VIPER_SHM_CHANNELS * sizeof(float));
    assert(input != NULL);
    for (uint32_t i = 0; i < total_frames * VIPER_SHM_CHANNELS; ++i) {
        input[i] = (float)i;
    }
    assert(viper_shm_write_frames(ring, input, total_frames) == total_frames);
    assert(viper_shm_write_frames(ring, input, 1) == 0);
    assert(viper_shm_available_write_samples(
        viper_shm_load_write_pos(ring), viper_shm_load_read_pos(ring)
    ) == 1);

    float *output = malloc((size_t)total_frames * VIPER_SHM_CHANNELS * sizeof(float));
    assert(output != NULL);
    assert(viper_shm_read_frames(ring, output, total_frames + 1) == total_frames);
    for (uint32_t i = 0; i < total_frames * VIPER_SHM_CHANNELS; ++i) {
        assert(output[i] == input[i]);
    }
    assert(viper_shm_read_frames(ring, output, 1) == 0);

    free(output);
    free(input);
    free(ring);
}

int main(void) {
    assert(offsetof(ViPERSharedRing, writePos) == 8);
    assert(offsetof(ViPERSharedRing, readPos) == 16);
    assert(offsetof(ViPERSharedRing, samples) == 24);
    test_rate_conversion_frame_counts();
    test_ring_wrap_and_partial_read();
    test_ring_capacity_and_starvation();
    puts("audio primitive tests passed");
    return 0;
}
