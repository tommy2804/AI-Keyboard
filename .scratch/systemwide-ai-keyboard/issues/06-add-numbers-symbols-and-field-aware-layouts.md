# 06 — Add numbers, symbols, and field-aware layouts

**What to build:** Extend the Functional English Keyboard so a user can enter everyday numbers, punctuation, and symbols and receives useful adaptations in common email and URL fields without requiring a separate keyboard implementation.

**Blocked by:** 04 — Type with the alphabetic English keyboard

**Status:** ready-for-agent

- [ ] The keyboard provides deterministic transitions between alphabetic, numeric, and secondary-symbol pages.
- [ ] Each page contains the agreed everyday characters and a clear route back to alphabetic input.
- [ ] Page switches preserve document content and reset or retain case state according to one documented rule.
- [ ] Email-address fields surface email-relevant characters without removing required navigation and deletion controls.
- [ ] URL fields surface URL-relevant characters without removing required navigation and deletion controls.
- [ ] Supported Return-key traits produce an appropriate visible label and the expected document action.
- [ ] Unsupported or unknown traits fall back to a safe standard layout.
- [ ] Layout data, rather than duplicated controllers, defines the alphabetic, numeric, symbol, email, and URL variants.
- [ ] Tests cover every page transition, every emitted character, field-trait adaptation, and fallback behavior.
- [ ] All variants remain usable in portrait and landscape with accessible labels and no network activity.

