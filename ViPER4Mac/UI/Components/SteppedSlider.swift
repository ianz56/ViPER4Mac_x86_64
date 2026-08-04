import SwiftUI

/// A slider that snaps to integer steps (the index into a value table), with an
/// optional display label and double-click-to-edit support.
///
/// `displayValue` maps an index to the *numeric quantity shown* (dB, ms, %, …).
/// When provided, typed input is matched against those quantities and snapped to
/// the nearest index — so typing "3.5" on a gain slider lands on the step whose
/// label reads 3.5 dB. When nil, the typed number is treated as the index.
struct SteppedSlider: View {
    let label: Text
    @Binding var value: Int
    let maxIndex: Int
    var displayLabel: String? = nil
    var displayValue: ((Int) -> Double)? = nil

    var body: some View {
        let floatBinding = Binding<Float>(
            get: { Float(value) },
            set: { value = Int($0.rounded()) }
        )
        HStack(spacing: 6) {
            label
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 65, alignment: .leading)
            Slider(value: floatBinding, in: 0 ... Float(maxIndex), step: 1)
                .tint(.viperPurple)
            EditableValueLabel(
                value: value,
                format: { _ in displayLabel ?? "\(value)" },
                commit: { text in
                    if let parsed = parse(text) { value = parsed }
                },
                width: 48
            )
        }
    }

    private func parse(_ text: String) -> Int? {
        guard let typed = SliderParsing.number(from: text) else { return nil }

        // Mapped slider: snap to the index whose shown quantity is closest.
        if let displayValue {
            var bestIndex = 0
            var bestDistance = Double.greatestFiniteMagnitude
            for i in 0 ... maxIndex {
                let distance = abs(displayValue(i) - typed)
                if distance < bestDistance {
                    bestDistance = distance
                    bestIndex = i
                }
            }
            return bestIndex
        }

        // Raw-index slider: clamp the typed number to the index range.
        return min(max(Int(typed.rounded()), 0), maxIndex)
    }
}