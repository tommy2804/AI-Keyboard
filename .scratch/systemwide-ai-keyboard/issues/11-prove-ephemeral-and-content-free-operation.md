# 11 — Prove ephemeral and content-free operation

**What to build:** Make the completed typing and Improvement Request flows auditable against the project's privacy promise. A tester's writing remains Ephemeral Content, ordinary keyboard use causes no AI traffic, and operators receive only explicitly allowed Content-Free Telemetry.

**Blocked by:** 05 — Polish native-feeling English input; 06 — Add numbers, symbols, and field-aware layouts; 09 — Safely apply or copy Writing Suggestions; 10 — Generate real suggestions through paid Gemini

**Status:** ready-for-agent

- [ ] Draft Excerpts, Writing Suggestions, clipboard fallback text, individual keystrokes, and reconstructed text are never written to App Group defaults, UserDefaults, Keychain, files, analytics, crash reports, or custom logs.
- [ ] Success, expiration, replacement, clipboard fallback, cancellation, every terminal failure, view disappearance, and session teardown clear all content-derived in-memory state.
- [ ] Content-Free Telemetry is limited to approved duration, coarse status, model identifier, character counts, expiration outcome, launch, and memory measurements.
- [ ] Telemetry contains no text fragment, text hash, token sample, individual key event, or identifier that could reconstruct writing.
- [ ] Privacy-safe system logs and provider usage dashboards are used without adding a general-purpose analytics or crash SDK to the extension.
- [ ] Tests prove no network request occurs for ordinary typing, pauses, rotation, layout switching, Spelling Suggestions, Local Mode, or an unavailable Improve interaction.
- [ ] Storage and log regression tests scan every success and failure path for known Draft Excerpts and Writing Suggestions.
- [ ] Cancellation and ignored late completion release their task, snapshot, result, and client references.
- [ ] Repeated launch, typing, spelling, Improvement Request, cancellation, replacement, clipboard fallback, rotation, and dismissal show no unbounded memory growth.
- [ ] The Companion App privacy copy accurately describes Ephemeral Content, Content-Free Telemetry, paid-provider safety logging, and the explicit Improve boundary.

