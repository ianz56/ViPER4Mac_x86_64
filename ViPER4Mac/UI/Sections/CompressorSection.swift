// ViPER4Mac/UI/Sections/CompressorSection.swift
import SwiftUI

extension PopoverContentView {
    
    var compressorSection: some View {
        VStack(spacing: 4) {
            SectionHeader(
                title: Text("FET Compressor"), icon: "rectangle.compress.vertical", id: "comp",
                isOn: $state.fetCompressorEnabled, expandedSections: $expandedSections
            )
            if expandedSections.contains("comp") {
                VStack(spacing: 4) {
                    ParamSlider(label: Text("Threshold"), intValue: $state.fetCompressorThreshold, range: 0 ... 200)
                    ParamSlider(label: Text("Ratio"), intValue: $state.fetCompressorRatio, range: 0 ... 200)
                    ToggleRow(label: Text("Auto Knee"), isOn: $state.fetCompressorAutoKnee)
                    ParamSlider(
                        label: Text("Knee"), intValue: $state.fetCompressorKnee, range: 0 ... 200,
                        enabled: !state.fetCompressorAutoKnee
                    )
                    ParamSlider(label: Text("Knee Multi"), intValue: $state.fetCompressorKneeMulti, range: 0 ... 200)
                    ToggleRow(label: Text("Auto Gain"), isOn: $state.fetCompressorAutoGain)
                    ParamSlider(
                        label: Text("Gain"), intValue: $state.fetCompressorGain, range: 0 ... 200,
                        enabled: !state.fetCompressorAutoGain
                    )
                    ToggleRow(label: Text("Auto Attack"), isOn: $state.fetCompressorAutoAttack)
                    ParamSlider(
                        label: Text("Attack"), intValue: $state.fetCompressorAttack, range: 0 ... 200,
                        enabled: !state.fetCompressorAutoAttack
                    )
                    ParamSlider(label: Text("Max Attack"), intValue: $state.fetCompressorMaxAttack, range: 0 ... 200)
                    ToggleRow(label: Text("Auto Release"), isOn: $state.fetCompressorAutoRelease)
                    ParamSlider(
                        label: Text("Release"), intValue: $state.fetCompressorRelease, range: 0 ... 200,
                        enabled: !state.fetCompressorAutoRelease
                    )
                    ParamSlider(label: Text("Max Release"), intValue: $state.fetCompressorMaxRelease, range: 0 ... 200)
                    ParamSlider(label: Text("Crest"), intValue: $state.fetCompressorCrest, range: 0 ... 300)
                    ParamSlider(label: Text("Adapt"), intValue: $state.fetCompressorAdapt, range: 0 ... 200)
                    ToggleRow(label: Text("No Clip"), isOn: $state.fetCompressorNoClip)
                }
                .padding(.leading, 4)
            }
        }
    }
}
