// ViPER4Mac/UI/Components/ToggleRow.swift
import SwiftUI

/// A simple label + toggle row used in effect sections.
struct ToggleRow: View {
    let label: Text
    @Binding var isOn: Bool
    
    var body: some View {
        HStack {
            label
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.mini)
                .tint(.viperPurple)
        }
    }
}
