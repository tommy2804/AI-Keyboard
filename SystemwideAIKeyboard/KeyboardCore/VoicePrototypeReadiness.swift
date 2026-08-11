import Foundation

#if canImport(AVFoundation)
import AVFoundation
#endif

/// Foreground readiness checklist before Gate 1/2 background testing.
public struct VoicePrototypeReadiness: Sendable, Equatable {
    public var microphonePermission: PermissionState
    public var appGroupAvailable: Bool
    public var identifiersProvisioned: Bool
    public var keyboardSeenRecently: Bool
    public var keyboardFullAccess: Bool?
    public var liveActivitiesAllowed: Bool
    public var systemControlGuidanceVisible: Bool

    public enum PermissionState: String, Sendable, Equatable {
        case undetermined
        case denied
        case granted
        case unavailable
    }

    public var isReadyForBackgroundProof: Bool {
        microphonePermission == .granted
            && appGroupAvailable
            && identifiersProvisioned
            && liveActivitiesAllowed
    }

    public var blockingReasons: [String] {
        var reasons: [String] = []
        if microphonePermission != .granted {
            reasons.append("Microphone permission is not granted in the Companion App.")
        }
        if !appGroupAvailable {
            reasons.append("App Group container is unavailable.")
        }
        if !identifiersProvisioned {
            reasons.append("Bundle/App Group identifiers are still placeholder identifiers.")
        }
        if !liveActivitiesAllowed {
            reasons.append("Live Activities are disabled for this app or system-wide.")
        }
        if keyboardFullAccess != true {
            reasons.append("Keyboard Full Access has not been observed yet (open a Writing App with this keyboard).")
        }
        return reasons
    }
}

@MainActor
public enum VoicePrototypeReadinessProbe {
    public static func current(liveActivitiesAllowed: Bool) -> VoicePrototypeReadiness {
        let keyboard = VoiceDictationSharedStore.keyboardReadiness()
        let seenRecently: Bool = {
            guard let seenAt = keyboard.seenAt else { return false }
            return Date().timeIntervalSince(seenAt) < 24 * 60 * 60
        }()

        return VoicePrototypeReadiness(
            microphonePermission: microphonePermissionState(),
            appGroupAvailable: VoicePrototypeConfiguration.appGroupContainerURL() != nil,
            identifiersProvisioned: !VoicePrototypeConfiguration.usesPlaceholderIdentifiers,
            keyboardSeenRecently: seenRecently,
            keyboardFullAccess: keyboard.hasFullAccess,
            liveActivitiesAllowed: liveActivitiesAllowed,
            systemControlGuidanceVisible: true
        )
    }

    private static func microphonePermissionState() -> VoicePrototypeReadiness.PermissionState {
        #if canImport(AVFoundation)
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            return .granted
        case .denied:
            return .denied
        case .undetermined:
            return .undetermined
        @unknown default:
            return .unavailable
        }
        #else
        return .unavailable
        #endif
    }
}
