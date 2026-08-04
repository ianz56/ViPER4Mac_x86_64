// ViPER4Mac/Audio/AudioEngine+Volume.swift
import CoreAudio
import Foundation

private let logger = AppLogger(category: "AudioEngine")

extension AudioEngine {
    
    // MARK: - Volume Listeners
    
    func installVolumeListeners() {
        guard inputDeviceID != kAudioObjectUnknown else { return }
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        
        let s1 = AudioObjectAddPropertyListener(
            inputDeviceID, &volAddr, engineVolumeChangedCallback, selfPtr
        )
        let s2 = AudioObjectAddPropertyListener(
            inputDeviceID, &muteAddr, engineVolumeChangedCallback, selfPtr
        )
        if s1 == noErr && s2 == noErr {
            volumeListenerInstalled = true
            logger.info("Volume/mute listeners installed on virtual device")
        } else {
            logger.error("Failed to install volume listeners: vol=\(s1) mute=\(s2)")
        }
        
        syncVolumeToOutput()
    }
    
    func removeVolumeListeners() {
        guard volumeListenerInstalled, inputDeviceID != kAudioObjectUnknown else { return }
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        
        AudioObjectRemovePropertyListener(
            inputDeviceID, &volAddr, engineVolumeChangedCallback, selfPtr
        )
        AudioObjectRemovePropertyListener(
            inputDeviceID, &muteAddr, engineVolumeChangedCallback, selfPtr
        )
        volumeListenerInstalled = false
    }
    
    // MARK: - Volume Control
    
    func readRealDeviceVolume() -> (volume: Float32, muted: Bool) {
        readRealDeviceVolume(for: outputDeviceID)
    }
    
    func readRealDeviceVolume(for deviceID: AudioDeviceID) -> (volume: Float32, muted: Bool) {
        guard deviceID != kAudioObjectUnknown else { return (1.0, false) }
        
        var volume: Float32 = 1.0
        let scopes: [AudioObjectPropertyScope] = [kAudioObjectPropertyScopeOutput]
        let elements: [AudioObjectPropertyElement] = [
            kAudioObjectPropertyElementMain, 1, 2
        ]
        
        for scope in scopes {
            for element in elements {
                var volAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyVolumeScalar,
                    mScope: scope,
                    mElement: element
                )
                if AudioObjectHasProperty(deviceID, &volAddr) {
                    var vol: Float32 = 1.0
                    var size = UInt32(MemoryLayout<Float32>.size)
                    if AudioObjectGetPropertyData(
                        deviceID, &volAddr, 0, nil, &size, &vol
                    ) == noErr {
                        volume = vol
                        break
                    }
                }
            }
        }
        
        var muted = false
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &muteAddr) {
            var muteVal: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(
                deviceID, &muteAddr, 0, nil, &size, &muteVal
            ) == noErr {
                muted = muteVal != 0
            }
        }
        
        return (volume, muted)
    }
    
    func captureRealDeviceVolume() {
        guard outputDeviceID != kAudioObjectUnknown else { return }
        let key = profileKey(for: outputDeviceID)
        let reading = readRealDeviceVolume()
        
        if let saved = savedOutputVolumes[key], reading.volume > 0.99, saved.volume < 0.99 {
            logger.info(
                "Capture skipped for \(getDeviceName(outputDeviceID)): hardware at max, keeping saved vol=\(saved.volume)"
            )
            return
        }
        
        savedOutputVolumes[key] = reading
        logger.info(
            "Captured hardware volume for \(getDeviceName(outputDeviceID)): vol=\(reading.volume) muted=\(reading.muted)"
        )
    }
    
    /// While ViPER is active, max the physical device so the macOS ViPER volume slider
    /// is the single attenuation control. Saved levels are restored when leaving ViPER.
    func applyViPERHardwareVolumePolicy() {
        setRealDeviceToMax()
    }
    
    func restoreRealDeviceVolume() {
        restoreRealDeviceVolume(for: outputDeviceID)
    }
    
    func restoreRealDeviceVolume(for deviceID: AudioDeviceID) {
        guard deviceID != kAudioObjectUnknown else { return }
        let key = profileKey(for: deviceID)
        guard let saved = savedOutputVolumes[key] else { return }
        
        setDeviceMuted(true, on: deviceID)
        setRealDeviceVolume(saved.volume, on: deviceID)
        setDeviceMuted(saved.muted, on: deviceID)
        
        logger.info(
            "Restored hardware volume for \(getDeviceName(deviceID)): vol=\(saved.volume) muted=\(saved.muted)"
        )
    }
    
    func setRealDeviceVolume(_ vol: Float32) {
        setRealDeviceVolume(vol, on: outputDeviceID)
    }
    
    func setRealDeviceVolume(_ vol: Float32, on deviceID: AudioDeviceID) {
        guard deviceID != kAudioObjectUnknown else { return }
        
        let scopes: [AudioObjectPropertyScope] = [kAudioObjectPropertyScopeOutput]
        let elements: [AudioObjectPropertyElement] = [
            kAudioObjectPropertyElementMain, 1, 2
        ]
        
        for scope in scopes {
            for element in elements {
                var volAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyVolumeScalar,
                    mScope: scope,
                    mElement: element
                )
                
                if AudioObjectHasProperty(deviceID, &volAddr) {
                    var isSettable: DarwinBoolean = false
                    AudioObjectIsPropertySettable(deviceID, &volAddr, &isSettable)
                    guard isSettable.boolValue else { continue }
                    
                    var volCopy = vol
                    AudioObjectSetPropertyData(
                        deviceID, &volAddr, 0, nil,
                        UInt32(MemoryLayout<Float32>.size), &volCopy
                    )
                }
            }
        }
    }
    
    func setRealDeviceToMax() {
        setRealDeviceToMax(on: outputDeviceID)
    }
    
    func setRealDeviceToMax(on deviceID: AudioDeviceID) {
        setRealDeviceVolume(1.0, on: deviceID)
    }
    
    func setDeviceMuted(_ muted: Bool, on deviceID: AudioDeviceID) {
        guard deviceID != kAudioObjectUnknown else { return }
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &muteAddr) else { return }
        var isSettable: DarwinBoolean = false
        AudioObjectIsPropertySettable(deviceID, &muteAddr, &isSettable)
        guard isSettable.boolValue else { return }
        var muteVal: UInt32 = muted ? 1 : 0
        AudioObjectSetPropertyData(
            deviceID, &muteAddr, 0, nil,
            UInt32(MemoryLayout<UInt32>.size), &muteVal
        )
    }
    
    func syncVolumeFromRealDevice() {
        guard outputDeviceID != kAudioObjectUnknown else { return }
        
        let scopes: [AudioObjectPropertyScope] = [kAudioObjectPropertyScopeOutput]
        let elements: [AudioObjectPropertyElement] = [
            kAudioObjectPropertyElementMain, 1, 2
        ]
        
        for scope in scopes {
            for element in elements {
                var volAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyVolumeScalar,
                    mScope: scope,
                    mElement: element
                )
                
                if AudioObjectHasProperty(outputDeviceID, &volAddr) {
                    var vol: Float32 = 1.0
                    var size = UInt32(MemoryLayout<Float32>.size)
                    let status = AudioObjectGetPropertyData(
                        outputDeviceID, &volAddr, 0, nil, &size, &vol
                    )
                    if status == noErr {
                        os_unfair_lock_lock(&volumeLock)
                        currentVolume = vol
                        os_unfair_lock_unlock(&volumeLock)
                        return
                    }
                }
            }
        }
    }
    
    func pushVolumeToRealDevice() {
        guard outputDeviceID != kAudioObjectUnknown else { return }
        
        os_unfair_lock_lock(&volumeLock)
        let vol = currentVolume
        os_unfair_lock_unlock(&volumeLock)
        
        setRealDeviceVolume(vol)
        
        os_unfair_lock_lock(&volumeLock)
        let muted = currentlyMuted
        os_unfair_lock_unlock(&volumeLock)
        
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(outputDeviceID, &muteAddr) {
            var isSettable: DarwinBoolean = false
            AudioObjectIsPropertySettable(outputDeviceID, &muteAddr, &isSettable)
            if isSettable.boolValue {
                var muteVal: UInt32 = muted ? 1 : 0
                AudioObjectSetPropertyData(
                    outputDeviceID, &muteAddr, 0, nil,
                    UInt32(MemoryLayout<UInt32>.size), &muteVal
                )
            }
        }
    }
    
    func syncVolumeToOutput() {
        guard inputDeviceID != kAudioObjectUnknown else { return }
        
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var volume: Float32 = 1.0
        var size = UInt32(MemoryLayout<Float32>.size)
        AudioObjectGetPropertyData(inputDeviceID, &volAddr, 0, nil, &size, &volume)
        
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var muted: UInt32 = 0
        var muteSize = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(inputDeviceID, &muteAddr, 0, nil, &muteSize, &muted)
        
        os_unfair_lock_lock(&volumeLock)
        currentVolume = volume
        currentlyMuted = (muted != 0)
        os_unfair_lock_unlock(&volumeLock)
        
        logger.info("Volume cached: vol=\(volume) muted=\(muted)")
        
        if processingEnabled && !userBypassedViPERRouting {
            applyViPERHardwareVolumePolicy()
        }
    }
}

// MARK: - Volume Listener Callback

private let engineVolumeChangedCallback: AudioObjectPropertyListenerProc = {
    _, _, _, clientData -> OSStatus in
    guard let clientData else { return noErr }
    let engine = Unmanaged<AudioEngine>.fromOpaque(clientData).takeUnretainedValue()
    DispatchQueue.main.async { engine.syncVolumeToOutput() }
    return noErr
}
