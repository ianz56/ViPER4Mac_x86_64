// ViPER4Mac/State/ViPERState+Persistence.swift
import Foundation

private let logger = AppLogger(category: "ViPERState")

/// UserDefaults save/restore, preset file management, and DDC/kernel loading.
extension ViPERState {
    
    // MARK: - UserDefaults keys
    
    private static let hpKey = "ViPER4Mac.headphoneState"
    private static let spkKey = "ViPER4Mac.speakerState"
    private static let enabledKey = "ViPER4Mac.isEnabled"
    
    // MARK: - Save / Restore
    
    func saveSettings() {
        persistCurrentDeviceProfile()
        persistDeviceProfilesToDisk()
        saveToMode(isSpk: isSpk)
        let encoder = JSONEncoder()
        if let hpData = try? encoder.encode(headphoneState) {
            UserDefaults.standard.set(hpData, forKey: Self.hpKey)
        }
        if let spkData = try? encoder.encode(speakerState) {
            UserDefaults.standard.set(spkData, forKey: Self.spkKey)
        }
        UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey)
        logger.info("Settings saved to UserDefaults")
    }
    
    func restoreSettings() {
        let decoder = JSONDecoder()
        if let hpData = UserDefaults.standard.data(forKey: Self.hpKey),
           let hp = try? decoder.decode(ModeState.self, from: hpData) {
            headphoneState = hp
            logger.info("Restored headphone state from UserDefaults")
        }
        if let spkData = UserDefaults.standard.data(forKey: Self.spkKey),
           let spk = try? decoder.decode(ModeState.self, from: spkData) {
            speakerState = spk
            logger.info("Restored speaker state from UserDefaults")
        }
        if UserDefaults.standard.object(forKey: Self.enabledKey) != nil {
            isEnabled = UserDefaults.standard.bool(forKey: Self.enabledKey)
        }
        let source = isActiveSpk ? speakerState : headphoneState
        loadModeToActive(source)
    }
    
    // MARK: - DDC
    
    func importDDC(from url: URL) {
        guard let name = ProfileFileManager.shared.importFile(from: url, type: .ddc) else { return }
        refreshFileLists()
        loadDDCByName(name)
        logger.info("Imported DDC: \(url.lastPathComponent)")
    }
    
    func loadDDCByName(_ name: String) {
        let url = ProfileFileManager.shared.fileURL(name: name, type: .ddc)
        loadDDCFile(at: url)
        if ddcEnabled {
            send(isActiveSpk ? Param.SPK_DDC_ENABLE : Param.HP_DDC_ENABLE, 1)
        }
    }
    
    func loadDDCFile(at url: URL) {
        logger.info("Loading DDC: \(url.lastPathComponent)")
        guard let content = try? String(contentsOf: url, encoding: .utf8) else {
            logger.error("Failed to load DDC: \(url.lastPathComponent)")
            return
        }
        let lines = content.components(separatedBy: .newlines)
        
        var coeffs44100: [Float]?
        var coeffs48000: [Float]?
        
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("SR_44100:") {
                let str = String(trimmed.dropFirst("SR_44100:".count))
                coeffs44100 = str.split(separator: ",").compactMap {
                    Float($0.trimmingCharacters(in: .whitespaces))
                }
            } else if trimmed.hasPrefix("SR_48000:") {
                let str = String(trimmed.dropFirst("SR_48000:".count))
                coeffs48000 = str.split(separator: ",").compactMap {
                    Float($0.trimmingCharacters(in: .whitespaces))
                }
            }
        }
        
        guard let c44 = coeffs44100, let c48 = coeffs48000,
              c44.count == c48.count, c44.count % 5 == 0 else {
            logger.error("Failed to load DDC: \(url.lastPathComponent)")
            return
        }
        
        let arrSize = c44.count
        let naturalSize = 4 + arrSize * 4 * 2
        let wireSize: Int
        if naturalSize <= 256 {
            wireSize = 256
        } else if naturalSize <= 1024 {
            wireSize = 1024
        } else {
            logger.error("DDC payload too large (\(naturalSize) bytes, max 1024)")
            return
        }
        
        var buffer = Data(count: wireSize)
        buffer.replaceSubrange(
            0 ..< 4, with: withUnsafeBytes(of: Int32(arrSize).littleEndian) { Data($0) }
        )
        var offset = 4
        for f in c44 {
            buffer.replaceSubrange(
                offset ..< offset + 4, with: withUnsafeBytes(of: f.bitPattern.littleEndian) { Data($0) }
            )
            offset += 4
        }
        for f in c48 {
            buffer.replaceSubrange(
                offset ..< offset + 4, with: withUnsafeBytes(of: f.bitPattern.littleEndian) { Data($0) }
            )
            offset += 4
        }
        
        bridge.setParameterWithData(
            Int32(isActiveSpk ? Param.SPK_DDC_COEFFICIENTS : Param.HP_DDC_COEFFICIENTS),
            data: buffer as Data
        )
        ddcFilePath = url.lastPathComponent
    }
    
    func deleteDDC(_ name: String) {
        logger.info("Deleting DDC: \(name)")
        ProfileFileManager.shared.deleteFile(name: name, type: .ddc)
        if ddcFilePath == name {
            ddcFilePath = ""
            ddcEnabled = false
        }
        refreshFileLists()
    }
    
    // MARK: - Convolver kernel
    
    func importKernel(from url: URL) {
        guard let name = ProfileFileManager.shared.importFile(from: url, type: .kernel) else { return }
        refreshFileLists()
        loadKernelByName(name)
        logger.info("Imported kernel: \(url.lastPathComponent)")
    }
    
    func loadKernelByName(_ name: String) {
        let url = ProfileFileManager.shared.fileURL(name: name, type: .kernel)
        loadConvolverKernel(at: url)
        if convolutionEnabled {
            send(isActiveSpk ? Param.SPK_CONVOLVER_ENABLE : Param.HP_CONVOLVER_ENABLE, 1)
        }
    }
    
    func loadConvolverKernel(at url: URL) {
        guard let wavData = try? Data(contentsOf: url) else {
            logger.error("Failed to load convolver kernel: \(url.lastPathComponent)")
            return
        }
        guard let floats = WavDecoder.decodeToFloat(wavData) else {
            logger.error("Failed to load convolver kernel: \(url.lastPathComponent)")
            return
        }
        let channelCount = WavDecoder.channelCount(wavData)
        let totalFloats = floats.count
        logger.info(
            "Loading convolver kernel: \(url.lastPathComponent) samples=\(floats.count) ch=\(channelCount)"
        )
        
        let prepareParam = isActiveSpk ? Param.SPK_CONVOLVER_PREPARE_BUFFER : Param.HP_CONVOLVER_PREPARE_BUFFER
        let setBufferParam = isActiveSpk ? Param.SPK_CONVOLVER_SET_BUFFER : Param.HP_CONVOLVER_SET_BUFFER
        let commitParam = isActiveSpk ? Param.SPK_CONVOLVER_COMMIT_BUFFER : Param.HP_CONVOLVER_COMMIT_BUFFER
        
        send(prepareParam, totalFloats, channelCount)
        
        var floatBytes = Data(capacity: totalFloats * 4)
        for f in floats {
            withUnsafeBytes(of: f.bitPattern.littleEndian) { floatBytes.append(contentsOf: $0) }
        }
        
        let crcValue = Checksums.crc32(floatBytes)
        
        let maxFloatsPerChunk = 2046
        var offset = 0
        var chunkIndex = 0
        while offset < totalFloats {
            let remaining = totalFloats - offset
            let floatsInChunk = min(remaining, maxFloatsPerChunk)
            let chunkByteCount = floatsInChunk * 4
            
            var chunkBuffer = Data(count: 8192)
            chunkBuffer.replaceSubrange(
                0 ..< 4, with: withUnsafeBytes(of: Int32(chunkIndex).littleEndian) { Data($0) }
            )
            chunkBuffer.replaceSubrange(
                4 ..< 8, with: withUnsafeBytes(of: Int32(floatsInChunk).littleEndian) { Data($0) }
            )
            chunkBuffer.replaceSubrange(
                8 ..< 8 + chunkByteCount, with: floatBytes[offset * 4 ..< offset * 4 + chunkByteCount]
            )
            
            bridge.setParameterWithData(Int32(setBufferParam), data: chunkBuffer as Data)
            offset += floatsInChunk
            chunkIndex += 1
        }
        
        let kernelId = Int32(Checksums.stableHash(url.lastPathComponent) & 0x7FFF_FFFF)
        send(
            commitParam, totalFloats, Int(Int32(bitPattern: UInt32(truncatingIfNeeded: crcValue))),
            Int(kernelId)
        )
        
        convolutionKernelPath = url.lastPathComponent
    }
    
    func deleteKernel(_ name: String) {
        logger.info("Deleting kernel: \(name)")
        ProfileFileManager.shared.deleteFile(name: name, type: .kernel)
        if convolutionKernelPath == name {
            convolutionKernelPath = ""
            convolutionEnabled = false
        }
        refreshFileLists()
    }
    
    // MARK: - Presets
    
    func savePreset(name: String) {
        logger.info("Saving preset: \(name) mode=\(isSpk ? "speaker" : "headphone")")
        saveToMode(isSpk: isSpk)
        var current = isSpk ? speakerState : headphoneState
        current.mode = fxType.rawValue
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        guard let data = try? encoder.encode(current) else { return }
        let url = ProfileFileManager.shared.fileURL(name: "\(name).json", type: .preset)
        try? data.write(to: url)
        refreshFileLists()
    }
    
    func loadPreset(name: String) {
        let url = ProfileFileManager.shared.fileURL(name: "\(name).json", type: .preset)
        guard let data = try? Data(contentsOf: url),
              let preset = try? JSONDecoder().decode(ModeState.self, from: data) else { return }
        let targetSpk = preset.mode == FXType.speaker.rawValue
        logger.info(
            "Loading preset: \(name) targetMode=\(targetSpk ? "speaker" : "headphone") viewingSpk=\(isSpk) activeSpk=\(isActiveSpk)"
        )
        if targetSpk {
            speakerState = preset
        } else {
            headphoneState = preset
        }
        if (targetSpk && isSpk) || (!targetSpk && !isSpk) {
            loadModeToActive(preset)
            reloadActiveFiles()
        }
        if (targetSpk && isActiveSpk) || (!targetSpk && !isActiveSpk) {
            dispatchFullModeState()
        }
    }
    
    func deletePreset(name: String) {
        logger.info("Deleting preset: \(name)")
        ProfileFileManager.shared.deleteFile(name: "\(name).json", type: .preset)
        refreshFileLists()
    }
    
    func exportPreset(name: String) -> URL? {
        let url = ProfileFileManager.shared.fileURL(name: "\(name).json", type: .preset)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }
    
    func importPreset(from url: URL) {
        guard let data = try? Data(contentsOf: url),
              (try? JSONDecoder().decode(ModeState.self, from: data)) != nil else { return }
        _ = ProfileFileManager.shared.importFile(from: url, type: .preset)
        refreshFileLists()
        logger.info("Imported preset: \(url.lastPathComponent)")
    }
    
    // MARK: - EQ Presets
    
    func saveEqPreset(name: String) {
        let preset = EqPreset(name: name, bandCount: equalizerBandCount, bands: equalizerBands)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        guard let data = try? encoder.encode(preset) else { return }
        let url = ProfileFileManager.shared.fileURL(name: "\(name).json", type: .eqPreset)
        try? data.write(to: url)
        refreshFileLists()
    }
    
    func loadEqPreset(name: String) {
        let url = ProfileFileManager.shared.fileURL(name: "\(name).json", type: .eqPreset)
        guard let data = try? Data(contentsOf: url),
              let preset = try? JSONDecoder().decode(EqPreset.self, from: data) else { return }
        guard preset.bandCount == equalizerBandCount else { return }
        equalizerBands = preset.bands
        equalizerBandsMap[equalizerBandCount] = preset.bands
        let bandParam = isActiveSpk ? Param.SPK_EQ_BAND_LEVEL : Param.HP_EQ_BAND_LEVEL
        for i in 0 ..< preset.bands.count {
            send(bandParam, i, Int(preset.bands[i] * 100))
        }
    }
    
    func deleteEqPreset(name: String) {
        ProfileFileManager.shared.deleteFile(name: "\(name).json", type: .eqPreset)
        refreshFileLists()
    }
    
    func eqPresetsForCurrentBandCount() -> [String] {
        eqPresetFiles.filter { name in
            let url = ProfileFileManager.shared.fileURL(name: "\(name).json", type: .eqPreset)
            guard let data = try? Data(contentsOf: url),
                  let preset = try? JSONDecoder().decode(EqPreset.self, from: data) else { return false }
            return preset.bandCount == equalizerBandCount
        }
    }
    
    // MARK: - Dynamic System Presets
    
    func saveDsPreset(name: String) {
        let preset = DynSysPreset(
            name: name, xLow: dsXLow, xHigh: dsXHigh, yLow: dsYLow, yHigh: dsYHigh,
            sideGainLow: dsSideGainLow, sideGainHigh: dsSideGainHigh
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        guard let data = try? encoder.encode(preset) else { return }
        let url = ProfileFileManager.shared.fileURL(name: "\(name).json", type: .dynSysPreset)
        try? data.write(to: url)
        refreshFileLists()
    }
    
    func loadDsPreset(name: String) {
        let url = ProfileFileManager.shared.fileURL(name: "\(name).json", type: .dynSysPreset)
        guard let data = try? Data(contentsOf: url),
              let preset = try? JSONDecoder().decode(DynSysPreset.self, from: data) else { return }
        let wasSuppressed = suppressDispatch
        suppressDispatch = true
        dsXLow = preset.xLow
        dsXHigh = preset.xHigh
        dsYLow = preset.yLow
        dsYHigh = preset.yHigh
        dsSideGainLow = preset.sideGainLow
        dsSideGainHigh = preset.sideGainHigh
        suppressDispatch = wasSuppressed
        if !wasSuppressed {
            sendDynamicSystemCoefficients()
        }
    }
    
    func deleteDsPreset(name: String) {
        ProfileFileManager.shared.deleteFile(name: "\(name).json", type: .dynSysPreset)
        refreshFileLists()
    }
}
