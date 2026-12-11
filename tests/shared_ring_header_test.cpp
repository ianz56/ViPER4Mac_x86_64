#include "ViPERDriver/Connection/SharedRingWriter.h"

#include <cstddef>

static_assert(offsetof(ViPERSharedRing, writePos) == 8);
static_assert(offsetof(ViPERSharedRing, readPos) == 16);
static_assert(offsetof(ViPERSharedRing, samples) == 24);
