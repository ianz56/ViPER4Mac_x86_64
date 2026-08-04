// ViPER4Mac/UI/Sections/MiscSections.swift
import SwiftUI
import UniformTypeIdentifiers

extension PopoverContentView {
    
    var ddcSection: some View {
        VStack(spacing: 4) {
            SectionHeader(
                title: Text("ViPER-DDC"), icon: "slider.horizontal.3", id: "ddc",
                isOn: $state.ddcEnabled, expandedSections: $expandedSections
            )
            if expandedSections.contains("ddc") {
                VStack(spacing: 4) {
                    HStack(spacing: 6) {
                        Text("File")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(width: 65, alignment: .leading)
                        Picker(
                            "",
                            selection: Binding(
                                get: { state.ddcFilePath },
                                set: { name in
                                    if name.isEmpty {
                                        state.ddcFilePath = ""
                                        state.ddcEnabled = false
                                    } else {
                                        state.loadDDCByName(name)
                                    }
                                }
                            )
                        ) {
                            Text("None").tag("")
                            ForEach(state.ddcFiles, id: \.self) { name in
                                Text(name).tag(name)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                    }
                    HStack(spacing: 6) {
                        Spacer()
                        Button("Import") {
                            let panel = NSOpenPanel()
                            panel.allowedContentTypes = [UTType(filenameExtension: "vdc")].compactMap { $0 }
                            panel.allowsOtherFileTypes = true
                            panel.allowsMultipleSelection = false
                            panel.canChooseDirectories = false
                            if panel.runModal() == .OK, let url = panel.url {
                                state.importDDC(from: url)
                            }
                        }
                        .controlSize(.small)
                        Button("Delete") {
                            guard !state.ddcFilePath.isEmpty else { return }
                            state.deleteDDC(state.ddcFilePath)
                        }
                        .controlSize(.small)
                        .disabled(state.ddcFilePath.isEmpty)
                    }
                }
                .padding(.leading, 4)
            }
        }
    }
    
    var convolverSection: some View {
        VStack(spacing: 4) {
            SectionHeader(
                title: Text("Convolver"), icon: "waveform.circle", id: "conv",
                isOn: $state.convolutionEnabled, expandedSections: $expandedSections            )
            if expandedSections.contains("conv") {
                VStack(spacing: 4) {
                    HStack(spacing: 6) {
                        Text("Kernel")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(width: 65, alignment: .leading)
                        Picker(
                            "",
                            selection: Binding(
                                get: { state.convolutionKernelPath },
                                set: { name in
                                    if name.isEmpty {
                                        state.convolutionKernelPath = ""
                                        state.convolutionEnabled = false
                                    } else {
                                        state.loadKernelByName(name)
                                    }
                                }
                            )
                        ) {
                            Text("None").tag("")
                            ForEach(state.kernelFiles, id: \.self) { name in
                                Text(name).tag(name)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                    }
                    HStack(spacing: 6) {
                        Spacer()
                        Button("Import") {
                            let panel = NSOpenPanel()
                            panel.allowedContentTypes = [UTType.wav, UTType(filenameExtension: "irs")].compactMap { $0 }
                            panel.allowsOtherFileTypes = true
                            panel.allowsMultipleSelection = false
                            panel.canChooseDirectories = false
                            if panel.runModal() == .OK, let url = panel.url {
                                state.importKernel(from: url)
                            }
                        }
                        .controlSize(.small)
                        Button("Delete") {
                            guard !state.convolutionKernelPath.isEmpty else { return }
                            state.deleteKernel(state.convolutionKernelPath)
                        }
                        .controlSize(.small)
                        .disabled(state.convolutionKernelPath.isEmpty)
                    }
                    ParamSlider(
                        label: Text("Cross Ch."), intValue: $state.convolutionCrossChannel, range: 0 ... 100,
                        displayFn: { "\($0)%" }
                    )
                }
                .padding(.leading, 4)
            }
        }
    }
    
    var analogXSection: some View {
        VStack(spacing: 4) {
            SectionHeader(
                title: Text("AnalogX"), icon: "memorychip", id: "analogx",
                isOn: $state.analogXEnabled, expandedSections: $expandedSections
            )
            if expandedSections.contains("analogx") {
                Picker("Mode", selection: $state.analogXMode) {
                    Text("Mild").tag(0)
                    Text("Medium").tag(1)
                    Text("Strong").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.leading, 4)
            }
        }
    }
    
    var cureSection: some View {
        VStack(spacing: 4) {
            SectionHeader(
                title: Text("Auditory System Protection"), icon: "cross.case.fill", id: "cure",
                isOn: $state.cureEnabled, expandedSections: $expandedSections
            )
            if expandedSections.contains("cure") {
                Picker("Preset", selection: $state.cureCrossfeedStrength) {
                    Text("Mild").tag(0)
                    Text("Medium").tag(1)
                    Text("Strong").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.leading, 4)
            }
        }
    }
}
