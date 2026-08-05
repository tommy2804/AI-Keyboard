# 20 — Generate real suggestions through paid Gemini

**What to build:** Replace the development improvement client with a production-shaped Firebase AI Logic client that sends an explicitly authorized Draft Excerpt through the paid Gemini Developer API and returns validated structured Grammar and Clarity Suggestions while preserving Local Mode and the deterministic test seam.

**Blocked by:** 08 — Request and display deterministic Writing Suggestions

**Status:** deferred — required before any distributed release

**Why deferred:** 10 — Generate real suggestions through OpenRouter took the personal-build path instead: an on-device key, which is acceptable for a single Xcode-installed device and is not shippable to testers. This ticket remains the path to distribution, because a credential in a distributed build is extractable from the binary no matter how it is stored. Nothing here is superseded; it is postponed.

**When this becomes necessary:** distributing to anyone else — TestFlight, a Private Beta, or the App Store. At that point the OpenRouter client is replaced rather than extended, and [`docs/adr/0006-use-openrouter-for-personal-builds.md`](../../../docs/adr/0006-use-openrouter-for-personal-builds.md) is superseded.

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

