// ViPER4Mac/Audio/AudioEngine+Devices.swift
import CoreAudio
import Foundation

private let logger = AppLogger(category: "AudioEngine")

extension AudioEngine {
    
    // MARK: - Device Discovery
    
    func lockOutputDevice(_ deviceID: AudioDeviceID) {
        guard deviceID != kAudioObjectUnknown else { return }
        userLockedOutputDeviceID = deviceID
        logger.info("Output device locked by user: \(getDeviceName(deviceID))")
    }
    
    /// Built-in output with speaker data source (not headphone jack).
    func findBuiltInSpeakerDevice() -> AudioDeviceID? {
        for deviceID in getAllDeviceIDs() {
            guard isBuiltInDevice(deviceID), hasOutputStreams(deviceID), isDeviceAlive(deviceID) else {
                continue
            }
            if builtInDataSourceCode(deviceID) == "spkr" {
                return deviceID
            }
        }
        for deviceID in getAllDeviceIDs() {
            if isBuiltInDevice(deviceID), hasOutputStreams(deviceID), isDeviceAlive(deviceID) {
                return deviceID
            }
        }
        return nil
    }
    
    func findViPERDevice() -> AudioDeviceID? {
        for deviceID in getAllDeviceIDs() {
            if getDeviceUID(deviceID) == viperDeviceUID as String {
                return deviceID
            }
        }
        return nil
    }
    
    func findRealOutputDevice() -> AudioDeviceID? {
        let viperUID = viperDeviceUID as String
        
        let defaultDevice = getDefaultOutputDevice()
        if defaultDevice != kAudioObjectUnknown {
            let uid = getDeviceUID(defaultDevice)
            if uid != viperUID
                && isDeviceAlive(defaultDevice)
                && hasOutputStreams(defaultDevice)
            {
                logger.info("findRealOutputDevice: using system default \(uid)")
                return defaultDevice
            }
        }
        
        for deviceID in getAllDeviceIDs() {
            let uid = getDeviceUID(deviceID)
            if uid == viperUID { continue }
            if isDeviceAlive(deviceID) && hasOutputStreams(deviceID) {
                logger.info("findRealOutputDevice: fallback \(uid)")
                return deviceID
            }
        }
        logger.error("findRealOutputDevice: NO REAL OUTPUT DEVICE FOUND")
        return nil
    }
    
    func getAllDeviceIDs() -> [AudioDeviceID] {
        var propAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject), &propAddr, 0, nil, &dataSize
        ) == noErr else { return [] }
        
        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &propAddr, 0, nil, &dataSize, &deviceIDs
        ) == noErr else { return [] }
        
        return deviceIDs
    }
    
    func getDeviceUID(_ deviceID: AudioDeviceID) -> String {
        var propAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceUID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var uid: CFString = "" as CFString
        var dataSize = UInt32(MemoryLayout<CFString>.size)
        guard AudioObjectGetPropertyData(
            deviceID, &propAddr, 0, nil, &dataSize, &uid
        ) == noErr else { return "" }
        return uid as String
    }
    
    func hasOutputStreams(_ deviceID: AudioDeviceID) -> Bool {
        var propAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            deviceID, &propAddr, 0, nil, &dataSize
        ) == noErr else { return false }
        return dataSize > 0
    }
    
    func isDeviceAlive(_ deviceID: AudioDeviceID) -> Bool {
        var propAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsAlive,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var isAlive: UInt32 = 0
        var dataSize = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(
            deviceID, &propAddr, 0, nil, &dataSize, &isAlive
        )
        return status == noErr && isAlive != 0
    }
    
    func getDefaultOutputDevice() -> AudioDeviceID {
        var propAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID: AudioDeviceID = kAudioObjectUnknown
        var dataSize = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &propAddr, 0, nil, &dataSize, &deviceID
        )
        if status != noErr {
            logger.error("getDefaultOutputDevice failed: \(status)")
        }
        return deviceID
    }
    
    @discardableResult
    func setDefaultOutputDevice(_ deviceID: AudioDeviceID) -> OSStatus {
        var propAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var id = deviceID
        let status = AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &propAddr, 0, nil,
            UInt32(MemoryLayout<AudioDeviceID>.size), &id
        )
        if status != noErr {
            lastError = "setDefaultOutputDevice failed: \(status)"
            logger.error(lastError!)
        }
        return status
    }
    
    @discardableResult
    func setDefaultSystemOutputDevice(_ deviceID: AudioDeviceID) -> OSStatus {
        var propAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultSystemOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var id = deviceID
        let status = AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &propAddr, 0, nil,
            UInt32(MemoryLayout<AudioDeviceID>.size), &id
        )
        if status != noErr {
            lastError = "setDefaultSystemOutputDevice failed: \(status)"
            logger.error(lastError!)
        }
        return status
    }
    
    func getSampleRate(for deviceID: AudioDeviceID) -> Float64 {
        var propAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var sampleRate: Float64 = 0
        var dataSize = UInt32(MemoryLayout<Float64>.size)
        let status = AudioObjectGetPropertyData(
            deviceID, &propAddr, 0, nil, &dataSize, &sampleRate
        )
        guard status == noErr, sampleRate.isFinite, sampleRate > 0 else {
            logger.error("getSampleRate: device=\(deviceID) status=\(status) rate=\(sampleRate)")
            return 0
        }
        return sampleRate
    }

    func getStreamFormat(
        for streamID: AudioStreamID,
        selector: AudioObjectPropertySelector
    ) -> AudioStreamBasicDescription? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var format = AudioStreamBasicDescription()
        var dataSize = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        let status = AudioObjectGetPropertyData(
            streamID, &address, 0, nil, &dataSize, &format
        )
        guard status == noErr else {
            logger.error("getStreamFormat: stream=\(streamID) selector=\(selector) status=\(status)")
            return nil
        }
        return format
    }

    @discardableResult
    func setStreamFormat(
        _ format: AudioStreamBasicDescription,
        for streamID: AudioStreamID,
        selector: AudioObjectPropertySelector
    ) -> OSStatus {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var mutableFormat = format
        let status = AudioObjectSetPropertyData(
            streamID,
            &address,
            0,
            nil,
            UInt32(MemoryLayout<AudioStreamBasicDescription>.size),
            &mutableFormat
        )
        if status != noErr {
            logger.error(
                "setStreamFormat: stream=\(streamID) selector=\(selector) rate=\(format.mSampleRate) status=\(status)"
            )
        }
        return status
    }

    func getOutputStreamFormats(
        for deviceID: AudioDeviceID
    ) -> [(streamID: AudioStreamID, physical: AudioStreamBasicDescription, virtual: AudioStreamBasicDescription)] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        let sizeStatus = AudioObjectGetPropertyDataSize(
            deviceID, &address, 0, nil, &dataSize
        )
        guard sizeStatus == noErr else {
            logger.error("getOutputStreamFormats: device=\(deviceID) size status=\(sizeStatus)")
            return []
        }

        let count = Int(dataSize) / MemoryLayout<AudioStreamID>.stride
        guard count > 0 else { return [] }
        var streamIDs = [AudioStreamID](repeating: 0, count: count)
        let readStatus = AudioObjectGetPropertyData(
            deviceID, &address, 0, nil, &dataSize, &streamIDs
        )
        guard readStatus == noErr else {
            logger.error("getOutputStreamFormats: device=\(deviceID) read status=\(readStatus)")
            return []
        }

        return streamIDs.compactMap { streamID in
            guard let physical = getStreamFormat(
                for: streamID, selector: kAudioStreamPropertyPhysicalFormat
            ), let virtual = getStreamFormat(
                for: streamID, selector: kAudioStreamPropertyVirtualFormat
            ) else { return nil }
            return (streamID, physical, virtual)
        }
    }
    
    func getDeviceName(_ deviceID: AudioDeviceID) -> String {
        var propAddr = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var name: CFString = "" as CFString
        var dataSize = UInt32(MemoryLayout<CFString>.size)
        guard AudioObjectGetPropertyData(
            deviceID, &propAddr, 0, nil, &dataSize, &name
        ) == noErr else { return "Unknown" }
        return name as String
    }
    
    func getBufferFrameSize(for deviceID: AudioDeviceID) -> UInt32 {
        var propAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyBufferFrameSize,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 512
        var dataSize = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(
            deviceID, &propAddr, 0, nil, &dataSize, &size
        )
        if status != noErr {
            logger.error("getBufferFrameSize: failed status=\(status), using 512")
            return 512
        }
        return size
    }
    
    func getAvailableOutputDevices() -> [OutputDeviceInfo] {
        let viperUID = viperDeviceUID as String
        return getAllDeviceIDs().compactMap { deviceID in
            let uid = getDeviceUID(deviceID)
            guard uid != viperUID,
                  hasOutputStreams(deviceID),
                  isDeviceAlive(deviceID)
            else { return nil }
            return OutputDeviceInfo(
                id: deviceID,
                name: getDeviceName(deviceID),
                uid: uid
            )
        }
    }
    
    // MARK: - Auto Device Selection
    
    func refreshTrackedOutputDevices() {
        let viperUID = viperDeviceUID as String
        trackedOutputDeviceUIDs = Set(
            getAllDeviceIDs().compactMap { deviceID in
                let uid = getDeviceUID(deviceID)
                guard uid != viperUID, hasOutputStreams(deviceID), isDeviceAlive(deviceID) else {
                    return nil
                }
                return uid
            }
        )
    }
    
    func profileKey(for deviceID: AudioDeviceID) -> String {
        guard deviceID != kAudioObjectUnknown else { return "" }
        let uid = getDeviceUID(deviceID)
        if isBuiltInDevice(deviceID) {
            return "\(uid)#\(builtInDataSourceCode(deviceID))"
        }
        return uid
    }
    
    func isBuiltInDevice(_ deviceID: AudioDeviceID) -> Bool {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var transportType: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &transportType) == noErr
        else { return false }
        return transportType == kAudioDeviceTransportTypeBuiltIn
    }
    
    func builtInDataSourceCode(_ deviceID: AudioDeviceID) -> String {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDataSource,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSource: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &dataSource) == noErr
        else { return "spkr" }
        let hdpn = fourCharCode("hdpn")
        return dataSource == hdpn ? "hdpn" : "spkr"
    }
    
    private func fourCharCode(_ str: String) -> UInt32 {
        let chars = Array(str.utf8)
        guard chars.count == 4 else { return 0 }
        return UInt32(chars[0]) << 24 | UInt32(chars[1]) << 16 | UInt32(chars[2]) << 8
            | UInt32(chars[3])
    }
    
    private func transportPriority(_ deviceID: AudioDeviceID) -> Int {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var transportType: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &transportType) == noErr
        else { return 99 }
        switch transportType {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return 0
        case kAudioDeviceTransportTypeUSB: return 1
        case kAudioDeviceTransportTypeBuiltIn: return 2
        default: return 3
        }
    }
    
    private func pickPreferredDevice(from devices: [AudioDeviceID]) -> AudioDeviceID? {
        devices.min { transportPriority($0) < transportPriority($1) }
    }
    
    /// Picks the best physical output when ViPER holds the system default.
    func findPreferredPhysicalOutput() -> AudioDeviceID? {
        if userBypassedViPERRouting { return nil }
        
        if userLockedOutputDeviceID != kAudioObjectUnknown,
           isDeviceAlive(userLockedOutputDeviceID),
           hasOutputStreams(userLockedOutputDeviceID),
           getDeviceUID(userLockedOutputDeviceID) != viperDeviceUID as String
        {
            return nil
        }
        
        let viperUID = viperDeviceUID as String
        let candidates = getAllDeviceIDs().filter { deviceID in
            let uid = getDeviceUID(deviceID)
            return uid != viperUID && hasOutputStreams(deviceID) && isDeviceAlive(deviceID)
        }
        guard !candidates.isEmpty else { return nil }
        
        let newDevices = candidates.filter { !trackedOutputDeviceUIDs.contains(getDeviceUID($0)) }
        if let picked = pickPreferredDevice(from: newDevices) {
            userLockedOutputDeviceID = picked
            logger.info("findPreferredPhysicalOutput: newly connected \(getDeviceName(picked))")
            return picked
        }
        
        if !candidates.contains(outputDeviceID)
            || !isDeviceAlive(outputDeviceID)
            || !hasOutputStreams(outputDeviceID)
        {
            if let picked = pickPreferredDevice(from: candidates) {
                logger.info("findPreferredPhysicalOutput: fallback \(getDeviceName(picked))")
                return picked
            }
        }
        
        return nil
    }
    
    func isHeadphoneClassDevice(_ deviceID: AudioDeviceID) -> Bool {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var transportType: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &transportType)

        switch transportType {
        case kAudioDeviceTransportTypeUSB,
             kAudioDeviceTransportTypeBluetooth,
             kAudioDeviceTransportTypeBluetoothLE:
            return true
        case kAudioDeviceTransportTypeBuiltIn:
            var dsAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDataSource,
                mScope: kAudioObjectPropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            var dataSource: UInt32 = 0
            var dsSize = UInt32(MemoryLayout<UInt32>.size)
            guard AudioObjectGetPropertyData(deviceID, &dsAddr, 0, nil, &dsSize, &dataSource) == noErr
            else { return false }
            let hdpn = "hdpn".utf8.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
            return dataSource == hdpn
        default:
            return false
        }
    }
}
