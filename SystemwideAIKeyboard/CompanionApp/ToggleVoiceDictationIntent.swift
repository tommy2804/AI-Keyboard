import AppIntents
import KeyboardCore

/// System trigger for start/stop of a finite Voice Dictation Session.
///
/// Compiled into BOTH the Companion App and DictationControls targets (Apple
/// requires dual membership for Control Center). With `AudioRecordingIntent` +
/// `LiveActivityIntent`, the system should execute `perform()` in the app
/// process — but we always record a diagnostic first so a silent miss is visible.
struct ToggleVoiceDictationIntent: AppIntent, AudioRecordingIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Voice Dictation"
    static let description = IntentDescription(
        "Starts or stops a Voice Dictation Session with a Live Activity."
    )
    static let openAppWhenRun: Bool = false

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        IntentDiagnostics.record("toggle_perform_entered module=\(Self.moduleLabel)")

        #if DICTATION_EXTENSION
        // Should not be the primary path once AppIntents metadata includes
        // AudioRecording. Still record so Companion can prove delivery.
        IntentDiagnostics.record("toggle_ran_in_extension — waiting for app-process AudioRecording handoff")
        #else
        _ = VoiceDictationController.shared
        await VoiceDictationController.shared.toggleFromSystemControl()
        IntentDiagnostics.record(
            "toggle_dispatched frames=\(VoiceDictationController.shared.snapshot.frameCount) phase=\(VoiceDictationController.shared.snapshot.phase.rawValue)"
        )
        #endif
        return .result()
    }

    private static var moduleLabel: String {
        #if DICTATION_EXTENSION
        "DictationControls"
        #else
        "SystemwideAIKeyboard"
        #endif
    }
}

/// Control Center toggle backing `ControlWidgetToggle`.
///
/// A `SetValueIntent` receives the state the system wants rather than a blind
/// flip, so a stale tile can't invert the real session state.
struct SetVoiceDictationIntent: AppIntent, SetValueIntent, AudioRecordingIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Voice Dictation"
    static let description = IntentDescription(
        "Starts or stops a Voice Dictation Session with a Live Activity."
    )
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Listening")
    var value: Bool

    init() {}

    init(value: Bool) {
        self.value = value
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        IntentDiagnostics.record("set_perform_entered module=\(Self.moduleLabel) value=\(value)")

        #if DICTATION_EXTENSION
        IntentDiagnostics.record("set_ran_in_extension — waiting for app-process AudioRecording handoff")
        #else
        _ = VoiceDictationController.shared
        await VoiceDictationController.shared.setFromSystemControl(active: value)
        IntentDiagnostics.record(
            "set_dispatched value=\(value) frames=\(VoiceDictationController.shared.snapshot.frameCount) phase=\(VoiceDictationController.shared.snapshot.phase.rawValue)"
        )
        #endif
        return .result()
    }

    private static var moduleLabel: String {
        #if DICTATION_EXTENSION
        "DictationControls"
        #else
        "SystemwideAIKeyboard"
        #endif
    }
}

/// Live Activity stop/finalize affordance; never starts a new session.
struct StopVoiceDictationIntent: AppIntent, AudioRecordingIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop Voice Dictation"
    static let openAppWhenRun: Bool = false

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        IntentDiagnostics.record("stop_perform_entered module=\(Self.moduleLabel)")
        #if DICTATION_EXTENSION
        IntentDiagnostics.record("stop_ran_in_extension_unexpected")
        #else
        _ = VoiceDictationController.shared
        await VoiceDictationController.shared.stopFromSystemControl()
        IntentDiagnostics.record("stop_dispatched")
        #endif
        return .result()
    }

    private static var moduleLabel: String {
        #if DICTATION_EXTENSION
        "DictationControls"
        #else
        "SystemwideAIKeyboard"
        #endif
    }
}
