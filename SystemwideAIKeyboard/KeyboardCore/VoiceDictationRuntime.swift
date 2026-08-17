import Foundation

/// Process-local hook so App Intents can reach the Companion App recorder.
///
/// `AudioRecordingIntent` / `LiveActivityIntent` run in the app process. The
/// widget extension only needs the intent type; the runtime is registered by
/// the Companion App at launch.
public protocol VoiceDictationControlling: AnyObject, Sendable {
    @MainActor
    func toggleFromSystemControl() async

    /// Absolute set from a `SetValueIntent`-backed Control Center toggle.
    @MainActor
    func setFromSystemControl(active: Bool) async

    @MainActor
    func stopFromSystemControl() async

    @MainActor
    var snapshot: VoiceDictationSnapshot { get }
}

public enum VoiceDictationRuntime {
    @MainActor
    public static var shared: (any VoiceDictationControlling)?
}
