// ViPER4Mac/UI/Components/EditableValueLabel.swift
import SwiftUI
import AppKit

/// A label that shows a formatted value and allows direct editing on double-click.
/// Used by SteppedSlider and ParamSlider for fix #1 (editable slider values).
struct EditableValueLabel<T: Equatable>: View {
    let value: T
    let format: (T) -> String
    let commit: (String) -> Void
    let width: CGFloat
    
    @State private var isEditing = false
    @State private var editText = ""
    @FocusState private var isFocused: Bool
    
    var body: some View {
        ZStack {
            if isEditing {
                TextField("", text: $editText)
                    .font(.caption)
                    .monospacedDigit()
                    .frame(width: width, alignment: .trailing)
                    .textFieldStyle(.plain)
                    .focused($isFocused)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.viperDeepBg.opacity(0.6))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(isFocused ? Color.viperPurple : Color.viperBorder, lineWidth: 1)
                    )
                    .onSubmit { commitEdit() }
                    .onAppear {
                        editText = format(value)
                        isFocused = true
                    }
                    .onChange(of: isFocused) { focused in
                        if !focused { commitEdit() }
                    }
                    // Handle Escape key to unfocus without committing
                    .background(
                        KeyEventHandlingView(
                            onEscape: {
                                isEditing = false
                                isFocused = false
                            }
                        )
                    )
            } else {
                Text(format(value))
                    .font(.caption)
                    .monospacedDigit()
                    .frame(width: width, alignment: .trailing)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.white.opacity(0.03))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(Color.viperBorder, lineWidth: 1)
                    )
                    .overlay(
                        HStack {
                            Spacer()
                            Image(systemName: "pencil")
                                .font(.system(size: 6))
                                .foregroundStyle(.secondary.opacity(0.4))
                                .offset(x: -4)
                        }
                    )
                    .onHover { hovering in
                        if hovering {
                            NSCursor.iBeam.push()
                        } else {
                            NSCursor.pop()
                        }
                    }
                    .onTapGesture(count: 2) {
                        editText = format(value)
                        isEditing = true
                        isFocused = true
                    }
            }
        }
        .frame(width: width + 20, alignment: .trailing)  // +20 for 10pt padding on each side
        .contentShape(Rectangle())
        // Click outside to unfocus when editing
        .onTapGesture {
            if isEditing {
                commitEdit()
            }
        }
    }
    
    private func commitEdit() {
        isEditing = false
        isFocused = false
        commit(editText)
    }
}

// MARK: - Escape Key Handler

/// A lightweight NSViewRepresentable that intercepts key events, specifically Escape.
struct KeyEventHandlingView: NSViewRepresentable {
    var onEscape: () -> Void
    
    func makeNSView(context: Context) -> NSView {
        let view = KeyEventView()
        view.onEscape = onEscape
        return view
    }
    
    func updateNSView(_ nsView: NSView, context: Context) {}
    
    class KeyEventView: NSView {
        var onEscape: (() -> Void)?
        
        override var acceptsFirstResponder: Bool { true }
        
        override func keyDown(with event: NSEvent) {
            if event.keyCode == 53 { // Escape key
                onEscape?()
            } else {
                super.keyDown(with: event)
            }
        }
    }
}