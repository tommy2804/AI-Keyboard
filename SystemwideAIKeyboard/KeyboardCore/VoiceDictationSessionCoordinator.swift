import Foundation

/// Pure Voice Dictation Session state machine used by the Companion App runtime.
///
/// Listening / Recording is entered only after capture is confirmed active.
/// Repeated start while recording requests finalization. Stop is idempotent.
public final class VoiceDictationSessionCoordinator: @unchecked Sendable {
    public private(set) var snapshot: VoiceDictationSnapshot = .idle {
        didSet {
            onChange?(snapshot)
        }
    }

    public var onChange: ((VoiceDictationSnapshot) -> Void)?

    private let uuidProvider: () -> String
    private let now: () -> Date

    public init(
        uuidProvider: @escaping () -> String = { UUID().uuidString },
        now: @escaping () -> Date = Date.init
    ) {
        self.uuidProvider = uuidProvider
        self.now = now
    }

    /// Toggle semantics for the system control: start when idle, finalize when active.
    @discardableResult
    public func handleToggleRequest() -> VoiceToggleDecision {
        switch snapshot.phase {
        case .idle, .completed, .failed:
            beginStarting()
            return .start
        case .starting, .recording:
            beginFinalizing(reason: nil)
            return .stop
        case .finalizing:
            return .ignored
        }
    }

    public func markCaptureActive() {
        guard snapshot.phase == .starting || snapshot.phase == .recording else { return }
        mutate {
            $0.phase = .recording
            $0.presentation = .listening
            $0.isCaptureActive = true
            if $0.startedAt == nil {
                $0.startedAt = now()
            }
        }
    }

    public func noteFrames(_ count: Int) {
        guard snapshot.phase == .recording || snapshot.phase == .starting else { return }
        mutate {
            $0.frameCount = count
            if $0.phase == .recording {
                $0.presentation = .listening
                $0.isCaptureActive = true
            }
        }
    }

    public func beginFinalizing(reason: VoiceDictationFailureReason?) {
        switch snapshot.phase {
        case .idle, .completed, .failed, .finalizing:
            return
        case .starting, .recording:
            mutate {
                $0.phase = .finalizing
                $0.presentation = .finalizing
                $0.failureReason = reason
            }
        }
    }

    public func completeSuccessfully() {
        guard snapshot.phase == .finalizing || snapshot.phase == .recording || snapshot.phase == .starting else {
            return
        }
        mutate {
            $0.phase = .completed
            $0.presentation = .completed
            $0.isCaptureActive = false
        }
    }

    public func fail(_ reason: VoiceDictationFailureReason) {
        switch snapshot.phase {
        case .idle, .completed, .failed:
            // Still publish a failed snapshot when start cannot begin.
            if snapshot.phase == .idle {
                mutate {
                    $0.sessionID = uuidProvider()
                    $0.phase = .failed
                    $0.presentation = .failed
                    $0.isCaptureActive = false
                    $0.failureReason = reason
                }
            }
            return
        case .starting, .recording, .finalizing:
            mutate {
                $0.phase = .failed
                $0.presentation = .failed
                $0.isCaptureActive = false
                $0.failureReason = reason
            }
        }
    }

    public func resetToIdle() {
        snapshot = .idle
    }

    private func beginStarting() {
        mutate {
            $0 = VoiceDictationSnapshot(
                sessionID: uuidProvider(),
                revision: $0.revision + 1,
                phase: .starting,
                presentation: .starting,
                isCaptureActive: false,
                frameCount: 0,
                startedAt: now(),
                failureReason: nil
            )
        }
    }

    private func mutate(_ body: (inout VoiceDictationSnapshot) -> Void) {
        var next = snapshot
        body(&next)
        next.revision += 1
        snapshot = next
    }
}

public enum VoiceToggleDecision: Sendable, Equatable {
    case start
    case stop
    case ignored
}
