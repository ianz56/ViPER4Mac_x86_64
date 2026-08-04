// ViPER4Mac/Audio/AudioEngine+IO.swift
import AudioToolbox
import CoreAudio
import Foundation

private let logger = AppLogger(category: "AudioEngine")
private let kOutputBus: AudioUnitElement = 0

extension AudioEngine {
    
    var sharedRing: UnsafeMutablePointer<ViPERSharedRing>? {
        sharedRingPtr?.assumingMemoryBound(to: ViPERSharedRing.self)
    }
    
    // MARK: - Shared Memory
    
    @discardableResult
    func mapSharedMemory() -> Bool {
        unmapSharedMemory()
        
        let shmPath = VIPER_SHM_PATH
        let fd = Darwin.open(shmPath, O_RDWR)
        if fd < 0 {
            let err = errno
            if err == EACCES {
                lastError = "Cannot access shared memory (permission denied). Use Fix Connection."
                logger.error("mapSHM: permission denied — driver SHM file not readable by app")
            } else {
                logger.error("mapSHM: open failed errno=\(err)")
            }
            shmConnected = false
            return false
        }
        
        var st = stat()
        if fstat(fd, &st) != 0 || st.st_size < off_t(MemoryLayout<ViPERSharedRing>.size) {
            logger.error("mapSHM: file too small or stat failed")
            Darwin.close(fd)
            shmConnected = false
            return false
        }
        
        let structSize = MemoryLayout<ViPERSharedRing>.size
        guard let ptr = Darwin.mmap(nil, structSize, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0),
              ptr != MAP_FAILED else {
            Darwin.close(fd)
            logger.error("mapSHM: mmap failed errno=\(errno)")
            shmConnected = false
            return false
        }
        Darwin.close(fd)
        
        let ring = ptr.assumingMemoryBound(to: ViPERSharedRing.self)
        guard viper_shm_header_valid(ring) else {
            logger.error("mapSHM: invalid header magic=\(ring.pointee.magic) version=\(ring.pointee.version)")
            munmap(ptr, structSize)
            shmConnected = false
            return false
        }
        
        sharedRingPtr = ptr
        sharedMappedSize = structSize
        sharedRingInode = UInt64(st.st_ino)
        
        let wp = viper_shm_load_write_pos(ring)
        viper_shm_store_read_pos(ring, wp)
        shmConnected = true
        logger.info("mapSHM: SUCCESS path=\(shmPath) size=\(structSize) inode=\(sharedRingInode) wp=\(wp)")
        return true
    }
    
    /// Retries SHM mapping — driver may load slightly after the app launches.
    @discardableResult
    func mapSharedMemoryWithRetry(maxAttempts: Int = 15, delayMs: Int = 400) -> Bool {
        for attempt in 1 ... maxAttempts {
            if mapSharedMemory() { return true }
            if attempt < maxAttempts {
                logger.info("mapSHM: retry \(attempt)/\(maxAttempts - 1) in \(delayMs)ms")
                usleep(UInt32(delayMs * 1000))
            }
        }
        return false
    }
    
    /// Re-map if the driver recreated the SHM file (inode changed) or header is stale.
    @discardableResult
    func ensureSharedMemoryMapped() -> Bool {
        if sharedRingPtr == nil { return mapSharedMemory() }
        
        var st = stat()
        if stat(VIPER_SHM_PATH, &st) != 0 {
            shmConnected = false
            return false
        }
        
        if UInt64(st.st_ino) != sharedRingInode {
            logger.info("ensureSHM: inode changed — remapping")
            return mapSharedMemory()
        }
        
        if let ring = sharedRing, !viper_shm_header_valid(ring) {
            logger.info("ensureSHM: header invalid — remapping")
            return mapSharedMemory()
        }
        
        shmConnected = true
        return true
    }
    
    func unmapSharedMemory() {
        if let ptr = sharedRingPtr {
            munmap(ptr, sharedMappedSize)
            sharedRingPtr = nil
            sharedMappedSize = 0
            sharedRingInode = 0
        }
        shmConnected = false
    }
    
    // MARK: - SHM pull + DSP (runs on output render thread — no mic IOProc needed)
    
    /// Reads up to `frameCount` frames from the driver SHM ring, applies DSP and volume.
    /// Returns the number of frames written to `outBuffer` (remainder should be silence).
    func pullProcessedFrames(into outBuffer: UnsafeMutablePointer<Float>, frameCount: Int) -> Int {
        guard ensureSharedMemoryMapped(), let ring = sharedRing else { return 0 }
        
        let ch = Int(channelCount)
        let ringCapacity = Int(VIPER_SHM_RING_SAMPLES)
        let wp = Int(viper_shm_load_write_pos(ring) % UInt64(ringCapacity))
        let rp = Int(viper_shm_load_read_pos(ring) % UInt64(ringCapacity))
        let samplesBase = UnsafeMutableRawPointer(ring)
            .advanced(by: MemoryLayout<UInt32>.size * 2 + MemoryLayout<UInt64>.size * 2)
            .assumingMemoryBound(to: Float.self)
        
        let availSamples = wp >= rp ? wp - rp : ringCapacity - rp + wp
        let availFrames = availSamples / ch
        guard availFrames > 0, let tempBuf = dspTempBuffer else { return 0 }
        
        let framesToRead = min(frameCount, availFrames, dspTempBufferFrames)
        let samplesToRead = framesToRead * ch
        
        let readStart = rp
        for i in 0 ..< samplesToRead {
            tempBuf[i] = samplesBase[(readStart + i) % ringCapacity]
        }
        let newRp = (rp + samplesToRead) % ringCapacity
        viper_shm_store_read_pos(ring, UInt64(newRp))
        
        var maxSample: Float = 0.0
        for i in 0 ..< samplesToRead {
            let s = abs(tempBuf[i])
            if s > maxSample { maxSample = s }
        }
        if maxSample > 1e-6 {
            lastNonSilentTime = monotonicTimeMs()
        }
        
        if processingEnabled {
            viperBridge.processAudio(tempBuf, frameCount: UInt32(framesToRead))
        }
        
        os_unfair_lock_lock(&volumeLock)
        let vol = currentVolume
        let muted = currentlyMuted
        os_unfair_lock_unlock(&volumeLock)
        
        let linearGain: Float = muted ? 0.0 : vol
        let gain: Float = linearGain * linearGain
        if gain < 0.9999 {
            for i in 0 ..< samplesToRead {
                tempBuf[i] *= gain
            }
        }
        
        memcpy(outBuffer, tempBuf, samplesToRead * MemoryLayout<Float>.size)
        return framesToRead
    }
    
    /// Feeds the SRC staging buffer from SHM (used when sample rates differ).
    func feedSrcBufferFromSHM(maxFrames: Int) {
        guard let tempBuf = dspTempBuffer else { return }
        let pulled = pullProcessedFrames(into: tempBuf, frameCount: maxFrames)
        if pulled > 0 {
            appendToSrcBuffer(tempBuf, frameCount: pulled)
        }
    }
    
    // MARK: - Output AUHAL
    
    func setupOutputUnit() -> Bool {
        var desc = AudioComponentDescription(
            componentType: kAudioUnitType_Output,
            componentSubType: kAudioUnitSubType_HALOutput,
            componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0,
            componentFlagsMask: 0
        )
        
        guard let component = AudioComponentFindNext(nil, &desc) else {
            logger.error("setupOutputUnit: component not found")
            return false
        }
        
        var unit: AudioUnit?
        var status = AudioComponentInstanceNew(component, &unit)
        guard status == noErr, let unit else {
            logger.error("setupOutputUnit: instance err=\(status)")
            return false
        }
        
        var deviceID = outputDeviceID
        status = AudioUnitSetProperty(
            unit,
            kAudioOutputUnitProperty_CurrentDevice,
            kAudioUnitScope_Global,
            kOutputBus,
            &deviceID,
            UInt32(MemoryLayout<AudioDeviceID>.size)
        )
        if status != noErr {
            logger.error("setupOutputUnit: SetDevice err=\(status)")
            AudioComponentInstanceDispose(unit)
            return false
        }
        
        var asbd = inputASBD
        status = AudioUnitSetProperty(
            unit,
            kAudioUnitProperty_StreamFormat,
            kAudioUnitScope_Input,
            kOutputBus,
            &asbd,
            UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        )
        if status != noErr {
            logger.error("setupOutputUnit: SetStreamFormat err=\(status)")
            AudioComponentInstanceDispose(unit)
            return false
        }
        
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        var callbackStruct = AURenderCallbackStruct(
            inputProc: outputCallback,
            inputProcRefCon: selfPtr
        )
        status = AudioUnitSetProperty(
            unit,
            kAudioUnitProperty_SetRenderCallback,
            kAudioUnitScope_Input,
            kOutputBus,
            &callbackStruct,
            UInt32(MemoryLayout<AURenderCallbackStruct>.size)
        )
        if status != noErr {
            logger.error("setupOutputUnit: SetRenderCallback err=\(status)")
            AudioComponentInstanceDispose(unit)
            return false
        }
        
        status = AudioUnitInitialize(unit)
        if status != noErr {
            logger.error("setupOutputUnit: Initialize err=\(status)")
            AudioComponentInstanceDispose(unit)
            return false
        }
        
        outputUnit = unit
        return true
    }
    
    func disposeOutputUnit() {
        if let unit = outputUnit {
            AudioUnitUninitialize(unit)
            AudioComponentInstanceDispose(unit)
            outputUnit = nil
        }
    }
    
    // MARK: - AudioConverter
    
    func setupAudioConverter(inputRate: Float64, outputRate: Float64) {
        disposeAudioConverter()
        
        converterInputRate = inputRate
        converterOutputRate = outputRate
        
        if abs(inputRate - outputRate) < 1.0 {
            isConverterActive = false
            logger.info(
                "AudioConverter: rates match (\(inputRate) Hz) — direct ring path with PLL"
            )
            return
        }
        
        var srcASBD = AudioStreamBasicDescription()
        srcASBD.mSampleRate = inputRate
        srcASBD.mFormatID = kAudioFormatLinearPCM
        srcASBD.mFormatFlags =
            kAudioFormatFlagIsFloat | kAudioFormatFlagsNativeEndian | kAudioFormatFlagIsPacked
        srcASBD.mBitsPerChannel = 32
        srcASBD.mChannelsPerFrame = channelCount
        srcASBD.mBytesPerFrame = channelCount * 4
        srcASBD.mFramesPerPacket = 1
        srcASBD.mBytesPerPacket = channelCount * 4
        
        var dstASBD = srcASBD
        dstASBD.mSampleRate = outputRate
        
        let status = AudioConverterNew(&srcASBD, &dstASBD, &audioConverter)
        if status != noErr {
            logger.error("AudioConverter: New failed status=\(status)")
            isConverterActive = false
            return
        }
        
        var quality = UInt32(kAudioConverterQuality_Max)
        AudioConverterSetProperty(
            audioConverter!,
            kAudioConverterSampleRateConverterQuality,
            UInt32(MemoryLayout<UInt32>.size),
            &quality
        )
        
        isConverterActive = true
        logger.info("AudioConverter: ACTIVE \(inputRate) → \(outputRate) Hz")
    }
    
    func disposeAudioConverter() {
        if let conv = audioConverter {
            AudioConverterDispose(conv)
            audioConverter = nil
        }
        isConverterActive = false
    }
    
    // MARK: - Ring Buffer
    
    func writeToRing(_ data: UnsafePointer<Float>, frameCount: Int) {
        guard let ring = ringBuffer else { return }
        let samplesToWrite = frameCount * Int(channelCount)
        let capacity = ringCapacityFrames * Int(channelCount)
        
        os_unfair_lock_lock(&ringLock)
        
        let used = (ringWritePos - ringReadPos + capacity) % capacity
        let available = capacity - used - 1
        let actualWrite = min(samplesToWrite, available)
        
        if actualWrite < samplesToWrite {
            ringDropCount += UInt64(samplesToWrite - actualWrite)
        }
        
        for i in 0 ..< actualWrite {
            ring[(ringWritePos + i) % capacity] = data[i]
        }
        ringWritePos = (ringWritePos + actualWrite) % capacity
        os_unfair_lock_unlock(&ringLock)
    }
    
    func readFromRing(_ data: UnsafeMutablePointer<Float>, frameCount: Int) {
        guard let ring = ringBuffer else { return }
        let samplesToRead = frameCount * Int(channelCount)
        let capacity = ringCapacityFrames * Int(channelCount)
        
        os_unfair_lock_lock(&ringLock)
        let used = (ringWritePos - ringReadPos + capacity) % capacity
        if samplesToRead > used {
            let availSamples = used
            for i in 0 ..< availSamples {
                data[i] = ring[(ringReadPos + i) % capacity]
            }
            for i in availSamples ..< samplesToRead {
                data[i] = 0.0
            }
            ringReadPos = (ringReadPos + availSamples) % capacity
        } else {
            for i in 0 ..< samplesToRead {
                data[i] = ring[(ringReadPos + i) % capacity]
            }
            ringReadPos = (ringReadPos + samplesToRead) % capacity
        }
        os_unfair_lock_unlock(&ringLock)
    }
    
    func availableFrames() -> Int {
        let capacity = ringCapacityFrames * Int(channelCount)
        os_unfair_lock_lock(&ringLock)
        let available = (ringWritePos - ringReadPos + capacity) % capacity
        os_unfair_lock_unlock(&ringLock)
        return available / Int(channelCount)
    }
    
    // MARK: - SRC Buffer
    
    func appendToSrcBuffer(_ data: UnsafePointer<Float>, frameCount: Int) {
        guard let buf = srcBuffer else { return }
        let ch = Int(channelCount)
        
        os_unfair_lock_lock(&srcLock)
        let spaceFrames = srcBufferCapacity - srcBufferFrames
        let framesActual = min(frameCount, spaceFrames)
        if framesActual < frameCount {
            ringDropCount += UInt64(frameCount - framesActual)
        }
        if framesActual > 0 {
            let dstOffset = srcBufferFrames * ch
            memcpy(buf + dstOffset, data, framesActual * ch * MemoryLayout<Float>.size)
            srcBufferFrames += framesActual
        }
        os_unfair_lock_unlock(&srcLock)
    }
    
    func consumeFromSrcBuffer(
        _ outData: UnsafeMutablePointer<Float>,
        maxFrames: Int
    ) -> Int {
        guard let buf = srcBuffer else { return 0 }
        let ch = Int(channelCount)
        
        os_unfair_lock_lock(&srcLock)
        let framesActual = min(maxFrames, srcBufferFrames)
        if framesActual > 0 {
            memcpy(outData, buf, framesActual * ch * MemoryLayout<Float>.size)
            let remaining = srcBufferFrames - framesActual
            if remaining > 0 {
                memmove(buf, buf + framesActual * ch, remaining * ch * MemoryLayout<Float>.size)
            }
            srcBufferFrames = remaining
        }
        os_unfair_lock_unlock(&srcLock)
        return framesActual
    }
    
    func srcBufferAvailableFrames() -> Int {
        os_unfair_lock_lock(&srcLock)
        let f = srcBufferFrames
        os_unfair_lock_unlock(&srcLock)
        return f
    }
}

private let outputCallback: AURenderCallback = {
    inRefCon, _, _, _, inNumberFrames, ioData -> OSStatus in
    let engine = Unmanaged<AudioEngine>.fromOpaque(inRefCon).takeUnretainedValue()
    engine.outputCallbackCount += 1
    
    guard let ioData else { return noErr }
    let abl = UnsafeMutableAudioBufferListPointer(ioData)
    guard let firstBuffer = abl.first, let dataPtr = firstBuffer.mData else { return noErr }
    
    let floatPtr = dataPtr.assumingMemoryBound(to: Float.self)
    let frameCount = Int(inNumberFrames)
    let byteCount = Int(firstBuffer.mDataByteSize)
    
    if engine.isConverterActive {
        while engine.srcBufferAvailableFrames() < frameCount + 512 {
            engine.feedSrcBufferFromSHM(maxFrames: 512)
            if engine.srcBufferAvailableFrames() == 0 { break }
        }
        
        let avail = engine.srcBufferAvailableFrames()
        if avail < frameCount {
            memset(dataPtr, 0, byteCount)
            return noErr
        }
        
        if let conv = engine.audioConverter {
            var outputABL = AudioBufferList()
            outputABL.mNumberBuffers = 1
            withUnsafeMutablePointer(to: &outputABL.mBuffers) { bufPtr in
                bufPtr.pointee.mNumberChannels = engine.channelCount
                bufPtr.pointee.mDataByteSize = UInt32(byteCount)
                bufPtr.pointee.mData = dataPtr
            }
            
            var outputFrames = UInt32(frameCount)
            let selfPtr = Unmanaged.passUnretained(engine).toOpaque()
            let status = AudioConverterFillComplexBuffer(
                conv,
                converterDataProc,
                selfPtr,
                &outputFrames,
                &outputABL,
                nil
            )
            if status != noErr && status != -1 {
                memset(dataPtr, 0, byteCount)
            }
        }
    } else {
        guard let tempBuf = engine.dspTempBuffer else {
            memset(dataPtr, 0, byteCount)
            return noErr
        }
        
        let pulled = engine.pullProcessedFrames(into: tempBuf, frameCount: frameCount)
        if pulled >= frameCount {
            memcpy(dataPtr, tempBuf, byteCount)
        } else if pulled > 0 {
            let partialBytes = pulled * Int(engine.channelCount) * MemoryLayout<Float>.size
            memcpy(dataPtr, tempBuf, partialBytes)
            memset(dataPtr.advanced(by: partialBytes), 0, byteCount - partialBytes)
        } else {
            memset(dataPtr, 0, byteCount)
        }
    }
    
    return noErr
}

private let converterDataProc: AudioConverterComplexInputDataProc = {
    converter, ioNumberDataPackets, ioData, outDataPacketDescription, inUserData
    -> OSStatus in
    
    guard let inUserData else {
        ioNumberDataPackets.pointee = 0
        return -1
    }
    
    let engine = Unmanaged<AudioEngine>.fromOpaque(inUserData).takeUnretainedValue()
    let ch = Int(engine.channelCount)
    let requestedFrames = Int(ioNumberDataPackets.pointee)
    
    guard let srcBuf = engine.srcBuffer else {
        ioNumberDataPackets.pointee = 0
        return -1
    }
    
    let availFrames = engine.srcBufferAvailableFrames()
    let framesToProvide = min(requestedFrames, availFrames)
    
    if framesToProvide == 0 {
        ioNumberDataPackets.pointee = 0
        return -1
    }
    
    let byteCount = framesToProvide * ch * MemoryLayout<Float>.size
    _ = engine.consumeFromSrcBuffer(srcBuf, maxFrames: framesToProvide)
    
    let abl = UnsafeMutableAudioBufferListPointer(ioData)
    if !abl.isEmpty {
        abl[0].mNumberChannels = UInt32(ch)
        abl[0].mDataByteSize = UInt32(byteCount)
        abl[0].mData = UnsafeMutableRawPointer(srcBuf)
    }
    
    ioNumberDataPackets.pointee = UInt32(framesToProvide)
    return noErr
}
