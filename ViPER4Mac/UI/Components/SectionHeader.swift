// ViPER4Mac/UI/Components/SectionHeader.swift
import SwiftUI

/// Reusable section header with expand/collapse chevron and enable toggle.
struct SectionHeader: View {
    let title: Text
    let icon: String
    let id: String
    @Binding var isOn: Bool
    @Binding var expandedSections: Set<String>
    
    var body: some View {
        HStack(spacing: 6) {
            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.mini)
                .tint(.viperPurple)
                .onTapGesture {}
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(isOn ? Color.viperAccent : .secondary)
                .frame(width: 16)
            HStack(spacing: 0) {
                title
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundStyle(isOn ? Color.viperPurpleLight : .secondary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(expandedSections.contains(id) ? 90 : 0))
            }
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.2)) {
                    if expandedSections.contains(id) {
                        expandedSections.remove(id)
                    } else {
                        expandedSections.insert(id)
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }
}

/// A simpler header for effects that have no sub-options (toggle only, no expand).
struct ToggleOnlyHeader: View {
    let title: Text
    let icon: String
    @Binding var isOn: Bool
    
    var body: some View {
        HStack(spacing: 6) {
            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.mini)
                .tint(.viperPurple)
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(isOn ? Color.viperAccent : .secondary)
                .frame(width: 16)
            title
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(isOn ? Color.viperPurpleLight : .secondary)
            Spacer()
        }
        .padding(.vertical, 2)
    }
}
