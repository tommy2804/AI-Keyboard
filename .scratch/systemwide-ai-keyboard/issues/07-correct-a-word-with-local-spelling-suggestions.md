# 07 — Correct a word with local Spelling Suggestions

**What to build:** Add the Typing state of the single top row so a user sees up to three on-device Spelling Suggestions for the current English word and can deliberately apply one without automatic correction or any Gemini request.

**Blocked by:** 03 — Onboard testers and preserve Local Mode; 04 — Type with the alphabetic English keyboard

**Status:** ready-for-agent

- [ ] The single top row renders Typing state with local Spelling Suggestions and an Improve control.
- [ ] Current-word extraction handles empty context, word boundaries, punctuation, apostrophes, hyphens, and cursor movement.
- [ ] Public on-device Apple text-checking or lexicon APIs provide no more than three English candidates.
- [ ] Suggestions update when the exposed current word changes and disappear when no useful candidate exists.
- [ ] Tapping a Spelling Suggestion first verifies that the source word still matches, then replaces only that word.
- [ ] A changed or missing source word prevents stale spelling replacement and leaves document text unchanged.
- [ ] No spelling candidate is applied automatically when the user enters whitespace or punctuation.
- [ ] Spelling remains fully available in Local Mode while Improve remains visibly unavailable with the agreed explanation.
- [ ] Tests prove spelling extraction, candidate state, guarded application, and stale-candidate rejection through the coordinator seam.
- [ ] Tests prove typing and Spelling Suggestions never call the improvement client or persist content.

