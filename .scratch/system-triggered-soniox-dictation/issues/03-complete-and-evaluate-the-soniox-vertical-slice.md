# 03 — Complete and evaluate the Soniox vertical slice

**What to build:** replace the deterministic transcript source with real in-memory microphone streaming to Soniox and use the proven mailbox path to insert finalized English and Hebrew speech into the active Writing App without presenting the Companion App. Add only the minimal protected temporary-key service and measurements necessary to make an evidence-backed go/no-go decision; production hardening remains separate.

**Blocked by:** 02 — Prove safe recorder-to-keyboard handoff

**Status:** ready-for-agent

- [ ] The Companion App converts microphone input away from the audio callback into bounded mono signed 16-bit little-endian PCM at the centralized Soniox-supported sample rate, without blocking the real-time thread or creating an audio file.
- [ ] A minimal protected backend keeps the permanent Soniox credential exclusively in secret storage and returns only an opaque product session identifier, expiry metadata, and a short-lived, single-use key scoped to real-time WebSocket transcription with a bounded session duration.
- [ ] The backend rejects unauthenticated or invalid prototype clients, receives no audio or transcript payload, and redacts credentials and authorization headers from observability output; any developer shortcut is build-gated out of distributed builds.
- [ ] The native streaming client sends a valid Soniox configuration before binary PCM, centralizes the model and English/Hebrew guidance, consumes incremental responses, and publishes only immutable finalized Transcript Segments into the proven mailbox.
- [ ] Stop and finalization send the documented end-of-audio operation, accept remaining final tokens within a bounded timeout, then close the WebSocket, stop capture, deactivate audio, and end the Live Activity exactly once.
- [ ] Authentication failure, rate limiting, malformed responses, connection loss, finalization timeout, audio interruption, and permission loss end the session safely without automatically replaying uncertain audio or creating duplicate text.
- [ ] Known English, Hebrew, and mixed-language utterances complete the full physical-device journey from system trigger to safe Writing App insertion; recognition quality is recorded without putting spoken or recognized content in telemetry.
- [ ] Normal-condition measurements include control-to-recording latency, time to first audio frame, provider provisional and final latency as numeric timing only, mailbox publication-to-consumption latency, insertion latency, duplicate count, missing-segment count, and foreground-app transitions.
- [ ] Finalized segments normally reach a visible keyboard within 500 milliseconds of mailbox publication, insert once and in order, and never auto-insert after keyboard disappearance or input-session invalidation.
- [ ] The physical-device matrix covers at least one iPhone on iOS 18, one current iPhone on the current shipping iOS, Control Center, Action Button where supported, cold and warm process states, Notes, Messages, one third-party Writing App, screen lock, call or Siri interruption, route change, network loss, and provider failure.
- [ ] Sandbox, App Group, logs, telemetry, crash output, and the built product are scanned after success and every failure path to verify that no raw audio, expired transcript, permanent credential, authorization header, document context, or keystroke content remains.
- [ ] The ticket ends with a concise feasibility report that marks every gate pass or fail, lists device and OS conditions, documents observed latency and lifecycle limitations, and recommends either production planning or stopping in favor of Apple Dictation or a future-OS experiment.
