# 10 — Generate real suggestions through OpenRouter

**What to build:** Replace the development improvement client with a real OpenRouter client for personal builds, so Improve returns genuine Grammar and Clarity Suggestions on a device the developer installs from Xcode. The credential lives on the device, which is acceptable for one user and explicitly not for distribution.

**Blocked by:** 08 — Request and display deterministic Writing Suggestions

**Status:** in-progress — implemented and verified against the live API; one on-device confirmation left

**Scope note:** This ticket exists because 20 — Generate real suggestions through paid Gemini is deferred. It deliberately breaks the spec's rule against an on-device credential ([`spec.md`](../../../spec.md) lines 33 and 166), and that trade is recorded in [`docs/adr/0006-use-openrouter-for-personal-builds.md`](../../../docs/adr/0006-use-openrouter-for-personal-builds.md). Do not carry this path into a distributed build.

- [x] A real client implements the existing improvement-client seam, so the coordinator and its tests are unchanged.
- [x] One structured request treats the Draft Excerpt as user content and asks for exactly `grammar` and `clarity` fields via a strict JSON schema.
- [x] The client centralizes one Flash-class model identifier that supports structured outputs. Now `google/gemini-3.5-flash-lite`, chosen on measurement: see "Model choice" below.
- [x] Provider routing prefers low latency and only endpoints that honour the schema, so a provider cannot silently return prose.
- [x] Failures are detected at all three levels OpenRouter uses: HTTP status, a top-level `error`, and a per-choice `error` returned inside an HTTP 200.
- [x] A truncated generation is rejected rather than offered as a complete rewrite.
- [x] Provider errors map to the coordinator's existing coarse categories using OpenRouter's stable `error_type`, falling back to status, and no provider message or draft text is logged.
- [x] Cancellation propagates as cancellation rather than as a retryable failure.
- [x] The credential lives in a gitignored file that source control cannot publish, with a committed template documenting the arrangement.
- [x] The client is constructed lazily rather than during extension startup, and uses an ephemeral session it owns rather than `URLSession.shared`.
- [x] Deterministic unit tests cover request shaping and every failure category without network access.
- [x] Improve is gated on runtime Full Access before a request is attempted, so a missing-permission failure is not reported as being offline. `improveUnavailability` returns `.requiresFullAccess` and `requestImprovement()` refuses before a request exists, so the -1009 mapping is never reached. The extension re-reads runtime Full Access on every `viewWillAppear`, so a mid-process grant or revocation is picked up.
- [x] Local Mode and ordinary typing are re-confirmed to issue no request once a real client is present. `testImproveIsRefusedInLocalMode` asserts zero requests reach the client.
- [ ] An Improvement Request succeeds end to end on a physical device and returns two distinguishable suggestions. The request shape itself is confirmed against the live API (below); what is left is confirming it from inside the extension's own sandbox.

## Verified against the live API

The client's exact request shape — system prompt, user-content excerpt, strict two-field schema, `sort: latency`, `require_parameters: true` — was replayed against OpenRouter and returned two distinguishable suggestions for a deliberately messy draft:

- grammar: "I think we should definitely meet tomorrow to discuss the plan. It's really very important."
- clarity: "We really need to meet tomorrow to discuss the important details of the plan."

Failure mapping was exercised on real bodies rather than only stubs. A live upstream 429 arrives with no `error_type`, and the status fallback classifies it `.rateLimited` correctly; a live 402 does the same. This is the case the code comment predicted, now observed.

## Model choice

Measured against this client's own request shape:

| model | latency | cost/request | reasoning tokens |
| --- | --- | --- | --- |
| `google/gemini-3.6-flash` | 3.1–3.8s | ~$0.0031 | 350–490, mandatory |
| `google/gemini-3.5-flash-lite` | 0.8–1.9s | ~$0.00015 | 0 |

Reasoning cannot be disabled on 3.6-flash: `"reasoning":{"enabled":false}` is rejected with HTTP 400 "Reasoning is mandatory for this endpoint". Since Improve runs while the user waits mid-writing, lite is the better fit at ~3x the speed and ~1/20th the cost, and its output was comparable on the test draft.

## Follow-ups deliberately not done here

- **OAuth PKCE.** OpenRouter supports a browser authorization flow that yields a user-owned key, removing the embedded credential. Better than a pasted key, but it does not solve distribution: the resulting key is long-lived and still on the device. Ticket 20 remains the answer for that.
- **Credit limit.** Already in place account-side: the key carries a $10/month cap (`limit_reset: monthly`), which is the main blast-radius limiter while a key sits on a device. At lite's measured cost that is a large number of requests, so the cap bounds spend without bounding normal use.
