// ViPER4Mac/UI/Sections/OutputSection.swift
import SwiftUI

extension PopoverContentView {
    
    var outputSection: some View {
        VStack(spacing: 6) {
            let volValues = ViPERState.outputVolumeValues
            let volPct = volValues[safe: state.outputVolume] ?? 100
            let volDb = volPct > 0 ? 20.0 * log10(Double(volPct) / 100.0) : -99.9
            SteppedSlider(
                label: Text("Output Gain"), value: $state.outputVolume, maxIndex: volValues.count - 1,
                displayLabel: String(format: "%.1fdB", volDb),
                displayValue: { i in
                    let pct = volValues[safe: i] ?? 100
                    return pct > 0 ? 20.0 * log10(Double(pct) / 100.0) : -99.9
                }
            )
            
            ParamSlider(label: Text("Output Pan"), intValue: $state.channelPan, range: -100 ... 100)
            
            let limValues = ViPERState.limiterValues
            let limPct = limValues[safe: state.limiter] ?? 100
            let limDb = limPct > 0 ? 20.0 * log10(Double(limPct) / 100.0) : -99.9
            SteppedSlider(
                label: Text("Threshold Limit"), value: $state.limiter, maxIndex: limValues.count - 1,
                displayLabel: String(format: "%.1fdB", limDb),
                displayValue: { i in
                    let pct = limValues[safe: i] ?? 100
                    return pct > 0 ? 20.0 * log10(Double(pct) / 100.0) : -99.9
                }
            )
        }
    }
}