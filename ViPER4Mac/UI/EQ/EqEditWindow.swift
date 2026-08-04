// ViPER4Mac/UI/EQ/EqEditWindow.swift
import AppKit
import SwiftUI

struct EqEditContentView: View {
    @ObservedObject private var state = ViPERState.shared
    @State private var selectedPreset: Int = -1
    @State private var showSaveSheet = false
    @State private var newPresetName = ""
    
    var body: some View {
        VStack(spacing: 12) {
            EqCurveGraph(
                bands: state.equalizerBands,
                bandCount: state.equalizerBandCount,
                height: 160,
                interactive: false
            )
            
            Picker(
                "Bands",
                selection: Binding(
                    get: { state.equalizerBandCount },
                    set: { newCount in
                        DispatchQueue.main.async {
                            state.setEQBandCount(newCount)
                            selectedPreset = -1
                        }
                    }
                )
            ) {
                Text("10").tag(10)
                Text("15").tag(15)
                Text("25").tag(25)
                Text("31").tag(31)
            }
            .pickerStyle(.segmented)
            
            HStack(spacing: 6) {
                Text("Preset")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 42, alignment: .trailing)
                Picker("", selection: $selectedPreset) {
                    Text("Custom").tag(-1)
                    ForEach(Array(EqPresets.names.enumerated()), id: \.offset) { i, name in
                        name.tag(i)
                    }
                    let userPresets = state.eqPresetsForCurrentBandCount()
                    if !userPresets.isEmpty {
                        Divider()
                        ForEach(Array(userPresets.enumerated()), id: \.offset) { i, name in
                            Text(name).tag(1000 + i)
                        }
                    }
                }
                .onChange(of: selectedPreset) {
                    let newValue = selectedPreset
                    if newValue >= 1000 {
                        let userPresets = state.eqPresetsForCurrentBandCount()
                        let idx = newValue - 1000
                        guard idx < userPresets.count else { return }
                        state.loadEqPreset(name: userPresets[idx])
                    } else if newValue >= 0 {
                        let presets = EqPresets.presets(for: state.equalizerBandCount)
                        guard newValue < presets.count else { return }
                        let bands = presets[newValue]
                        state.equalizerBands = bands
                        state.equalizerBandsMap[state.equalizerBandCount] = bands
                        for i in 0 ..< bands.count {
                            state.sendEQBand(index: i, level: bands[i])
                        }
                    }
                }
                Button {
                    showSaveSheet = true
                    newPresetName = ""
                } label: {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 11))
                }
                .buttonStyle(.borderless)
                .help("Save current EQ as preset")
                if selectedPreset >= 1000 {
                    Button {
                        let userPresets = state.eqPresetsForCurrentBandCount()
                        let idx = selectedPreset - 1000
                        guard idx < userPresets.count else { return }
                        state.deleteEqPreset(name: userPresets[idx])
                        selectedPreset = -1
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 11))
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.borderless)
                    .help("Delete selected preset")
                }
            }
            .sheet(isPresented: $showSaveSheet) {
                VStack(spacing: 12) {
                    Text("Save EQ Preset")
                        .font(.headline)
                    TextField("Preset name", text: $newPresetName)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 200)
                    HStack(spacing: 8) {
                        Button("Cancel") {
                            showSaveSheet = false
                        }
                        Button("Save") {
                            let trimmed = newPresetName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            state.saveEqPreset(name: trimmed)
                            showSaveSheet = false
                            let userPresets = state.eqPresetsForCurrentBandCount()
                            if let idx = userPresets.firstIndex(of: trimmed) {
                                selectedPreset = 1000 + idx
                            }
                        }
                        .disabled(newPresetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .keyboardShortcut(.defaultAction)
                    }
                }
                .padding(20)
                .frame(width: 260)
            }
            
            ScrollView {
                VStack(spacing: 2) {
                    let labels = EqLabels.fullLabels(for: state.equalizerBandCount)
                    ForEach(Array(0 ..< state.equalizerBandCount), id: \.self) { i in
                        eqBandRow(index: i, label: labels[safe: i] ?? "")
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 420, height: 580)
    }
    
    private func eqBandRow(index i: Int, label: String) -> some View {
        let currentValue = i < state.equalizerBands.count ? state.equalizerBands[i] : 0
        let isAtMin = currentValue <= dbMin
        let isAtMax = currentValue >= dbMax
        return HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 50, alignment: .trailing)
            Button {
                adjustBand(index: i, delta: -0.1)
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 9, weight: .bold))
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.borderless)
            .disabled(isAtMin)
            Slider(
                value: Binding(
                    get: { Double(currentValue) },
                    set: { val in
                        if i < state.equalizerBands.count {
                            state.equalizerBands[i] = Float(val)
                            state.sendEQBand(index: i, level: Float(val))
                            selectedPreset = -1
                        }
                    }
                ), in: Double(dbMin) ... Double(dbMax)
            )
            Button {
                adjustBand(index: i, delta: 0.1)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 9, weight: .bold))
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.borderless)
            .disabled(isAtMax)
            Text(String(format: "%.1fdB", currentValue))
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .trailing)
        }
    }
    
    private func adjustBand(index i: Int, delta: Float) {
        guard i < state.equalizerBands.count else { return }
        let newValue = min(dbMax, max(dbMin, state.equalizerBands[i] + delta))
        let rounded = (newValue * 10).rounded() / 10
        state.equalizerBands[i] = rounded
        state.sendEQBand(index: i, level: rounded)
        selectedPreset = -1
    }
}

enum EqEditWindow {
    private static var panel: NSPanel?
    
    static func show() {
        if let existing = panel {
            existing.makeKeyAndOrderFront(nil)
            return
        }
        
        AppDelegate.shared?.popover?.behavior = .applicationDefined
        
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 600),
            styleMask: [.titled, .closable, .nonactivatingPanel, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        p.title = "Equalizer"
        p.isFloatingPanel = true
        p.level = .floating
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.contentView = NSHostingView(rootView: EqEditContentView())
        
        positionBesidePopover(p)
        p.makeKeyAndOrderFront(nil)
        
        panel = p
        
        NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: p, queue: .main
        ) { _ in
            AppDelegate.shared?.popover?.behavior = .transient
            panel = nil
        }
    }
    
    static func hide() {
        panel?.close()
    }
    
    private static func positionBesidePopover(_ panel: NSPanel) {
        guard let screen = NSScreen.main else {
            panel.center()
            return
        }
        
        let popoverWindows = NSApp.windows.filter {
            $0 !== panel && $0.isVisible && $0.className.contains("Popover")
        }
        
        if let popoverWindow = popoverWindows.first {
            let popFrame = popoverWindow.frame
            let panelSize = panel.frame.size
            var x = popFrame.minX - panelSize.width - 8
            if x < screen.visibleFrame.minX {
                x = popFrame.maxX + 8
            }
            let y = popFrame.maxY - panelSize.height
            panel.setFrameOrigin(NSPoint(x: x, y: max(y, screen.visibleFrame.minY)))
        } else {
            panel.center()
        }
    }
}
