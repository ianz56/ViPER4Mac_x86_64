// Portable sample-rate math shared by the CoreAudio render path and tests.

#pragma once

#include <stdbool.h>
#include <stdint.h>

bool viper_audio_required_input_frames(
    uint32_t output_frames,
    double input_rate,
    double output_rate,
    uint32_t max_input_frames,
    uint32_t *required_input_frames
);
