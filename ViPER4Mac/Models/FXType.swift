// ViPER4Mac/Models/FXType.swift
import Foundation

/// Output device category — determines which DSP parameter set (HP/SPK) is active.
/// Mirrors AudioOutputDetector.OutputType but kept as a separate UI-layer concept
/// since the user can manually override the tab regardless of detected device.
enum FXType: Int {
    case headphone = 0
    case speaker = 1
}
