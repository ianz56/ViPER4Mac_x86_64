// ViPER4Mac/Bridge/ViPERBridge.mm

#import "ViPERBridge.h"
#include "viper/ViPER.h"
#include <os/lock.h>
#include <atomic>
#include <cstring>
#include <vector>

namespace {
constexpr size_t kInitialProcessBufferSamples = 16384 * 2;
}

@implementation ViPERBridge {
  ViPER _engine;
  os_unfair_lock _lock;
  std::vector<float> _processBuffer;
  std::atomic<bool> _processingEnabled;
  std::atomic<uint64_t> _processedBlockCount;
  std::atomic<uint64_t> _bypassedBlockCount;
  std::atomic<uint64_t> _disabledBlockCount;
  std::atomic<uint64_t> _underrunCount;
}

- (instancetype)init {
  self = [super init];
  if (self) {
    _lock = OS_UNFAIR_LOCK_INIT;
    _processBuffer.resize(kInitialProcessBufferSamples);
    _processingEnabled.store(true, std::memory_order_relaxed);
    _processedBlockCount.store(0, std::memory_order_relaxed);
    _bypassedBlockCount.store(0, std::memory_order_relaxed);
    _disabledBlockCount.store(0, std::memory_order_relaxed);
    _underrunCount.store(0, std::memory_order_relaxed);
  }
  return self;
}

- (BOOL)processAudio:(float *)buffer frameCount:(uint32_t)frameCount {
  if (buffer == nullptr || frameCount == 0) {
    return NO;
  }
  if (!_processingEnabled.load(std::memory_order_relaxed)) {
    _disabledBlockCount.fetch_add(1, std::memory_order_relaxed);
    return NO;
  }

  // Try-lock: if UI is updating params, pass audio through unprocessed rather
  // than blocking the realtime thread.
  if (!os_unfair_lock_trylock(&_lock)) {
    _bypassedBlockCount.fetch_add(1, std::memory_order_relaxed);
    return NO;
  }
  const size_t requiredSamples = static_cast<size_t>(frameCount) * 2;
  if (_processBuffer.size() < requiredSamples) {
    _processBuffer.resize(requiredSamples);
  }
  std::memcpy(_processBuffer.data(), buffer, requiredSamples * sizeof(float));
  _engine.process(_processBuffer, frameCount);
  std::memcpy(buffer, _processBuffer.data(), requiredSamples * sizeof(float));
  os_unfair_lock_unlock(&_lock);
  _processedBlockCount.fetch_add(1, std::memory_order_relaxed);
  return YES;
}

- (void)setProcessingEnabled:(BOOL)enabled {
  _processingEnabled.store(enabled, std::memory_order_relaxed);
}

- (void)recordAudioUnderrun {
  _underrunCount.fetch_add(1, std::memory_order_relaxed);
}

- (uint64_t)getProcessedBlockCount {
  return _processedBlockCount.load(std::memory_order_relaxed);
}

- (uint64_t)getBypassedBlockCount {
  return _bypassedBlockCount.load(std::memory_order_relaxed);
}

- (uint64_t)getDisabledBlockCount {
  return _disabledBlockCount.load(std::memory_order_relaxed);
}

- (uint64_t)getUnderrunCount {
  return _underrunCount.load(std::memory_order_relaxed);
}

- (void)setParameter:(int)param
              value1:(int)v1
              value2:(int)v2
              value3:(int)v3
              value4:(int)v4 {
  os_unfair_lock_lock(&_lock);
  _engine.DispatchCommand(param, v1, v2, v3, v4, 0, nullptr);
  os_unfair_lock_unlock(&_lock);
}

- (void)setParameterWithData:(int)param data:(NSData *)data {
  os_unfair_lock_lock(&_lock);
  if (data.length == 8192) {
    const uint8_t *bytes = static_cast<const uint8_t *>(data.bytes);
    int value1 = *reinterpret_cast<const int *>(bytes);
    uint32_t arrSize = *reinterpret_cast<const uint32_t *>(bytes + sizeof(int));
    signed char *arr =
        const_cast<signed char *>(reinterpret_cast<const signed char *>(
            bytes + sizeof(int) + sizeof(uint32_t)));
    _engine.DispatchCommand(param, value1, 0, 0, 0, arrSize, arr);
  } else if (data.length == 256 || data.length == 1024) {
    const uint8_t *bytes = static_cast<const uint8_t *>(data.bytes);
    uint32_t arrSize = *reinterpret_cast<const uint32_t *>(bytes);
    signed char *arr = const_cast<signed char *>(
        reinterpret_cast<const signed char *>(bytes + sizeof(uint32_t)));
    _engine.DispatchCommand(param, 0, 0, 0, 0, arrSize, arr);
  } else {
    _engine.DispatchCommand(param, 0, 0, 0, 0, (uint32_t)data.length,
                            (signed char *)data.bytes);
  }
  os_unfair_lock_unlock(&_lock);
}

- (void)setSamplingRate:(uint32_t)rate {
  os_unfair_lock_lock(&_lock);
  if (_engine.GetSamplingRate() != rate) {
    _engine.SetSamplingRate(rate);
    _engine.resetAllEffects();
  }
  os_unfair_lock_unlock(&_lock);
}

- (uint32_t)getSamplingRate {
  os_unfair_lock_lock(&_lock);
  uint32_t rate = _engine.GetSamplingRate();
  os_unfair_lock_unlock(&_lock);
  return rate;
}

- (uint64_t)getProcessTimeMs {
  os_unfair_lock_lock(&_lock);
  uint64_t t = _engine.GetProcessTimeMs();
  os_unfair_lock_unlock(&_lock);
  return t;
}

- (uint32_t)getConvolverKernelID {
  os_unfair_lock_lock(&_lock);
  uint32_t kid = _engine.GetConvolverKernelID();
  os_unfair_lock_unlock(&_lock);
  return kid;
}

@end
