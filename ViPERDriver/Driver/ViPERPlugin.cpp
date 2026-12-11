// ViPERDriver/Driver/ViPERPlugin.cpp

#include "Common/DriverConstants.h"
#include "Common/DriverLogger.h"
#include "ViPERDevice.h"
#include "ViPERIOHandler.h"

#include <CoreAudio/AudioServerPlugIn.h>
#include <CoreFoundation/CoreFoundation.h>
#include <aspl/Context.hpp>
#include <aspl/Driver.hpp>
#include <aspl/MuteControl.hpp>
#include <aspl/Plugin.hpp>
#include <aspl/Stream.hpp>
#include <aspl/VolumeControl.hpp>

#if defined(__x86_64__)
#include <pmmintrin.h>
#include <xmmintrin.h>
static void enableFlushToZero() {
    _MM_SET_FLUSH_ZERO_MODE(_MM_FLUSH_ZERO_ON);
    _MM_SET_DENORMALS_ZERO_MODE(_MM_DENORMALS_ZERO_ON);
}
#else
static void enableFlushToZero() {}
#endif

static std::shared_ptr<aspl::Driver> s_driver;

extern "C" void *ViPER4Mac_Create(CFAllocatorRef allocator, CFUUIDRef typeUUID) {
    (void) allocator;

    LOG_INFO("Plugin", "ViPER4Mac_Create called");

    if (!CFEqual(typeUUID, kAudioServerPlugInTypeUUID)) {
        CFStringRef desc = CFCopyDescription(typeUUID);
        if (desc) {
            char buf[256];
            CFStringGetCString(desc, buf, sizeof(buf), kCFStringEncodingUTF8);
            LOG_ERROR(
                "Plugin", "Wrong typeUUID: %s (expected kAudioServerPlugInTypeUUID)", buf
            );
            CFRelease(desc);
        } else {
            LOG_ERROR("Plugin", "Wrong typeUUID (could not describe)");
        }
        return nullptr;
    }

    LOG_INFO("Plugin", "typeUUID matches kAudioServerPlugInTypeUUID — proceeding");

    enableFlushToZero();

    const Float64 initialRate = kViPERDefaultSampleRate;

    LOG_INFO("Plugin", "Creating context and IOHandler");
    auto context = std::make_shared<aspl::Context>();
    auto ioHandler = std::make_shared<ViPERIOHandler>();

    aspl::DeviceParameters deviceParams;
    deviceParams.Name = kViPERDeviceName;
    deviceParams.DeviceUID = kViPERDeviceUID;
    deviceParams.SampleRate = initialRate;
    deviceParams.ChannelCount = kViPERChannelCount;
    deviceParams.CanBeDefault = true;
    deviceParams.CanBeDefaultForSystemSounds = true;
    deviceParams.Latency = 0;
    deviceParams.SafetyOffset = 0;
    deviceParams.ZeroTimeStampPeriod = 512;
    deviceParams.ClockIsStable = true;

    LOG_INFO(
        "Plugin",
        "DeviceParams: name=%s uid=%s rate=%.0f ch=%u period=%u",
        kViPERDeviceName,
        kViPERDeviceUID,
        initialRate,
        kViPERChannelCount,
        deviceParams.ZeroTimeStampPeriod
    );

    auto device = std::make_shared<ViPERDevice>(context, deviceParams);
    device->SetIOHandler(ioHandler);
    LOG_INFO("Plugin", "Device created, IOHandler attached");

    AudioStreamBasicDescription format = {};
    format.mSampleRate = initialRate;
    format.mFormatID = kAudioFormatLinearPCM;
    format.mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagsNativeEndian
                          | kAudioFormatFlagIsPacked;
    format.mBitsPerChannel = 32;
    format.mChannelsPerFrame = kViPERChannelCount;
    format.mBytesPerFrame = kViPERChannelCount * sizeof(Float32);
    format.mFramesPerPacket = 1;
    format.mBytesPerPacket = kViPERChannelCount * sizeof(Float32);

    LOG_INFO(
        "Plugin",
        "StreamFormat: rate=%.0f fmt=LinearPCM float32 ch=%u bpf=%u",
        initialRate,
        kViPERChannelCount,
        format.mBytesPerFrame
    );

    aspl::StreamParameters outputStreamParams;
    outputStreamParams.Direction = aspl::Direction::Output;
    outputStreamParams.Format = format;
    auto outputStream = device->AddStreamAsync(outputStreamParams);
    device->SetOutputStream(outputStream);
    LOG_INFO("Plugin", "Output stream added");

    const std::vector<Float64> rates = {44100.0, 48000.0, 88200.0, 96000.0};
    std::vector<AudioValueRange> availableRates;
    std::vector<AudioStreamRangedDescription> availableFormats;
    availableRates.reserve(rates.size());
    availableFormats.reserve(rates.size());
    for (const Float64 rate : rates) {
        availableRates.push_back({rate, rate});
        AudioStreamRangedDescription rangedFormat = {};
        rangedFormat.mFormat = format;
        rangedFormat.mFormat.mSampleRate = rate;
        rangedFormat.mSampleRateRange = {rate, rate};
        availableFormats.push_back(rangedFormat);
    }

    device->SetAvailableSampleRatesAsync(availableRates);
    outputStream->SetAvailablePhysicalFormatsAsync(availableFormats);
    outputStream->SetAvailableVirtualFormatsAsync(availableFormats);
    LOG_INFO("Plugin", "Available sample rates set: 44100, 48000, 88200, 96000");

    device->AddVolumeControlAsync(kAudioObjectPropertyScopeOutput);
    device->AddMuteControlAsync(kAudioObjectPropertyScopeOutput);
    LOG_INFO("Plugin", "Volume + Mute controls added");

    auto plugin = std::make_shared<aspl::Plugin>(context);
    plugin->AddDevice(device);
    LOG_INFO("Plugin", "Device added to plugin");

    s_driver = std::make_shared<aspl::Driver>(context, plugin);

    void *ref = s_driver->GetReference();
    LOG_INFO(
        "Plugin",
        "ViPER4Mac_Create COMPLETE: initialRate=%.0f period=%u ref=%p",
        initialRate,
        static_cast<UInt32>(initialRate),
        ref
    );

    return ref;
}