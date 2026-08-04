// ViPER4Mac/UI/Sections/DynamicSystemSection.swift
import SwiftUI

extension PopoverContentView {
    
    var dynamicSystemSection: some View {
        VStack(spacing: 4) {
            SectionHeader(
                title: Text("Dynamic System"), icon: "hifispeaker.fill", id: "dynsys",
                isOn: $state.dynamicSystemEnabled, expandedSections: $expandedSections
            )
            if expandedSections.contains("dynsys") {
                VStack(spacing: 4) {
                    HStack {
                        Picker("Device", selection: $state.dynamicSystemDevice) {
                            ForEach(0 ..< ViPERState.dynamicSystemDevices.count, id: \.self) { i in
                                Text(ViPERState.dynamicSystemDevices[i].name).tag(i)
                            }
                            if !state.dsPresetFiles.isEmpty {
                                Divider()
                                ForEach(Array(state.dsPresetFiles.enumerated()), id: \.offset) { i, name in
                                    Text(name).tag(1000 + i)
                                }
                            }
                        }
                        .onChange(of: state.dynamicSystemDevice) {
                            let newValue = state.dynamicSystemDevice
                            if newValue >= 1000 {
                                let idx = newValue - 1000
                                guard idx < state.dsPresetFiles.count else { return }
                                state.loadDsPreset(name: state.dsPresetFiles[idx])
                            }
                        }
                        Button {
                            showSaveDsPreset = true
                            dsPresetName = ""
                        } label: {
                            Image(systemName: "square.and.arrow.down")
                                .font(.system(size: 11))
                        }
                        .buttonStyle(.borderless)
                        .help("Save current DS as preset")
                        if state.dynamicSystemDevice >= 1000 {
                            Button {
                                let idx = state.dynamicSystemDevice - 1000
                                guard idx < state.dsPresetFiles.count else { return }
                                state.deleteDsPreset(name: state.dsPresetFiles[idx])
                                state.dynamicSystemDevice = 0
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.red)
                            }
                            .buttonStyle(.borderless)
                            .help("Delete selected preset")
                        }
                    }
                    .sheet(isPresented: $showSaveDsPreset) {
                        VStack(spacing: 12) {
                            Text("Save DS Preset")
                                .font(.headline)
                            TextField("Preset name", text: $dsPresetName)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 200)
                            HStack(spacing: 8) {
                                Button("Cancel") {
                                    showSaveDsPreset = false
                                }
                                Button("Save") {
                                    let trimmed = dsPresetName.trimmingCharacters(in: .whitespacesAndNewlines)
                                    guard !trimmed.isEmpty else { return }
                                    state.saveDsPreset(name: trimmed)
                                    showSaveDsPreset = false
                                    if let idx = state.dsPresetFiles.firstIndex(of: trimmed) {
                                        state.dynamicSystemDevice = 1000 + idx
                                    }
                                }
                                .disabled(dsPresetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                .keyboardShortcut(.defaultAction)
                            }
                        }
                        .padding(20)
                    }
                    ParamSlider(
                        label: Text("Strength"), intValue: $state.dynamicSystemStrength, range: 0 ... 100,
                        displayFn: { "\($0)%" }
                    )
                    ParamSlider(
                        label: Text("X Low Freq"), intValue: $state.dsXLow, range: 0 ... 2400,
                        displayFn: { "\($0) Hz" }
                    )
                    ParamSlider(
                        label: Text("X High Freq"), intValue: $state.dsXHigh, range: 0 ... 12000,
                        displayFn: { "\($0) Hz" }
                    )
                    ParamSlider(
                        label: Text("Y Low Freq"), intValue: $state.dsYLow, range: 0 ... 200,
                        displayFn: { "\($0) Hz" }
                    )
                    ParamSlider(
                        label: Text("Y High Freq"), intValue: $state.dsYHigh, range: 0 ... 300,
                        displayFn: { "\($0) Hz" }
                    )
                    ParamSlider(
                        label: Text("Side Gain Lo"), intValue: $state.dsSideGainLow, range: 0 ... 100,
                        displayFn: { "\($0)%" }
                    )
                    ParamSlider(
                        label: Text("Side Gain Hi"), intValue: $state.dsSideGainHigh, range: 0 ... 100,
                        displayFn: { "\($0)%" }
                    )
                }
                .padding(.leading, 4)
            }
        }
    }
}
