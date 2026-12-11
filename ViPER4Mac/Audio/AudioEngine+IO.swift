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
    
    func startSharedMemoryMonitor() {
        stopSharedMemoryMonitor()
        let timer = DispatchSource.makeTimerSource(queue: deviceSwitchQueue)
        timer.schedule(deadline: .now() + 1, repeating: 1)
        var diagnosticTicks = 0
        timer.setEventHandler { [weak self] in
            guard let self, self.isRunning else { return }
            diagnosticTicks += 1
            if diagnosticTicks % 30 == 0 {
                self.logAudioBufferDiagnostics()
            }
            var st = stat()
            let statStatus = stat(VIPER_SHM_PATH, &st)
            guard statStatus != 0 || UInt64(st.st_ino) != self.sharedRingInode else { return }

            guard let unit = self.outputUnit else { return }
            logger.warning("Shared-memory ring changed; remapping outside the render callback")
            AudioOutputUnitStop(unit)
            self.unmapSharedMemory()
            let mapped = self.mapSharedMemory()
            if !mapped {
                self.lastError = "Shared-memory ring remap failed"
                logger.error(self.lastError!)
                return
            }

            let status = AudioOutputUnitStart(unit)
            if status != noErr {
                self.failOutputReconfiguration(
                    "AudioOutputUnitStart after ring remap failed: \(status)"
                )
            } else {
                self.lastError = nil
            }
        }
        sharedMemoryMonitor = timer
        timer.resume()
    }

    func stopSharedMemoryMonitor() {
        sharedMemoryMonitor?.cancel()
        sharedMemoryMonitor = nil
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
        guard let ring = sharedRing else { return 0 }
        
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
            _ = viperBridge.processAudio(tempBuf, frameCount: UInt32(framesToRead))
        }
        
        if os_unfair_lock_trylock(&volumeLock) {
            renderVolume = currentVolume
            renderMuted = currentlyMuted
            os_unfair_lock_unlock(&volumeLock)
        }
        
        let linearGain: Float = renderMuted ? 0.0 : renderVolume
        let gain: Float = linearGain * linearGain
        if gain < 0.9999 {
            for i in 0 ..< samplesToRead {
                tempBuf[i] *= gain
            }
        }
        
        if outBuffer != tempBuf {
            memcpy(outBuffer, tempBuf, samplesToRead * MemoryLayout<Float>.size)
        }
        return framesToRead
    }

    func logAudioBufferDiagnostics() {
        var occupancyFrames = 0
        if let ring = sharedRing {
            let capacity = Int(VIPER_SHM_RING_SAMPLES)
            let writePos = Int(viper_shm_load_write_pos(ring) % UInt64(capacity))
            let readPos = Int(viper_shm_load_read_pos(ring) % UInt64(capacity))
            let sampleCount = writePos >= readPos
                ? writePos - readPos
                : capacity - readPos + writePos
            occupancyFrames = sampleCount / Int(channelCount)
        }
        logger.info(
            "Audio runtime: ringOccupancy=\(occupancyFrames)/\(VIPER_SHM_RING_FRAMES) frames underruns=\(viperBridge.getUnderrunCount()) DSP processed=\(viperBridge.getProcessedBlockCount()) lockBypassed=\(viperBridge.getBypassedBlockCount())"
        )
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
    
    func logAudioFormatDiagnostics(stage: String) {
        let virtualRate = getSampleRate(for: inputDeviceID)
        let outputRate = getSampleRate(for: outputDeviceID)
        logger.info(
            "Audio formats (\(stage)): virtualDevice=\(inputDeviceID) nominal=\(virtualRate) Hz; physicalDevice=\(outputDeviceID) name=\(getDeviceName(outputDeviceID)) nominal=\(outputRate) Hz"
        )

        for (deviceID, label) in [(inputDeviceID, "virtual"), (outputDeviceID, "physical")] {
            for format in getOutputStreamFormats(for: deviceID) {
                logger.info(
                    "Audio formats (\(stage)): \(label) stream=\(format.streamID) physical={\(describeAudioFormat(format.physical))} virtual={\(describeAudioFormat(format.virtual))}"
                )
            }
        }

        guard let unit = outputUnit else { return }
        var clientFormat = AudioStreamBasicDescription()
        var dataSize = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        let status = AudioUnitGetProperty(
            unit,
            kAudioUnitProperty_StreamFormat,
            kAudioUnitScope_Input,
            kOutputBus,
            &clientFormat,
            &dataSize
        )
        if status == noErr {
            logger.info(
                "Audio formats (\(stage)): AUHAL client={\(describeAudioFormat(clientFormat))} DSP=\(viperBridge.getSamplingRate()) Hz"
            )
        } else {
            logger.error("Audio formats (\(stage)): AUHAL client format query failed status=\(status)")
        }
    }

    // MARK: - AudioConverter
    
    func setupAudioConverter(inputRate: Float64, outputRate: Float64) -> Bool {
        disposeAudioConverter()
        
        converterInputRate = inputRate
        converterOutputRate = outputRate

        guard inputRate.isFinite, inputRate > 0, outputRate.isFinite, outputRate > 0 else {
            lastError = "Cannot configure audio conversion with an invalid sample rate."
            logger.error(lastError!)
            return false
        }
        
        if abs(inputRate - outputRate) < 1.0 {
            isConverterActive = false
            logger.info("AudioConverter: rates match (\(inputRate) Hz) — direct ring path")
            return true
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
            lastError = "AudioConverter initialization failed: \(status)"
            logger.error(lastError!)
            isConverterActive = false
            return false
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
        return true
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
    }
    
    func consumeFromSrcBuffer(
        _ outData: UnsafeMutablePointer<Float>,
        maxFrames: Int
    ) -> Int {
        guard let buf = srcBuffer else { return 0 }
        let ch = Int(channelCount)
        
        let framesActual = min(maxFrames, srcBufferFrames)
        if framesActual > 0 {
            memcpy(outData, buf, framesActual * ch * MemoryLayout<Float>.size)
            let remaining = srcBufferFrames - framesActual
            if remaining > 0 {
                memmove(buf, buf + framesActual * ch, remaining * ch * MemoryLayout<Float>.size)
            }
            srcBufferFrames = remaining
        }
        return framesActual
    }
    
    func srcBufferAvailableFrames() -> Int {
        srcBufferFrames
    }
}

private let outputCallback: AURenderCallback = {
    inRefCon, _, _, _, inNumberFrames, ioData -> OSStatus in
    let engine = Unmanaged<AudioEngine>.fromOpaque(inRefCon).takeUnretainedValue()
    engine.outputCallbackCount += 1
    
    guard let ioData else { return noErr }
    let abl = UnsafeMutableAudioBufferListPointer(ioData)
    guard let firstBuffer = abl.first, let dataPtr = firstBuffer.mData else { return noErr }
    
    let frameCount = Int(inNumberFrames)
    let byteCount = Int(firstBuffer.mDataByteSize)
    
    if engine.isConverterActive {
        let rateRatio = engine.converterInputRate / engine.converterOutputRate
        guard rateRatio.isFinite, rateRatio > 0 else {
            memset(dataPtr, 0, byteCount)
            engine.viperBridge.recordAudioUnderrun()
            return noErr
        }
        let requiredInputFramesValue = ceil(Double(frameCount) * rateRatio)
        guard requiredInputFramesValue.isFinite,
              requiredInputFramesValue > 0,
              requiredInputFramesValue <= Double(engine.srcBufferCapacity)
        else {
            memset(dataPtr, 0, byteCount)
            engine.viperBridge.recordAudioUnderrun()
            return noErr
        }
        let requiredInputFrames = Int(requiredInputFramesValue)
        guard requiredInputFrames > 0,
              requiredInputFrames <= engine.srcBufferCapacity
        else {
            memset(dataPtr, 0, byteCount)
            engine.viperBridge.recordAudioUnderrun()
            return noErr
        }

        let targetInputFrames = min(engine.srcBufferCapacity, requiredInputFrames + 512)
        while engine.srcBufferAvailableFrames() < targetInputFrames {
            let previousFrames = engine.srcBufferAvailableFrames()
            engine.feedSrcBufferFromSHM(maxFrames: 512)
            if engine.srcBufferAvailableFrames() <= previousFrames { break }
        }
        
        let avail = engine.srcBufferAvailableFrames()
        if avail < requiredInputFrames {
            memset(dataPtr, 0, byteCount)
            engine.viperBridge.recordAudioUnderrun()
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
                engine.viperBridge.recordAudioUnderrun()
            } else if outputFrames < UInt32(frameCount) {
                let producedBytes = Int(outputFrames) * Int(engine.channelCount)
                    * MemoryLayout<Float>.size
                memset(dataPtr.advanced(by: producedBytes), 0, byteCount - producedBytes)
                engine.viperBridge.recordAudioUnderrun()
            }
        }
    } else {
        guard let tempBuf = engine.dspTempBuffer else {
            memset(dataPtr, 0, byteCount)
            return noErr
        }
        
        let pulled = engine.pullProcessedFrames(into: tempBuf, frameCount: frameCount)
        if pulled < frameCount {
            engine.viperBridge.recordAudioUnderrun()
        }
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
    
    guard let converterBuffer = engine.converterInputBuffer else {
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
    _ = engine.consumeFromSrcBuffer(converterBuffer, maxFrames: framesToProvide)
    
    let abl = UnsafeMutableAudioBufferListPointer(ioData)
    if !abl.isEmpty {
        abl[0].mNumberChannels = UInt32(ch)
        abl[0].mDataByteSize = UInt32(byteCount)
        abl[0].mData = UnsafeMutableRawPointer(converterBuffer)
    }
    
    ioNumberDataPackets.pointee = UInt32(framesToProvide)
    return noErr
}

private func describeAudioFormat(_ format: AudioStreamBasicDescription) -> String {
    "\(format.mSampleRate) Hz, \(format.mChannelsPerFrame) ch, "
        + "\(format.mBitsPerChannel)-bit, flags=0x\(String(format.mFormatFlags, radix: 16))"
}
