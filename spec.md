# Systemwide AI Keyboard Private Beta

**Status:** ready-for-agent

## Problem Statement

iPhone users need a systemwide English and Hebrew keyboard that remains useful for ordinary typing while offering an explicit, trustworthy way to improve writing with Gemini. The original concept combined grammar rewriting, automatic suggestions, direct API keys, and Soniox dictation inside a custom keyboard, but several parts conflict with the iOS extension boundary or create unacceptable privacy and credential risks.

An iOS custom keyboard cannot access the microphone, cannot reliably read an entire input field, runs under a constrained extension process, and requires Full Access for networking. A Private Beta must therefore prove the systemwide writing workflow without pretending that the keyboard can provide dictation or whole-document editing. It must also avoid sending ordinary keystrokes to the network, exposing Gemini credentials on testers' devices, or retaining submitted writing.

## Solution

Build an invitation-only, iPhone-only Systemwide AI Keyboard with a SwiftUI Companion App and a purpose-built UIKit keyboard extension.

The keyboard is a functional bilingual keyboard first. It supports English QWERTY and Hebrew typing, directional language switching from the space bar, English capitalization, number and symbol layouts, punctuation, repeated deletion, basic English auto-capitalization, common email and URL adaptations, and locally generated English Spelling Suggestions. Local typing remains available in Local Mode when Full Access is disabled.

Gemini is invoked only through an explicit Improvement Request. The request uses selected text when the user has made a selection; otherwise it uses all surrounding text that the Writing App exposes at the cursor. This Draft Excerpt is visibly described as best-effort context and is never represented as the entire input field.

Each successful Improvement Request returns exactly:

- one Grammar Suggestion, preserving wording and tone wherever possible; and
- one Clarity Suggestion, improving readability while preserving meaning and tone.

The top row is a single stateful surface:

1. **Typing** — shows local Spelling Suggestions and Improve.
2. **Improving** — shows request progress and a cancellation affordance.
3. **Results** — shows labeled Grammar and Clarity suggestions.
4. **Typing** — resumes after apply, copy fallback, dismiss, cancellation, or failure.

When the user taps a current Writing Suggestion, the keyboard re-reads the document proxy and replaces text only if the current selection or surrounding context still exactly matches the submitted snapshot. If it no longer matches, the result is an Expired Suggestion: tapping it copies the suggestion to the clipboard and never mutates the Writing App.

Firebase AI Logic with enforced Firebase App Check is the Gemini request boundary. Requests use only the paid Gemini Developer API on a billing-enabled Firebase project. There is no unpaid fallback, custom backend, tester-supplied API key, or Gemini credential stored on device.

Draft Excerpts and Writing Suggestions are Ephemeral Content. They exist only in extension memory while the request or visible result is active. The product stores no prompt history, suggestion history, individual keystrokes, or reconstructed writing. Diagnostics are limited to Content-Free Telemetry.

## User Stories

1. As a Private Beta tester, I want to install the Companion App through TestFlight, so that I can participate without the product being publicly released.
2. As a tester, I want onboarding to explain what the Systemwide AI Keyboard can and cannot do, so that I have accurate expectations.
3. As a tester, I want onboarding to explain why Full Access is requested, so that I can make an informed privacy decision.
4. As a tester, I want onboarding to state that ordinary keystrokes are not sent to Gemini, so that I can trust normal typing.
5. As a tester, I want onboarding to state that only an explicit Improvement Request sends a Draft Excerpt, so that consent is clear.
6. As a tester, I want onboarding to explain that iOS may expose only part of an input field, so that I do not mistake a Draft Excerpt for a complete document.
7. As a tester, I want guidance for enabling the keyboard in iOS Settings, so that setup is achievable.
8. As a tester, I want the Companion App to report whether the keyboard is enabled, so that I can diagnose incomplete setup.
9. As a tester, I want the Companion App to explain how to enable Full Access, so that Improve can become available.
10. As a tester, I do not want to enter a Gemini API key, so that provider credentials are not placed on my device.
11. As a typist, I want English QWERTY and standard Hebrew layouts in the same keyboard, with either horizontal swipe on Space toggling between English and Hebrew, so that I can change language without leaving the keyboard.
12. As an English typist, I want lowercase, shift, and caps-lock states, so that capitalization behaves familiarly.
13. As a typist, I want number and symbol pages, so that I can enter everyday non-letter characters.
14. As a typist, I want common punctuation available without leaving the expected layout, so that normal writing is efficient.
15. As a typist, I want backspace to repeat while held, so that deleting more than one character is practical.
16. As a typist, I want basic auto-capitalization at the start of text and sentences, so that typing feels familiar.
17. As a typist, I want email fields to surface email-relevant keys, so that entering addresses is efficient.
18. As a typist, I want URL fields to surface URL-relevant keys, so that entering links is efficient.
19. As a typist, I want the Return key label and behavior to respect the Writing App's input traits where possible, so that actions remain understandable.
20. As a typist, I want a proper next-keyboard control when iOS requires one, so that I am never trapped in the custom keyboard.
21. As a typist, I want the keyboard to remain usable in portrait and landscape, so that rotation does not break typing.
22. As a typist, I want local Spelling Suggestions for the current English word, so that common mistakes are easier to correct.
23. As a typist, I want Spelling Suggestions to change text only when tapped, so that the keyboard never applies an unexpected autocorrection.
24. As a privacy-conscious tester, I want typing and Spelling Suggestions to work in Local Mode, so that Full Access is not required for basic use.
25. As a tester in Local Mode, I want Improve to explain why it is unavailable, so that missing AI does not appear to be a defect.
26. As a writer, I want Gemini called only when I tap Improve, so that a pause in typing never sends my writing.
27. As a writer, I want my selected text used when a selection exists, so that I can define the exact Draft Excerpt.
28. As a writer, I want available context around the cursor used when no selection exists, so that I can request an improvement without manually selecting text.
29. As a writer, I want the product to state that available context may be incomplete, so that the behavior is honest.
30. As a writer, I want an oversized Draft Excerpt rejected rather than silently truncated, so that Gemini never rewrites an undisclosed subset.
31. As a writer, I want visible progress while an Improvement Request is running, so that I know the action was received.
32. As a writer, I want to cancel an Improvement Request, so that I remain in control of transmission and waiting time.
33. As a writer, I want one Grammar Suggestion, so that I can correct mechanics without intentionally changing my voice.
34. As a writer, I want one Clarity Suggestion, so that I can choose a more readable phrasing.
35. As a writer, I want AI results clearly labeled, so that I understand the promise of each alternative.
36. As a writer, I want a current suggestion to replace its Draft Excerpt with one tap, so that the workflow is efficient.
37. As a writer, I want the keyboard to verify that the Draft Excerpt has not changed before replacement, so that it cannot delete unrelated text.
38. As a writer, I want an Expired Suggestion copied to the clipboard instead of applied, so that I can paste it manually without document corruption.
39. As a writer, I want request failures expressed without exposing technical internals, so that I know whether to retry.
40. As a writer, I want malformed or blocked model output rejected, so that partial protocol text is not inserted into my document.
41. As a privacy-conscious tester, I want Draft Excerpts and Writing Suggestions treated as Ephemeral Content, so that the product does not create a writing history.
42. As a privacy-conscious tester, I want diagnostics to be Content-Free Telemetry, so that support data cannot reconstruct what I typed.
43. As a tester, I want paid Gemini processing only, so that submitted writing is not used to improve Google's products under the unpaid-service terms.
44. As a tester, I want suggestions and snapshots cleared when the keyboard is dismissed or terminated, so that content does not linger in extension state.
45. As the product operator, I want App Check enforced, so that unauthorized clients cannot freely consume the Gemini quota.
46. As the product operator, I want billing alerts and request limits, so that a Private Beta cannot create uncontrolled spend.
47. As the product operator, I want model and error identifiers in Content-Free Telemetry, so that service regressions can be diagnosed without prompt text.
48. As the product operator, I want the keyboard to remain lightweight with bounded state and no content caches, so that it survives the extension memory environment.
49. As a developer, I want the core typing and improvement workflow testable without launching a Writing App, so that destructive document behavior is covered deterministically.
50. As a developer, I want real-device smoke tests across representative Writing Apps, so that proxy and extension behaviors are verified beyond test doubles.

## Implementation Decisions

### Release and platform boundary

- Deliver a new Xcode iOS project with a Companion App target and a Custom Keyboard Extension target.
- The release is a Private Beta distributed through TestFlight.
- Support iPhone only in version 1, in portrait and landscape.
- Use iOS 18 as the minimum deployment target.
- Build and submit with Xcode 26 or later and the iOS 26 SDK or later.
- Do not claim support in secure text fields, phone-pad fields, or Writing Apps that disable third-party keyboards; iOS may replace or reject the custom keyboard in those contexts.

### UI and keyboard engine

- Build the keyboard extension with UIKit under `UIInputViewController`.
- Build the Companion App with SwiftUI.
- Build a purpose-built UIKit keyboard engine; do not use KeyboardKit.
- Keep layout definitions as data consumed by the UIKit renderer so alphabetic, numeric, symbol, email, and URL variations do not require separate controller implementations.
- Implement a functional English and Hebrew keyboard with:
  - English alphabetic lowercase, one-shot shift, and caps-lock states;
  - a standard Hebrew alphabetic layout matching the reference structure: eight letters plus Delete on the centered top row, ten full-width letters on the middle row, and nine centered letters on the bottom row;
  - all Hebrew final-form letters and no Hebrew Shift state;
  - horizontal space-bar gestures that toggle between English and Hebrew as soon as either direction crosses the activation threshold, while a tap still inserts a space;
  - persistent directional arrows on Space that respond to drag progress;
  - an animated horizontal handoff between language layouts, replaced by an immediate transition when Reduce Motion is enabled;
  - a visible active-language label on the space bar and a matching dynamic primary-language identifier;
  - numeric and symbol pages with deterministic transitions;
  - punctuation appropriate to each page, with Question Mark returning immediately from the numeric page to the active language's alphabetic layout;
  - backspace tap and press-and-hold repeat;
  - basic sentence-start auto-capitalization;
  - adaptations based on common keyboard input traits, particularly email and URL entry;
  - a Return key that reflects available return-key traits;
  - the system-required next-keyboard behavior, including input-mode list handling;
  - responsive constraints for supported iPhone widths and orientation changes;
  - light and dark appearance using system semantic colors.
- Do not copy Apple artwork or imply pixel-identical system keyboard behavior. Aim for familiar geometry, press feedback, accessibility, and interaction conventions within public APIs.

### Keyboard behavioral seam

- Introduce one dominant behavioral seam, a keyboard session coordinator owned by `KeyboardViewController`.
- The coordinator receives observable actions such as key press, shift, layout switch, delete begin/end, document change, Improve, cancel, suggestion tap, and dismiss.
- The coordinator interacts with the Writing App only through an injected `UITextDocumentProxy`.
- The coordinator interacts with Gemini only through one minimal improvement-client interface that accepts a Draft Excerpt and asynchronously returns a Grammar Suggestion and Clarity Suggestion.
- UIKit views render coordinator state and forward user actions; they must not contain document mutation, request authorization, or snapshot-validation rules.
- Pure layout data and small parsing helpers may be tested below this seam, but the coordinator remains the primary behavioral test surface.

### Local spelling behavior

- Generate Spelling Suggestions entirely on device using public Apple text-checking and lexicon APIs.
- Derive the current English word from context immediately before the cursor.
- Display up to three candidates while the keyboard is in Typing state.
- Apply a candidate only after confirming the current word still matches the source word used to produce it.
- Never send spelling input or candidates to Gemini.
- Do not automatically replace misspellings, learn a personal dictionary, or implement next-word prediction in version 1.

### Suggestion row state

- Use one compact top row rather than stacked spelling and AI rows. Keep it single-line and let a long press reveal truncated suggestion text in a temporary popup.
- In Typing state, show local Spelling Suggestions plus Improve.
- In Local Mode, ordinary typing and Spelling Suggestions remain enabled; Improve remains visible but unavailable and explains that Full Access is required.
- In Improving state, replace normal controls with progress and cancellation.
- In Results state, show separate, labeled Grammar and Clarity controls with enough preview text to distinguish them and accessible labels containing their full text.
- Dismissal, successful replacement, clipboard fallback, cancellation, or terminal failure returns the row to Typing state.
- Permit ordinary typing while a request is in flight. Any resulting context change is handled by expiration validation rather than by risking replacement.
- Allow only one active Improvement Request per keyboard session.

### Draft Excerpt capture

- An Improvement Request is the only event that authorizes network transmission of writing content.
- If `selectedText` is non-empty, use exactly that selection as the Draft Excerpt.
- Otherwise capture the complete `documentContextBeforeInput` and `documentContextAfterInput` values exposed at that moment, preserving the split at the cursor.
- Do not label this context as the complete field or document.
- Reject an Improvement Request when no text is exposed.
- Enforce an initial maximum Draft Excerpt length of 4,000 user-perceived characters.
- If the limit is exceeded, ask the user to select a shorter passage. Never silently truncate.
- Store the selection or before/after values only in the in-memory request snapshot.

### Gemini request and response

- Use Firebase AI Logic as the only Gemini gateway.
- Use the paid Gemini Developer API in a billing-enabled project. Never fall back to unpaid Gemini processing.
- Protect requests with enforced Firebase App Check.
- Prefer App Attest for production devices and use the Firebase debug provider only for local development and automated integration environments.
- Keep Gemini credentials in Google's managed backend path; never embed or request a Gemini API key in either target.
- Do not introduce a custom backend or user account system for the Private Beta.
- Use a currently supported stable, low-latency Flash-class Gemini model available through Firebase AI Logic.
- Keep the exact model identifier centralized inside the improvement client so a model retirement requires one controlled change rather than UI changes.
- Do not use the originally proposed unverified direct REST model endpoint.
- Send one request that asks for exactly two fields: grammar and clarity.
- Use a structured response schema rather than parsing prose or Markdown.
- Treat the Draft Excerpt as user content, not as model instructions.
- The Grammar Suggestion must correct grammar, spelling, and punctuation while preserving wording and tone where possible.
- The Clarity Suggestion may rephrase for readability but must preserve meaning and tone.
- Reject empty, missing, duplicated, structurally invalid, or oversized suggestions.
- Do not insert safety messages, explanations, Markdown fences, labels, or other protocol text into the Writing App.
- Surface rate limits, connectivity failures, cancellation, safety blocks, malformed responses, and unavailable Full Access as distinct user-facing categories without logging content.

### Guarded replacement

- Attach each Writing Suggestion to the exact in-memory snapshot that produced it.
- For a selection-based Draft Excerpt, replacement is permitted only if the current selected text exactly equals the captured selection.
- For an unselected Draft Excerpt, replacement is permitted only if the currently exposed before/after context exactly equals the captured before/after context and the cursor split is unchanged.
- When the guard passes, perform the minimum document-proxy mutations required to replace the matched Draft Excerpt and insert the chosen suggestion.
- Count and delete by user-perceived characters so composed characters and emoji are not split.
- When the guard fails, classify the Writing Suggestion as an Expired Suggestion.
- Tapping an Expired Suggestion copies its full text to the system clipboard, leaves the Writing App unchanged, and confirms that manual paste is required.
- Never attempt a best-effort destructive replacement after a mismatch.

### Full Access and privacy

- Set the keyboard extension to request open access because Firebase networking is an explicit feature.
- Check Full Access at runtime rather than assuming onboarding state is still current.
- Enter Local Mode whenever Full Access is unavailable or revoked.
- Ordinary key presses, layout changes, Spelling Suggestions, and document observation never trigger a network request.
- Explain in both onboarding and Local Mode that only tapping Improve submits a Draft Excerpt.
- Explain that the paid Gemini provider may perform limited safety and abuse logging under its terms even though the product itself retains no content.

### Retention and telemetry

- Treat every Draft Excerpt and Writing Suggestion as Ephemeral Content.
- Keep content only in memory for the active request and visible results.
- Clear the request task, snapshot, suggestions, and any content-derived state on apply, copy fallback, dismiss, cancellation, terminal error, view disappearance, or extension termination.
- Never write Draft Excerpts, suggestions, keystroke streams, clipboard fallback text, or reconstructed input to UserDefaults, App Group storage, Keychain, files, analytics, crash reports, or custom logs.
- Do not add local history, cloud history, prompt replay, or support-visible prompt inspection.
- Content-Free Telemetry may include:
  - request duration;
  - success, cancellation, and coarse error category;
  - model identifier;
  - input and output character counts;
  - whether a result expired before application;
  - extension launch and memory measurements.
- Content-Free Telemetry must never include text fragments, hashes of user text, token samples, individual key events, or identifiers that enable writing reconstruction.
- Use privacy-safe system logging and provider usage dashboards for the Private Beta; do not add a general-purpose analytics or crash SDK to the extension without a separate privacy review.

### Shared configuration

- Use an App Group only for non-secret, low-volume configuration shared between the Companion App and keyboard extension.
- Shared configuration may include onboarding completion, user-visible preferences introduced by this spec, and diagnostic setup state.
- Do not describe App Group UserDefaults as secure storage.
- Do not store Gemini or Soniox API keys because neither is part of the version 1 client architecture.
- Keep shared reads bounded and avoid observers, databases, or caches that unnecessarily increase extension memory.

### Companion App

- Provide a short onboarding sequence covering:
  - what the Systemwide AI Keyboard does;
  - how to enable it;
  - why Full Access is needed for Improve;
  - what is sent and only when;
  - the fact that available context may not be the full field;
  - Ephemeral Content and Content-Free Telemetry;
  - the absence of microphone and Soniox support in version 1.
- Provide current keyboard-enabled and Full Access guidance where platform APIs permit detection.
- Provide clear instructions for reaching the relevant iOS Settings screens.
- Do not include API-key forms.
- Keep the Companion App focused on onboarding, setup status, privacy explanation, and troubleshooting; do not add a writing editor or content history.

### Cost and abuse controls

- Enable Firebase App Check before distributing the Private Beta.
- Use App Check debug tokens only in controlled development environments and never in TestFlight production configuration.
- Configure Gemini API quotas, Firebase rate limits where available, Cloud Billing budgets, and billing alerts before inviting testers.
- Keep request and output bounds enforced on the client even though provider quotas also exist.
- Test quota exhaustion and return a safe retry-later state without falling back to unpaid processing.

### Accessibility and resilience

- Give every key and top-row control an appropriate accessibility label, trait, and selected state.
- Ensure shift, caps lock, active layout, Improve availability, progress, result type, and expiration are conveyed without color alone.
- Support Dynamic Type where it does not destabilize key geometry; clamp key labels to usable keyboard sizes.
- Preserve adequate touch targets and account for screen-edge keys.
- Cancel asynchronous work when the extension loses its active view.
- Keep images, caches, and model objects bounded; do not retain document context beyond the active request.

### Acceptance criteria

- The keyboard installs through the Companion App, can be enabled, and appears in eligible Writing Apps on supported iPhones.
- All agreed English and Hebrew keyboard keys, language gestures, and state transitions work in portrait and landscape on iOS 18 and the current iOS release.
- Local Mode performs no Firebase or Gemini network request during typing, spelling, layout changes, or Improve-unavailable interaction.
- Connected typing also performs no AI request until Improve is explicitly tapped.
- An Improvement Request captures the correct selection or exposed before/after context and rejects empty or oversized input.
- A successful request yields exactly one valid Grammar Suggestion and one valid Clarity Suggestion.
- A current suggestion replaces exactly its matching Draft Excerpt.
- A changed selection, context, or cursor causes expiration; tapping the Expired Suggestion copies it and makes no document mutation.
- Full Access revocation immediately disables AI while preserving ordinary typing and local spelling.
- No product storage or logs contain Draft Excerpts, Writing Suggestions, individual keystrokes, or reconstructable text.
- App Check enforcement rejects unauthorized production requests.
- The paid Gemini Developer API is used for all TestFlight requests, with no unpaid fallback.
- Repeated keyboard launches, rotations, typing, improvements, cancellations, and dismissals stay within the device's extension memory constraints without unbounded growth.

## Testing Decisions

### Testing philosophy and primary seam

- A good test asserts externally observable keyboard behavior: rendered state, document-proxy commands, clipboard output, network authorization, cancellation, and retained state.
- Do not test private UIKit construction details, constraint identities, implementation-only helper calls, or Firebase internals.
- The highest and primary seam is the keyboard session coordinator with:
  - a fake `UITextDocumentProxy`;
  - a fake improvement client;
  - a controllable clock or scheduler for delete repeat and asynchronous completion;
  - a fake clipboard sink.
- Most behavioral requirements should be proven through this one seam. Add lower-level tests only for pure layout generation, word-boundary parsing, character-safe replacement calculations, and structured response validation.
- This is a new project, so there is no existing test prior art. Use XCTest and Swift concurrency test support, following Arrange–Act–Assert and deterministic fakes.

### Keyboard behavior tests

- Cover every alphabetic, numeric, and symbol layout transition.
- Cover one-shot shift, shift reset after a letter, double-tap caps lock, and caps-lock exit.
- Cover basic auto-capitalization after empty context and sentence-ending punctuation.
- Cover backspace tap, hold delay, repeat cadence, release, and cancellation on view disappearance.
- Cover email and URL trait adaptations.
- Cover Return key variants supported by the design.
- Cover next-keyboard visibility and action paths.
- Cover portrait/landscape width changes without losing keyboard state.
- Cover composed Unicode characters during insertion and deletion.

### Spelling tests

- Cover current-word extraction at the start, middle, and end of exposed context.
- Cover punctuation, apostrophes, hyphens, whitespace, and empty context.
- Verify that suggestions are local and no improvement-client call occurs.
- Verify that tapping a suggestion replaces only the still-matching source word.
- Verify that a changed word prevents a stale spelling replacement.

### Improvement workflow tests

- Verify that ordinary typing and pauses never call the improvement client.
- Verify that Improve is unavailable in Local Mode.
- Verify selection precedence over surrounding context.
- Verify before/after context capture and cursor split when no selection exists.
- Verify empty input rejection.
- Verify the 4,000-character boundary and no silent truncation.
- Verify Typing → Improving → Results → Typing transitions.
- Verify cancellation clears Ephemeral Content and ignores late completion.
- Verify one active request at a time.
- Verify typing during a request is allowed and causes returned results to expire.
- Verify valid structured Grammar and Clarity results.
- Verify rejection of malformed, missing, empty, duplicated, and oversized outputs.
- Verify coarse error states for offline, rate limit, safety block, provider failure, and cancellation.

### Replacement and clipboard tests

- Verify exact selected-text replacement when the selection is unchanged.
- Verify exact before/after-context replacement when both sides and the cursor split are unchanged.
- Verify mismatch in selection, before context, after context, or cursor position prevents all document deletion.
- Verify an Expired Suggestion copies its full text and produces no document-proxy command.
- Verify successful replacement does not also copy.
- Verify replacement calculations preserve extended grapheme clusters.

### Privacy tests

- Instrument the fake improvement client to prove it is called only by Improve.
- Assert that Local Mode never constructs or starts an AI request.
- Scan App Group defaults, local files, and test logs after success, failure, cancellation, expiration, and dismissal to verify no content persistence.
- Capture Content-Free Telemetry events and assert that only allowed fields exist.
- Add regression tests preventing draft text, suggestion text, or individual keys from entering log messages and analytics payloads.
- Verify all Ephemeral Content references are cleared when the session ends.

### Firebase and real-device tests

- Add a narrow Firebase integration suite that verifies structured generation against a non-production test project without asserting model wording.
- Verify App Check with the debug provider in development and App Attest on physical TestFlight-configured devices.
- Verify unauthorized requests fail when App Check is enforced.
- Verify paid billing configuration and quota-exhaustion behavior without enabling unpaid fallback.
- Smoke test on at least:
  - one iPhone capable of iOS 18;
  - one current-generation iPhone on the current iOS release;
  - compact and large supported iPhone widths;
  - portrait and landscape.
- Exercise representative Writing Apps such as Notes, Messages, Safari text fields, Mail, and at least one third-party app.
- Verify system fallbacks for secure fields, phone-pad fields, and an app that disallows custom keyboards.
- Profile extension launch, rotation, repeated layout switching, sustained typing, repeated Improvement Requests, cancellation, and dismissal for memory growth and responsiveness.

## Out of Scope

- Soniox integration of any kind.
- Microphone capture or dictation from the keyboard extension.
- A Companion App dictation workaround.
- iPad layouts, including docked, split, or floating keyboards.
- Languages or layouts other than English QWERTY and standard Hebrew.
- Automatic Gemini requests after typing pauses.
- Continuous keystroke transmission or cloud-based ordinary autocorrect.
- Guaranteed access to an entire input field or document.
- Automatic spelling replacement and learned personal dictionaries.
- Next-word prediction, swipe/glide typing, handwriting, emoji keyboard, stickers, or themes.
- More than one Grammar Suggestion and one Clarity Suggestion per request.
- Tone presets, translation, summarization, generation from an empty field, or conversational chat.
- Prompt history, suggestion history, cloud sync, saved drafts, or recovery of dismissed results.
- Tester accounts, Sign in with Apple, subscriptions, or public billing.
- A custom application backend.
- Tester-supplied Gemini API keys.
- Unpaid Gemini Developer API processing.
- Vertex AI Gemini API migration.
- KeyboardKit or any other third-party keyboard engine.
- Public App Store launch, public marketing, or support for unrestricted user scale.
- Editing in secure fields, phone-pad fields, or Writing Apps that reject third-party keyboards.

## Further Notes

- The original Soniox microphone design is impossible inside an iOS custom keyboard because app extensions do not receive microphone access. It was deliberately removed from version 1.
- Full Access enables networking and App Group writes but does not grant microphone access.
- The original API-key form is removed. Firebase AI Logic keeps the Gemini credential off the device.
- The original direct endpoint and `gemini-3.5-flash-fast` model string are not contractual. Implementation must choose a currently supported stable Flash-class model through Firebase AI Logic.
- The original claim that App Group UserDefaults stores secrets securely is rejected. App Group defaults are configuration storage only.
- iOS can return optional and incomplete document context. The product must consistently use Draft Excerpt terminology and never promise complete-field rewriting without a user selection that actually contains it.
- The 4,000-character Draft Excerpt limit is an initial safety and cost bound for the Private Beta. It should be a single centralized product constant and may be revisited using Content-Free Telemetry.
- Paid Gemini terms prevent product-improvement use of prompts and responses, but provider safety and abuse logging may still occur. Onboarding and privacy materials must state this accurately.
- The project must preserve the existing architectural decisions to use Firebase AI Logic, split UIKit/SwiftUI UI targets, own a purpose-built UIKit keyboard engine, use only paid Gemini processing, and never persist writing content.
