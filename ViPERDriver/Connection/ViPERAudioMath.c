#include "ViPERAudioMath.h"

#include <math.h>
#include <stddef.h>

bool viper_audio_required_input_frames(
    uint32_t output_frames,
    double input_rate,
    double output_rate,
    uint32_t max_input_frames,
    uint32_t *required_input_frames
) {
    if (required_input_frames == NULL || output_frames == 0 || max_input_frames == 0
        || !isfinite(input_rate) || input_rate <= 0.0
        || !isfinite(output_rate) || output_rate <= 0.0) {
        return false;
    }

    const double input_frames = ceil((double)output_frames * input_rate / output_rate);
    if (!isfinite(input_frames) || input_frames < 1.0
        || input_frames > (double)max_input_frames) {
        return false;
    }

    *required_input_frames = (uint32_t)input_frames;
    return true;
}
