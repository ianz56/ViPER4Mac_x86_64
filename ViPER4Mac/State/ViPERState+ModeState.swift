// ViPER4Mac/State/ViPERState+ModeState.swift
import Foundation

private let logger = AppLogger(category: "ViPERState")

/// Serialization between @Published properties and the flat ModeState struct.
extension ViPERState {
    
    /// Copies the current UI state into the appropriate ModeState struct.
    func saveToMode(isSpk spk: Bool) {
        var s = ModeState()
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
        if spk { speakerState = s } else { headphoneState = s }
        logger.debug("Saved state to \(spk ? "speaker" : "headphone")")
    }
    
    /// Restores @Published properties from a ModeState snapshot, suppressing
    /// DSP dispatch so we don't fire every binding during bulk load.
    func loadModeToActive(_ s: ModeState) {
        logger.debug("Loading state from mode=\(s.mode)")
        suppressDispatch = true
        outputVolume = s.outputVolume
        channelPan = s.channelPan
        limiter = s.limiter
        convolutionEnabled = s.convolutionEnabled
        convolutionCrossChannel = s.convolutionCrossChannel
        convolutionKernelPath = s.convolutionKernelPath
        vheEnabled = s.vheEnabled
        vheQuality = s.vheQuality
        ddcEnabled = s.ddcEnabled
        ddcFilePath = s.ddcFilePath
        spectrumExtensionEnabled = s.spectrumExtensionEnabled
        spectrumExtensionBark = s.spectrumExtensionBark
        spectrumExtensionBarkReconstruct = s.spectrumExtensionBarkReconstruct
        equalizerEnabled = s.equalizerEnabled
        equalizerBandCount = s.equalizerBandCount
        equalizerBands = s.equalizerBands
        equalizerBandsMap = s.equalizerBandsMap
        fieldSurroundEnabled = s.fieldSurroundEnabled
        fieldSurroundWidening = s.fieldSurroundWidening
        fieldSurroundMidImage = s.fieldSurroundMidImage
        fieldSurroundDepth = s.fieldSurroundDepth
        diffSurroundEnabled = s.diffSurroundEnabled
        diffSurroundDelay = s.diffSurroundDelay
        diffSurroundReverse = s.diffSurroundReverse
        reverberationEnabled = s.reverberationEnabled
        reverberationRoomSize = s.reverberationRoomSize
        reverberationRoomWidth = s.reverberationRoomWidth
        reverberationRoomDampening = s.reverberationRoomDampening
        reverberationWetSignal = s.reverberationWetSignal
        reverberationDrySignal = s.reverberationDrySignal
        dynamicSystemEnabled = s.dynamicSystemEnabled
        dynamicSystemDevice = s.dynamicSystemDevice
        dynamicSystemStrength = s.dynamicSystemStrength
        dsXLow = s.dsXLow
        dsXHigh = s.dsXHigh
        dsYLow = s.dsYLow
        dsYHigh = s.dsYHigh
        dsSideGainLow = s.dsSideGainLow
        dsSideGainHigh = s.dsSideGainHigh
        tubeSimulatorEnabled = s.tubeSimulatorEnabled
        analogXEnabled = s.analogXEnabled
        analogXMode = s.analogXMode
        cureEnabled = s.cureEnabled
        cureCrossfeedStrength = s.cureCrossfeedStrength
        viperBassEnabled = s.viperBassEnabled
        viperBassMode = s.viperBassMode
        viperBassFrequency = s.viperBassFrequency
        viperBassGain = s.viperBassGain
        viperBassAntiPop = s.viperBassAntiPop
        viperBassMonoEnabled = s.viperBassMonoEnabled
        viperBassMonoMode = s.viperBassMonoMode
        viperBassMonoFrequency = s.viperBassMonoFrequency
        viperBassMonoGain = s.viperBassMonoGain
        viperBassMonoAntiPop = s.viperBassMonoAntiPop
        viperClarityEnabled = s.viperClarityEnabled
        viperClarityMode = s.viperClarityMode
        viperClarityGain = s.viperClarityGain
        speakerCorrectionEnabled = s.speakerCorrectionEnabled
        playbackGainEnabled = s.playbackGainEnabled
        playbackGainStrength = s.playbackGainStrength
        playbackGainMaxGain = s.playbackGainMaxGain
        playbackGainOutputThreshold = s.playbackGainOutputThreshold
        fetCompressorEnabled = s.fetCompressorEnabled
        fetCompressorThreshold = s.fetCompressorThreshold
        fetCompressorRatio = s.fetCompressorRatio
        fetCompressorAutoKnee = s.fetCompressorAutoKnee
        fetCompressorKnee = s.fetCompressorKnee
        fetCompressorKneeMulti = s.fetCompressorKneeMulti
        fetCompressorAutoGain = s.fetCompressorAutoGain
        fetCompressorGain = s.fetCompressorGain
        fetCompressorAutoAttack = s.fetCompressorAutoAttack
        fetCompressorAttack = s.fetCompressorAttack
        fetCompressorMaxAttack = s.fetCompressorMaxAttack
        fetCompressorAutoRelease = s.fetCompressorAutoRelease
        fetCompressorRelease = s.fetCompressorRelease
        fetCompressorMaxRelease = s.fetCompressorMaxRelease
        fetCompressorCrest = s.fetCompressorCrest
        fetCompressorAdapt = s.fetCompressorAdapt
        fetCompressorNoClip = s.fetCompressorNoClip
        suppressDispatch = false
    }
}
