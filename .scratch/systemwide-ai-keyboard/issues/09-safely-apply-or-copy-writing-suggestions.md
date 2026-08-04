# 09 — Safely apply or copy Writing Suggestions

**What to build:** Let a user act on a Writing Suggestion without risking unrelated text. A still-current result replaces exactly its source Draft Excerpt; a result whose selection, surrounding context, or cursor changed becomes an Expired Suggestion and is copied for manual paste without any document mutation.

**Blocked by:** 08 — Request and display deterministic Writing Suggestions

**Status:** ready-for-agent

- [ ] A selection-based suggestion is current only when the Writing App still exposes the exact captured selection.
- [ ] An unselected suggestion is current only when before context, after context, and cursor split exactly match the captured snapshot.
- [ ] Tapping a current selection-based result replaces exactly the selected Draft Excerpt.
- [ ] Tapping a current context-based result removes exactly the matched before/after excerpt and inserts the chosen suggestion at the preserved boundary.
- [ ] All replacement calculations preserve user-perceived characters and extended grapheme clusters.
- [ ] Any mismatch classifies the result as an Expired Suggestion before a delete or insertion command is issued.
- [ ] Tapping an Expired Suggestion copies its full text, leaves the Writing App unchanged, and confirms that manual paste is required.
- [ ] Successful replacement does not also copy, duplicate, or retain the result.
- [ ] Applying or copying returns the top row to Typing and clears Ephemeral Content.
- [ ] Tests cover selection, context, cursor, Unicode, success, every mismatch dimension, clipboard output, and the absence of destructive proxy commands on expiration.

