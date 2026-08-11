import SwiftUI
import KeyboardCore
import ActivityKit
import AVFoundation

@MainActor
final class OnboardingModel: ObservableObject {
    @Published var readiness: VoicePrototypeReadiness
    @Published var snapshot: VoiceDictationSnapshot = .idle
    @Published var lastDiagnostic: String?
    @Published var statusMessage: String?

    init() {
        readiness = VoicePrototypeReadinessProbe.current(
            liveActivitiesAllowed: ActivityAuthorizationInfo().areActivitiesEnabled
        )
        refresh()
    }

    func refresh() {
        readiness = VoicePrototypeReadinessProbe.current(
            liveActivitiesAllowed: ActivityAuthorizationInfo().areActivitiesEnabled
        )
        snapshot = VoiceDictationSharedStore.loadSnapshot()
        lastDiagnostic = VoiceDictationSharedStore.lastDiagnosticLine()
            ?? readDiagnosticFile()
            ?? UserDefaults.standard.string(forKey: "voice.diagnostics.lastLine.fallback")
    }

    private func readDiagnosticFile() -> String? {
        guard let url = VoicePrototypeConfiguration.appGroupContainerURL()?
            .appendingPathComponent("voice-last-diagnostic.txt") else {
            return nil
        }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    func requestMicrophonePermission() async {
        let granted = await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { allowed in
                continuation.resume(returning: allowed)
            }
        }
        statusMessage = granted
            ? "Microphone access granted. Keep this app in the background for Control Center tests."
            : "Microphone access denied. Background recording cannot start."
        refresh()
    }
}

struct ContentView: View {
    @StateObject private var model = OnboardingModel()

    var body: some View {
        NavigationStack {
            List {
                Section("Voice Dictation Gate 1/2") {
                    Text(
                        "This Companion App captures microphone frames only after a Control Center or Action Button trigger. No audio is saved or transcribed in this slice."
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }

                Section("Readiness") {
                    readinessRow("Microphone", state: microphoneLabel)
                    readinessRow(
                        "App Group",
                        state: model.readiness.appGroupAvailable ? "Ready" : "Missing"
                    )
                    readinessRow(
                        "Provisioned identifiers",
                        state: model.readiness.identifiersProvisioned
                            ? "Ready"
                            : "Still using placeholder identifiers"
                    )
                    readinessRow(
                        "Keyboard seen",
                        state: model.readiness.keyboardSeenRecently ? "Recently" : "Not yet"
                    )
                    readinessRow(
                        "Full Access",
                        state: fullAccessLabel
                    )
                    readinessRow(
                        "Live Activities",
                        state: model.readiness.liveActivitiesAllowed ? "Allowed" : "Disabled"
                    )
                    readinessRow(
                        "System control",
                        state: "Add “Voice Dictation” in Control Center; assign Action Button where supported"
                    )
                }

                Section("Actions") {
                    Button("Request Microphone Permission") {
                        Task { await model.requestMicrophonePermission() }
                    }
                    Button("Refresh Status") {
                        model.refresh()
                    }
                    if model.readiness.isReadyForBackgroundProof {
                        Text("Ready for background Control Center testing. Leave this UI unopened after setup.")
                            .font(.footnote)
                            .foregroundStyle(.green)
                    } else {
                        ForEach(model.readiness.blockingReasons, id: \.self) { reason in
                            Text(reason)
                                .font(.footnote)
                                .foregroundStyle(.orange)
                        }
                    }
                }

                Section("Session (content-free)") {
                    LabeledContent("Phase", value: model.snapshot.phase.rawValue)
                    LabeledContent("Presentation", value: model.snapshot.presentation.rawValue)
                    LabeledContent("Frames", value: "\(model.snapshot.frameCount)")
                    LabeledContent("Capture active", value: model.snapshot.isCaptureActive ? "yes" : "no")
                    if let failure = model.snapshot.failureReason {
                        LabeledContent("Failure", value: failure.rawValue)
                    }
                    if let outcome = UserDefaults.standard.string(forKey: "voice.lastOutcome") {
                        LabeledContent("Last outcome", value: outcome)
                    }
                }

                Section("Last diagnostic") {
                    Text(model.lastDiagnostic
                          ?? UserDefaults.standard.string(forKey: "voice.diagnostics.lastLine.fallback")
                          ?? "No diagnostic yet — run Voice Dictation, then Refresh Status.")
                        .font(.caption2)
                        .textSelection(.enabled)
                }
            }
            .navigationTitle("Systemwide AI Keyboard")
            .onAppear { model.refresh() }
        }
    }

    private var microphoneLabel: String {
        switch model.readiness.microphonePermission {
        case .granted: return "Granted"
        case .denied: return "Denied"
        case .undetermined: return "Not requested"
        case .unavailable: return "Unavailable"
        }
    }

    private var fullAccessLabel: String {
        switch model.readiness.keyboardFullAccess {
        case .some(true): return "Observed"
        case .some(false): return "Off / Local Mode"
        case .none: return "Unknown — open a Writing App"
        }
    }

    private func readinessRow(_ title: String, state: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
            Text(state)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}
