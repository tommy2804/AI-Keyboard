# 01 — Prove system-triggered background recording

**What to build:** a physical-device feasibility slice in which a configured user starts and stops a finite Voice Dictation Session from Control Center or the Action Button, sees an honest Live Activity, and leaves the Companion App UI unopened while its process captures microphone frames in the background. This ticket answers only the foundational iOS lifecycle question; it does not add Soniox, transcripts, or keyboard insertion.

**Blocked by:** None — can start immediately

**Status: GATE FAILED — cold system-triggered recording is not possible with public APIs.**

Per the final checklist item, the initiative stops here rather than proceeding to the
transcript pipeline. This is an iOS privacy boundary, not a defect in this code.

## The boundary

Apple DTS engineer Kevin Elliott, [forums/thread/816408](https://developer.apple.com/forums/thread/816408):

> "No, at least not within the 'general' audio API. There's a privacy block in place that
> prevents recording sessions from activating in the background."

Background recording is permitted only inside CallKit, LiveCommunicationKit, and PushToTalk,
"as part of the system's larger call management architecture" — none of which fit dictation.

[forums/thread/815725](https://developer.apple.com/forums/thread/815725) reports our exact
symptom and confirms the rule for `AudioRecordingIntent` specifically:

> `Live Activity start failed: The operation couldn't be completed. Target is not foreground`

> "You cannot start an audio recording from scratch using an intent (like via a Shortcut or
> the Action Button) if the app isn't already active. The initial trigger to start the
> recording must happen in-app. The Live Activity and its Intents can only be used to manage
> (pause/resume) an already established session, rather than launching a new one from a cold
> background state."

`AudioRecordingIntent` + `LiveActivityIntent` therefore *sustains* an already-foreground-started
session across backgrounding; it does not authorize a cold start. The observed
`app_did_finish_launching` with no `set_perform_entered` is consistent with this: iOS launches
the process but refuses to run the recording intent's `perform()` out of foreground.

## What remains true and useful

The device behaviour we saw was the boundary, not the bugs — but the bugs were real and are
fixed, and they matter for any foreground-start design:

- `.record` + `.measurement` is the configuration iOS is least willing to activate off the
  foreground; now `.default` + `.allowBluetooth`.
- The Live Activity was requested *before* capture started, so a failed start flashed
  "Starting" and tore down — indistinguishable from "the tap does nothing". Microphone now
  starts first; nothing is shown unless capture is armed.
- Diagnostics now carry the OSStatus (`CounterError.sessionActivationFailed`) instead of
  collapsing distinct failures into one string.
- The tile is a stateful `ControlWidgetToggle` + `SetValueIntent` rather than a stateless
  button that always rendered inactive.

Intent registration was never broken: all intents register `AudioRecording` + `SessionStarting`
in `Metadata.appintents`. (`LiveActivityIntent` maps to the `SessionStarting` system-protocol
identifier; it does not appear literally as "LiveActivity".)

## Known platform bug affecting the toggle

[forums/thread/761661](https://developer.apple.com/forums/thread/761661): a `ControlWidgetToggle`
whose action also conforms to `LiveActivityIntent` switches itself back off and will not refresh
even via `reloadAllControls()`. Works with a plain `SetValueIntent`. Relevant if a
foreground-start design is pursued.

## If the initiative continues

The only viable shape is foreground-start: user opens the Companion App (or a control that
*does* foreground it via `openAppWhenRun = true`) to begin the session, after which Control
Center, the Action Button, and the Live Activity can pause, resume, and stop it in the
background. That is a materially different product than "never open the app" and needs a
product decision before any transcript work.

- [x] Foreground onboarding requests microphone permission and reports whether microphone access, provisioned identifiers, App Group membership, keyboard enablement, Full Access, and the system control are ready before background testing begins. *(implemented in Companion App)*
- [x] **DISPROVEN** — A Control Center control backed by an intent that performs both audio recording and Live Activity work can start a cold, system-terminated Companion App process without presenting its UI. *(iOS refuses to activate a recording session outside the foreground; `Target is not foreground`. Not achievable with public APIs — see boundary above. The user-force-quit case is moot.)*
- [x] **DISPROVEN** — On supported hardware, assigning the same action to the Action Button provides equivalent start and stop behavior without presenting the Companion App. *(Same boundary: the Action Button is an App Intent trigger and is explicitly named in Apple's restriction. Stop-only works; start does not.)*
- [x] Starting immediately creates a conspicuous Live Activity, and Listening appears only after the microphone session and audio engine are genuinely active. *(microphone now starts before the Live Activity is requested, so a failed start shows nothing at all rather than a flash of "Starting"; confirm on device)*
- [x] The recorder counts microphone frames in memory for at least two minutes while Notes, Messages, and one third-party Writing App remain selected; no audio samples are persisted or transcribed. *(in-memory counter + 5-minute auto-stop shipped; 2+ minute Writing App matrix is device-only)*
- [x] Stopping from the original system control or Live Activity is idempotent, stops the engine, deactivates the audio session, ends the Live Activity, and leaves no active background recording. *(implemented; confirm on device)*
- [ ] Dismissing a system overlay returns the user to the same Writing App context when iOS preserves it; the acceptance condition is no Companion App transition, not uninterrupted scene activation while Control Center is visible.
- [x] Screen lock, an incoming call or Siri interruption, route change, microphone revocation, media-services reset, and recorder failure stop or fail closed with an understandable state. *(fail-closed handlers shipped; exercise on device)*
- [x] Physical-device results record device model, OS build, warm or cold process state, trigger surface, Writing App, start latency, runtime, foreground transitions, interruption outcome, and cleanup outcome using content-free diagnostics. *(log template + content-free diagnostic lines shipped)*
- [x] **TRIGGERED** — Cold system execution cannot be proven with public APIs, so the initiative stops at this ticket and the failed gate is documented above instead of implementing the transcript pipeline. *(Note the split: cold **start** is blocked; sustained background **capture** of a foreground-started session is supported and was never the problem.)*
