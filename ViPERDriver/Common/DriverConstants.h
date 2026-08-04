//ViPERDriver/Common/DriverConstants.h

#pragma once

#include <MacTypes.h>

inline constexpr const char *kViPERDeviceUID = "ViPER4Mac_VirtualDevice";
inline constexpr const char *kViPERDeviceName = "ViPER4Mac";
inline constexpr UInt32 kViPERChannelCount = 2;
inline constexpr UInt32 kViPERDefaultSampleRate = 44100;

// Loopback buffer capacity: used by ViPERIOHandler to size the TPCircularBuffer
inline constexpr UInt32 kViPERRingBufferFrames = 16384;