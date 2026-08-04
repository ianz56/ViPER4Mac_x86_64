//
//  SliderParsing.swift
//  ViPER4Mac
//
//  Created by Eren on 19/06/2026.
//

import Foundation

/// Shared helpers for parsing user-typed values out of slider readouts.
enum SliderParsing {
    /// Strips common unit suffixes (kHz, Hz, ms, dB, %) and returns the number.
    static func number(from text: String) -> Double? {
        var cleaned = text.trimmingCharacters(in: .whitespaces).lowercased()
        for suffix in ["khz", "hz", "ms", "db", "%"] {
            if cleaned.hasSuffix(suffix) {
                cleaned = String(cleaned.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
                break
            }
        }
        return Double(cleaned)
    }
}
