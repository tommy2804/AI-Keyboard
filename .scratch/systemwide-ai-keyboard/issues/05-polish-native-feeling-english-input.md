# 05 — Polish native-feeling English input

**What to build:** Make alphabetic typing credible for daily Private Beta use by adding the expected capitalization, deletion, orientation, appearance, feedback, Unicode, and accessibility behavior around the core delivered in ticket 04.

**Blocked by:** 04 — Type with the alphabetic English keyboard

**Status:** ready-for-agent

- [ ] Double-tapping shift enters a visible caps-lock state and a later shift action exits it predictably.
- [ ] Basic auto-capitalization activates for empty input and after recognized sentence boundaries without overriding caps lock.
- [ ] Holding backspace begins deletion after a deliberate delay, repeats at a bounded cadence, and stops immediately on release or view disappearance.
- [ ] Backspace and replacement calculations preserve extended grapheme clusters such as composed accents and emoji.
- [ ] Portrait and landscape layouts remain usable on compact and large supported iPhone widths without losing case or layout state.
- [ ] Light and dark appearances use semantic colors and maintain readable contrast.
- [ ] Screen-edge keys retain adequate touch targets, and press feedback does not draw outside extension limits.
- [ ] Every key exposes an accurate accessibility label, trait, and selected state where applicable.
- [ ] Shift, caps lock, delete repeat, rotation, appearance, and Unicode behavior have deterministic coordinator or pure-logic tests.
- [ ] Repeated typing, rotation, and deletion do not create unbounded timers, views, retained proxy context, or memory growth.

