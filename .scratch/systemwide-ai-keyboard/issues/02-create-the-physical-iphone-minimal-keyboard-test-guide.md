# 02 — Create the physical-iPhone minimal keyboard test guide

**What to build:** Create a project-specific, step-by-step guide that lets the user open the project, install the Companion App on a physical iPhone, enable the minimal Systemwide AI Keyboard, switch to it in Notes, and verify the character delivered by ticket 01. This ticket creates documentation only and must not change keyboard behavior.

**Blocked by:** 01 — Install and type through a minimal keyboard

**Status:** ready-for-agent

- [ ] The guide lists the required Mac, Xcode, Apple development account, cable or wireless connection, supported iPhone, and supported iOS prerequisites.
- [ ] The guide explains how to open the project, choose the Companion App scheme, select the connected iPhone, configure the development team, and resolve bundle-signing prompts.
- [ ] The guide explains iPhone trust and Developer Mode steps, including the restart or confirmation flow when iOS requires it.
- [ ] The guide shows how to build and install the Companion App and states the expected successful result.
- [ ] The guide gives exact iOS Settings navigation for adding the custom keyboard and distinguishes enabling the keyboard from granting Full Access.
- [ ] The guide states that Full Access and Firebase setup are not required to test the ticket 01 minimal key.
- [ ] The guide shows how to open Notes, focus an editable field, switch keyboards with the globe control, tap the minimal key, and recognize the expected inserted character.
- [ ] The guide verifies the next-keyboard control returns to another enabled keyboard.
- [ ] A troubleshooting section covers missing schemes, signing failures, untrusted developer messages, disabled Developer Mode, missing keyboard entries, extension not appearing, and the system keyboard replacing custom keyboards in restricted fields.
- [ ] The instructions are checked against the actual project names, schemes, bundle configuration, and minimal-key behavior produced by ticket 01.

