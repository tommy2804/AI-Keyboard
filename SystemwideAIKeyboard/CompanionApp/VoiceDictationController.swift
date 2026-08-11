@preconcurrency import ActivityKit
import AVFoundation
import Foundation
import KeyboardCore
import UIKit
import WidgetKit

/// Owns Live Activity + microphone capture for Gate 1/2.
@MainActor
final class VoiceDictationController: VoiceDictationControlling {
    static let shared = VoiceDictationController()

    private let coordinator = VoiceDictationSessionCoordinator()
    private let counter = MicrophoneFrameCounter()
    private var activityID: String?
    private var maxDurationTask: Task<Void, Never>?
    private var activityWatchTask: Task<Void, Never>?
    private var lastPublishedPresentation: VoiceDictationPresentation = .inactive
    private var didLogCaptureActive = false
    private var lastWatchdogLogAt: Date = .distantPast

    var snapshot: VoiceDictationSnapshot { coordinator.snapshot }

    private init() {
        coordinator.onChange = { [weak self] snapshot in
            guard let self else { return }
            VoiceDictationSharedStore.publish(snapshot)

            // Live Activity updates ONLY on presentation/phase changes.
            // Frame-count spam is a known way to get ActivityKit to drop the
            // activity — and AudioRecordingIntent dies with it.
            guard snapshot.presentation != self.lastPublishedPresentation else { return }
            self.lastPublishedPresentation = snapshot.presentation

            Task { @MainActor in
                await self.refreshLiveActivity(with: snapshot)
                ControlCenter.shared.reloadControls(
                    ofKind: VoicePrototypeConfiguration.dictationControlKind
                )
            }
        }

        counter.onFrames = { [weak self] count in
            guard let self else { return }

            if self.coordinator.snapshot.phase == .starting
                || (self.coordinator.snapshot.phase == .recording
                    && !self.coordinator.snapshot.isCaptureActive)
            {
                self.coordinator.markCaptureActive()
                if !self.didLogCaptureActive {
                    self.didLogCaptureActive = true
                    self.log("capture_active", detail: "first_frames=\(count)")
                }
            }

            // Keep frame count in shared diagnostics without ActivityKit churn.
            if count == 1 || count % 16_000 == 0 {
                self.coordinator.noteFrames(count)
            }
        }

        counter.onFailure = { [weak self] reason in
            self?.log("fail_closed", detail: "reason=\(reason.rawValue)")
            self?.failClosed(reason)
        }

        counter.onEvent = { [weak self] detail in
            guard let self else { return }
            // Throttle noisy watchdog lines.
            if detail.hasPrefix("watchdog ok") {
                guard Date().timeIntervalSince(self.lastWatchdogLogAt) >= 5 else { return }
                self.lastWatchdogLogAt = Date()
            }
            self.log("audio_event", detail: detail)
        }

        VoiceDictationRuntime.shared = self
    }

    func toggleFromSystemControl() async {
        let decision = coordinator.handleToggleRequest()
        log("toggle", detail: "decision=\(decision)")
        switch decision {
        case .start:
            await startSession()
        case .stop:
            await stopSession(failure: nil)
        case .ignored:
            break
        }
    }

    /// Absolute set from the Control Center toggle. Idempotent: the system may
    /// re-send the state the session is already in.
    func setFromSystemControl(active: Bool) async {
        let isActive = coordinator.snapshot.isActive
        log("set", detail: "requested=\(active) current=\(isActive)")
        guard active != isActive else { return }
        if active {
            await startSession()
        } else {
            await stopSession(failure: nil)
        }
    }

    func stopFromSystemControl() async {
        guard coordinator.snapshot.isActive else { return }
        await stopSession(failure: nil)
    }

    private func startSession() async {
        didLogCaptureActive = false
        lastPublishedPresentation = .inactive
        log("start_requested", detail: "trigger=system_control")

        let readiness = VoicePrototypeReadinessProbe.current(
            liveActivitiesAllowed: ActivityAuthorizationInfo().areActivitiesEnabled
        )
        guard readiness.microphonePermission == .granted else {
            coordinator.fail(.microphonePermissionDenied)
            log("start_failed", detail: "reason=microphonePermissionDenied")
            persistLastFailure(.microphonePermissionDenied)
            return
        }
        guard readiness.liveActivitiesAllowed else {
            coordinator.fail(.liveActivityUnavailable)
            log("start_failed", detail: "reason=liveActivityUnavailable")
            persistLastFailure(.liveActivityUnavailable)
            return
        }

        // Microphone first, Live Activity second. Requesting the activity before
        // capture is confirmed makes a failed start flash a "Starting" activity
        // that is immediately torn down — the exact misleading state Gate 1/2
        // forbids. If the engine cannot start we never show anything.
        do {
            try counter.start()
        } catch {
            counter.stop()
            coordinator.fail(.audioSessionFailed)
            log("start_failed", detail: "reason=audioSessionFailed \(Self.detail(for: error))")
            persistLastFailure(.audioSessionFailed)
            return
        }

        do {
            try await startLiveActivity(for: coordinator.snapshot)
        } catch {
            // Mic is live but the system refused the Live Activity; without it a
            // background AudioRecordingIntent loses its assertion, so fail closed.
            counter.stop()
            coordinator.fail(.liveActivityUnavailable)
            log("start_failed", detail: "reason=liveActivityUnavailable \(Self.detail(for: error))")
            persistLastFailure(.liveActivityUnavailable)
            return
        }

        scheduleMaximumDurationWatch()
        watchLiveActivityStillPresent()
        log("capture_armed", detail: "engine=started live_activity=started waiting_for_frames=true")
    }

    private func stopSession(failure: VoiceDictationFailureReason?) async {
        maxDurationTask?.cancel()
        maxDurationTask = nil
        activityWatchTask?.cancel()
        activityWatchTask = nil

        let framesBeforeStop = coordinator.snapshot.frameCount

        if let failure {
            coordinator.beginFinalizing(reason: failure)
        } else if coordinator.snapshot.phase == .recording || coordinator.snapshot.phase == .starting {
            coordinator.beginFinalizing(reason: nil)
        }

        counter.stop()

        if let failure {
            coordinator.fail(failure)
            log("session_failed", detail: "reason=\(failure.rawValue) frames=\(framesBeforeStop)")
            persistLastFailure(failure)
        } else {
            coordinator.completeSuccessfully()
            log("session_completed", detail: "frames=\(framesBeforeStop)")
            UserDefaults.standard.set("completed frames=\(framesBeforeStop)", forKey: "voice.lastOutcome")
        }

        await endLiveActivity()
        coordinator.resetToIdle()
        lastPublishedPresentation = .inactive
        VoiceDictationSharedStore.publish(coordinator.snapshot)
        ControlCenter.shared.reloadControls(
            ofKind: VoicePrototypeConfiguration.dictationControlKind
        )
    }

    private func failClosed(_ reason: VoiceDictationFailureReason) {
        Task { await stopSession(failure: reason) }
    }

    private func persistLastFailure(_ reason: VoiceDictationFailureReason) {
        UserDefaults.standard.set(reason.rawValue, forKey: "voice.lastFailureReason")
        UserDefaults.standard.set("failed:\(reason.rawValue)", forKey: "voice.lastOutcome")
    }

    private func scheduleMaximumDurationWatch() {
        maxDurationTask?.cancel()
        let limit = VoicePrototypeConfiguration.maximumSessionDuration
        maxDurationTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(limit * 1_000_000_000))
            guard !Task.isCancelled else { return }
            guard let self else { return }
            self.log("max_duration_reached", detail: "finalizing=true")
            await self.stopSession(failure: nil)
        }
    }

    private func watchLiveActivityStillPresent() {
        activityWatchTask?.cancel()
        let expectedID = activityID
        activityWatchTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard self.coordinator.snapshot.isActive else { return }
                let stillThere = Activity<VoiceDictationAttributes>.activities.contains {
                    $0.id == expectedID
                }
                if !stillThere {
                    self.log("live_activity_missing", detail: "expected=\(expectedID ?? "-")")
                    // System dropped the Live Activity → AudioRecordingIntent recording ends.
                    await self.stopSession(failure: .unknown)
                    return
                }
            }
        }
    }

    private func startLiveActivity(for snapshot: VoiceDictationSnapshot) async throws {
        await endLiveActivity()

        let attributes = VoiceDictationAttributes(sessionID: snapshot.sessionID)
        let state = VoiceDictationAttributes.ContentState(
            presentation: .starting,
            frameCount: 0,
            failureReason: nil,
            revision: snapshot.revision
        )
        let activity = try Activity.request(
            attributes: attributes,
            content: .init(state: state, staleDate: nil),
            pushType: nil
        )
        activityID = activity.id
        lastPublishedPresentation = .starting
        log("live_activity_started", detail: "id=\(activity.id)")
    }

    private func refreshLiveActivity(with snapshot: VoiceDictationSnapshot) async {
        let content = ActivityContent(
            state: VoiceDictationAttributes.ContentState(
                presentation: snapshot.presentation,
                frameCount: snapshot.frameCount,
                failureReason: snapshot.failureReason,
                revision: snapshot.revision
            ),
            staleDate: nil
        )
        await updateActivities(with: content, end: false)
    }

    private func endLiveActivity() async {
        let content = ActivityContent(
            state: VoiceDictationAttributes.ContentState(
                presentation: coordinator.snapshot.presentation == .failed ? .failed : .completed,
                frameCount: coordinator.snapshot.frameCount,
                failureReason: coordinator.snapshot.failureReason,
                revision: coordinator.snapshot.revision
            ),
            staleDate: nil
        )
        await updateActivities(with: content, end: true)
        activityID = nil
    }

    private func updateActivities(
        with content: ActivityContent<VoiceDictationAttributes.ContentState>,
        end: Bool
    ) async {
        let targetID = activityID
        let ids = Activity<VoiceDictationAttributes>.activities.map(\.id)
        for id in ids where targetID == nil || id == targetID {
            guard let activity = Activity<VoiceDictationAttributes>.activities.first(where: { $0.id == id }) else {
                continue
            }
            if end {
                await activity.end(content, dismissalPolicy: .immediate)
            } else {
                await activity.update(content)
            }
        }
    }

    /// Keeps the OSStatus in diagnostics. `localizedDescription` alone collapses
    /// "no background recording assertion" and "route unavailable" into the same
    /// unhelpful string.
    private static func detail(for error: Error) -> String {
        if case let MicrophoneFrameCounter.CounterError.sessionActivationFailed(code, message) = error {
            return "stage=session_activate code=\(code) message=\(message)"
        }
        let nsError = error as NSError
        return "stage=\(String(describing: error)) domain=\(nsError.domain) code=\(nsError.code)"
    }

    private func log(_ kind: String, detail: String) {
        let event = VoiceDiagnosticEvent(
            kind: kind,
            sessionID: coordinator.snapshot.sessionID,
            phase: coordinator.snapshot.phase,
            frameCount: coordinator.snapshot.frameCount,
            detail: detail
        )
        VoiceDictationSharedStore.appendDiagnostic(event)
        UserDefaults.standard.set(event.line, forKey: "voice.diagnostics.lastLine.fallback")
        #if DEBUG
        print(event.line)
        #endif
    }
}
