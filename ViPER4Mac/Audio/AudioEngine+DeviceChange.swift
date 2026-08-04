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
        
        let oldName = getDeviceName(outputDeviceID)
        let newName = getDeviceName(newDevice)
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
        viperBridge.setSamplingRate(UInt32(matchedRate))
        inputASBD.mSampleRate = matchedRate
        
        inputBufferFrameSize = getBufferFrameSize(for: inputDeviceID)
        
        let outputRate = getSampleRate(for: outputDeviceID)
        setupAudioConverter(inputRate: matchedRate, outputRate: outputRate)
        
        guard setupOutputUnit() else {
            lastError = "Failed to setup output unit for \(newName)"
            logger.error(lastError!)
            return
        }
        
        let status = AudioOutputUnitStart(outputUnit!)
        if status != noErr {
            lastError = "Failed to start output unit: \(status)"
            logger.error(lastError!)
            disposeOutputUnit()
            return
        }
        
        os_unfair_lock_lock(&ringLock)
        ringWritePos = 0
        ringReadPos = 0
        os_unfair_lock_unlock(&ringLock)
        
        os_unfair_lock_lock(&srcLock)
        srcBufferFrames = 0
        os_unfair_lock_unlock(&srcLock)
        pllDriftAccumulator = 0
        pllCallbacksSinceLastCorrection = 0
        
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
    
    @discardableResult
    func matchSampleRates() -> Float64 {
        let outputRate = getSampleRate(for: outputDeviceID)
        let currentVirtualRate = getSampleRate(for: inputDeviceID)
        
        logger.info("matchSampleRates: outputRate=\(outputRate) currentVirtualRate=\(currentVirtualRate)")
        
        if abs(currentVirtualRate - outputRate) < 1.0 {
            logger.info("matchSampleRates: already matched at \(outputRate)")
            Thread.sleep(forTimeInterval: 0.1)
            return outputRate
        }
        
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
            return currentVirtualRate
        }
        
        var verifiedRate = currentVirtualRate
        let deadline = Date().addingTimeInterval(0.5)
        while Date() < deadline {
            verifiedRate = getSampleRate(for: inputDeviceID)
            if abs(verifiedRate - outputRate) < 1.0 { break }
            Thread.sleep(forTimeInterval: 0.02)
        }
        
        Thread.sleep(forTimeInterval: 0.2)
        verifiedRate = getSampleRate(for: inputDeviceID)
        
        if abs(verifiedRate - outputRate) > 1.0 {
            logger.error("matchSampleRates: rate mismatch verified=\(verifiedRate) wanted=\(outputRate)")
        } else {
            logger.info("matchSampleRates: stable at \(verifiedRate)")
        }
        
        return verifiedRate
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
