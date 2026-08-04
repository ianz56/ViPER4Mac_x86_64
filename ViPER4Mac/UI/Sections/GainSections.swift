// ViPER4Mac/UI/Sections/GainSections.swift
import SwiftUI

extension PopoverContentView {
    
    var agcSection: some View {
        VStack(spacing: 4) {
            SectionHeader(
                title: Text("Playback Gain Control"), icon: "chart.line.uptrend.xyaxis", id: "agc",
                isOn: $state.playbackGainEnabled, expandedSections: $expandedSections
            )
            if expandedSections.contains("agc") {
                VStack(spacing: 4) {
                    SteppedSlider(label: Text("Strength"), value: $state.playbackGainStrength, maxIndex: 2)
                    SteppedSlider(label: Text("Max Gain"), value: $state.playbackGainMaxGain, maxIndex: 10)
                    let threshValues = ViPERState.limiterValues
                    let threshPct = threshValues[safe: state.playbackGainOutputThreshold] ?? 100
                    let threshDb = threshPct > 0 ? 20.0 * log10(Double(threshPct) / 100.0) : -99.9
                    SteppedSlider(
                        label: Text("Threshold"), value: $state.playbackGainOutputThreshold,
                        maxIndex: threshValues.count - 1,
                        displayLabel: String(format: "%.1fdB", threshDb),
                        displayValue: { i in
                            let pct = threshValues[safe: i] ?? 100
                            return pct > 0 ? 20.0 * log10(Double(pct) / 100.0) : -99.9
                        }
                    )
                }
                .padding(.leading, 4)
            }
        }
    }
    
    var spectrumSection: some View {
        VStack(spacing: 4) {
            SectionHeader(
                title: Text("Spectrum Extension"), icon: "water.waves", id: "vse",
                isOn: $state.spectrumExtensionEnabled, expandedSections: $expandedSections
            )
            if expandedSections.contains("vse") {
                VStack(spacing: 4) {
                    SteppedSlider(
                        label: Text("Strength"), value: $state.spectrumExtensionBark, maxIndex: 10
                    )
                    ParamSlider(
                        label: Text("Exciter"), intValue: $state.spectrumExtensionBarkReconstruct, range: 0 ... 100,
                        displayFn: { "\($0)%" }
                    )
                }
                .padding(.leading, 4)
            }
        }
    }
}