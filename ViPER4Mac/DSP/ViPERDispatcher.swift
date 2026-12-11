// ViPER4Mac/DSP/ViPERDispatcher.swift
import Foundation

private let logger = AppLogger(category: "ViPERDispatcher")

/// DSP command dispatch methods — sends parameter updates to the ViPER engine
/// via ViPERBridge. Lives on ViPERState because it needs access to the current
/// fxType (headphone vs speaker) to select the correct param set.
extension ViPERState {
    
    /// Low-level parameter dispatch
    func send(_ param: Int, _ val1: Int, _ val2: Int = 0, _ val3: Int = 0, _ val4: Int = 0) {
        logger.debug("DSP param=\(param) v1=\(val1) v2=\(val2) v3=\(val3) v4=\(val4)")
        bridge.setParameter(
            Int32(param), value1: Int32(val1), value2: Int32(val2),
            value3: Int32(val3), value4: Int32(val4)
        )
    }
    
    /// Sends all current UI state to the DSP engine — used on profile switch,
    /// device change, and at startup.
    func dispatchFullModeState() {
        logger.info("Dispatching full state: mode=\(isActiveSpk ? "speaker" : "headphone")")
        send(Param.SET_RESET_STATUS, 1)
        send(Param.FX_TYPE_SWITCH, activeDeviceType.rawValue)
        let spk = isActiveSpk
        let volParam = spk ? Param.SPK_OUTPUT_VOLUME : Param.HP_OUTPUT_VOLUME
        let limParam = spk ? Param.SPK_LIMITER : Param.HP_LIMITER
        let convEnParam = spk ? Param.SPK_CONVOLVER_ENABLE : Param.HP_CONVOLVER_ENABLE
        let convCcParam = spk ? Param.SPK_CONVOLVER_CROSS_CHANNEL : Param.HP_CONVOLVER_CROSS_CHANNEL
        let eqEnParam = spk ? Param.SPK_EQ_ENABLE : Param.HP_EQ_ENABLE
        let eqBandParam = spk ? Param.SPK_EQ_BAND_LEVEL : Param.HP_EQ_BAND_LEVEL
        let eqCountParam = spk ? Param.SPK_EQ_BAND_COUNT : Param.HP_EQ_BAND_COUNT
        let revEnParam = spk ? Param.SPK_REVERB_ENABLE : Param.HP_REVERB_ENABLE
        let revSizeParam = spk ? Param.SPK_REVERB_ROOM_SIZE : Param.HP_REVERB_ROOM_SIZE
        let revWidthParam = spk ? Param.SPK_REVERB_ROOM_WIDTH : Param.HP_REVERB_ROOM_WIDTH
        let revDampParam = spk ? Param.SPK_REVERB_ROOM_DAMPENING : Param.HP_REVERB_ROOM_DAMPENING
        let revWetParam = spk ? Param.SPK_REVERB_ROOM_WET_SIGNAL : Param.HP_REVERB_ROOM_WET_SIGNAL
        let revDryParam = spk ? Param.SPK_REVERB_ROOM_DRY_SIGNAL : Param.HP_REVERB_ROOM_DRY_SIGNAL
        let agcEnParam = spk ? Param.SPK_AGC_ENABLE : Param.HP_AGC_ENABLE
        let agcRatioParam = spk ? Param.SPK_AGC_RATIO : Param.HP_AGC_RATIO
        let agcVolParam = spk ? Param.SPK_AGC_VOLUME : Param.HP_AGC_VOLUME
        let agcMaxParam = spk ? Param.SPK_AGC_MAX_SCALER : Param.HP_AGC_MAX_SCALER
        let fetBase = spk ? Param.SPK_FET_COMPRESSOR_ENABLE : Param.HP_FET_COMPRESSOR_ENABLE
        
        send(volParam, ViPERState.outputVolumeValues[safe: outputVolume] ?? 100)
        send(spk ? Param.SPK_CHANNEL_PAN : Param.HP_CHANNEL_PAN, channelPan)
        send(limParam, ViPERState.limiterValues[safe: limiter] ?? 100)
        send(convEnParam, convolutionEnabled && !convolutionKernelPath.isEmpty ? 1 : 0)
        send(convCcParam, convolutionCrossChannel)
        send(eqEnParam, equalizerEnabled ? 1 : 0)
        send(eqCountParam, equalizerBandCount)
        for i in 0 ..< equalizerBands.count {
            send(eqBandParam, i, Int(equalizerBands[i] * 100))
        }
        send(revEnParam, reverberationEnabled ? 1 : 0)
        send(revSizeParam, reverberationRoomSize * 10)
        send(revWidthParam, reverberationRoomWidth * 10)
        send(revDampParam, reverberationRoomDampening)
        send(revWetParam, reverberationWetSignal)
        send(revDryParam, reverberationDrySignal)
        send(agcEnParam, playbackGainEnabled ? 1 : 0)
        send(agcRatioParam, ViPERState.agcRatioValues[safe: playbackGainStrength] ?? 50)
        send(agcVolParam, ViPERState.limiterValues[safe: playbackGainOutputThreshold] ?? 100)
        send(agcMaxParam, ViPERState.agcMaxGainValues[safe: playbackGainMaxGain] ?? 100)
        send(fetBase, fetCompressorEnabled ? 100 : 0)
        send(fetBase + 1, fetCompressorThreshold)
        send(fetBase + 2, fetCompressorRatio)
        send(fetBase + 3, fetCompressorKnee)
        send(fetBase + 4, fetCompressorAutoKnee ? 100 : 0)
        send(fetBase + 5, fetCompressorGain)
        send(fetBase + 6, fetCompressorAutoGain ? 100 : 0)
        send(fetBase + 7, fetCompressorAttack)
        send(fetBase + 8, fetCompressorAutoAttack ? 100 : 0)
        send(fetBase + 9, fetCompressorRelease)
        send(fetBase + 10, fetCompressorAutoRelease ? 100 : 0)
        send(fetBase + 11, fetCompressorKneeMulti)
        send(fetBase + 12, fetCompressorMaxAttack)
        send(fetBase + 13, fetCompressorMaxRelease)
        send(fetBase + 14, fetCompressorCrest)
        send(fetBase + 15, fetCompressorAdapt)
        send(fetBase + 16, fetCompressorNoClip ? 100 : 0)
        
        send(spk ? Param.SPK_BASS_ENABLE : Param.HP_BASS_ENABLE, viperBassEnabled ? 1 : 0)
        send(spk ? Param.SPK_BASS_MODE : Param.HP_BASS_MODE, viperBassMode)
        send(spk ? Param.SPK_BASS_FREQUENCY : Param.HP_BASS_FREQUENCY, viperBassFrequency + 15)
        send(spk ? Param.SPK_BASS_GAIN : Param.HP_BASS_GAIN, viperBassGain * 50 + 50)
        send(spk ? Param.SPK_BASS_ANTI_POP : Param.HP_BASS_ANTI_POP, viperBassAntiPop ? 1 : 0)
        send(spk ? Param.SPK_BASS_MONO_ENABLE : Param.HP_BASS_MONO_ENABLE, viperBassMonoEnabled ? 1 : 0)
        send(spk ? Param.SPK_BASS_MONO_MODE : Param.HP_BASS_MONO_MODE, viperBassMonoMode)
        send(
            spk ? Param.SPK_BASS_MONO_FREQUENCY : Param.HP_BASS_MONO_FREQUENCY,
            viperBassMonoFrequency + 15
        )
        send(spk ? Param.SPK_BASS_MONO_GAIN : Param.HP_BASS_MONO_GAIN, viperBassMonoGain * 50 + 50)
        send(
            spk ? Param.SPK_BASS_MONO_ANTI_POP : Param.HP_BASS_MONO_ANTI_POP, viperBassMonoAntiPop ? 1 : 0
        )
        send(spk ? Param.SPK_CLARITY_ENABLE : Param.HP_CLARITY_ENABLE, viperClarityEnabled ? 1 : 0)
        send(spk ? Param.SPK_CLARITY_MODE : Param.HP_CLARITY_MODE, viperClarityMode)
        send(spk ? Param.SPK_CLARITY_GAIN : Param.HP_CLARITY_GAIN, viperClarityGain * 50)
        send(
            spk ? Param.SPK_FIELD_SURROUND_ENABLE : Param.HP_FIELD_SURROUND_ENABLE,
            fieldSurroundEnabled ? 1 : 0
        )
        send(
            spk ? Param.SPK_FIELD_SURROUND_WIDENING : Param.HP_FIELD_SURROUND_WIDENING,
            ViPERState.fieldSurroundWideningValues[safe: fieldSurroundWidening] ?? 0
        )
        send(
            spk ? Param.SPK_FIELD_SURROUND_MID_IMAGE : Param.HP_FIELD_SURROUND_MID_IMAGE,
            fieldSurroundMidImage * 10 + 100
        )
        send(
            spk ? Param.SPK_FIELD_SURROUND_DEPTH : Param.HP_FIELD_SURROUND_DEPTH,
            fieldSurroundDepth * 75 + 200
        )
        send(
            spk ? Param.SPK_DIFF_SURROUND_ENABLE : Param.HP_DIFF_SURROUND_ENABLE,
            diffSurroundEnabled ? 1 : 0
        )
        send(
            spk ? Param.SPK_DIFF_SURROUND_DELAY : Param.HP_DIFF_SURROUND_DELAY,
            ViPERState.diffSurroundDelayValues[safe: diffSurroundDelay] ?? 500
        )
        send(
            spk ? Param.SPK_DIFF_SURROUND_REVERSE : Param.HP_DIFF_SURROUND_REVERSE,
            diffSurroundReverse ? 1 : 0
        )
        send(
            spk ? Param.SPK_DYNAMIC_SYSTEM_ENABLE : Param.HP_DYNAMIC_SYSTEM_ENABLE,
            dynamicSystemEnabled ? 1 : 0
        )
        send(
            spk ? Param.SPK_DYNAMIC_SYSTEM_X_COEFFICIENTS : Param.HP_DYNAMIC_SYSTEM_X_COEFFICIENTS,
            dsXLow, dsXHigh
        )
        send(
            spk ? Param.SPK_DYNAMIC_SYSTEM_Y_COEFFICIENTS : Param.HP_DYNAMIC_SYSTEM_Y_COEFFICIENTS,
            dsYLow, dsYHigh
        )
        send(
            spk ? Param.SPK_DYNAMIC_SYSTEM_SIDE_GAIN : Param.HP_DYNAMIC_SYSTEM_SIDE_GAIN, dsSideGainLow,
            dsSideGainHigh
        )
        send(
            spk ? Param.SPK_DYNAMIC_SYSTEM_STRENGTH : Param.HP_DYNAMIC_SYSTEM_STRENGTH,
            dynamicSystemStrength * 20 + 100
        )
        send(
            spk ? Param.SPK_TUBE_SIMULATOR_ENABLE : Param.HP_TUBE_SIMULATOR_ENABLE,
            tubeSimulatorEnabled ? 1 : 0
        )
        send(spk ? Param.SPK_ANALOGX_ENABLE : Param.HP_ANALOGX_ENABLE, analogXEnabled ? 1 : 0)
        send(spk ? Param.SPK_ANALOGX_MODE : Param.HP_ANALOGX_MODE, analogXMode)
        send(spk ? Param.SPK_CURE_ENABLE : Param.HP_CURE_ENABLE, cureEnabled ? 1 : 0)
        send(spk ? Param.SPK_CURE_STRENGTH : Param.HP_CURE_STRENGTH, cureCrossfeedStrength)
        send(
            spk ? Param.SPK_HEADPHONE_SURROUND_ENABLE : Param.HP_HEADPHONE_SURROUND_ENABLE,
            vheEnabled ? 1 : 0
        )
        send(
            spk ? Param.SPK_HEADPHONE_SURROUND_STRENGTH : Param.HP_HEADPHONE_SURROUND_STRENGTH, vheQuality
        )
        send(
            spk ? Param.SPK_SPECTRUM_EXTENSION_ENABLE : Param.HP_SPECTRUM_EXTENSION_ENABLE,
            spectrumExtensionEnabled ? 1 : 0
        )
        send(
            spk ? Param.SPK_SPECTRUM_EXTENSION_BARK : Param.HP_SPECTRUM_EXTENSION_BARK,
            ViPERState.vseBarkValues[safe: spectrumExtensionBark] ?? 7600
        )
        send(
            spk
                ? Param.SPK_SPECTRUM_EXTENSION_BARK_RECONSTRUCT
                : Param.HP_SPECTRUM_EXTENSION_BARK_RECONSTRUCT,
            Int(Double(spectrumExtensionBarkReconstruct) * 5.6)
        )
        send(
            spk ? Param.SPK_DDC_ENABLE : Param.HP_DDC_ENABLE, ddcEnabled && !ddcFilePath.isEmpty ? 1 : 0
        )
        send(Param.SPK_SPEAKER_CORRECTION_ENABLE, speakerCorrectionEnabled ? 1 : 0)
    }
    
    /// Sends a single EQ band update to the DSP
    func sendEQBand(index: Int, level: Float) {
        equalizerBandsMap[equalizerBandCount] = equalizerBands
        let param = isActiveSpk ? Param.SPK_EQ_BAND_LEVEL : Param.HP_EQ_BAND_LEVEL
        send(param, index, Int(level * 100))
    }
    
    /// Changes the EQ band count, preserving existing band data in the map
    func setEQBandCount(_ count: Int) {
        let oldCount = equalizerBandCount
        logger.debug("EQ band count: \(oldCount) -> \(count)")
        equalizerBandsMap[oldCount] = equalizerBands
        
        equalizerBandCount = count
        let restored = equalizerBandsMap[count] ?? Array(repeating: 0.0, count: count)
        equalizerBands = restored
        
        let param = isActiveSpk ? Param.SPK_EQ_BAND_COUNT : Param.HP_EQ_BAND_COUNT
        send(param, count)
        let bandParam = isActiveSpk ? Param.SPK_EQ_BAND_LEVEL : Param.HP_EQ_BAND_LEVEL
        for i in 0 ..< count {
            send(bandParam, i, Int(restored[i] * 100))
        }
    }
    
    /// Sends all Dynamic System filter coefficients atomically without transient mismatched pairs.
    func sendDynamicSystemCoefficients() {
        guard fxType == activeDeviceType else { return }
        let spk = isActiveSpk
        send(
            spk ? Param.SPK_DYNAMIC_SYSTEM_X_COEFFICIENTS : Param.HP_DYNAMIC_SYSTEM_X_COEFFICIENTS,
            dsXLow, dsXHigh
        )
        send(
            spk ? Param.SPK_DYNAMIC_SYSTEM_Y_COEFFICIENTS : Param.HP_DYNAMIC_SYSTEM_Y_COEFFICIENTS,
            dsYLow, dsYHigh
        )
        send(
            spk ? Param.SPK_DYNAMIC_SYSTEM_SIDE_GAIN : Param.HP_DYNAMIC_SYSTEM_SIDE_GAIN,
            dsSideGainLow, dsSideGainHigh
        )
    }

    /// Parses and applies a Dynamic System device preset from the coeffs table
    func applyDynamicSystemDevice(_ index: Int) {
        guard index >= 0 && index < ViPERState.dynamicSystemDevices.count else { return }
        let coeffs = ViPERState.dynamicSystemDevices[index].coeffs
        let parts = coeffs.split(separator: ";").compactMap { Int($0) }
        guard parts.count >= 6 else { return }
        let wasSuppressed = suppressDispatch
        suppressDispatch = true
        dsXLow = parts[0]
        dsXHigh = parts[1]
        dsYLow = parts[2]
        dsYHigh = parts[3]
        dsSideGainLow = parts[4]
        dsSideGainHigh = parts[5]
        suppressDispatch = wasSuppressed
        if !wasSuppressed {
            sendDynamicSystemCoefficients()
        }
    }
}
