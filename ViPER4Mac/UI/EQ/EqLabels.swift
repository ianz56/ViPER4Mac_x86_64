// ViPER4Mac/UI/EQ/EqLabels.swift
import Foundation

enum EqLabels {
    static let graph10 = ["31", "62", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
    static let graph15 = [
        "25", "40", "63", "100", "160", "250", "400", "630", "1k", "1.6k", "2.5k", "4k", "6.3k", "10k",
        "16k",
    ]
    static let graph25 = [
        "20", "31", "40", "50", "80", "100", "125", "160", "250", "315", "400", "500", "800", "1k",
        "1.25k", "1.6k", "2.5k", "3.15k", "4k", "5k", "8k", "10k", "12.5k", "16k", "20k",
    ]
    static let graph31 = [
        "20", "25", "31", "40", "50", "63", "80", "100", "125", "160", "200", "250", "315", "400",
        "500", "630", "800", "1k", "1.25k", "1.6k", "2k", "2.5k", "3.15k", "4k", "5k", "6.3k", "8k",
        "10k", "12.5k", "16k", "20k",
    ]
    
    static let full10 = [
        "31Hz", "62Hz", "125Hz", "250Hz", "500Hz", "1kHz", "2kHz", "4kHz", "8kHz", "16kHz",
    ]
    static let full15 = [
        "25Hz", "40Hz", "63Hz", "100Hz", "160Hz", "250Hz", "400Hz", "630Hz", "1kHz", "1.6kHz", "2.5kHz",
        "4kHz", "6.3kHz", "10kHz", "16kHz",
    ]
    static let full25 = [
        "20Hz", "31Hz", "40Hz", "50Hz", "80Hz", "100Hz", "125Hz", "160Hz", "250Hz", "315Hz", "400Hz",
        "500Hz", "800Hz", "1kHz", "1.25kHz", "1.6kHz", "2.5kHz", "3.15kHz", "4kHz", "5kHz", "8kHz",
        "10kHz", "12.5kHz", "16kHz", "20kHz",
    ]
    static let full31 = [
        "20Hz", "25Hz", "31Hz", "40Hz", "50Hz", "63Hz", "80Hz", "100Hz", "125Hz", "160Hz", "200Hz",
        "250Hz", "315Hz", "400Hz", "500Hz", "630Hz", "800Hz", "1kHz", "1.25kHz", "1.6kHz", "2kHz",
        "2.5kHz", "3.15kHz", "4kHz", "5kHz", "6.3kHz", "8kHz", "10kHz", "12.5kHz", "16kHz", "20kHz",
    ]
    
    static func graphLabels(for count: Int) -> [String] {
        switch count {
        case 15: return graph15
        case 25: return graph25
        case 31: return graph31
        default: return graph10
        }
    }
    
    static func fullLabels(for count: Int) -> [String] {
        switch count {
        case 15: return full15
        case 25: return full25
        case 31: return full31
        default: return full10
        }
    }
    
    static func labelStep(for count: Int) -> Int {
        switch count {
        case 31: return 5
        case 25: return 4
        case 15: return 2
        default: return 1
        }
    }
}
