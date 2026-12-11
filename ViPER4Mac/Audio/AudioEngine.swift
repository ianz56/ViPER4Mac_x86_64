// ViPER4Mac/Audio/AudioEngine.swift
import AudioToolbox
import CoreAudio
import Foundation

private let logger = AppLogger(category: "AudioEngine")

struct OutputDeviceInfo: Identifiable, Equatable {
    let id: AudioDeviceID
    let name: String
    let uid: String
}

final class AudioEngine {
    static let shared = AudioEngine()
    
    let viperBridge = ViPERBridge()
    let viperDeviceUID = "ViPER4Mac_VirtualDevice" as CFString
    
    var inputDeviceID: AudioDeviceID = kAudioObjectUnknown
    var outputDeviceID: AudioDeviceID = kAudioObjectUnknown
    /// User's pre-ViPER default output — captured once at first start, never overwritten on switch.
    var userOriginalDefaultDeviceID: AudioDeviceID = kAudioObjectUnknown
    
    var outputUnit: AudioUnit?
    var inputIOProcID: AudioDeviceIOProcID?
    
    var isRunning = false
    var settingDevice = false
    var deviceListenerInstalled = false
    var deviceListChangedListenerInstalled = false
    var volumeListenerInstalled = false
    var onOutputDeviceChanged: (() -> Void)?
    
    /// Serializes all output device reconfiguration work.
    let deviceSwitchQueue = DispatchQueue(label: "com.viper4mac.deviceSwitch", qos: .userInitiated)
    let deviceSwitchQueueKey = DispatchSpecificKey<Bool>()
    var deviceSwitchInProgress = false
    
    /// User picked a non-ViPER device in macOS Sound settings — stop reclaiming ViPER.
    var userBypassedViPERRouting = false
    /// User manually picked an output in the app dropdown (or auto on new connect).
    var userLockedOutputDeviceID: AudioDeviceID = kAudioObjectUnknown
    
    /// Gates the input IOProc during output teardown/rebuild.
    var ioProcStateLock = os_unfair_lock()
    var ioProcSuspended = false
    var ioProcInFlight = 0
    
    var processingEnabled = true {
        didSet {
            viperBridge.setProcessingEnabled(processingEnabled)
            guard isRunning, processingEnabled != oldValue else { return }
            if processingEnabled {
                userBypassedViPERRouting = false
                captureRealDeviceVolume()
                syncVolumeFromRealDevice()
                applyViPERHardwareVolumePolicy()
                settingDevice = true
                _ = setDefaultOutputDevice(inputDeviceID)
                _ = setDefaultSystemOutputDevice(inputDeviceID)
                settingDevice = false
            } else {
                userBypassedViPERRouting = true
                restoreRealDeviceVolume()
                settingDevice = true
                _ = setDefaultOutputDevice(outputDeviceID)
                _ = setDefaultSystemOutputDevice(outputDeviceID)
                settingDevice = false
            }
        }
    }
    
    var inputCallbackCount: UInt64 = 0
    var outputCallbackCount: UInt64 = 0
    
    // MARK: - Status / telemetry
    var lastError: String?
    var shmConnected = false
    var ringDropCount: UInt64 = 0
    var ringThrottleCount: UInt64 = 0
    
    // MARK: - Ring Buffer
    var ringBuffer: UnsafeMutablePointer<Float>?
    let ringCapacityFrames = 8192
    let channelCount: UInt32 = 2
    var ringWritePos: Int = 0
    var ringReadPos: Int = 0
    var ringLock = os_unfair_lock()
    
    // MARK: - Shared Memory
    var inputASBD = AudioStreamBasicDescription()
    var sharedRingPtr: UnsafeMutableRawPointer?
    var sharedMappedSize: Int = 0
    var sharedRingInode: UInt64 = 0
    var sharedMemoryMonitor: DispatchSourceTimer?
    
    // MARK: - DSP temp buffer
    var dspTempBuffer: UnsafeMutablePointer<Float>?
    let dspTempBufferFrames = 4096
    
    // MARK: - Software volume
    var currentVolume: Float = 1.0
    var currentlyMuted: Bool = false
    var volumeLock = os_unfair_lock()
    /// Hardware volume saved before ViPER forces output to 100%.
    var savedOutputVolumes: [String: (volume: Float32, muted: Bool)] = [:]
    
    // MARK: - Buffer frame size
    var inputBufferFrameSize: UInt32 = 512
    
    // MARK: - AudioConverter (ASRC)
    var audioConverter: AudioConverterRef?
    var converterInputRate: Float64 = 48000
    var converterOutputRate: Float64 = 44100
    var isConverterActive = false
    
    var srcBuffer: UnsafeMutablePointer<Float>?
    // Owned by the render callback; control-plane resets happen only after stopping AUHAL.
    var srcBufferFrames: Int = 0
    var srcBufferCapacity: Int = 8192
    var converterInputBuffer: UnsafeMutablePointer<Float>?
    var renderVolume: Float = 1.0
    var renderMuted = false
    
    /// Monotonic ms timestamp — safe for RT thread (no allocations).
    var lastNonSilentTime: UInt64 = 0
    var lastNonSilentTimeMs: UInt64 { lastNonSilentTime }
    private var rtTimebaseInfo = mach_timebase_info_data_t()
    
    // MARK: - Init / Deinit
    
    private init() {
        mach_timebase_info(&rtTimebaseInfo)
        deviceSwitchQueue.setSpecific(key: deviceSwitchQueueKey, value: true)
        
        let totalSamples = ringCapacityFrames * Int(channelCount)
        ringBuffer = UnsafeMutablePointer<Float>.allocate(capacity: totalSamples)
        ringBuffer?.initialize(repeating: 0.0, count: totalSamples)
        
        let tempSamples = dspTempBufferFrames * Int(channelCount)
        dspTempBuffer = UnsafeMutablePointer<Float>.allocate(capacity: tempSamples)
        dspTempBuffer?.initialize(repeating: 0.0, count: tempSamples)
        
        let srcSamples = srcBufferCapacity * Int(channelCount)
        srcBuffer = UnsafeMutablePointer<Float>.allocate(capacity: srcSamples)
        srcBuffer?.initialize(repeating: 0.0, count: srcSamples)

        converterInputBuffer = UnsafeMutablePointer<Float>.allocate(capacity: srcSamples)
        converterInputBuffer?.initialize(repeating: 0.0, count: srcSamples)
    }
    
    deinit {
        stop()
        ringBuffer?.deallocate()
        dspTempBuffer?.deallocate()
        srcBuffer?.deallocate()
        converterInputBuffer?.deallocate()
        if let conv = audioConverter {
            AudioConverterDispose(conv)
        }
    }
    
    func monotonicTimeMs() -> UInt64 {
        let t = mach_absolute_time()
        let numer = UInt64(t) * UInt64(rtTimebaseInfo.numer)
        return numer / UInt64(rtTimebaseInfo.denom) / 1_000_000
    }
    
    // MARK: - IOProc gate
    
    func suspendIOProcForReconfiguration() {
        os_unfair_lock_lock(&ioProcStateLock)
        ioProcSuspended = true
        os_unfair_lock_unlock(&ioProcStateLock)
        
        var spins = 0
        while spins < 500 {
            os_unfair_lock_lock(&ioProcStateLock)
            let inFlight = ioProcInFlight
            os_unfair_lock_unlock(&ioProcStateLock)
            if inFlight == 0 { break }
            usleep(2000)
            spins += 1
        }
    }
    
    func resumeIOProcAfterReconfiguration() {
        os_unfair_lock_lock(&ioProcStateLock)
        ioProcSuspended = false
        os_unfair_lock_unlock(&ioProcStateLock)
    }
    
    // MARK: - Start / Stop
    
    func start() {
        logger.info("AudioEngine.start() ENTERED")
        guard !isRunning else {
            logger.info("AudioEngine.start() bailed: already running")
            return
        }
        lastError = nil
        
        let pidString = "\(ProcessInfo.processInfo.processIdentifier)"
        try? pidString.write(toFile: "/tmp/viper4mac.pid", atomically: true, encoding: .utf8)
        logger.info("Wrote PID file: \(pidString)")
        
        guard let viperDevice = findViPERDevice() else {
            lastError = "Virtual device not found. Is the driver installed?"
            logger.error(lastError!)
            return
        }
        inputDeviceID = viperDevice
        
        let currentDefault = getDefaultOutputDevice()
        let viperUID = viperDeviceUID as String
        if getDeviceUID(currentDefault) != viperUID {
            userOriginalDefaultDeviceID = currentDefault
        }
        
        guard let realDevice = findRealOutputDevice() else {
            lastError = "No real output device found."
            logger.error(lastError!)
            return
        }
        outputDeviceID = realDevice
        
        if userOriginalDefaultDeviceID == kAudioObjectUnknown {
            userOriginalDefaultDeviceID = realDevice
        }
        
        guard mapSharedMemoryWithRetry() else {
            if lastError == nil {
                lastError = "Shared memory ring not available. Restart the driver and app."
            }
            logger.error(lastError!)
            return
        }
        
        inputBufferFrameSize = getBufferFrameSize(for: inputDeviceID)
        
        let matchedRate = matchSampleRates()
        guard matchedRate > 0 else {
            if lastError == nil {
                lastError = "Could not determine a synchronized virtual stream format."
            }
            unmapSharedMemory()
            logger.error(lastError!)
            return
        }
        viperBridge.setSamplingRate(UInt32(matchedRate))
        logger.info("Start: matchedRate=\(matchedRate) bufferFrames=\(inputBufferFrameSize)")
        
        let outputRate = getSampleRate(for: outputDeviceID)
        guard outputRate > 0 else {
            lastError = "Could not read the physical output sample rate."
            unmapSharedMemory()
            logger.error(lastError!)
            return
        }
        
        inputASBD.mSampleRate = outputRate
        inputASBD.mFormatID = kAudioFormatLinearPCM
        inputASBD.mFormatFlags =
            kAudioFormatFlagIsFloat | kAudioFormatFlagsNativeEndian | kAudioFormatFlagIsPacked
        inputASBD.mBitsPerChannel = 32
        inputASBD.mChannelsPerFrame = channelCount
        inputASBD.mBytesPerFrame = channelCount * UInt32(MemoryLayout<Float>.size)
        inputASBD.mFramesPerPacket = 1
        inputASBD.mBytesPerPacket = inputASBD.mBytesPerFrame
        
        guard setupAudioConverter(inputRate: matchedRate, outputRate: outputRate) else {
            unmapSharedMemory()
            logger.error(lastError ?? "AudioConverter initialization failed")
            return
        }
        
        guard setupOutputUnit() else {
            lastError = "Output AUHAL setup failed"
            logger.error(lastError!)
            disposeAudioConverter()
            unmapSharedMemory()
            return
        }
        logAudioFormatDiagnostics(stage: "start")
        
        settingDevice = true
        _ = setDefaultOutputDevice(inputDeviceID)
        _ = setDefaultSystemOutputDevice(inputDeviceID)
        settingDevice = false
        
        if processingEnabled && !userBypassedViPERRouting {
            captureRealDeviceVolume()
            applyViPERHardwareVolumePolicy()
        }
        
        let status = AudioOutputUnitStart(outputUnit!)
        if status != noErr {
            lastError = "AudioOutputUnitStart failed: \(status)"
            logger.error(lastError!)
            settingDevice = true
            _ = setDefaultOutputDevice(outputDeviceID)
            _ = setDefaultSystemOutputDevice(outputDeviceID)
            settingDevice = false
            disposeOutputUnit()
            disposeAudioConverter()
            unmapSharedMemory()
            return
        }
        
        isRunning = true
        startSharedMemoryMonitor()
        logAudioBufferDiagnostics()
        refreshTrackedOutputDevices()
        installDeviceListListener()
        installVolumeListeners()
        logger.info(
            "Audio engine started. Virtual=\(inputDeviceID) Output=\(outputDeviceID) DSP=\(processingEnabled) matchedRate=\(matchedRate) outputRate=\(outputRate) shm=\(shmConnected)"
        )
    }
    
    func stop() {
        if DispatchQueue.getSpecific(key: deviceSwitchQueueKey) == true {
            stopOnDeviceSwitchQueue()
        } else {
            deviceSwitchQueue.sync { stopOnDeviceSwitchQueue() }
        }
    }

    private func stopOnDeviceSwitchQueue() {
        guard isRunning else { return }
        stopSharedMemoryMonitor()
        isRunning = false
        try? FileManager.default.removeItem(atPath: "/tmp/viper4mac.pid")
        logger.info("Removed PID file")
        
        removeDeviceListListener()
        removeVolumeListeners()
        
        if processingEnabled {
            restoreRealDeviceVolume()
        }
        
        if let unit = outputUnit {
            AudioOutputUnitStop(unit)
        }
        
        disposeOutputUnit()
        disposeAudioConverter()
        unmapSharedMemory()
        
        var restoreDevice = userOriginalDefaultDeviceID
        let viperUID = viperDeviceUID as String
        if restoreDevice == kAudioObjectUnknown || getDeviceUID(restoreDevice) == viperUID {
            restoreDevice = outputDeviceID
        }
        if restoreDevice != kAudioObjectUnknown && getDeviceUID(restoreDevice) != viperUID {
            settingDevice = true
            _ = setDefaultOutputDevice(restoreDevice)
            _ = setDefaultSystemOutputDevice(restoreDevice)
            settingDevice = false
        }
        
        ringWritePos = 0
        ringReadPos = 0
        
        srcBufferFrames = 0
        
        inputCallbackCount = 0
        outputCallbackCount = 0
        shmConnected = false
        
        logger.info("Audio engine stopped, restored output to device \(restoreDevice)")
    }
    
    // MARK: - Public Accessors
    
    var outputDeviceName: String {
        guard outputDeviceID != kAudioObjectUnknown else { return "None" }
        return getDeviceName(outputDeviceID)
    }
    
    /// Stable key for per-device settings (includes built-in jack vs speaker).
    var outputProfileKey: String {
        profileKey(for: outputDeviceID)
    }
    
    /// UIDs of physical output devices seen at last device-list scan.
    var trackedOutputDeviceUIDs: Set<String> = []
    
    var virtualDeviceInstalled: Bool {
        findViPERDevice() != nil
    }
}
