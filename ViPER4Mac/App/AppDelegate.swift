// ViPER4Mac/App/AppDelegate.swift
import AppKit
import SwiftUI

private let logger = AppLogger(category: "AppDelegate")

final class AppDelegate: NSObject, NSApplicationDelegate {
    static var shared: AppDelegate?
    private let statusBarController = StatusBarController()
    
    /// Forwarding accessor so EqEditWindow can reach the popover
    var popover: NSPopover? {
        statusBarController.popover
    }
    
    func applicationDidFinishLaunching(_: Notification) {
        // Prevent multiple instances
        let runningApps = NSRunningApplication.runningApplications(
            withBundleIdentifier: Bundle.main.bundleIdentifier ?? ""
        )
        if runningApps.count > 1 {
            logger.warning("Another instance is already running, terminating.")
            NSApp.terminate(nil)
            return
        }
        
        AppDelegate.shared = self
        logger.info("applicationDidFinishLaunching")
        
        // Start audio engine, then init state (syncs isEnabled → processingEnabled)
        startAudioEngineWithRetry()
        _ = ViPERState.shared
        setupEngineDeviceCallback()
        
        // Setup menu bar
        statusBarController.setup()
        
        // Setup output detection
        setupOutputDetector()
    }
    
    func applicationWillTerminate(_: Notification) {
        ViPERState.shared.saveSettings()
        AudioOutputDetector.shared.stop()
        AudioEngine.shared.stop()
    }
    
    private func setupOutputDetector() {
        let detector = AudioOutputDetector.shared
        detector.onOutputTypeChanged = { newType in
            ViPERState.shared.handleDeviceTypeChange(newType)
        }
        detector.start()
    }
    
    private func setupEngineDeviceCallback() {
        AudioEngine.shared.onOutputDeviceChanged = {
            ViPERState.shared.handlePhysicalOutputChanged()
            AudioOutputDetector.shared.checkAndNotify()
            ViPERState.shared.refreshDriverStatus()
        }
    }
    
    /// Driver SHM may appear shortly after coreaudiod loads — retry engine start.
    private func startAudioEngineWithRetry() {
        AudioEngine.shared.start()
        guard !AudioEngine.shared.isRunning else { return }
        
        for delay in [2.0, 4.0, 6.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                guard !AudioEngine.shared.isRunning else { return }
                logger.info("Retrying AudioEngine.start() after \(delay)s")
                AudioEngine.shared.start()
                if AudioEngine.shared.isRunning {
                    ViPERState.shared.refreshDriverStatus()
                }
            }
        }
    }
}
