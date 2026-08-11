import AVFoundation
import Foundation
import KeyboardCore

/// In-memory microphone frame counter for Gate 1/2.
///
/// Captures PCM only long enough to count frames. No samples are written to
/// disk, App Group storage, or a network client.
final class MicrophoneFrameCounter: @unchecked Sendable {
    enum CounterError: Error {
        case engineStartFailed
        case tapInstallFailed
        /// Carries the underlying OSStatus so a background-assertion denial
        /// (`!pri` / cannot-start-recording) is distinguishable from a route failure.
        case sessionActivationFailed(code: Int, message: String)
    }

    private let engine = AVAudioEngine()
    private let session = AVAudioSession.sharedInstance()
    private let lock = NSLock()
    private var isRunning = false
    private var _frameCount = 0
    private var watchdogTask: Task<Void, Never>?

    var frameCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return _frameCount
    }

    var onFrames: (@MainActor (Int) -> Void)?
    var onFailure: (@MainActor (VoiceDictationFailureReason) -> Void)?
    var onEvent: (@MainActor (String) -> Void)?

    @MainActor
    func start() throws {
        lock.lock()
        let alreadyRunning = isRunning
        lock.unlock()
        guard !alreadyRunning else { return }

        lock.lock()
        _frameCount = 0
        lock.unlock()

        // `.measurement` disables system AGC/ducking and is the configuration iOS
        // is least willing to activate for a non-foreground process. A Control
        // Center cold start must use `.default` or activation fails with
        // "cannot start recording" before a single frame arrives.
        try session.setCategory(.record, mode: .default, options: [.allowBluetooth])
        do {
            try session.setActive(true, options: [])
        } catch let error as NSError {
            throw CounterError.sessionActivationFailed(
                code: error.code,
                message: error.localizedDescription
            )
        }

        let input = engine.inputNode
        let format = input.inputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw CounterError.tapInstallFailed
        }

        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            let frames = Int(buffer.frameLength)
            guard frames > 0, let self else { return }

            if AVAudioApplication.shared.recordPermission != .granted {
                self.failClosed(.microphoneRevoked)
                return
            }

            self.lock.lock()
            guard self.isRunning else {
                self.lock.unlock()
                return
            }
            self._frameCount += frames
            let total = self._frameCount
            self.lock.unlock()

            Task { @MainActor in
                self.onFrames?(total)
            }
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw CounterError.engineStartFailed
        }

        lock.lock()
        isRunning = true
        lock.unlock()

        observeSessionEvents()
        startWatchdog()
    }

    @MainActor
    func stop() {
        watchdogTask?.cancel()
        watchdogTask = nil

        lock.lock()
        let running = isRunning || engine.isRunning
        isRunning = false
        lock.unlock()

        guard running else {
            deactivateSessionQuietly()
            return
        }

        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        deactivateSessionQuietly()
        NotificationCenter.default.removeObserver(self)
    }

    private func deactivateSessionQuietly() {
        try? session.setActive(false, options: [.notifyOthersOnDeactivation])
    }

    private func observeSessionEvents() {
        NotificationCenter.default.removeObserver(self)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleInterruption),
            name: AVAudioSession.interruptionNotification,
            object: session
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleRouteChange),
            name: AVAudioSession.routeChangeNotification,
            object: session
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleMediaServicesReset),
            name: AVAudioSession.mediaServicesWereResetNotification,
            object: session
        )
    }

    /// Gate 1/2: log interruptions/routes, but only fail-closed when capture is
    /// actually dead. Control Center dismissal often posts interruptions that
    /// must not tear down a still-running engine.
    @objc private func handleInterruption(_ notification: Notification) {
        guard
            let info = notification.userInfo,
            let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
            let type = AVAudioSession.InterruptionType(rawValue: typeValue)
        else {
            return
        }

        let reasonValue = info[AVAudioSessionInterruptionReasonKey] as? UInt
        Task { @MainActor in
            self.onEvent?(
                "interruption type=\(type.rawValue) reason=\(reasonValue.map(String.init) ?? "-") engine=\(self.engine.isRunning)"
            )
        }

        guard type == .began else { return }

        // Give the session a moment; only fail if the engine is gone.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 500_000_000)
            if self.isMarkedRunning && !self.engine.isRunning {
                self.failClosed(.interruption)
            }
        }
    }

    @objc private func handleRouteChange(_ notification: Notification) {
        guard
            let info = notification.userInfo,
            let reasonValue = info[AVAudioSessionRouteChangeReasonKey] as? UInt
        else {
            return
        }
        Task { @MainActor in
            self.onEvent?("route_change reason=\(reasonValue) engine=\(self.engine.isRunning)")
        }
        // Never fail-closed solely on route change for Gate 1/2.
    }

    @objc private func handleMediaServicesReset(_ notification: Notification) {
        failClosed(.mediaServicesReset)
    }

    private func startWatchdog() {
        watchdogTask?.cancel()
        watchdogTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard self.isMarkedRunning else { return }

                if !self.engine.isRunning {
                    self.failClosed(.engineFailed)
                    return
                }

                let frames = self.frameCount
                await MainActor.run {
                    self.onEvent?("watchdog ok frames=\(frames) engine=1")
                }
            }
        }
    }

    private var isMarkedRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return isRunning
    }

    private func failClosed(_ reason: VoiceDictationFailureReason) {
        Task { @MainActor in
            self.stop()
            self.onFailure?(reason)
        }
    }
}
