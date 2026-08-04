# 10 — Generate real suggestions through paid Gemini

**What to build:** Replace the deterministic development client with a production-shaped Firebase AI Logic client that sends an explicitly authorized Draft Excerpt through the paid Gemini Developer API and returns validated structured Grammar and Clarity Suggestions while preserving Local Mode and the deterministic test seam.

**Blocked by:** 08 — Request and display deterministic Writing Suggestions

**Status:** ready-for-agent

- [ ] Firebase AI Logic is integrated as the only Gemini gateway, without a custom backend or tester-supplied API key.
- [ ] The configured Firebase project has active billing so every request uses paid Gemini processing, with no unpaid fallback path.
- [ ] Firebase App Check is enforced for the AI Logic resource, with the debug provider limited to documented development configurations.
- [ ] The improvement client centralizes one currently supported stable, low-latency Flash-class model identifier.
- [ ] One structured request treats the Draft Excerpt as user content and requests exactly `grammar` and `clarity` result fields.
- [ ] The client validates missing, empty, duplicated, malformed, oversized, explanatory, and safety-blocked output before it reaches the keyboard state.
- [ ] Provider connectivity, cancellation, rate limit, quota, safety, decoding, and service errors map to the coordinator's existing coarse user-facing categories without content logging.
- [ ] Local Mode and ordinary connected typing never initialize or issue an Improvement Request.
- [ ] Deterministic unit tests continue to use the injected fake client and do not depend on Firebase internals or model wording.
- [ ] A narrow integration test against a non-production Firebase project verifies App Check debug authorization and the structured response contract without asserting exact prose.
- [ ] No Gemini credential, prompt, result, or individual keystroke is stored in App Group defaults, Keychain, files, or logs.

