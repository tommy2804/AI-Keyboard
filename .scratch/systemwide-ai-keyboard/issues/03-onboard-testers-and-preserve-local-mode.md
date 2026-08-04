# 03 — Onboard testers and preserve Local Mode

**What to build:** Give a Private Beta tester an honest setup path in the Companion App and a useful Local Mode in the keyboard. The tester can understand enablement and Full Access, see what is and is not sent, and continue using local keyboard input when network permission is absent or revoked.

**Blocked by:** 01 — Install and type through a minimal keyboard

**Status:** ready-for-agent

- [ ] The Companion App presents concise SwiftUI onboarding for keyboard enablement, Full Access, explicit Improvement Requests, incomplete Writing App context, Ephemeral Content, and Content-Free Telemetry.
- [ ] Onboarding explicitly says version 1 has no Soniox or microphone capability and contains no API-key form.
- [ ] The Companion App provides accurate keyboard-enabled status where public platform information permits it and labels unavailable status as unknown rather than guessing.
- [ ] The Companion App provides current, project-specific instructions for reaching the relevant iOS Settings screens.
- [ ] Non-secret onboarding and setup state is shared through the App Group and no value is described as securely stored credentials.
- [ ] The keyboard checks runtime Full Access rather than trusting a previously stored onboarding state.
- [ ] Without Full Access, the keyboard remains usable for local document input and visibly identifies Improve as unavailable with a concise explanation.
- [ ] Enabling or revoking Full Access is reflected when the keyboard session refreshes.
- [ ] Coordinator tests prove Local Mode performs no network or improvement-client action.
- [ ] Neither target persists Draft Excerpts, Writing Suggestions, individual keystrokes, or reconstructed text.

