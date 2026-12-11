// ViPERDriver/Driver/ViPERDevice.cpp

#include "ViPERDevice.h"
#include "Common/DriverLogger.h"
#include <aspl/Stream.hpp>

ViPERDevice::ViPERDevice(std::shared_ptr<aspl::Context> context,
                         const aspl::DeviceParameters& params)
    : aspl::Device(std::move(context), params)
{
    LOG_INFO("Device",
             "ViPERDevice constructed sampleRate=%.0f channels=%u",
             params.SampleRate,
             params.ChannelCount);
}

void ViPERDevice::SetOutputStream(std::shared_ptr<aspl::Stream> stream) {
    outputStream_ = std::move(stream);
}

UInt32 ViPERDevice::GetTransportType() const {
    return kAudioDeviceTransportTypeBuiltIn;
}

OSStatus ViPERDevice::StartIOImpl(UInt32 clientID, UInt32 startCount) {
    LOG_INFO("Device", "StartIO clientID=%u startCount=%u", clientID, startCount);
    OSStatus status = aspl::Device::StartIOImpl(clientID, startCount);
    if (status != kAudioHardwareNoError) {
        LOG_ERROR("Device", "StartIO base class failed status=%d", (int)status);
    }
    return status;
}

OSStatus ViPERDevice::StopIOImpl(UInt32 clientID, UInt32 stopCount) {
    LOG_INFO("Device", "StopIO clientID=%u stopCount=%u", clientID, stopCount);
    OSStatus status = aspl::Device::StopIOImpl(clientID, stopCount);
    if (status != kAudioHardwareNoError) {
        LOG_ERROR("Device", "StopIO base class failed status=%d", (int)status);
    }
    return status;
}

OSStatus ViPERDevice::SetNominalSampleRateImpl(Float64 rate) {
    Float64 oldRate = GetNominalSampleRate();
    LOG_INFO("Device",
             "SetNominalSampleRate: requested=%.0f current=%.0f",
             rate, oldRate);

    OSStatus status = aspl::Device::SetNominalSampleRateImpl(rate);
    if (status != kAudioHardwareNoError) {
        LOG_ERROR("Device", "SetNominalSampleRate base class failed status=%d", (int)status);
        return status;
    }

    if (outputStream_) {
        AudioStreamBasicDescription physicalFormat = outputStream_->GetPhysicalFormat();
        AudioStreamBasicDescription virtualFormat = outputStream_->GetVirtualFormat();
        physicalFormat.mSampleRate = rate;
        virtualFormat.mSampleRate = rate;

        status = outputStream_->SetPhysicalFormatAsync(physicalFormat);
        if (status != kAudioHardwareNoError) {
            Device::SetNominalSampleRateImpl(oldRate);
            LOG_ERROR("Device", "SetPhysicalFormat failed status=%d", (int)status);
            return status;
        }

        status = outputStream_->SetVirtualFormatAsync(virtualFormat);
        if (status != kAudioHardwareNoError) {
            physicalFormat.mSampleRate = oldRate;
            outputStream_->SetPhysicalFormatAsync(physicalFormat);
            Device::SetNominalSampleRateImpl(oldRate);
            LOG_ERROR("Device", "SetVirtualFormat failed status=%d", (int)status);
            return status;
        }
    }

    status = SetZeroTimeStampPeriodAsync(512);
    if (status != kAudioHardwareNoError) {
        LOG_ERROR("Device", "SetZeroTimeStampPeriod failed status=%d", (int)status);
        return status;
    }

    LOG_INFO("Device", "SetNominalSampleRate: applied %.0f Hz to device and stream", rate);
    return kAudioHardwareNoError;
}

OSStatus ViPERDevice::WillDoIOOperationImpl(UInt32 clientID,
                                            UInt32 operationID,
                                            Boolean* outWillDo,
                                            Boolean* outWillDoInPlace) {
    switch (operationID) {
        case kAudioServerPlugInIOOperationMixOutput:
        case kAudioServerPlugInIOOperationWriteMix:
            *outWillDo = true;
            *outWillDoInPlace = true;
            break;
        default:
            break;
    }
    return kAudioHardwareNoError;
}
