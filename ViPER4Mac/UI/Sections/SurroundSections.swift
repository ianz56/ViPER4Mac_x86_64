// ViPER4Mac/UI/Sections/SurroundSections.swift
import SwiftUI

extension PopoverContentView {
    
    var surroundSection: some View {
        VStack(spacing: 4) {
            SectionHeader(
                title: Text("Field Surround"), icon: "dot.radiowaves.left.and.right", id: "surround",
                isOn: $state.fieldSurroundEnabled, expandedSections: $expandedSections
            )
            if expandedSections.contains("surround") {
                VStack(spacing: 4) {
                    SteppedSlider(
                        label: Text("Widening"), value: $state.fieldSurroundWidening, maxIndex: 8
                    )
                    SteppedSlider(
                        label: Text("Mid Image"), value: $state.fieldSurroundMidImage, maxIndex: 10
                    )
                    SteppedSlider(label: Text("Depth"), value: $state.fieldSurroundDepth, maxIndex: 10)
                }
                .padding(.leading, 4)
            }
        }
    }
    
    var diffSurroundSection: some View {
        VStack(spacing: 4) {
            SectionHeader(
                title: Text("Differential Surround"), icon: "person.wave.2", id: "diffsurr",
                isOn: $state.diffSurroundEnabled, expandedSections: $expandedSections
            )
            if expandedSections.contains("diffsurr") {
                VStack(spacing: 4) {
                    let delayVal = ViPERState.diffSurroundDelayValues[safe: state.diffSurroundDelay] ?? 500
                    SteppedSlider(
                        label: Text("Delay"), value: $state.diffSurroundDelay, maxIndex: 19,
                        displayLabel: "\(delayVal / 100)ms",
                        displayValue: { i in Double((ViPERState.diffSurroundDelayValues[safe: i] ?? 500) / 100) }
                    )
                    ToggleRow(label: Text("Reverse"), isOn: $state.diffSurroundReverse)
                }
                .padding(.leading, 4)
            }
        }
    }
    
    var vheSection: some View {
        VStack(spacing: 4) {
            SectionHeader(
                title: Text("Headphone Surround+"), icon: "headphones", id: "vhe",
                isOn: $state.vheEnabled, expandedSections: $expandedSections
            )
            if expandedSections.contains("vhe") {
                SteppedSlider(label: Text("Quality"), value: $state.vheQuality, maxIndex: 4)
                    .padding(.leading, 4)
            }
        }
    }
    
    var reverbSection: some View {
        VStack(spacing: 4) {
            SectionHeader(
                title: Text("Reverberation"), icon: "aqi.medium", id: "reverb",
                isOn: $state.reverberationEnabled, expandedSections: $expandedSections
            )
            if expandedSections.contains("reverb") {
                VStack(spacing: 4) {
                    SteppedSlider(
                        label: Text("Room Size"), value: $state.reverberationRoomSize, maxIndex: 10
                    )
                    SteppedSlider(label: Text("Width"), value: $state.reverberationRoomWidth, maxIndex: 10)
                    SteppedSlider(
                        label: Text("Dampening"), value: $state.reverberationRoomDampening, maxIndex: 10
                    )
                    ParamSlider(
                        label: Text("Wet"), intValue: $state.reverberationWetSignal, range: 0 ... 100,
                        displayFn: { "\($0)%" }
                    )
                    ParamSlider(
                        label: Text("Dry"), intValue: $state.reverberationDrySignal, range: 0 ... 100,
                        displayFn: { "\($0)%" }
                    )
                }
                .padding(.leading, 4)
            }
        }
    }
}