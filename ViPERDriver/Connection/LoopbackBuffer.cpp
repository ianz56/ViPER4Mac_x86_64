// ViPERDriver/Connection/LoopbackBuffer.cpp

#include "LoopbackBuffer.h"
#include "Common/DriverLogger.h"

LoopbackBuffer::LoopbackBuffer(uint32_t capacityBytes) {
    LOG_INFO("Loopback", "Initializing TPCircularBuffer capacity=%u bytes", capacityBytes);
    TPCircularBufferInit(&ring_, capacityBytes);
}

LoopbackBuffer::~LoopbackBuffer() {
    LOG_INFO("Loopback", "Cleanup TPCircularBuffer");
    TPCircularBufferCleanup(&ring_);
}

void LoopbackBuffer::produce(const void* bytes, uint32_t bytesCount) {
    TPCircularBufferProduceBytes(&ring_, bytes, bytesCount);
}

bool LoopbackBuffer::consume(void* bytes, uint32_t bytesCount) {
    uint32_t availableBytes = 0;
    void* head = TPCircularBufferTail(&ring_, &availableBytes);

    if (head && availableBytes >= bytesCount) {
        memcpy(bytes, head, bytesCount);
        TPCircularBufferConsume(&ring_, bytesCount);
        return true;
    }

    uint64_t count = ++underrunCount_;
    if (count <= 5 || count % 1000 == 0) {
        LOG_WARN("Loopback", "Underrun #%llu: need=%u avail=%u",
                 count, bytesCount, availableBytes);
    }
    return false;
}