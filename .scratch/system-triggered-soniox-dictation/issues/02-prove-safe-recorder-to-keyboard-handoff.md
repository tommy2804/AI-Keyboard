# 02 — Prove safe recorder-to-keyboard handoff

**What to build:** an end-to-end deterministic slice in which the proven system-triggered recorder publishes fake finalized Transcript Segments through a short-lived App Group mailbox and the visible Systemwide AI Keyboard inserts them safely into the same Writing App input session. The slice makes normal delivery exactly once while lifecycle uncertainty fails closed; it does not use Soniox or provisional transcript content.

**Blocked by:** 01 — Prove system-triggered background recording

**Status:** ready-for-agent

- [ ] Starting the proven Voice Dictation Session creates an opaque voice-session identifier and monotonic revision, while the visible keyboard publishes a short-lived keyboard generation and visibility heartbeat containing no writing content.
- [ ] The recorder publishes deterministic immutable final segments with a schema version, voice-session identifier, monotonic sequence, opaque segment identifier, finalized text, creation time, and expiry time; it never places fake audio or provisional text in the mailbox.
- [ ] The keyboard polls only while visible and inserts eligible finalized segments through the existing document-proxy seam once each, in sequence, with correct whitespace when the field is empty, ends in whitespace, or already ends in punctuation.
- [ ] Automatic insertion requires the same voice session, keyboard generation, document identifier where available, and no unmatched external document transition; any inconclusive identity or lifecycle state surfaces an explicit Insert transcript action instead.
- [ ] Keyboard disappearance, field or document change, secure-keyboard replacement, stale heartbeat, expired session, and a segment from an older session prevent automatic insertion into the Writing App.
- [ ] A segment is atomically claimed before insertion and acknowledged afterward. Normal uninterrupted delivery is exactly once; a restart after an uncertain claim never auto-inserts the segment again, even when avoiding duplication may require explicit recovery or losing an unconfirmed segment.
- [ ] Acknowledged content is deleted immediately. Unacknowledged final segments may survive session completion for explicit recovery but expire and purge after at most 60 seconds.
- [ ] An active-session keyboard action can request idempotent stop or finalization through shared state, while an idle keyboard never claims it can cold-start the recorder.
- [ ] Ordinary English and Hebrew typing remains usable during supported voice states, and new Improvement Requests are unavailable only while recording or finalization could otherwise race document mutation.
- [ ] Coordinator, mailbox, ordering, deduplication, expiry, recovery, spacing, and unsafe-insertion paths are covered with deterministic tests using the existing fake document proxy, followed by physical-device demonstrations in at least two representative Writing Apps.
- [ ] Success, cancellation, expiry, interruption, simulated process loss, and terminal failure leave no transcript residue after acknowledgement or the hard expiry and produce only content-free diagnostics.
