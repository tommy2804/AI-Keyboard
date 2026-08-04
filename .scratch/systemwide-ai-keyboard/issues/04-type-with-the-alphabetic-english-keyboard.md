# 04 — Type with the alphabetic English keyboard

**What to build:** Replace the single-key proof with a usable alphabetic Functional English Keyboard. A user can enter ordinary English text, switch case for the next letter, delete, add spaces and line breaks, and leave the keyboard without the UIKit hierarchy owning typing rules.

**Blocked by:** 01 — Install and type through a minimal keyboard

**Status:** ready-for-agent

- [ ] The alphabetic layout renders complete English QWERTY rows with familiar relative geometry across supported iPhone widths.
- [ ] Letter taps insert the visible lowercase or uppercase character through the document proxy.
- [ ] Shift supports a clear off state and one-shot uppercase state, then returns to lowercase after a letter.
- [ ] Backspace tap deletes one user-perceived character through the document proxy.
- [ ] Space and Return insert their expected text, with the Return label reflecting supported input traits where possible.
- [ ] The next-keyboard control follows `needsInputModeSwitchKey` and supports the system input-mode list interaction.
- [ ] Key press visuals provide immediate feedback using public UIKit behavior and semantic system styling.
- [ ] The coordinator is the single owner of layout and case transitions, inserted text, deletion, and next-keyboard actions.
- [ ] Coordinator tests cover every letter, one-shot shift, backspace, space, Return, and globe behavior.
- [ ] Ordinary alphabetic typing never invokes an improvement client or writes content to shared storage.

