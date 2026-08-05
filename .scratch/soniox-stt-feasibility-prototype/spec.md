# System-Triggered Soniox Dictation Feasibility Prototype

**Status:** ready-for-agent

## Problem Statement

Users of the Systemwide AI Keyboard must be able to dictate a message in English or Hebrew without leaving the Writing App. A custom keyboard extension cannot access the microphone, Full Access does not grant microphone access, and a keyboard cannot legally cold-launch its Companion App. A microphone implementation placed directly inside the keyboard is therefore not a viable path on shipping iOS 18–26.

The open product question is whether public iOS recording APIs can provide nearly the same experience: the user starts dictation from the Action Button or Control Center while the Writing App remains foregrounded; the Companion App process records and transcribes with Soniox; and the visible keyboard inserts finalized text into the active field.

The project currently has no microphone capture, recording intent, Live Activity, Soniox client, temporary-key backend, transcript bridge, or voice-session UI. Its existing specification also excludes Soniox, Companion App dictation, custom backends, and persistence of writing content. This work is therefore a deliberately narrow feasibility prototype whose result determines whether those product decisions should be changed.

## Solution

Build a physical-device prototype for a finite, explicitly started Voice Dictation Session:

1. After one-time onboarding and microphone consent, the user opens an eligible Writing App and selects the Systemwide AI Keyboard.
2. The user starts dictation from an app Control Center control or a configured Action Button while the Writing App stays onscreen.
3. An `AudioRecordingIntent` starts a required Live Activity and gives the Companion App process legitimate recording runtime without foregrounding its UI.
4. The Companion App configures its audio session, captures microphone PCM with `AVAudioEngine`, converts it to the format expected by Soniox, obtains a short-lived single-use Soniox key from a minimal backend, and streams the audio to the Soniox real-time WebSocket.
5. The Companion App publishes only finalized Transcript Segments to a short-lived App Group mailbox. It never stores raw audio.
6. While visible, the keyboard observes the Voice Dictation Session, consumes each new finalized segment, validates that the original Writing App input session is still active, and inserts safe segments through its document proxy.
7. The user stops and finalizes from the same system control, the Live Activity, or an active-session control in the keyboard. All content-bearing shared state is then deleted.

The prototype is successful only if this complete journey works reliably on a physical iPhone without foregrounding the Companion App. It is not sufficient to prove microphone capture, Soniox transcription, or App Group transfer separately.

## User Stories

1. As a writer, I want to dictate while my Writing App remains visible, so that composing a message does not require an app round trip.
2. As a writer, I want one system-level action to start dictation, so that the workaround remains fast enough for frequent use.
3. As a writer with a supported iPhone, I want to assign dictation to the Action Button, so that recording can begin with one physical press.
4. As a writer, I want a Control Center control, so that the feature is available without requiring an Action Button.
5. As a writer, I want the start control to acknowledge my action quickly, so that I know recording has begun.
6. As a writer, I want the Writing App to remain foregrounded when recording starts, so that I do not lose context or cursor position.
7. As a writer, I want a clear Live Activity while recording, so that microphone use is never hidden.
8. As a writer, I want the keyboard to show an honest listening state, so that I know when speech is being captured.
9. As a writer, I want to stop and finalize from the same system control, so that the interaction is predictable.
10. As a writer, I want to stop and finalize from the keyboard once a Voice Dictation Session is active, so that repeated app or system navigation is unnecessary.
11. As a writer, I want recording to stop automatically at a safe maximum duration, so that an accidental session cannot run indefinitely.
12. As an English speaker, I want English speech transcribed accurately, so that I can compose messages naturally.
13. As a Hebrew speaker, I want Hebrew speech transcribed accurately, so that the voice feature supports both Keyboard Languages.
14. As a bilingual speaker, I want mixed English and Hebrew speech evaluated, so that the prototype measures the real target workflow.
15. As a writer, I want finalized words to appear in the active field promptly, so that dictation feels interactive.
16. As a writer, I want provisional recognition kept out of the Writing App, so that changing hypotheses do not corrupt my message.
17. As a writer, I want finalized segments inserted in their original order, so that my sentence remains coherent.
18. As a writer, I want every normal-session segment inserted once, so that text is neither duplicated nor silently repeated.
19. As a writer, I want spaces and punctuation handled correctly across segment boundaries, so that I do not have to repair every insertion.
20. As a writer, I want normal keyboard typing to remain available during and after dictation, so that voice does not replace the Functional Bilingual Keyboard.
21. As a writer, I want Improve and dictation to avoid conflicting with each other, so that two asynchronous writing operations cannot mutate the field simultaneously.
22. As a writer, I want insertion to stop when I move to another field, so that speech never enters the wrong recipient or document.
23. As a writer, I want insertion to stop when the keyboard disappears, so that pending text cannot unexpectedly appear later.
24. As a writer, I want uncertain recovery to require an explicit Insert action, so that lifecycle failures fail closed.
25. As a writer, I want a clear failure state when the recorder cannot start, so that I know the system action did not capture speech.
26. As a writer, I want a clear offline state, so that silence caused by network loss is not mistaken for recording.
27. As a writer, I want recording interrupted safely by calls, route changes, or microphone revocation, so that the feature does not become stuck.
28. As a writer, I want Apple Dictation to remain available as a fallback, so that failed custom STT does not remove the supported system option.
29. As a new user, I want onboarding to request microphone permission before background use, so that a system trigger never needs to present permission UI over another app.
30. As a new user, I want onboarding to explain how to add the Control Center control, so that setup is achievable.
31. As a new user with an Action Button, I want setup guidance for assigning the control, so that I can obtain the fastest interaction.
32. As a new user, I want onboarding to verify the App Group, Full Access, microphone, and control prerequisites, so that configuration failures are understandable.
33. As a privacy-conscious user, I want explicit disclosure that microphone audio and transcript data are sent to Soniox, so that I can give informed consent.
34. As a privacy-conscious user, I want recording indicated by iOS and by the product, so that capture is always conspicuous.
35. As a privacy-conscious user, I want raw microphone audio kept out of local files and App Group storage, so that the prototype minimizes sensitive data.
36. As a privacy-conscious user, I want finalized Transcript Segments deleted immediately after consumption, so that the App Group does not become writing history.
37. As a privacy-conscious user, I want abandoned Transcript Segments purged after a short time limit, so that crashes do not leave content behind.
38. As a privacy-conscious user, I want logs and telemetry to remain content-free, so that diagnostics cannot reconstruct dictated speech.
39. As the product operator, I want the permanent Soniox credential stored only on a backend, so that extracting the app cannot expose the account key.
40. As the product operator, I want each device to receive only a short-lived, single-use Soniox key, so that a leaked session credential has limited value.
41. As the product operator, I want the temporary-key endpoint protected from anonymous abuse, so that it cannot become an open transcription relay.
42. As the product operator, I want recording duration, latency, coarse failure category, and lifecycle outcomes measured without content, so that feasibility can be evaluated objectively.
43. As a developer, I want the voice-session rules testable without a real microphone or Soniox account, so that state transitions and unsafe insertion paths remain deterministic.
44. As a developer, I want the transcript bridge testable through the existing keyboard coordinator and fake document proxy, so that document mutation remains covered at the highest existing seam.
45. As a developer, I want audio conversion and Soniox framing tested independently with generated samples, so that protocol errors are distinguishable from iOS lifecycle failures.
46. As a developer, I want the complete flow tested on physical iPhones and representative Writing Apps, so that simulator success is not mistaken for platform feasibility.
47. As a developer, I want cold and warm Companion App states tested, so that the system trigger's actual launch behavior is known.
48. As a developer, I want forced termination, screen lock, interruption, and keyboard replacement tested, so that lifecycle limits are documented before product commitment.
49. As a product owner, I want explicit pass/fail gates, so that an attractive partial demo cannot be mistaken for a shippable architecture.
50. As a product owner, I want failed assumptions and their device/OS conditions recorded, so that the next product decision is evidence-based.

## Implementation Decisions

### Prototype boundary and decision

- Treat this work as a feasibility spike for iOS 18–26, not as a production release or a promise of App Store approval.
- Preserve the current UIKit keyboard extension, SwiftUI Companion App, Functional Bilingual Keyboard, Local Mode, Writing App terminology, and keyboard session coordinator.
- The decision being tested is whether a public system control can cold-start a finite Companion App recording session, keep it alive while another app remains foregrounded, and deliver text to the visible keyboard with acceptable latency and safety.
- Do not broaden the spike into general voice-command handling, audio history, account management, subscriptions, or a production backend.
- Record the tested iPhone model, OS build, app lifecycle state, trigger surface, Writing App, and outcome for every physical-device run.

### Primary behavioral seam

- Use one highest acceptance seam: a user starts a Voice Dictation Session from a system control while a Writing App and the Systemwide AI Keyboard remain visible, speaks a known phrase, and observes the finalized phrase inserted safely into the same input session without the Companion App appearing.
- Keep the existing keyboard session coordinator as the primary automated keyboard seam. Extend it with observable voice-session state and a minimal transcript-mailbox interface rather than putting insertion or validation rules in UIKit views.
- The iOS process boundary forces two supporting seams below the acceptance seam:
  - a recorder seam that accepts start, stop, audio and interruption events and exposes Voice Dictation Session state;
  - a transcript-mailbox seam that publishes, consumes, acknowledges and expires finalized segments.
- Keep Soniox behind a streaming-transcription client interface so tests can substitute a deterministic fake without changing recorder or keyboard behavior.
- UIKit and SwiftUI views render state and forward actions; they do not own microphone, mailbox, ordering, deduplication, expiry, or insertion rules.

### Voice Dictation Session states

- Model the Companion App recording lifecycle as Idle, Starting, Recording, Finalizing, Completed and Failed.
- Model the keyboard-facing states as Recorder Inactive, Starting, Listening, Finalizing, Transcript Available and Failed.
- Every state update carries an opaque session identifier and a monotonic revision so the keyboard can ignore stale snapshots from an earlier session.
- A new start while Recording toggles to Finalizing rather than creating a second concurrent session.
- Allow only one Voice Dictation Session and one Soniox WebSocket at a time.
- Set a finite prototype duration limit, initially five minutes, after which the session automatically finalizes and stops.
- Make state transitions idempotent because system controls and Live Activity actions may be delivered more than once.

### System trigger and Live Activity

- Add a WidgetKit controls surface backed by an `AudioRecordingIntent` for Control Center and compatible Action Button assignment.
- Use the same intent semantics for start and stop, with current shared session state determining the requested transition.
- Start the Live Activity as part of recording startup and keep it active for the entire audio capture period, as required by iOS recording intents.
- The Live Activity shows Starting, Listening, Finalizing and Failed states and provides an explicit stop/finalize action.
- The intent must not foreground the Companion App for a configured, permissioned user. Any foreground transition during the primary flow is a failed feasibility gate.
- The system trigger must fail clearly when onboarding is incomplete, microphone permission is unavailable, recording is already owned elsewhere, or the device/OS does not support the requested surface.
- Do not attempt to invoke the intent from the keyboard on shipping iOS 18–26. An idle keyboard voice control may explain the configured Action Button or Control Center gesture, but it must not imply that tapping it can cold-start recording.

### Companion App onboarding and capabilities

- Request microphone permission in the foreground during onboarding. The background trigger must never be responsible for the first permission prompt.
- Explain that voice audio and generated transcript data are sent to Soniox for the active Voice Dictation Session.
- Provide setup status for microphone permission, keyboard enablement, Full Access, App Group availability, and system-control configuration.
- Add the microphone usage description, background audio capability, App Group capability and Live Activity support required by the prototype.
- Replace placeholder App Group and bundle identifiers with provisionable identifiers before physical-device testing.
- Do not request Apple's Speech Recognition permission because transcription is performed by Soniox rather than `SFSpeechRecognizer`.
- Keep Apple Dictation unsuppressed as a fallback; do not set the keyboard's dictation-key flag to hide the system affordance.

### Audio capture

- The Companion App process exclusively owns `AVAudioSession`, `AVAudioEngine`, audio conversion and the Soniox connection. The keyboard never opens an audio input route.
- Configure an explicit recording-appropriate audio session and activate it only for an authorized Voice Dictation Session.
- Install an `AVAudioEngine` input tap and convert the device's native stream to mono signed 16-bit little-endian PCM at a Soniox-supported sample rate, initially 16 kHz.
- Stream bounded audio frames directly from memory; never write raw audio to disk or the App Group.
- Keep real-time audio work off the main actor and prevent networking or file operations from blocking the audio callback.
- Finalize by sending Soniox's end-of-audio signal, waiting for remaining final tokens within a bounded timeout, closing the WebSocket, stopping the engine, deactivating the audio session and ending the Live Activity.
- Handle route changes, interruptions, media-services reset, engine failure, permission loss and app termination by stopping capture and publishing a coarse failure state.
- Do not keep a silent or indefinitely armed audio session alive between explicit user-started sessions.

### Temporary-key backend

- Add one minimal backend operation whose only purpose is minting a Soniox `transcribe_websocket` temporary API key.
- Keep the permanent Soniox API key exclusively in backend secret storage.
- Scope each returned key to real-time WebSocket transcription, make it single-use, and cap both credential lifetime and permitted session duration.
- Return only an opaque product session identifier, the temporary Soniox key and its expiry metadata.
- Do not send microphone audio, Transcript Segments or Writing App content through the key-minting backend.
- Protect the operation with device/app attestation suitable for the prototype; it must not be an anonymous public key dispenser.
- Exclude credentials and authorization headers from logs, analytics, crash reports and App Group state.
- A developer-only local shortcut may be used to isolate iOS recording feasibility, but it must be clearly build-gated and cannot be part of any distributed build.

### Soniox real-time client

- Use Apple's native WebSocket client to connect directly from the Companion App to the Soniox real-time endpoint; do not add a cross-platform Soniox SDK solely for this prototype.
- Send one configuration message before binary audio, with the selected PCM format and English/Hebrew language guidance supported by the current Soniox real-time model.
- Keep the exact Soniox model and protocol options centralized so provider changes do not affect UI or mailbox code.
- Parse Soniox tokens incrementally, but publish only finalized text to the transcript mailbox.
- Assemble final tokens into ordered Transcript Segments with stable segment identifiers and normalized boundary whitespace.
- Never mutate or retract a Transcript Segment after publication.
- Treat malformed responses, authentication failure, rate limits, socket closure and finalization timeout as explicit coarse failures.
- Do not replay uncertain audio automatically after reconnect because duplicate recognition could produce duplicate text. End the prototype session and let the user retry.

### App Group transcript mailbox

- Use the shared App Group as a small atomic mailbox between the Companion App and keyboard extension, not as an audio transport or transcript history database.
- Require Full Access for the prototype because the keyboard must publish its heartbeat and acknowledgements as well as read Transcript Segments.
- Publish session state separately from content-bearing Transcript Segments so status updates do not repeatedly rewrite transcript text.
- Each Transcript Segment contains a schema version, session identifier, monotonic sequence, opaque segment identifier, finalized text, creation time and expiry time.
- The keyboard publishes a short-lived visibility heartbeat containing an opaque keyboard-session generation and, where available, an opaque Writing App document identifier. It contains no user text.
- Use atomic replacement and coordinated access so the keyboard never observes a partially written record.
- The keyboard polls only while its view is visible, with a bounded foreground cadence suitable for sub-second handoff. App Group writes are not treated as a wake mechanism.
- Acknowledge consumed sequence numbers using content-free state. The Companion App removes acknowledged segments immediately.
- Purge every unacknowledged content-bearing segment after a short prototype time-to-live, initially 60 seconds, and purge all remaining session content when finalization or failure completes.
- No raw audio, provisional transcript, permanent credential, individual keystroke, Draft Excerpt or Writing Suggestion may enter the mailbox.

### Keyboard voice UX and safe insertion

- Extend the existing single top-row experience rather than stacking a second permanent panel on the keyboard.
- When no recorder is active, preserve normal Typing behavior and expose concise guidance for the configured system trigger when the user asks for voice.
- While Starting, Listening or Finalizing, let the voice state temporarily own the top row, keep ordinary typing available, and suspend new Improvement Requests until the voice session ends.
- Show Listening only after the Companion App confirms that audio capture is active; never infer it from the user's button press alone.
- Once a Voice Dictation Session is active, permit a keyboard stop/finalize action by writing an idempotent command to the App Group. This command cannot start a cold recorder.
- Latch the current keyboard-session generation and Writing App document identifier when the keyboard first observes the new voice session.
- Insert a finalized segment only while the keyboard remains visible, the same voice session remains active, and the Writing App input identity still matches the latched identity.
- Perform document insertion through the existing document-proxy abstraction on the main actor.
- Track monotonic segment sequence so a repeated mailbox observation cannot insert the same segment twice during normal execution.
- Prefer fail-closed, at-most-once recovery across extension termination: atomically claim a segment before insertion. If the process dies between claim and insertion, do not auto-insert the uncertain segment after restart; surface an explicit recovery action if the text remains within its short time-to-live.
- Do not claim transactional exactly-once delivery across an extension crash because App Group state and a third-party Writing App text field cannot participate in one transaction. Normal uninterrupted delivery must be exactly once; uncertain lifecycle recovery must avoid duplicates even if that can lose an unconfirmed segment.
- If the keyboard disappears, the document identifier changes, a secure field replaces the keyboard, or validation is inconclusive, stop automatic insertion and require an explicit user action before any remaining text is inserted.
- Normalize spacing at the boundary between consecutive segments without deleting or rewriting pre-existing Writing App content.
- After successful insertion, update the coordinator's expected document state and immediately acknowledge the consumed segment.
- Clear all voice UI and return the top row to Typing after completion, cancellation or terminal failure.

### Privacy, retention and telemetry

- Treat dictated audio and Transcript Segments as sensitive writing content.
- Obtain explicit consent before the first Soniox session and provide a clear way to withdraw that consent in the Companion App.
- Keep iOS's microphone indicator, the Live Activity and the keyboard state aligned so recording is never hidden.
- Store no raw audio and retain no transcript history.
- The App Group mailbox is a deliberate, prototype-only exception to the existing no-writing-content-persistence ADR. Minimize it to finalized segments, delete on acknowledgement, enforce the 60-second hard expiry, and scan for residue after every test.
- A production decision must either formalize this narrow bounded exception in a new ADR or replace the mailbox content path with a non-persisting authenticated transport before distribution.
- Limit diagnostics to Content-Free Telemetry: timestamps, durations, byte counts, segment counts, state transitions, coarse errors, OS/device class, trigger type and latency measurements.
- Never log audio samples, recognized text, hashes of recognized text, Soniox tokens, document context, individual keystrokes, credentials or identifiers that can reconstruct writing behavior.

### Feasibility gates

- Gate 1 — system execution: after foreground onboarding and permission, Control Center can cold-run the recording intent without foregrounding the Companion App.
- Gate 2 — recording runtime: the intent starts the required Live Activity and `AVAudioEngine` capture remains active while representative Writing Apps stay foregrounded.
- Gate 3 — real-time STT: captured PCM reaches Soniox and produces correct final English and Hebrew text without storing raw audio.
- Gate 4 — handoff: finalized segments reach a visible keyboard through the App Group within 500 milliseconds of publication under normal conditions.
- Gate 5 — safe insertion: normal uninterrupted segments insert once and in order through the document proxy; stale sessions and changed fields never receive automatic text.
- Gate 6 — lifecycle honesty: interruption, lock, permission loss, keyboard dismissal, socket failure and process termination stop or fail closed with understandable state.
- Gate 7 — no-switch UX: the Writing App never loses foreground focus during start, listening, finalization or insertion in the primary flow.
- Gate 8 — privacy: no raw audio is persisted, content-bearing mailbox records expire as specified, and telemetry remains content-free.
- Gate 9 — product viability: Action Button and Control Center setup and repeated use are understandable enough that a tester can dictate without coaching after onboarding.
- If Gate 1 or Gate 2 fails on supported physical devices, stop expanding the architecture. Document the failure and return the product decision to Apple Dictation, a finite pre-armed Companion App session, or a future-OS experiment.

## Testing Decisions

### Testing philosophy and highest seam

- A good test asserts externally observable behavior: system-trigger result, recorder state, Live Activity state, Soniox protocol output, mailbox records, keyboard UI state and document-proxy commands.
- Do not test private view hierarchy, constraint identities, `AVAudioEngine` internals, polling helper calls or implementation-only storage details.
- The highest automated seam drives a fake system start into the real Voice Dictation Session coordinator, supplies deterministic PCM, returns deterministic Soniox final tokens, lets the real mailbox abstraction publish them, and observes the existing keyboard coordinator's document-proxy commands.
- The highest physical-device seam starts from the real Action Button or Control Center and ends with visible text in a real Writing App. This is the authoritative feasibility result.
- Use lower-level tests only where process boundaries or external frameworks make the highest seam nondeterministic.

### Voice-session state tests

- Cover Idle → Starting → Recording → Finalizing → Completed.
- Cover failure from every nonterminal state and verify cleanup is idempotent.
- Verify a repeated start while Recording requests finalization rather than opening another session.
- Verify only one recorder and Soniox connection can exist.
- Verify the five-minute maximum duration automatically finalizes.
- Verify late callbacks from an older session identifier cannot change the current session.
- Verify stop/finalize actions are safe when delivered multiple times.

### Audio and Soniox contract tests

- Feed generated audio in representative device formats and verify conversion to the configured mono PCM format without file output.
- Verify the Soniox configuration message precedes binary audio frames.
- Verify audio callbacks enqueue bounded frames without blocking on networking.
- Verify final tokens become ordered immutable Transcript Segments.
- Verify provisional tokens never enter the App Group mailbox or document proxy.
- Verify the end-of-audio signal is sent and remaining final tokens are accepted within the finalization timeout.
- Verify authentication failure, malformed responses, rate limit, disconnect and timeout produce the correct coarse failure and cleanup.
- Run a narrow live Soniox test with known English, Hebrew and mixed-language recordings without asserting exact punctuation beyond an agreed fixture tolerance.

### Backend tests

- Verify the permanent Soniox key never appears in a client response, app bundle fixture, log or App Group record.
- Verify a valid attested request receives a scoped, single-use, short-lived key.
- Verify missing or invalid attestation is rejected.
- Verify a temporary key cannot be reused and cannot exceed the configured session duration.
- Verify the backend receives no audio or transcript payload.
- Verify credentials and authorization headers are redacted from all observability output.

### Mailbox tests

- Verify atomic publication never exposes a partial segment.
- Verify session identifiers and monotonic sequences preserve ordering.
- Verify repeated polling returns no already-consumed segment.
- Verify acknowledgements delete content-bearing segments promptly.
- Verify unacknowledged segments are purged at the 60-second expiry.
- Verify a completed, cancelled or failed session leaves no transcript content behind.
- Verify an old session snapshot cannot be interpreted as the current recorder.
- Verify polling starts only while the keyboard is visible and stops on disappearance.
- Verify the mailbox remains bounded under repeated segments and sessions.

### Keyboard coordinator tests

- Reuse the existing fake document proxy and coordinator-style tests as prior art.
- Verify Recorder Inactive, Starting, Listening, Finalizing, Transcript Available and Failed render as observable coordinator state.
- Verify a normal finalized segment produces exactly one insertion command.
- Verify two final segments insert once each and in sequence.
- Verify repeated observation of a segment produces no duplicate insertion.
- Verify boundary whitespace is correct when the field is empty, ends in whitespace, or already contains punctuation.
- Verify changing the document identifier prevents automatic insertion.
- Verify keyboard disappearance invalidates the insertion session.
- Verify a segment from an old voice session is ignored.
- Verify a crash-recovery fixture never auto-inserts a segment whose prior claim is uncertain.
- Verify an active-session keyboard stop writes one idempotent finalize command.
- Verify an idle keyboard control never claims that it started the microphone.
- Verify Improvement Requests cannot begin during active recording or finalization and become available afterward.
- Verify ordinary Functional Bilingual Keyboard typing remains available throughout the supported voice states.

### Privacy and cleanup tests

- Inspect the app sandbox and App Group container after success, cancellation, timeout, interruption, socket failure and forced termination.
- Assert that no raw audio file is ever created.
- Assert that finalized transcript records disappear after acknowledgement or expiry.
- Capture telemetry events and assert that only the allowed Content-Free Telemetry fields exist.
- Add regression scans preventing recognized text, Soniox tokens, credentials, document context and keystrokes from entering logs or crash metadata.
- Verify withdrawing Soniox consent blocks new sessions without affecting ordinary keyboard typing or Apple Dictation.

### Physical-device feasibility matrix

- Test at least one iPhone on iOS 18 and one current-generation iPhone on the current shipping iOS release.
- Test a cold Companion App process, warm background process, recently terminated process and device restart after onboarding.
- Test Control Center on every supported device and Action Button where hardware supports it.
- Test Notes, Messages, Mail, Safari text fields and at least one third-party messaging app.
- Test English, Hebrew, mixed language, short utterances, multi-sentence speech and five-minute automatic finalization.
- Test screen lock, incoming call, Siri interruption, Bluetooth route change, AirPods connection change, network loss, Soniox failure, microphone revocation, keyboard dismissal, input-field change and an app that disables third-party keyboards.
- Record start latency, time to first audio frame, Soniox finalization latency, App Group handoff latency, insertion latency, duplicate count, missing-segment count and foreground-app transitions.
- Consider the prototype failed if it requires opening the Companion App during normal per-message use, silently records, inserts into a changed field, duplicates recovered text, or relies on undocumented/private APIs.

## Out of Scope

- Direct microphone access from the keyboard extension.
- Cold-starting recording by tapping a keyboard button on shipping iOS 18–26.
- Future iOS 27 execution-target APIs or a future keyboard-intent experiment.
- Replacing, intercepting or programmatically triggering Apple Dictation.
- A public App Store release or final App Review approval.
- A production-scale backend, user accounts, subscriptions, billing or cross-device sync.
- Transcript history, audio recordings, playback, export or cloud storage.
- Indefinite background listening or a permanently pre-armed microphone session.
- Inserting provisional Soniox hypotheses into the Writing App.
- Editing, deleting or rewriting existing Writing App content using STT.
- Voice commands for punctuation, selection, navigation, formatting or sending a message.
- Offline STT, local Whisper, Apple's Speech framework or providers other than Soniox.
- PushToTalk, ReplayKit, CallKit, VoIP, silent-audio keepalive, private URL schemes or responder-chain workarounds.
- Secure text fields, phone-pad fields and Writing Apps that prohibit third-party keyboards.
- Guaranteeing transactional exactly-once insertion across extension termination.
- Redesigning the existing keyboard, spelling or Improvement Request workflows beyond the minimal voice-session state integration.

## Further Notes

- The existing platform conclusion remains unchanged: Full Access enables networking and App Group writes but does not grant microphone access to the keyboard.
- The prototype intentionally changes four assumptions from the current Private Beta specification: Soniox is in scope, the Companion App owns dictation, a minimal custom backend is required, and finalized transcript content briefly enters App Group storage.
- The App Group transcript mailbox conflicts with the existing “Never Persist Writing Content” ADR. The bounded prototype exception is explicit, but production work must resolve the conflict rather than silently weakening the ADR.
- The current shared App Group and bundle identifiers are placeholders and cannot prove physical-device behavior until they are replaced with provisioned identifiers.
- The Companion App currently provides onboarding only; microphone permission, controls, Live Activity, recording and Soniox behavior are all net-new.
- The keyboard already requests Full Access and has a coordinator/document-proxy test seam suitable for safe transcript insertion.
- The keyboard already reports English and Hebrew primary-language identifiers and should continue leaving Apple's system Dictation affordance available as a fallback.
- The primary research evidence and rejected-workaround analysis are captured in the repository's iOS keyboard STT research note. Implementation agents should re-verify beta or current-OS API signatures against the installed SDK before coding.
- Passing this prototype proves technical feasibility, not App Store acceptance. Review notes for any later distribution must explain the recording intent, background audio mode, Live Activity, App Group handoff, Soniox data flow, consent and deletion behavior.
