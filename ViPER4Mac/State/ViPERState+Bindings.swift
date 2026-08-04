// ViPER4Mac/State/ViPERState+Bindings.swift
import Combine
import Foundation

private let logger = AppLogger(category: "ViPERState")

/// Combine pipelines that react to @Published property changes
/// and forward them to the DSP engine.  Each sink drops the initial
/// value (`.dropFirst()`) so we don't re-dispatch on launch.
extension ViPERState {
    
    func setupBindings() {
        $isEnabled.dropFirst().sink { on in
            AudioEngine.shared.processingEnabled = on
            logger.info("Processing \(on ? "enabled" : "disabled")")
        }.store(in: &cancellables)
        
        $fxType.dropFirst().sink { [weak self] newType in
            guard let self, !self.suppressDispatch else { return }
            logger.info("FX tab switched to \(newType == .speaker ? "speaker" : "headphone")")
            self.persistCurrentDeviceProfile()
            let previousWasSpk = newType == .speaker ? false : true
            self.saveToMode(isSpk: previousWasSpk)
            let source = newType == .speaker ? self.speakerState : self.headphoneState
            self.loadModeToActive(source)
            self.reloadActiveFiles()
            self.persistDeviceProfilesToDisk()
        }.store(in: &cancellables)
        
        $outputVolume.dropFirst().sink { [weak self] idx in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            let v = ViPERState.outputVolumeValues[safe: idx] ?? 100
            self.send(self.isActiveSpk ? Param.SPK_OUTPUT_VOLUME : Param.HP_OUTPUT_VOLUME, v)
        }.store(in: &cancellables)
        
        $channelPan.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_CHANNEL_PAN : Param.HP_CHANNEL_PAN, v)
        }.store(in: &cancellables)
        
        $limiter.dropFirst().sink { [weak self] idx in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            let v = ViPERState.limiterValues[safe: idx] ?? 100
            self.send(self.isActiveSpk ? Param.SPK_LIMITER : Param.HP_LIMITER, v)
        }.store(in: &cancellables)
        
        $equalizerEnabled.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_EQ_ENABLE : Param.HP_EQ_ENABLE, on ? 1 : 0)
        }.store(in: &cancellables)
        
        $viperBassEnabled.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_BASS_ENABLE : Param.HP_BASS_ENABLE, on ? 1 : 0)
        }.store(in: &cancellables)
        
        $viperBassMode.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_BASS_MODE : Param.HP_BASS_MODE, v)
        }.store(in: &cancellables)
        
        $viperBassFrequency.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_BASS_FREQUENCY : Param.HP_BASS_FREQUENCY, v + 15)
        }.store(in: &cancellables)
        
        $viperBassGain.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_BASS_GAIN : Param.HP_BASS_GAIN, v * 50 + 50)
        }.store(in: &cancellables)
        
        $viperBassAntiPop.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_BASS_ANTI_POP : Param.HP_BASS_ANTI_POP, on ? 1 : 0)
        }.store(in: &cancellables)
        
        $viperBassMonoEnabled.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_BASS_MONO_ENABLE : Param.HP_BASS_MONO_ENABLE, on ? 1 : 0
            )
        }.store(in: &cancellables)
        
        $viperBassMonoMode.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_BASS_MONO_MODE : Param.HP_BASS_MONO_MODE, v)
        }.store(in: &cancellables)
        
        $viperBassMonoFrequency.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_BASS_MONO_FREQUENCY : Param.HP_BASS_MONO_FREQUENCY, v + 15
            )
        }.store(in: &cancellables)
        
        $viperBassMonoGain.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_BASS_MONO_GAIN : Param.HP_BASS_MONO_GAIN, v * 50 + 50)
        }.store(in: &cancellables)
        
        $viperBassMonoAntiPop.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_BASS_MONO_ANTI_POP : Param.HP_BASS_MONO_ANTI_POP, on ? 1 : 0
            )
        }.store(in: &cancellables)
        
        $viperClarityEnabled.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_CLARITY_ENABLE : Param.HP_CLARITY_ENABLE, on ? 1 : 0)
        }.store(in: &cancellables)
        
        $viperClarityMode.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_CLARITY_MODE : Param.HP_CLARITY_MODE, v)
        }.store(in: &cancellables)
        
        $viperClarityGain.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_CLARITY_GAIN : Param.HP_CLARITY_GAIN, v * 50)
        }.store(in: &cancellables)
        
        $fieldSurroundEnabled.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_FIELD_SURROUND_ENABLE : Param.HP_FIELD_SURROUND_ENABLE,
                on ? 1 : 0
            )
        }.store(in: &cancellables)
        
        $fieldSurroundWidening.dropFirst().sink { [weak self] idx in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            let v = ViPERState.fieldSurroundWideningValues[safe: idx] ?? 0
            self.send(
                self.isActiveSpk ? Param.SPK_FIELD_SURROUND_WIDENING : Param.HP_FIELD_SURROUND_WIDENING, v
            )
        }.store(in: &cancellables)
        
        $fieldSurroundMidImage.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_FIELD_SURROUND_MID_IMAGE : Param.HP_FIELD_SURROUND_MID_IMAGE,
                v * 10 + 100
            )
        }.store(in: &cancellables)
        
        $fieldSurroundDepth.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_FIELD_SURROUND_DEPTH : Param.HP_FIELD_SURROUND_DEPTH,
                v * 75 + 200
            )
        }.store(in: &cancellables)
        
        $diffSurroundEnabled.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_DIFF_SURROUND_ENABLE : Param.HP_DIFF_SURROUND_ENABLE,
                on ? 1 : 0
            )
        }.store(in: &cancellables)
        
        $diffSurroundDelay.dropFirst().sink { [weak self] idx in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            let v = ViPERState.diffSurroundDelayValues[safe: idx] ?? 500
            self.send(self.isActiveSpk ? Param.SPK_DIFF_SURROUND_DELAY : Param.HP_DIFF_SURROUND_DELAY, v)
        }.store(in: &cancellables)
        
        $diffSurroundReverse.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_DIFF_SURROUND_REVERSE : Param.HP_DIFF_SURROUND_REVERSE,
                on ? 1 : 0
            )
        }.store(in: &cancellables)
        
        $reverberationEnabled.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_REVERB_ENABLE : Param.HP_REVERB_ENABLE, on ? 1 : 0)
        }.store(in: &cancellables)
        
        $reverberationRoomSize.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_REVERB_ROOM_SIZE : Param.HP_REVERB_ROOM_SIZE, v * 10)
        }.store(in: &cancellables)
        
        $reverberationRoomWidth.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_REVERB_ROOM_WIDTH : Param.HP_REVERB_ROOM_WIDTH, v * 10)
        }.store(in: &cancellables)
        
        $reverberationRoomDampening.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_REVERB_ROOM_DAMPENING : Param.HP_REVERB_ROOM_DAMPENING, v
            )
        }.store(in: &cancellables)
        
        $reverberationWetSignal.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_REVERB_ROOM_WET_SIGNAL : Param.HP_REVERB_ROOM_WET_SIGNAL, v
            )
        }.store(in: &cancellables)
        
        $reverberationDrySignal.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_REVERB_ROOM_DRY_SIGNAL : Param.HP_REVERB_ROOM_DRY_SIGNAL, v
            )
        }.store(in: &cancellables)
        
        $dynamicSystemEnabled.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_DYNAMIC_SYSTEM_ENABLE : Param.HP_DYNAMIC_SYSTEM_ENABLE,
                on ? 1 : 0
            )
        }.store(in: &cancellables)
        
        $dynamicSystemDevice.dropFirst().sink { [weak self] idx in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.applyDynamicSystemDevice(idx)
        }.store(in: &cancellables)
        
        $dynamicSystemStrength.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_DYNAMIC_SYSTEM_STRENGTH : Param.HP_DYNAMIC_SYSTEM_STRENGTH,
                v * 20 + 100
            )
        }.store(in: &cancellables)
        
        $dsXLow.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk
                    ? Param.SPK_DYNAMIC_SYSTEM_X_COEFFICIENTS : Param.HP_DYNAMIC_SYSTEM_X_COEFFICIENTS, v,
                self.dsXHigh
            )
        }.store(in: &cancellables)
        
        $dsXHigh.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk
                    ? Param.SPK_DYNAMIC_SYSTEM_X_COEFFICIENTS : Param.HP_DYNAMIC_SYSTEM_X_COEFFICIENTS,
                self.dsXLow, v
            )
        }.store(in: &cancellables)
        
        $dsYLow.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk
                    ? Param.SPK_DYNAMIC_SYSTEM_Y_COEFFICIENTS : Param.HP_DYNAMIC_SYSTEM_Y_COEFFICIENTS, v,
                self.dsYHigh
            )
        }.store(in: &cancellables)
        
        $dsYHigh.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk
                    ? Param.SPK_DYNAMIC_SYSTEM_Y_COEFFICIENTS : Param.HP_DYNAMIC_SYSTEM_Y_COEFFICIENTS,
                self.dsYLow, v
            )
        }.store(in: &cancellables)
        
        $dsSideGainLow.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_DYNAMIC_SYSTEM_SIDE_GAIN : Param.HP_DYNAMIC_SYSTEM_SIDE_GAIN,
                v, self.dsSideGainHigh
            )
        }.store(in: &cancellables)
        
        $dsSideGainHigh.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_DYNAMIC_SYSTEM_SIDE_GAIN : Param.HP_DYNAMIC_SYSTEM_SIDE_GAIN,
                self.dsSideGainLow, v
            )
        }.store(in: &cancellables)
        
        $tubeSimulatorEnabled.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_TUBE_SIMULATOR_ENABLE : Param.HP_TUBE_SIMULATOR_ENABLE,
                on ? 1 : 0
            )
        }.store(in: &cancellables)
        
        $analogXEnabled.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_ANALOGX_ENABLE : Param.HP_ANALOGX_ENABLE, on ? 1 : 0)
        }.store(in: &cancellables)
        
        $analogXMode.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_ANALOGX_MODE : Param.HP_ANALOGX_MODE, v)
        }.store(in: &cancellables)
        
        $cureEnabled.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_CURE_ENABLE : Param.HP_CURE_ENABLE, on ? 1 : 0)
        }.store(in: &cancellables)
        
        $cureCrossfeedStrength.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_CURE_STRENGTH : Param.HP_CURE_STRENGTH, v)
        }.store(in: &cancellables)
        
        $vheEnabled.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_HEADPHONE_SURROUND_ENABLE : Param.HP_HEADPHONE_SURROUND_ENABLE,
                on ? 1 : 0
            )
        }.store(in: &cancellables)
        
        $vheQuality.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk
                    ? Param.SPK_HEADPHONE_SURROUND_STRENGTH : Param.HP_HEADPHONE_SURROUND_STRENGTH, v
            )
        }.store(in: &cancellables)
        
        $spectrumExtensionEnabled.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_SPECTRUM_EXTENSION_ENABLE : Param.HP_SPECTRUM_EXTENSION_ENABLE,
                on ? 1 : 0
            )
        }.store(in: &cancellables)
        
        $spectrumExtensionBark.dropFirst().sink { [weak self] idx in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            let v = ViPERState.vseBarkValues[safe: idx] ?? 7600
            self.send(
                self.isActiveSpk ? Param.SPK_SPECTRUM_EXTENSION_BARK : Param.HP_SPECTRUM_EXTENSION_BARK, v
            )
        }.store(in: &cancellables)
        
        $spectrumExtensionBarkReconstruct.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk
                    ? Param.SPK_SPECTRUM_EXTENSION_BARK_RECONSTRUCT
                    : Param.HP_SPECTRUM_EXTENSION_BARK_RECONSTRUCT, Int(Double(v) * 5.6)
            )
        }.store(in: &cancellables)
        
        // FET Compressor
        $fetCompressorEnabled.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_FET_COMPRESSOR_ENABLE : Param.HP_FET_COMPRESSOR_ENABLE,
                on ? 100 : 0
            )
        }.store(in: &cancellables)
        $fetCompressorThreshold.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_FET_COMPRESSOR_THRESHOLD : Param.HP_FET_COMPRESSOR_THRESHOLD, v
            )
        }.store(in: &cancellables)
        $fetCompressorRatio.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_FET_COMPRESSOR_RATIO : Param.HP_FET_COMPRESSOR_RATIO, v
            )
        }.store(in: &cancellables)
        $fetCompressorAutoKnee.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_FET_COMPRESSOR_AUTO_KNEE : Param.HP_FET_COMPRESSOR_AUTO_KNEE,
                on ? 100 : 0
            )
        }.store(in: &cancellables)
        $fetCompressorKnee.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_FET_COMPRESSOR_KNEE : Param.HP_FET_COMPRESSOR_KNEE, v)
        }.store(in: &cancellables)
        $fetCompressorKneeMulti.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_FET_COMPRESSOR_KNEE_MULTI : Param.HP_FET_COMPRESSOR_KNEE_MULTI,
                v
            )
        }.store(in: &cancellables)
        $fetCompressorAutoGain.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_FET_COMPRESSOR_AUTO_GAIN : Param.HP_FET_COMPRESSOR_AUTO_GAIN,
                on ? 100 : 0
            )
        }.store(in: &cancellables)
        $fetCompressorGain.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_FET_COMPRESSOR_GAIN : Param.HP_FET_COMPRESSOR_GAIN, v)
        }.store(in: &cancellables)
        $fetCompressorAutoAttack.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk
                    ? Param.SPK_FET_COMPRESSOR_AUTO_ATTACK : Param.HP_FET_COMPRESSOR_AUTO_ATTACK, on ? 100 : 0
            )
        }.store(in: &cancellables)
        $fetCompressorAttack.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_FET_COMPRESSOR_ATTACK : Param.HP_FET_COMPRESSOR_ATTACK, v
            )
        }.store(in: &cancellables)
        $fetCompressorMaxAttack.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_FET_COMPRESSOR_MAX_ATTACK : Param.HP_FET_COMPRESSOR_MAX_ATTACK,
                v
            )
        }.store(in: &cancellables)
        $fetCompressorAutoRelease.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk
                    ? Param.SPK_FET_COMPRESSOR_AUTO_RELEASE : Param.HP_FET_COMPRESSOR_AUTO_RELEASE,
                on ? 100 : 0
            )
        }.store(in: &cancellables)
        $fetCompressorRelease.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_FET_COMPRESSOR_RELEASE : Param.HP_FET_COMPRESSOR_RELEASE, v
            )
        }.store(in: &cancellables)
        $fetCompressorMaxRelease.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk
                    ? Param.SPK_FET_COMPRESSOR_MAX_RELEASE : Param.HP_FET_COMPRESSOR_MAX_RELEASE, v
            )
        }.store(in: &cancellables)
        $fetCompressorCrest.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_FET_COMPRESSOR_CREST : Param.HP_FET_COMPRESSOR_CREST, v
            )
        }.store(in: &cancellables)
        $fetCompressorAdapt.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_FET_COMPRESSOR_ADAPT : Param.HP_FET_COMPRESSOR_ADAPT, v
            )
        }.store(in: &cancellables)
        $fetCompressorNoClip.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_FET_COMPRESSOR_NO_CLIP : Param.HP_FET_COMPRESSOR_NO_CLIP,
                on ? 100 : 0
            )
        }.store(in: &cancellables)
        
        // Playback Gain
        $playbackGainEnabled.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(self.isActiveSpk ? Param.SPK_AGC_ENABLE : Param.HP_AGC_ENABLE, on ? 1 : 0)
        }.store(in: &cancellables)
        $playbackGainStrength.dropFirst().sink { [weak self] idx in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            let v = ViPERState.agcRatioValues[safe: idx] ?? 50
            self.send(self.isActiveSpk ? Param.SPK_AGC_RATIO : Param.HP_AGC_RATIO, v)
        }.store(in: &cancellables)
        $playbackGainMaxGain.dropFirst().sink { [weak self] idx in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            let v = ViPERState.agcMaxGainValues[safe: idx] ?? 100
            self.send(self.isActiveSpk ? Param.SPK_AGC_MAX_SCALER : Param.HP_AGC_MAX_SCALER, v)
        }.store(in: &cancellables)
        $playbackGainOutputThreshold.dropFirst().sink { [weak self] idx in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            let v = ViPERState.limiterValues[safe: idx] ?? 100
            self.send(self.isActiveSpk ? Param.SPK_AGC_VOLUME : Param.HP_AGC_VOLUME, v)
        }.store(in: &cancellables)
        
        // Convolver
        $convolutionEnabled.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            let effective = on && !self.convolutionKernelPath.isEmpty ? 1 : 0
            self.send(
                self.isActiveSpk ? Param.SPK_CONVOLVER_ENABLE : Param.HP_CONVOLVER_ENABLE, effective
            )
        }.store(in: &cancellables)
        $convolutionCrossChannel.dropFirst().sink { [weak self] v in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(
                self.isActiveSpk ? Param.SPK_CONVOLVER_CROSS_CHANNEL : Param.HP_CONVOLVER_CROSS_CHANNEL, v
            )
        }.store(in: &cancellables)
        
        // DDC
        $ddcEnabled.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            let effective = on && !self.ddcFilePath.isEmpty ? 1 : 0
            self.send(self.isActiveSpk ? Param.SPK_DDC_ENABLE : Param.HP_DDC_ENABLE, effective)
        }.store(in: &cancellables)
        
        // Speaker Correction
        $speakerCorrectionEnabled.dropFirst().sink { [weak self] on in
            guard let self, !self.suppressDispatch, self.fxType == self.activeDeviceType else { return }
            self.send(Param.SPK_SPEAKER_CORRECTION_ENABLE, on ? 1 : 0)
        }.store(in: &cancellables)
    }
}
