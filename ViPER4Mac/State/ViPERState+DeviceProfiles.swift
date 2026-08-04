// ViPER4Mac/State/ViPERState+DeviceProfiles.swift
import Combine
import CoreAudio
import Foundation

private let logger = AppLogger(category: "ViPERState")

/// Automatic per-output-device settings — no manual preset required.
extension ViPERState {
    
    private static let deviceProfilesKey = "ViPER4Mac.deviceProfiles"
    
    func setupDeviceProfileAutoSave() {
        profileSaveCancellable = objectWillChange
            .debounce(for: .milliseconds(400), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                self?.persistCurrentDeviceProfile()
            }
    }
    
    /// Called when the engine routes to a different physical output or built-in data source.
    func handlePhysicalOutputChanged() {
        let engine = AudioEngine.shared
        let newKey = engine.outputProfileKey
        guard !newKey.isEmpty, newKey != activeOutputProfileKey else { return }
        
        logger.info("Output profile changed: \(activeOutputProfileKey) -> \(newKey)")
        persistCurrentDeviceProfile()
        activeOutputProfileKey = newKey
        loadDeviceProfile(forKey: newKey)
        reloadActiveFiles()
        dispatchFullModeState()
        persistDeviceProfilesToDisk()
    }
    
    func persistCurrentDeviceProfile() {
        guard !activeOutputProfileKey.isEmpty else { return }
        var snapshot = ModeState()
        copyPublishedState(into: &snapshot)
        deviceProfiles[activeOutputProfileKey] = snapshot
    }
    
    func loadDeviceProfile(forKey key: String) {
        guard !key.isEmpty else { return }
        let engine = AudioEngine.shared
        let deviceID = engine.outputDeviceID
        let snapshot = deviceProfiles[key] ?? defaultProfile(for: deviceID)
        loadModeToActive(snapshot)
        
        let detected: FXType = engine.isHeadphoneClassDevice(deviceID) ? .headphone : .speaker
        activeDeviceType = detected
        suppressDispatch = true
        fxType = detected
        suppressDispatch = false
    }
    
    func restoreDeviceProfiles() {
        if let data = UserDefaults.standard.data(forKey: Self.deviceProfilesKey),
           let decoded = try? JSONDecoder().decode([String: ModeState].self, from: data) {
            deviceProfiles = decoded
            logger.info("Restored \(decoded.count) per-device profile(s)")
        }
    }
    
    func persistDeviceProfilesToDisk() {
        persistCurrentDeviceProfile()
        if let data = try? JSONEncoder().encode(deviceProfiles) {
            UserDefaults.standard.set(data, forKey: Self.deviceProfilesKey)
        }
    }
    
    private func defaultProfile(for deviceID: AudioDeviceID) -> ModeState {
        let engine = AudioEngine.shared
        let isHP = engine.isHeadphoneClassDevice(deviceID)
        var base = isHP ? headphoneState : speakerState
        base.mode = isHP ? FXType.headphone.rawValue : FXType.speaker.rawValue
        return base
    }
    
    /// Copies live @Published values into a ModeState (same fields as saveToMode).
    private func copyPublishedState(into s: inout ModeState) {
        s.mode = activeDeviceType.rawValue
        s.outputVolume = outputVolume
        s.channelPan = channelPan
        s.limiter = limiter
        s.convolutionEnabled = convolutionEnabled
        s.convolutionCrossChannel = convolutionCrossChannel
        s.convolutionKernelPath = convolutionKernelPath
        s.vheEnabled = vheEnabled
        s.vheQuality = vheQuality
        s.ddcEnabled = ddcEnabled
        s.ddcFilePath = ddcFilePath
        s.spectrumExtensionEnabled = spectrumExtensionEnabled
        s.spectrumExtensionBark = spectrumExtensionBark
        s.spectrumExtensionBarkReconstruct = spectrumExtensionBarkReconstruct
        s.equalizerEnabled = equalizerEnabled
        s.equalizerBandCount = equalizerBandCount
        s.equalizerBands = equalizerBands
        s.equalizerBandsMap = equalizerBandsMap
        s.fieldSurroundEnabled = fieldSurroundEnabled
        s.fieldSurroundWidening = fieldSurroundWidening
        s.fieldSurroundMidImage = fieldSurroundMidImage
        s.fieldSurroundDepth = fieldSurroundDepth
        s.diffSurroundEnabled = diffSurroundEnabled
        s.diffSurroundDelay = diffSurroundDelay
        s.diffSurroundReverse = diffSurroundReverse
        s.reverberationEnabled = reverberationEnabled
        s.reverberationRoomSize = reverberationRoomSize
        s.reverberationRoomWidth = reverberationRoomWidth
        s.reverberationRoomDampening = reverberationRoomDampening
        s.reverberationWetSignal = reverberationWetSignal
        s.reverberationDrySignal = reverberationDrySignal
        s.dynamicSystemEnabled = dynamicSystemEnabled
        s.dynamicSystemDevice = dynamicSystemDevice
        s.dynamicSystemStrength = dynamicSystemStrength
        s.dsXLow = dsXLow
        s.dsXHigh = dsXHigh
        s.dsYLow = dsYLow
        s.dsYHigh = dsYHigh
        s.dsSideGainLow = dsSideGainLow
        s.dsSideGainHigh = dsSideGainHigh
        s.tubeSimulatorEnabled = tubeSimulatorEnabled
        s.analogXEnabled = analogXEnabled
        s.analogXMode = analogXMode
        s.cureEnabled = cureEnabled
        s.cureCrossfeedStrength = cureCrossfeedStrength
        s.viperBassEnabled = viperBassEnabled
        s.viperBassMode = viperBassMode
        s.viperBassFrequency = viperBassFrequency
        s.viperBassGain = viperBassGain
        s.viperBassAntiPop = viperBassAntiPop
        s.viperBassMonoEnabled = viperBassMonoEnabled
        s.viperBassMonoMode = viperBassMonoMode
        s.viperBassMonoFrequency = viperBassMonoFrequency
        s.viperBassMonoGain = viperBassMonoGain
        s.viperBassMonoAntiPop = viperBassMonoAntiPop
        s.viperClarityEnabled = viperClarityEnabled
        s.viperClarityMode = viperClarityMode
        s.viperClarityGain = viperClarityGain
        s.speakerCorrectionEnabled = speakerCorrectionEnabled
        s.playbackGainEnabled = playbackGainEnabled
        s.playbackGainStrength = playbackGainStrength
        s.playbackGainMaxGain = playbackGainMaxGain
        s.playbackGainOutputThreshold = playbackGainOutputThreshold
        s.fetCompressorEnabled = fetCompressorEnabled
        s.fetCompressorThreshold = fetCompressorThreshold
        s.fetCompressorRatio = fetCompressorRatio
        s.fetCompressorAutoKnee = fetCompressorAutoKnee
        s.fetCompressorKnee = fetCompressorKnee
        s.fetCompressorKneeMulti = fetCompressorKneeMulti
        s.fetCompressorAutoGain = fetCompressorAutoGain
        s.fetCompressorGain = fetCompressorGain
        s.fetCompressorAutoAttack = fetCompressorAutoAttack
        s.fetCompressorAttack = fetCompressorAttack
        s.fetCompressorMaxAttack = fetCompressorMaxAttack
        s.fetCompressorAutoRelease = fetCompressorAutoRelease
        s.fetCompressorRelease = fetCompressorRelease
        s.fetCompressorMaxRelease = fetCompressorMaxRelease
        s.fetCompressorCrest = fetCompressorCrest
        s.fetCompressorAdapt = fetCompressorAdapt
        s.fetCompressorNoClip = fetCompressorNoClip
    }
}
