import ActivityKit
import KeyboardCore
import SwiftUI
import WidgetKit

struct VoiceDictationLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: VoiceDictationAttributes.self) { context in
            VStack(alignment: .leading, spacing: 6) {
                Text(title(for: context.state.presentation))
                    .font(.headline)
                Text(subtitle(for: context.state))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button(intent: StopVoiceDictationIntent()) {
                    Text("Stop")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()
            .activityBackgroundTint(.black.opacity(0.75))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(title(for: context.state.presentation), systemImage: "mic.fill")
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("\(context.state.frameCount) frames")
                        .font(.caption2)
                        .monospacedDigit()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Button(intent: StopVoiceDictationIntent()) {
                        Text("Stop Dictation")
                    }
                }
            } compactLeading: {
                Image(systemName: "mic.fill")
            } compactTrailing: {
                Text(compactLabel(for: context.state.presentation))
                    .font(.caption2)
            } minimal: {
                Image(systemName: "mic.fill")
            }
        }
    }

    private func title(for presentation: VoiceDictationPresentation) -> LocalizedStringResource {
        switch presentation {
        case .inactive: return "Idle"
        case .starting: return "Starting"
        case .listening: return "Listening"
        case .finalizing: return "Finalizing"
        case .failed: return "Failed"
        case .completed: return "Completed"
        }
    }

    private func compactLabel(for presentation: VoiceDictationPresentation) -> String {
        switch presentation {
        case .inactive: return "—"
        case .starting: return "…"
        case .listening: return "ON"
        case .finalizing: return "…"
        case .failed: return "!"
        case .completed: return "OK"
        }
    }

    private func subtitle(for state: VoiceDictationAttributes.ContentState) -> String {
        if state.presentation == .listening {
            return "Microphone active · \(state.frameCount) frames counted in memory"
        }
        if state.presentation == .starting {
            return "Preparing microphone session"
        }
        if let failure = state.failureReason {
            return "Stopped · \(failure.rawValue)"
        }
        return "Session \(state.presentation.rawValue)"
    }
}
