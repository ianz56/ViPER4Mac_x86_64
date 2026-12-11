// ViPER4Mac/Audio/AudioEngine+DeviceChange.swift
import CoreAudio
import Foundation
import AudioToolbox

private let logger = AppLogger(category: "AudioEngine")

extension AudioEngine {
    
    // MARK: - Device Change Handling
    
    func installDeviceListListener() {
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        
        if !deviceListenerInstalled {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            let status = AudioObjectAddPropertyListener(
                AudioObjectID(kAudioObjectSystemObject),
                &addr,
                engineDeviceChangedCallback,
                selfPtr
            )
            if status == noErr {
                deviceListenerInstalled = true
            } else {
                logger.error("Failed to install default device listener: \(status)")
            }
        }
        
        if !deviceListChangedListenerInstalled {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDevices,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            let status = AudioObjectAddPropertyListener(
                AudioObjectID(kAudioObjectSystemObject),
                &addr,
                engineDeviceListChangedCallback,
                selfPtr
            )
            if status == noErr {
                deviceListChangedListenerInstalled = true
            } else {
                logger.error("Failed to install device list listener: \(status)")
            }
        }
        
        logger.info("Engine device listeners installed")
    }
    
    func removeDeviceListListener() {
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        
        if deviceListenerInstalled {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListener(
                AudioObjectID(kAudioObjectSystemObject),
                &addr,
                engineDeviceChangedCallback,
                selfPtr
            )
            deviceListenerInstalled = false
        }
        
        if deviceListChangedListenerInstalled {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDevices,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListener(
                AudioObjectID(kAudioObjectSystemObject),
                &addr,
                engineDeviceListChangedCallback,
                selfPtr
            )
            deviceListChangedListenerInstalled = false
        }
    }
    
    func handleDefaultDeviceChanged() {
        guard isRunning, !settingDevice else { return }
        let newDefault = getDefaultOutputDevice()
        let viperUID = viperDeviceUID as String
        let newIsViper = getDeviceUID(newDefault) == viperUID
        
        if !newIsViper {
            if processingEnabled {
                userBypassedViPERRouting = true
                if newDefault != kAudioObjectUnknown {
                    restoreRealDeviceVolume(for: newDefault)
                }
                restoreRealDeviceVolume()
                logger.info("User chose non-ViPER system output — not reclaiming ViPER")
            }
            return
        }
        
        userBypassedViPERRouting = false
        
        if processingEnabled {
            captureRealDeviceVolume()
            applyViPERHardwareVolumePolicy()
            if let preferred = findPreferredPhysicalOutput(), preferred != outputDeviceID {
                switchOutputDevice(to: preferred)
            }
            return
        }
        
        guard let fallback = findRealOutputDevice() else {
            lastError = "No fallback output found"
            logger.error(lastError!)
            return
        }
        if fallback == outputDeviceID { return }
        switchOutputDevice(to: fallback)
    }
    
    func handleDeviceListChanged() {
        guard isRunning, !settingDevice else { return }
        
        let viperUID = viperDeviceUID as String
        let allDevices = getAllDeviceIDs()
        let outputStillExists =
            allDevices.contains(outputDeviceID)
            && hasOutputStreams(outputDeviceID)
            && getDeviceUID(outputDeviceID) != viperUID
            && isDeviceAlive(outputDeviceID)
        
        if !outputStillExists {
            guard let fallback = findRealOutputDevice() else {
                lastError = "Device disappeared but no fallback output found"
                logger.error(lastError!)
                refreshTrackedOutputDevices()
                return
            }
            logger.info(
                "Output device disappeared: \(getDeviceName(outputDeviceID)) -> \(getDeviceName(fallback))"
            )
            refreshTrackedOutputDevices()
            switchOutputDevice(to: fallback)
            return
        }
        
        if !userBypassedViPERRouting,
           let preferred = findPreferredPhysicalOutput(),
           preferred != outputDeviceID
        {
            switchOutputDevice(to: preferred)
        }
        
        refreshTrackedOutputDevices()
    }
    
    func switchOutputDevice(to newDevice: AudioDeviceID) {
        deviceSwitchQueue.async { [weak self] in
            self?.performSwitchOutputDevice(to: newDevice)
        }
    }
    
    private func performSwitchOutputDevice(to newDevice: AudioDeviceID) {
        guard isRunning else { return }
        if deviceSwitchInProgress { return }
        deviceSwitchInProgress = true
        defer { deviceSwitchInProgress = false }
        lastError = nil
        
        let oldName = getDeviceName(outputDeviceID)
        let newName = getDeviceName(newDevice)
        let newOutputRate = getSampleRate(for: newDevice)
        guard newOutputRate > 0 else {
            lastError = "Could not read the sample rate for \(newName)"
            logger.error(lastError!)
            return
        }
        logger.info("Switching output: \(oldName) -> \(newName)")
        
        if outputDeviceID != kAudioObjectUnknown {
            restoreRealDeviceVolume()
        }
        
        suspendIOProcForReconfiguration()
        defer { resumeIOProcAfterReconfiguration() }
        
        if let unit = outputUnit {
            AudioOutputUnitStop(unit)
        }
        disposeOutputUnit()
        disposeAudioConverter()
        
        outputDeviceID = newDevice
        
        let matchedRate = matchSampleRates()
        guard matchedRate > 0 else {
            failOutputReconfiguration(
                lastError ?? "Could not determine a synchronized virtual stream format."
            )
            return
        }
        viperBridge.setSamplingRate(UInt32(matchedRate))
        inputASBD.mSampleRate = newOutputRate
        
        inputBufferFrameSize = getBufferFrameSize(for: inputDeviceID)
        
        let outputRate = newOutputRate
        guard setupAudioConverter(inputRate: matchedRate, outputRate: outputRate) else {
            failOutputReconfiguration(lastError ?? "AudioConverter initialization failed")
            return
        }
        
        guard setupOutputUnit() else {
            failOutputReconfiguration("Failed to setup output unit for \(newName)")
            return
        }
        logAudioFormatDiagnostics(stage: "output switch")
        
        os_unfair_lock_lock(&ringLock)
        ringWritePos = 0
        ringReadPos = 0
        os_unfair_lock_unlock(&ringLock)
        srcBufferFrames = 0

        let status = AudioOutputUnitStart(outputUnit!)
        if status != noErr {
            disposeOutputUnit()
            failOutputReconfiguration("Failed to start output unit: \(status)")
            return
        }
        
        if processingEnabled && !userBypassedViPERRouting {
            settingDevice = true
            captureRealDeviceVolume()
            applyViPERHardwareVolumePolicy()
            _ = setDefaultOutputDevice(inputDeviceID)
            _ = setDefaultSystemOutputDevice(inputDeviceID)
            settingDevice = false
        }

        DispatchQueue.main.async { [weak self] in
            self?.onOutputDeviceChanged?()
        }
        logger.info(
            "Output re-routed to \(newName) matchedRate=\(matchedRate) outputRate=\(outputRate) converter=\(isConverterActive)"
        )
    }

    func failOutputReconfiguration(_ message: String) {
        lastError = message
        logger.error(message)
        stopSharedMemoryMonitor()
        isRunning = false
        disposeOutputUnit()
        disposeAudioConverter()
        removeDeviceListListener()
        removeVolumeListeners()
        unmapSharedMemory()
        settingDevice = true
        _ = setDefaultOutputDevice(outputDeviceID)
        _ = setDefaultSystemOutputDevice(outputDeviceID)
        settingDevice = false
    }
    
    @discardableResult
    func matchSampleRates() -> Float64 {
        let outputRate = getSampleRate(for: outputDeviceID)
        let currentVirtualRate = getSampleRate(for: inputDeviceID)
        
        logger.info("matchSampleRates: outputRate=\(outputRate) currentVirtualRate=\(currentVirtualRate)")
        guard outputRate > 0, currentVirtualRate > 0 else {
            lastError = "Unable to read a valid virtual or physical nominal sample rate."
            logger.error(lastError!)
            return 0
        }

        var targetStreamRate = currentVirtualRate
        if abs(currentVirtualRate - outputRate) < 1.0 {
            logger.info("matchSampleRates: nominal rates already match at \(outputRate)")
            targetStreamRate = outputRate
        } else {
            var propAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyNominalSampleRate,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var rate = outputRate
            let setStatus = AudioObjectSetPropertyData(
                inputDeviceID, &propAddr, 0, nil,
                UInt32(MemoryLayout<Float64>.size), &rate
            )
            if setStatus != noErr {
                logger.error("matchSampleRates: SetPropertyData failed status=\(setStatus)")
            } else {
                targetStreamRate = outputRate
            }
        }

        var streamFormats: [(streamID: AudioStreamID, physical: AudioStreamBasicDescription, virtual: AudioStreamBasicDescription)] = []
        let initialDeadline = Date().addingTimeInterval(0.25)
        while Date() < initialDeadline {
            streamFormats = getOutputStreamFormats(for: inputDeviceID)
            if !streamFormats.isEmpty,
               streamFormats.allSatisfy({ abs($0.physical.mSampleRate - targetStreamRate) < 1.0
                   && abs($0.virtual.mSampleRate - targetStreamRate) < 1.0 })
            {
                break
            }
            Thread.sleep(forTimeInterval: 0.02)
        }

        if streamFormats.contains(where: {
            abs($0.physical.mSampleRate - targetStreamRate) >= 1.0
                || abs($0.virtual.mSampleRate - targetStreamRate) >= 1.0
        }) {
            logger.warning(
                "matchSampleRates: nominal rate is \(targetStreamRate) Hz but stream formats differ; requesting stream-format synchronization"
            )
            for stream in streamFormats {
                var physical = stream.physical
                physical.mSampleRate = targetStreamRate
                var virtual = stream.virtual
                virtual.mSampleRate = targetStreamRate
                _ = setStreamFormat(
                    physical,
                    for: stream.streamID,
                    selector: kAudioStreamPropertyPhysicalFormat
                )
                _ = setStreamFormat(
                    virtual,
                    for: stream.streamID,
                    selector: kAudioStreamPropertyVirtualFormat
                )
            }
        }

        let deadline = Date().addingTimeInterval(0.5)
        while Date() < deadline {
            streamFormats = getOutputStreamFormats(for: inputDeviceID)
            if !streamFormats.isEmpty,
               streamFormats.allSatisfy({
                   abs($0.physical.mSampleRate - $0.virtual.mSampleRate) < 1.0
               })
            {
                break
            }
            Thread.sleep(forTimeInterval: 0.02)
        }

        guard let effectiveRate = streamFormats.first?.physical.mSampleRate,
              effectiveRate.isFinite, effectiveRate > 0,
              streamFormats.allSatisfy({
                  abs($0.physical.mSampleRate - $0.virtual.mSampleRate) < 1.0
                      && abs($0.physical.mSampleRate - effectiveRate) < 1.0
              })
        else {
            lastError = "Virtual device physical and virtual stream formats are missing or inconsistent."
            logger.error(lastError!)
            return 0
        }

        if abs(effectiveRate - outputRate) > 1.0 {
            logger.warning(
                "matchSampleRates: stream format remains at \(effectiveRate) Hz; output is \(outputRate) Hz, using sample-rate conversion"
            )
        } else {
            logger.info("matchSampleRates: nominal and stream formats synchronized at \(effectiveRate) Hz")
        }

        return effectiveRate
    }
}

// MARK: - Property Listener Callbacks

private let engineDeviceChangedCallback: AudioObjectPropertyListenerProc = {
    _, _, _, clientData -> OSStatus in
    guard let clientData else { return noErr }
    let engine = Unmanaged<AudioEngine>.fromOpaque(clientData).takeUnretainedValue()
    engine.deviceSwitchQueue.async { engine.handleDefaultDeviceChanged() }
    return noErr
}

private let engineDeviceListChangedCallback: AudioObjectPropertyListenerProc = {
    _, _, _, clientData -> OSStatus in
    guard let clientData else { return noErr }
    let engine = Unmanaged<AudioEngine>.fromOpaque(clientData).takeUnretainedValue()
    engine.deviceSwitchQueue.async { engine.handleDeviceListChanged() }
    return noErr
}
