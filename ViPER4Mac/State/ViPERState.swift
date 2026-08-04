// ViPER4Mac/State/ViPERState.swift
import Combine
import CoreAudio
import Foundation
import ServiceManagement

private let logger = AppLogger(category: "ViPERState")

final class ViPERState: ObservableObject {
    static let shared = ViPERState()
    
    var bridge: ViPERBridge {
        AudioEngine.shared.viperBridge
    }
    
    // MARK: - Internal helpers (used by extensions in this module)
    var suppressDispatch = false
    
    /// The *user's* selected tab (headphone or speaker) — may differ from
    /// `activeDeviceType` during an auto-switch transition.
    @Published var fxType: FXType = .headphone
    
    /// The *actual* output category reported by the detector — drives which
    /// DSP param set (HP vs SPK) is sent to the engine.
    var activeDeviceType: FXType = .headphone
    
    /// True when the speaker tab is selected (regardless of actual device).
    var isSpk: Bool { fxType == .speaker }
    
    /// True when the engine is currently using speaker params.
    var isActiveSpk: Bool { activeDeviceType == .speaker }
    
    // MARK: - Published state (bound by SwiftUI)
    
    @Published var isEnabled = true
    @Published var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled {
        didSet {
            do {
                if launchAtLogin {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                launchAtLogin = SMAppService.mainApp.status == .enabled
            }
        }
    }
    
    @Published var outputVolume: Int = 11
    @Published var channelPan: Int = 0
    @Published var limiter: Int = 5
    
    @Published var convolutionEnabled = false
    @Published var convolutionCrossChannel: Int = 0
    @Published var convolutionKernelPath: String = ""
    
    @Published var vheEnabled = false
    @Published var vheQuality: Int = 0
    
    @Published var ddcEnabled = false
    @Published var ddcFilePath: String = ""
    
    @Published var spectrumExtensionEnabled = false
    @Published var spectrumExtensionBark: Int = 9
    @Published var spectrumExtensionBarkReconstruct: Int = 0
    
    @Published var equalizerEnabled = false
    @Published var equalizerBandCount: Int = 10
    @Published var equalizerBands: [Float] = Array(repeating: 0.0, count: 10)
    var equalizerBandsMap: [Int: [Float]] = [10: Array(repeating: 0.0, count: 10)]
    
    @Published var fieldSurroundEnabled = false
    @Published var fieldSurroundWidening: Int = 0
    @Published var fieldSurroundMidImage: Int = 5
    @Published var fieldSurroundDepth: Int = 0
    
    @Published var diffSurroundEnabled = false
    @Published var diffSurroundDelay: Int = 4
    @Published var diffSurroundReverse: Bool = false
    
    @Published var reverberationEnabled = false
    @Published var reverberationRoomSize: Int = 0
    @Published var reverberationRoomWidth: Int = 0
    @Published var reverberationRoomDampening: Int = 0
    @Published var reverberationWetSignal: Int = 0
    @Published var reverberationDrySignal: Int = 50
    
    @Published var dynamicSystemEnabled = false
    @Published var dynamicSystemDevice: Int = 0
    @Published var dynamicSystemStrength: Int = 50
    @Published var dsXLow: Int = 100
    @Published var dsXHigh: Int = 5600
    @Published var dsYLow: Int = 40
    @Published var dsYHigh: Int = 80
    @Published var dsSideGainLow: Int = 50
    @Published var dsSideGainHigh: Int = 50
    
    @Published var fetCompressorEnabled = false
    @Published var fetCompressorThreshold: Int = 100
    @Published var fetCompressorRatio: Int = 100
    @Published var fetCompressorAutoKnee = true
    @Published var fetCompressorKnee: Int = 0
    @Published var fetCompressorKneeMulti: Int = 0
    @Published var fetCompressorAutoGain = true
    @Published var fetCompressorGain: Int = 0
    @Published var fetCompressorAutoAttack = true
    @Published var fetCompressorAttack: Int = 20
    @Published var fetCompressorMaxAttack: Int = 80
    @Published var fetCompressorAutoRelease = true
    @Published var fetCompressorRelease: Int = 50
    @Published var fetCompressorMaxRelease: Int = 100
    @Published var fetCompressorCrest: Int = 100
    @Published var fetCompressorAdapt: Int = 50
    @Published var fetCompressorNoClip = true
    
    @Published var viperBassEnabled = false
    @Published var viperBassMode: Int = 0
    @Published var viperBassFrequency: Int = 55
    @Published var viperBassGain: Int = 0
    @Published var viperBassAntiPop: Bool = true
    
    @Published var viperBassMonoEnabled = false
    @Published var viperBassMonoMode: Int = 0
    @Published var viperBassMonoFrequency: Int = 55
    @Published var viperBassMonoGain: Int = 0
    @Published var viperBassMonoAntiPop: Bool = true
    
    @Published var viperClarityEnabled = false
    @Published var viperClarityMode: Int = 0
    @Published var viperClarityGain: Int = 1
    
    @Published var cureEnabled = false
    @Published var cureCrossfeedStrength: Int = 0
    
    @Published var tubeSimulatorEnabled = false
    
    @Published var analogXEnabled = false
    @Published var analogXMode: Int = 0
    
    @Published var speakerCorrectionEnabled = false
    
    @Published var ddcFiles: [String] = []
    @Published var kernelFiles: [String] = []
    @Published var presetFiles: [String] = []
    @Published var eqPresetFiles: [String] = []
    @Published var dsPresetFiles: [String] = []
    
    @Published var driverInstalled = false
    @Published var isProcessing = false
    @Published var shmConnected = false
    @Published var lastEngineError: String?
    @Published var isRestartingAudioStack = false
    @Published var currentSampleRate: UInt32 = 0
    @Published var outputDeviceName: String = "None"
    @Published var driverVersion: String = "N/A"
    @Published var viperSystemOutputEnabled = false
    private var statusTimer: Timer?
    
    @Published var availableOutputDevices: [OutputDeviceInfo] = []
    @Published var selectedOutputDeviceID: AudioDeviceID = 0 {
        didSet {
            guard selectedOutputDeviceID != oldValue,
                  selectedOutputDeviceID != 0,
                  selectedOutputDeviceID != AudioEngine.shared.outputDeviceID
            else { return }
            AudioEngine.shared.switchOutputDevice(to: selectedOutputDeviceID)
            AudioEngine.shared.lockOutputDevice(selectedOutputDeviceID)
        }
    }
    
    @Published var playbackGainEnabled = false
    @Published var playbackGainStrength: Int = 0
    @Published var playbackGainMaxGain: Int = 3
    @Published var playbackGainOutputThreshold: Int = 3
    
    // MARK: - Internal storage
    
    var headphoneState = ModeState()
    var speakerState = ModeState()
    var cancellables = Set<AnyCancellable>()
    
    /// Saved DSP snapshots keyed by output profile key (device UID or UID#datasource).
    var deviceProfiles: [String: ModeState] = [:]
    /// Profile key for the currently routed physical output.
    var activeOutputProfileKey: String = ""
    var profileSaveCancellable: AnyCancellable?
    
    // MARK: - Init
    
    private init() {
        let detected = AudioOutputDetector.shared.currentOutputType
        activeDeviceType = detected == .headphone ? .headphone : .speaker
        fxType = activeDeviceType
        refreshFileLists()
        restoreSettings()
        restoreDeviceProfiles()
        setupBindings()
        setupDeviceProfileAutoSave()
        reloadActiveFiles()
        dispatchFullModeState()
        AudioEngine.shared.processingEnabled = isEnabled
        startStatusTimer()
        logger.info("Init: device=\(activeDeviceType == .headphone ? "headphone" : "speaker")")
    }
    
    // MARK: - Status timer
    
    private func startStatusTimer() {
        refreshDriverStatus()
        statusTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.refreshDriverStatus()
        }
    }
    
    func refreshDriverStatus() {
        ensureEngineRunning()
        
        let engine = AudioEngine.shared
        driverInstalled = engine.virtualDeviceInstalled
        shmConnected = engine.shmConnected
        lastEngineError = engine.lastError
        outputDeviceName = engine.outputDeviceName
        currentSampleRate = bridge.getSamplingRate()
        driverVersion = Self.readDriverVersion()
        availableOutputDevices = engine.getAvailableOutputDevices()
        
        let defaultOutput = engine.getDefaultOutputDevice()
        let viperUID = engine.viperDeviceUID as String
        viperSystemOutputEnabled =
            isEnabled
            && engine.processingEnabled
            && !engine.userBypassedViPERRouting
            && engine.getDeviceUID(defaultOutput) == viperUID
        
        selectedOutputDeviceID = engine.outputDeviceID
        handlePhysicalOutputChanged()
        let lastAudio = engine.lastNonSilentTimeMs
        if lastAudio == 0 {
            isProcessing = false
        } else {
            let now = engine.monotonicTimeMs()
            isProcessing = now >= lastAudio && (now - lastAudio < 2000)
        }
    }
    
    private static func readDriverVersion() -> String {
        let driverPath = "/Library/Audio/Plug-Ins/HAL/ViPER4Mac.driver"
        guard let bundle = Bundle(path: driverPath),
              let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        else { return "N/A" }
        return version
    }
    
    /// Called by AudioOutputDetector when the physical output type changes
    /// (e.g. headphones plugged in).  Switches the DSP profile silently —
    /// the user's fxType tab selection is updated but the Combine sink
    /// must not re-run the save/load cycle.
    func handleDeviceTypeChange(_ newType: AudioOutputDetector.OutputType) {
        let fx: FXType = newType == .headphone ? .headphone : .speaker
        
        // Built-in jack vs speaker uses the same device ID but a different profile key.
        handlePhysicalOutputChanged()
        
        guard fx != activeDeviceType else { return }
        logger.info("Device type changed: \(fx.rawValue) active=\(activeDeviceType.rawValue)")
        
        persistCurrentDeviceProfile()
        activeDeviceType = fx
        
        suppressDispatch = true
        fxType = fx
        suppressDispatch = false
        
        loadDeviceProfile(forKey: activeOutputProfileKey)
        reloadActiveFiles()
        dispatchFullModeState()
        persistDeviceProfilesToDisk()
    }
    
    /// Refreshes the file lists from disk (used after import/delete)
    func refreshFileLists() {
        ddcFiles = ProfileFileManager.shared.listFiles(type: .ddc)
        kernelFiles = ProfileFileManager.shared.listFiles(type: .kernel)
        presetFiles = ProfileFileManager.shared.listFiles(type: .preset)
            .map { ($0 as NSString).deletingPathExtension }
        eqPresetFiles = ProfileFileManager.shared.listFiles(type: .eqPreset)
            .map { ($0 as NSString).deletingPathExtension }
        dsPresetFiles = ProfileFileManager.shared.listFiles(type: .dynSysPreset)
            .map { ($0 as NSString).deletingPathExtension }
    }
    
    func reloadActiveFiles() {
        if !ddcFilePath.isEmpty {
            let url = ProfileFileManager.shared.fileURL(name: ddcFilePath, type: .ddc)
            if FileManager.default.fileExists(atPath: url.path) {
                loadDDCFile(at: url)
            } else {
                logger.info("DDC file missing, clearing: \(ddcFilePath)")
                ddcFilePath = ""
                ddcEnabled = false
            }
        }
        if !convolutionKernelPath.isEmpty {
            let url = ProfileFileManager.shared.fileURL(name: convolutionKernelPath, type: .kernel)
            if FileManager.default.fileExists(atPath: url.path) {
                loadConvolverKernel(at: url)
            } else {
                logger.info("Convolver kernel missing, clearing: \(convolutionKernelPath)")
                convolutionKernelPath = ""
                convolutionEnabled = false
            }
        }
    }
}