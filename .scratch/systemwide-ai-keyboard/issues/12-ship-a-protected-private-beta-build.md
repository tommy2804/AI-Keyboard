# 12 — Ship a protected Private Beta build

**What to build:** Produce a TestFlight-ready Private Beta build whose production attestation, cost controls, accessibility, memory behavior, and real-Writing-App behavior match the specification. This is the release gate, not a place to add new product features.

**Blocked by:** 11 — Prove ephemeral and content-free operation

**Status:** ready-for-agent

- [ ] The TestFlight configuration uses production App Attest for Firebase App Check and excludes debug-provider secrets or bypasses.
- [ ] Unauthorized or unattested production requests are rejected without falling back to unpaid Gemini processing.
- [ ] Gemini quotas, available Firebase rate controls, Cloud Billing budgets, and billing alerts are configured and documented before testers are invited.
- [ ] Quota exhaustion produces the agreed retry-later experience without exposing technical details or content.
- [ ] The Companion App and embedded extension install, enable, and operate on a physical iPhone running iOS 18 and a current-generation iPhone on the current iOS release.
- [ ] Portrait and landscape smoke tests cover Notes, Messages, Mail, Safari text fields, and at least one third-party Writing App.
- [ ] Secure fields, phone-pad fields, and a Writing App that disallows third-party keyboards exhibit the documented system fallback rather than a product failure.
- [ ] VoiceOver can identify keys, case and layout states, Improve availability, progress, Grammar and Clarity results, and expiration without relying on color alone.
- [ ] Sustained typing, delete repeat, layout switching, rotation, repeated AI requests, cancellation, replacement, clipboard fallback, and dismissal remain responsive and within extension memory constraints.
- [ ] Release signing, bundle identifiers, entitlements, App Group, Firebase configuration, privacy disclosures, and TestFlight metadata are reviewed as one coherent production configuration.
- [ ] A release checklist records the tested devices, OS versions, Writing Apps, expected limitations, known issues, and rollback or access-disable procedure.
- [ ] The final build contains no Soniox, microphone, KeyboardKit, custom backend, API-key form, content history, unpaid Gemini path, or other out-of-scope capability.
