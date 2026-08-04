// ViPER4Mac/Models/Presets.swift
import Foundation

/// User-saved equalizer preset — a named collection of band levels for a specific band count.
struct EqPreset: Codable {
    let name: String
    let bandCount: Int
    let bands: [Float]
}

/// User-saved Dynamic System preset — captures the six coefficients that define a DS curve.
struct DynSysPreset: Codable {
    let name: String
    let xLow: Int
    let xHigh: Int
    let yLow: Int
    let yHigh: Int
    let sideGainLow: Int
    let sideGainHigh: Int
}
