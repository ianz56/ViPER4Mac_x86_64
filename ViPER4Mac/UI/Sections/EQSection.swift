// ViPER4Mac/UI/Sections/EQSection.swift
import SwiftUI

extension PopoverContentView {
    
    var eqSection: some View {
        VStack(spacing: 4) {
            SectionHeader(
                title: Text("FIR Equalizer"), icon: "slider.vertical.3", id: "eq",
                isOn: $state.equalizerEnabled, expandedSections: $expandedSections
            )
            if expandedSections.contains("eq") {
                EqCurveGraph(
                    bands: state.equalizerBands,
                    bandCount: state.equalizerBandCount,
                    height: 120,
                    interactive: true,
                    onTap: { EqEditWindow.show() }
                )
                .padding(.leading, 4)
            }
        }
    }
}
