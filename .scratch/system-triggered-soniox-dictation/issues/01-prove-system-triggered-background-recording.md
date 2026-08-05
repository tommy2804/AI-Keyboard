# 01 — Prove system-triggered background recording

**What to build:** a physical-device feasibility slice in which a configured user starts and stops a finite Voice Dictation Session from Control Center or the Action Button, sees an honest Live Activity, and leaves the Companion App UI unopened while its process captures microphone frames in the background. This ticket answers only the foundational iOS lifecycle question; it does not add Soniox, transcripts, or keyboard insertion.

**Blocked by:** None — can start immediately

**Status:** ready-for-agent

- [ ] Foreground onboarding requests microphone permission and reports whether microphone access, provisioned identifiers, App Group membership, keyboard enablement, Full Access, and the system control are ready before background testing begins.
- [ ] A Control Center control backed by an intent that performs both audio recording and Live Activity work can start a cold, system-terminated Companion App process without presenting its UI; a user-force-quit process is recorded separately as an expected operating-system boundary.
- [ ] On supported hardware, assigning the same action to the Action Button provides equivalent start and stop behavior without presenting the Companion App.
- [ ] Starting immediately creates a conspicuous Live Activity, and Listening appears only after the microphone session and audio engine are genuinely active.
- [ ] The recorder counts microphone frames in memory for at least two minutes while Notes, Messages, and one third-party Writing App remain selected; no audio samples are persisted or transcribed.
- [ ] Stopping from the original system control or Live Activity is idempotent, stops the engine, deactivates the audio session, ends the Live Activity, and leaves no active background recording.
- [ ] Dismissing a system overlay returns the user to the same Writing App context when iOS preserves it; the acceptance condition is no Companion App transition, not uninterrupted scene activation while Control Center is visible.
- [ ] Screen lock, an incoming call or Siri interruption, route change, microphone revocation, media-services reset, and recorder failure stop or fail closed with an understandable state.
- [ ] Physical-device results record device model, OS build, warm or cold process state, trigger surface, Writing App, start latency, runtime, foreground transitions, interruption outcome, and cleanup outcome using content-free diagnostics.
- [ ] If cold system execution or sustained background microphone capture cannot be proven with public APIs, stop the initiative at this ticket and document the failed gate instead of implementing the transcript pipeline.
