// ViPER4Mac/UI/DriverStatusView.swift
import SwiftUI

/// The small popover that shows driver/audio status when the info button is clicked.
struct DriverStatusView: View {
    @ObservedObject var state: ViPERState
    @State private var showRestartConfirm = false
    
    private var restartButtonTitle: String {
        state.needsAudioStackAttention ? "Fix Connection" : "Restart Audio Stack"
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ViPER4Mac")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(Color.viperAccent)
            
            statusRow(
                Text("App Version"),
                value: Text(
                    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                        ?? "?"
                )
            )
            statusRow(
                Text("Driver"),
                value: Text(
                    state.driverInstalled
                        ? "v\(state.driverVersion)" : "Not Found"
                ),
                color: state.driverInstalled ? .green : .red
            )
            statusRow(
                Text("Shared Memory"),
                value: Text(state.shmConnected ? "Connected" : "Disconnected"),
                color: state.shmConnected ? .green : .red
            )
            statusRow(
                Text("ViPER4Mac Sound Output"),
                value: Text(state.viperSystemOutputEnabled ? "Enabled" : "Disabled"),
                color: state.viperSystemOutputEnabled ? .green : .yellow
            )
            statusRow(
                Text("Streaming"),
                value: Text(state.isProcessing ? "Active" : "Inactive"),
                color: state.isProcessing ? .green : .orange
            )
            
            if let err = state.lastEngineError, !err.isEmpty {
                Text(err)
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            
            Button {
                showRestartConfirm = true
            } label: {
                HStack(spacing: 6) {
                    if state.isRestartingAudioStack {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Text(restartButtonTitle)
                        .font(.caption)
                        .fontWeight(.medium)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(state.needsAudioStackAttention ? Color.viperPurple : .secondary)
            .controlSize(.small)
            .disabled(state.isRestartingAudioStack)
            
            HStack {
                Button("View App Logs") {
                    state.revealAppLogs()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                
                Spacer()
                
                Button("View Driver Logs") {
                    state.revealDriverLogs()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            
            Divider()
            
            statusRow(
                Text("Audio Mode"),
                value: Text(state.fxType == .headphone ? "Headphone" : "Speaker")
            )
            statusRow(
                Text("Sample Rate"),
                value: Text(
                    state.currentSampleRate > 0
                        ? "\(state.currentSampleRate) Hz" : "N/A"
                )
            )
            statusRow(
                Text("Output Device"),
                value: Text(state.outputDeviceName)
            )
        }
        .padding(12)
        .frame(width: 280)
        .alert("Restart Audio Stack?", isPresented: $showRestartConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Restart", role: .destructive) {
                state.restartAudioStack()
            }
        } message: {
            Text(
                "This will restart the ViPER driver (coreaudiod) and relaunch the app. "
                    + "System audio will pause briefly."
            )
        }
    }
    
    private func statusRow(_ label: Text, value: Text, color: Color? = nil) -> some View {
        HStack {
            label
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            HStack(spacing: 4) {
                if let color {
                    Circle()
                        .fill(color)
                        .frame(width: 6, height: 6)
                }
                value
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(.primary)
            }
        }
    }
}
