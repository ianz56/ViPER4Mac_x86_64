// ViPER4Mac/UI/PopoverContentView.swift
import CoreAudio
import SwiftUI
import UniformTypeIdentifiers

struct PopoverContentView: View {
    @ObservedObject var state = ViPERState.shared
    
    @State var expandedSections: Set<String> = []
    @State var presetName: String = ""
    @State var showSavePreset = false
    @State var showDriverStatus = false
    @State var dsPresetName: String = ""
    @State var showSaveDsPreset = false
    
    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                headerSection
                Divider()
                presetSection
                Divider()
                outputSection
                Divider()
                effectSections
                Divider()
                footerSection
            }
            .padding(12)
        }
        .frame(width: 340, height: 560)
        .controlSize(.small)
    }
    
    // MARK: - Header
    
    var headerSection: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: "waveform.path.ecg.rectangle")
                    .foregroundStyle(Color.viperAccent)
                Text("ViPER4Mac")
                    .font(.headline)
                    .fontWeight(.bold)
                    .foregroundStyle(Color.viperAccent)
                Button {
                    showDriverStatus.toggle()
                } label: {
                    Image(systemName: "info.circle")
                        .font(.caption)
                        .foregroundStyle(statusInfoIconColor)
                }
                .buttonStyle(.borderless)
                .popover(isPresented: $showDriverStatus, arrowEdge: .bottom) {
                    DriverStatusView(state: state)
                }
                Spacer()
                Toggle("", isOn: $state.isEnabled)
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .tint(.viperPurple)
            }
            
            if !state.availableOutputDevices.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "hifispeaker.2")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 16)
                    Picker("", selection: $state.selectedOutputDeviceID) {
                        ForEach(state.availableOutputDevices) { device in
                            Text(device.name).tag(device.id)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
    
    // MARK: - Presets
    
    var presetSection: some View {
        VStack(spacing: 4) {
            if showSavePreset {
                HStack(spacing: 6) {
                    TextField("Preset name", text: $presetName)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                    Button("Save") {
                        let trimmed = presetName.trimmingCharacters(in: .whitespaces)
                        guard !trimmed.isEmpty else { return }
                        state.savePreset(name: trimmed)
                        presetName = ""
                        showSavePreset = false
                    }
                    .controlSize(.small)
                    .disabled(presetName.trimmingCharacters(in: .whitespaces).isEmpty)
                    Button("Cancel") {
                        presetName = ""
                        showSavePreset = false
                    }
                    .controlSize(.small)
                }
            } else {
                HStack(spacing: 6) {
                    Text("Preset")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 45, alignment: .leading)
                    Menu {
                        ForEach(state.presetFiles, id: \.self) { name in
                            Button(name) {
                                state.loadPreset(name: name)
                            }
                        }
                        if !state.presetFiles.isEmpty {
                            Divider()
                            Menu("Delete") {
                                ForEach(state.presetFiles, id: \.self) { name in
                                    Button(name, role: .destructive) {
                                        state.deletePreset(name: name)
                                    }
                                }
                            }
                        }
                    } label: {
                        Text(state.presetFiles.isEmpty ? "No presets" : "Load...")
                            .font(.caption)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .menuStyle(.borderlessButton)
                    .frame(maxWidth: .infinity)
                    Button("Save") {
                        showSavePreset = true
                    }
                    .controlSize(.small)
                    Button("Import") {
                        let panel = NSOpenPanel()
                        panel.allowedContentTypes = [.json]
                        panel.allowsMultipleSelection = false
                        panel.canChooseDirectories = false
                        if panel.runModal() == .OK, let url = panel.url {
                            state.importPreset(from: url)
                        }
                    }
                    .controlSize(.small)
                }
            }
        }
    }
    
    // MARK: - Effects
    
    var effectSections: some View {
        VStack(spacing: 4) {
            agcSection
            compressorSection
            ddcSection
            spectrumSection
            eqSection
            convolverSection
            surroundSection
            diffSurroundSection
            vheSection
            reverbSection
            dynamicSystemSection
            ToggleOnlyHeader(
                title: Text("Tube Simulator (6N1J)"), icon: "music.note",
                isOn: $state.tubeSimulatorEnabled
            )
            bassSection
            bassMonoSection
            claritySection
            cureSection
            analogXSection
            if state.fxType == .speaker {
                ToggleOnlyHeader(
                    title: Text("Speaker Optimization"), icon: "hifispeaker.fill",
                    isOn: $state.speakerCorrectionEnabled
                )
            }
        }
    }
    
    // MARK: - Footer
    
    var footerSection: some View {
        HStack {
            Toggle("Launch at Login", isOn: $state.launchAtLogin)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .font(.caption)
                .foregroundStyle(.secondary)
                .tint(.viperPurple)
            Spacer()
            Button("Quit") {
                AudioEngine.shared.stop()
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .font(.caption)
        }
        .padding(.top, 4)
    }
    
    private var statusInfoIconColor: Color {
        if !state.shmConnected || state.lastEngineError != nil {
            return .orange
        }
        if state.driverInstalled && state.isProcessing {
            return Color.viperAccent
        }
        return .secondary
    }
}