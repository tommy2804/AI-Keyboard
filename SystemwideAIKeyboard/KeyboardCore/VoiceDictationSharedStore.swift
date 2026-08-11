import Foundation

/// Mutable App Group mirror of the active Voice Dictation Session.
///
/// Gate 1/2 uses this so Control Center, the Live Activity surfaces, and the
/// Companion App can observe the same content-free session state. No audio
/// samples or transcript text are stored.
public enum VoiceDictationSharedStore {
    public static func publish(_ snapshot: VoiceDictationSnapshot) {
        guard let defaults = VoicePrototypeConfiguration.appGroupDefaults() else { return }
        defaults.set(snapshot.phase.rawValue, forKey: VoiceSharedKeys.sessionPhase)
        defaults.set(snapshot.sessionID, forKey: VoiceSharedKeys.sessionID)
        defaults.set(snapshot.revision, forKey: VoiceSharedKeys.sessionRevision)
        defaults.set(snapshot.frameCount, forKey: VoiceSharedKeys.frameCount)
        defaults.set(snapshot.isCaptureActive, forKey: VoiceSharedKeys.isCaptureActive)
        if let startedAt = snapshot.startedAt {
            defaults.set(startedAt.timeIntervalSince1970, forKey: VoiceSharedKeys.startedAt)
        } else {
            defaults.removeObject(forKey: VoiceSharedKeys.startedAt)
        }
        if let failureReason = snapshot.failureReason {
            defaults.set(failureReason.rawValue, forKey: VoiceSharedKeys.failureReason)
        } else {
            defaults.removeObject(forKey: VoiceSharedKeys.failureReason)
        }
    }

    public static func loadSnapshot() -> VoiceDictationSnapshot {
        guard let defaults = VoicePrototypeConfiguration.appGroupDefaults() else {
            return .idle
        }

        let phase = VoiceDictationPhase(
            rawValue: defaults.string(forKey: VoiceSharedKeys.sessionPhase) ?? ""
        ) ?? .idle
        let failure = VoiceDictationFailureReason(
            rawValue: defaults.string(forKey: VoiceSharedKeys.failureReason) ?? ""
        )
        let startedInterval = defaults.object(forKey: VoiceSharedKeys.startedAt) as? Double
        let presentation: VoiceDictationPresentation
        switch phase {
        case .idle:
            presentation = .inactive
        case .starting:
            presentation = .starting
        case .recording:
            presentation = defaults.bool(forKey: VoiceSharedKeys.isCaptureActive)
                ? .listening
                : .starting
        case .finalizing:
            presentation = .finalizing
        case .completed:
            presentation = .completed
        case .failed:
            presentation = .failed
        }

        return VoiceDictationSnapshot(
            sessionID: defaults.string(forKey: VoiceSharedKeys.sessionID) ?? "",
            revision: defaults.integer(forKey: VoiceSharedKeys.sessionRevision),
            phase: phase,
            presentation: presentation,
            isCaptureActive: defaults.bool(forKey: VoiceSharedKeys.isCaptureActive),
            frameCount: defaults.integer(forKey: VoiceSharedKeys.frameCount),
            startedAt: startedInterval.map { Date(timeIntervalSince1970: $0) },
            failureReason: failure
        )
    }

    public static func recordKeyboardAppearance(hasFullAccess: Bool) {
        guard let defaults = VoicePrototypeConfiguration.appGroupDefaults() else { return }
        defaults.set(Date().timeIntervalSince1970, forKey: VoiceSharedKeys.keyboardSeenAt)
        defaults.set(hasFullAccess, forKey: VoiceSharedKeys.keyboardHasFullAccess)
    }

    public static func keyboardReadiness() -> (seenAt: Date?, hasFullAccess: Bool?) {
        guard let defaults = VoicePrototypeConfiguration.appGroupDefaults() else {
            return (nil, nil)
        }
        let seen = (defaults.object(forKey: VoiceSharedKeys.keyboardSeenAt) as? Double)
            .map { Date(timeIntervalSince1970: $0) }
        let fullAccess: Bool? = defaults.object(forKey: VoiceSharedKeys.keyboardHasFullAccess) == nil
            ? nil
            : defaults.bool(forKey: VoiceSharedKeys.keyboardHasFullAccess)
        return (seen, fullAccess)
    }

    public static func appendDiagnostic(_ event: VoiceDiagnosticEvent) {
        guard let defaults = VoicePrototypeConfiguration.appGroupDefaults() else { return }
        defaults.set(event.line, forKey: VoiceSharedKeys.lastDiagnosticLine)
    }

    public static func lastDiagnosticLine() -> String? {
        VoicePrototypeConfiguration.appGroupDefaults()?
            .string(forKey: VoiceSharedKeys.lastDiagnosticLine)
    }
}
