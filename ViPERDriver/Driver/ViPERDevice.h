// ViPERDriver/Driver/ViPERDevice.h

#pragma once
#include <MacTypes.h>
#include <aspl/Device.hpp>

class ViPERDevice : public aspl::Device {
public:
    ViPERDevice(
        std::shared_ptr<aspl::Context> context, const aspl::DeviceParameters &params
    );

    void SetOutputStream(std::shared_ptr<aspl::Stream> stream);

    UInt32 GetTransportType() const override;

    OSStatus StartIOImpl(UInt32 clientID, UInt32 startCount) override;
    OSStatus StopIOImpl(UInt32 clientID, UInt32 stopCount) override;

    OSStatus SetNominalSampleRateImpl(Float64 rate) override;

    OSStatus WillDoIOOperationImpl(
        UInt32 clientID, UInt32 operationID, Boolean *outWillDo, Boolean *outWillDoInPlace
    ) override;

private:
    std::shared_ptr<aspl::Stream> outputStream_;
};