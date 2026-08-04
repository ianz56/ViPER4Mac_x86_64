// ViPER4Mac/UI/Sections/BassSections.swift
import SwiftUI

extension PopoverContentView {
    
    var bassSection: some View {
        VStack(spacing: 4) {
            SectionHeader(
                title: Text("ViPER Bass"), icon: "waveform", id: "bass",
                isOn: $state.viperBassEnabled, expandedSections: $expandedSections
            )
            if expandedSections.contains("bass") {
                VStack(spacing: 4) {
                    Picker("Mode", selection: $state.viperBassMode) {
                        Text("Natural").tag(0)
                        Text("Pure Bass+").tag(1)
                        Text("Subwoofer").tag(2)
                    }
                    .pickerStyle(.segmented)
                    if state.viperBassMode != 2 {
                        ParamSlider(
                            label: Text("Frequency"), intValue: $state.viperBassFrequency, range: 0 ... 135,
                            displayFn: { "\($0 + 15)Hz" }, parseTransform: { $0 - 15 }
                        )
                    }
                    SteppedSlider(
                        label: Text("Gain"), value: $state.viperBassGain, maxIndex: 19,
                        displayLabel: ViPERState.bassGainDbLabels[safe: state.viperBassGain].map { "\($0)dB" } ?? "--",
                        displayValue: { i in Double(ViPERState.bassGainDbLabels[safe: i] ?? "0") ?? 0 }
                    )
                    ToggleRow(label: Text("Fade-in"), isOn: $state.viperBassAntiPop)
                }
                .padding(.leading, 4)
            }
        }
    }
    
    var bassMonoSection: some View {
        VStack(spacing: 4) {
            SectionHeader(
                title: Text("ViPER Bass Mono"), icon: "waveform", id: "bassMono",
                isOn: $state.viperBassMonoEnabled, expandedSections: $expandedSections
            )
            if expandedSections.contains("bassMono") {
                VStack(spacing: 4) {
                    Picker("Mode", selection: $state.viperBassMonoMode) {
                        Text("Natural").tag(0)
                        Text("Pure Bass+").tag(1)
                        Text("Subwoofer").tag(2)
                    }
                    .pickerStyle(.segmented)
                    if state.viperBassMonoMode != 2 {
                        ParamSlider(
                            label: Text("Frequency"), intValue: $state.viperBassMonoFrequency, range: 0 ... 135,
                            displayFn: { "\($0 + 15)Hz" }, parseTransform: { $0 - 15 }
                        )
                    }
                    SteppedSlider(
                        label: Text("Gain"), value: $state.viperBassMonoGain, maxIndex: 19,
                        displayLabel: ViPERState.bassGainDbLabels[safe: state.viperBassMonoGain].map { "\($0)dB" } ?? "--",
                        displayValue: { i in Double(ViPERState.bassGainDbLabels[safe: i] ?? "0") ?? 0 }
                    )
                    ToggleRow(label: Text("Fade-in"), isOn: $state.viperBassMonoAntiPop)
                }
                .padding(.leading, 4)
            }
        }
    }
    
    var claritySection: some View {
        VStack(spacing: 4) {
            SectionHeader(
                title: Text("ViPER Clarity"), icon: "ear", id: "clarity",
                isOn: $state.viperClarityEnabled, expandedSections: $expandedSections
            )
            if expandedSections.contains("clarity") {
                VStack(spacing: 4) {
                    Picker("Mode", selection: $state.viperClarityMode) {
                        Text("Natural").tag(0)
                        Text("OZone+").tag(1)
                        Text("XHiFi").tag(2)
                    }
                    .pickerStyle(.segmented)
                    SteppedSlider(
                        label: Text("Gain"), value: $state.viperClarityGain, maxIndex: 9,
                        displayLabel: ViPERState.clarityGainDbLabels[safe: state.viperClarityGain].map { "\($0)dB" } ?? "--",
                        displayValue: { i in Double(ViPERState.clarityGainDbLabels[safe: i] ?? "0") ?? 0 }
                    )
                }
                .padding(.leading, 4)
            }
        }
    }
}