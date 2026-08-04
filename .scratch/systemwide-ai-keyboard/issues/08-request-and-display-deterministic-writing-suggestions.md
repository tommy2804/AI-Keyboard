# 08 — Request and display deterministic Writing Suggestions

**What to build:** Deliver the complete Improvement Request interaction against an injected deterministic AI client. A user explicitly taps Improve, sees the exact Draft Excerpt boundary and progress, can cancel, and receives one labeled Grammar Suggestion and one labeled Clarity Suggestion without introducing Firebase yet.

**Blocked by:** 07 — Correct a word with local Spelling Suggestions

**Status:** ready-for-agent

- [ ] Only tapping Improve can invoke the improvement client; typing, pausing, spelling, layout changes, and document observation cannot.
- [ ] A non-empty `selectedText` becomes the exact Draft Excerpt when present.
- [ ] Without a selection, the snapshot preserves all exposed before/after context and the cursor split without claiming it is the full field.
- [ ] Empty context is rejected, and Draft Excerpts over 4,000 user-perceived characters are rejected without silent truncation.
- [ ] The top row follows Typing → Improving → Results → Typing and permits only one active request.
- [ ] Improving state provides visible progress and cancellation; cancellation clears the request and ignores late completion.
- [ ] A deterministic development client returns exactly one Grammar Suggestion and one Clarity Suggestion so the flow is demoable without provider setup.
- [ ] Results are visibly labeled, distinguishable, accessible, and contain no protocol prose, Markdown, or hidden automatic insertion.
- [ ] Deterministic failures cover offline, rate limit, safety block, malformed response, provider failure, and cancellation categories.
- [ ] Ephemeral request and result state clears on dismiss, terminal error, cancellation, apply handoff, view disappearance, and session teardown.
- [ ] Coordinator tests cover explicit authorization, capture precedence, limits, concurrency, state transitions, cancellation, valid results, and every failure category.

