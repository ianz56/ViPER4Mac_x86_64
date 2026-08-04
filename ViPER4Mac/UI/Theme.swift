// ViPER4Mac/UI/Theme.swift
import SwiftUI

extension Color {
    static let viperPurple = Color(red: 0.66, green: 0.55, blue: 0.98)
    static let viperPurpleLight = Color(red: 0.87, green: 0.82, blue: 1.0)
    static let viperAccent = Color(red: 0.76, green: 0.67, blue: 1.0)
    static let viperDeepBg = Color(red: 0.04, green: 0.03, blue: 0.08)
    static let viperSurface = Color(red: 0.11, green: 0.11, blue: 0.12)
    static let viperBorder = Color(hex: 0x3f3280)
}

extension Color {
    init(hex: UInt) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0
        )
    }
}