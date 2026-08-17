import Foundation

/// Shared identifiers and readiness helpers for the Gate 1/2 voice spike.
public enum VoicePrototypeConfiguration: Sendable {
    public static let appGroupIdentifier = "group.com.systemwide.aikeyboard"
    public static let companionBundleIdentifier = "com.systemwide.aikeyboard"
    public static let keyboardBundleIdentifier = "com.systemwide.aikeyboard.keyboard"
    public static let controlsBundleIdentifier = "com.systemwide.aikeyboard.DictationControls"
    public static let dictationControlKind = "com.systemwide.aikeyboard.dictation-control"

    /// Finite prototype session limit from the feasibility spec.
    public static let maximumSessionDuration: TimeInterval = 5 * 60

    /// Gate 1 proof requires sustained capture for at least this long.
    public static let minimumProofCaptureDuration: TimeInterval = 2 * 60

    public static var usesPlaceholderIdentifiers: Bool {
        companionBundleIdentifier.hasPrefix("com.example.")
            || appGroupIdentifier.hasPrefix("group.com.example.")
    }

    public static func appGroupContainerURL() -> URL? {
        FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroupIdentifier
        )
    }

    public static func appGroupDefaults() -> UserDefaults? {
        UserDefaults(suiteName: appGroupIdentifier)
    }
}

/// Content-free App Group keys used by Gate 1/2 only.
public enum VoiceSharedKeys: Sendable {
    public static let sessionPhase = "voice.session.phase"
    public static let sessionID = "voice.session.id"
    public static let sessionRevision = "voice.session.revision"
    public static let frameCount = "voice.session.frameCount"
    public static let startedAt = "voice.session.startedAt"
    public static let failureReason = "voice.session.failureReason"
    public static let isCaptureActive = "voice.session.isCaptureActive"
    public static let keyboardSeenAt = "voice.readiness.keyboardSeenAt"
    public static let keyboardHasFullAccess = "voice.readiness.keyboardHasFullAccess"
    public static let lastDiagnosticLine = "voice.diagnostics.lastLine"
}
