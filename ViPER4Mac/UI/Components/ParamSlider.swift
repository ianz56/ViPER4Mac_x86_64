import SwiftUI

/// A continuous-integer slider with optional unit/display formatting and
/// double-click-to-edit support.
///
/// `parseTransform` maps the number the user types (the *displayed* number) back
/// to the stored value, for sliders whose readout differs from the underlying
/// value. Default is identity. The bass-frequency sliders display `value + 15`,
/// so they pass `{ $0 - 15 }`.
struct ParamSlider: View {
    let label: Text
    @Binding var intValue: Int
    let range: ClosedRange<Int>
    var unit: String = ""
    var displayFn: ((Int) -> String)? = nil
    var enabled: Bool = true
    var parseTransform: (Int) -> Int = { $0 }

    var body: some View {
        let floatBinding = Binding<Float>(
            get: { Float(intValue) },
            set: { intValue = Int($0) }
        )
        let display = displayFn?(intValue) ?? "\(intValue)\(unit)"
        HStack(spacing: 6) {
            label
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 65, alignment: .leading)
            Slider(value: floatBinding, in: Float(range.lowerBound) ... Float(range.upperBound))
                .tint(.viperPurple)
                .disabled(!enabled)
            EditableValueLabel(
                value: intValue,
                format: { _ in display },
                commit: { text in
                    if let parsed = parse(text) { intValue = parsed }
                },
                width: 48
            )
        }
        .opacity(enabled ? 1.0 : 0.5)
    }

    private func parse(_ text: String) -> Int? {
        guard let typed = SliderParsing.number(from: text) else { return nil }
        let stored = parseTransform(Int(typed.rounded()))
        return min(max(stored, range.lowerBound), range.upperBound)
    }
}