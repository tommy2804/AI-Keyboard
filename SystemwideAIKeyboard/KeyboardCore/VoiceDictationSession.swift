import Foundation

/// Companion-owned recording lifecycle for a Voice Dictation Session.
public enum VoiceDictationPhase: String, Codable, Sendable, Equatable {
    case idle
    case starting
    case recording
    case finalizing
    case completed
    case failed
}

/// Live Activity / keyboard-facing honesty labels for Gate 1/2.
public enum VoiceDictationPresentation: String, Codable, Sendable, Equatable {
    case inactive
    case starting
    case listening
    case finalizing
    case failed
    case completed
}

public enum VoiceDictationFailureReason: String, Codable, Sendable, Equatable {
    case microphonePermissionDenied
    case liveActivityUnavailable
    case audioSessionFailed
    case engineFailed
    case interruption
    case routeChange
    case mediaServicesReset
    case microphoneRevoked
    case screenLocked
    case maximumDurationReached
    case notReady
    case unknown
}

public struct VoiceDictationSnapshot: Codable, Sendable, Equatable {
    public var sessionID: String
    public var revision: Int
    public var phase: VoiceDictationPhase
    public var presentation: VoiceDictationPresentation
    public var isCaptureActive: Bool
    public var frameCount: Int
    public var startedAt: Date?
    public var failureReason: VoiceDictationFailureReason?

    public static let idle = VoiceDictationSnapshot(
        sessionID: "",
        revision: 0,
        phase: .idle,
        presentation: .inactive,
        isCaptureActive: false,
        frameCount: 0,
        startedAt: nil,
        failureReason: nil
    )

    public init(
        sessionID: String,
        revision: Int,
        phase: VoiceDictationPhase,
        presentation: VoiceDictationPresentation,
        isCaptureActive: Bool,
        frameCount: Int,
        startedAt: Date?,
        failureReason: VoiceDictationFailureReason?
    ) {
        self.sessionID = sessionID
        self.revision = revision
        self.phase = phase
        self.presentation = presentation
        self.isCaptureActive = isCaptureActive
        self.frameCount = frameCount
        self.startedAt = startedAt
        self.failureReason = failureReason
    }

    public var isActive: Bool {
        switch phase {
        case .starting, .recording, .finalizing:
            return true
        case .idle, .completed, .failed:
            return false
        }
    }
}

/// Content-free diagnostic line for physical-device Gate 1/2 runs.
public struct VoiceDiagnosticEvent: Sendable, Equatable {
    public let timestamp: Date
    public let kind: String
    public let sessionID: String
    public let phase: VoiceDictationPhase
    public let frameCount: Int
    public let detail: String

    public init(
        timestamp: Date = Date(),
        kind: String,
        sessionID: String,
        phase: VoiceDictationPhase,
        frameCount: Int,
        detail: String
    ) {
        self.timestamp = timestamp
        self.kind = kind
        self.sessionID = sessionID
        self.phase = phase
        self.frameCount = frameCount
        self.detail = detail
    }

    public var line: String {
        let formatter = ISO8601DateFormatter()
        return [
            formatter.string(from: timestamp),
            kind,
            "session=\(sessionID.isEmpty ? "-" : sessionID)",
            "phase=\(phase.rawValue)",
            "frames=\(frameCount)",
            detail
        ].joined(separator: " | ")
    }
}
