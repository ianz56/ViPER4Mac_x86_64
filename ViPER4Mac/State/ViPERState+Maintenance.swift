// ViPER4Mac/State/ViPERState+Maintenance.swift
import AppKit
import Foundation

private let logger = AppLogger(category: "ViPERState")

extension ViPERState {
    
    /// True when shared memory is down or the engine reported an error.
    var needsAudioStackAttention: Bool {
        !shmConnected || !(lastEngineError?.isEmpty ?? true)
    }
    
    /// Start the engine if the driver is present but audio isn't running yet.
    func ensureEngineRunning() {
        let engine = AudioEngine.shared
        guard engine.virtualDeviceInstalled else { return }
        
        if !engine.isRunning {
            logger.info("Engine not running — attempting start")
            engine.start()
            if engine.isRunning {
                lastEngineError = nil
            }
        } else if !engine.shmConnected {
            _ = engine.ensureSharedMemoryMapped()
        }
    }
    
    func revealAppLogs() {
        logger.info("Revealing app logs in Finder")
        FileLogger.revealInFinder(FileLogger.appLogFile)
    }
    
    func revealDriverLogs() {
        logger.info("Revealing driver logs in Finder")
        FileLogger.revealInFinder(FileLogger.driverLogFile)
    }
    
    /// Restarts coreaudiod (admin prompt) and relaunches ViPER4Mac.
    func restartAudioStack() {
        guard !isRestartingAudioStack else { return }
        isRestartingAudioStack = true
        logger.info("Restarting audio stack (coreaudiod + app)")
        
        saveSettings()
        AudioEngine.shared.stop()
        
        let appPath = Bundle.main.bundleURL.path
        let escapedPath = appPath.replacingOccurrences(of: "'", with: "'\\''")
        let source = """
        do shell script "killall coreaudiod 2>/dev/null; rm -f /tmp/viper4mac_ring.bin /tmp/viper4mac.pid; sleep 3; open '\(escapedPath)'" with administrator privileges
        """
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var errorInfo: NSDictionary?
            let script = NSAppleScript(source: source)
            _ = script?.executeAndReturnError(&errorInfo)
            
            DispatchQueue.main.async {
                guard let self else { return }
                self.isRestartingAudioStack = false
                
                if let errorInfo {
                    let message = (errorInfo[NSAppleScript.errorMessage] as? String) ?? "Unknown error"
                    logger.error("Audio stack restart failed: \(message)")
                    self.lastEngineError = "Restart failed: \(message)"
                    if !AudioEngine.shared.isRunning {
                        AudioEngine.shared.start()
                    }
                    self.ensureEngineRunning()
                    return
                }
                
                NSApp.terminate(nil)
            }
        }
    }
}
