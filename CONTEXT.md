# Systemwide AI Keyboard

This context describes a writing keyboard that works across eligible iOS apps and offers optional AI-assisted rewriting.

## Language

**Systemwide AI Keyboard**:
The user-selected keyboard used for ordinary text entry and AI-assisted writing across eligible iOS apps.
_Avoid_: Keyboard app, Soniox keyboard

**Functional Bilingual Keyboard**:
The ordinary English and Hebrew typing capability within the Systemwide AI Keyboard, including letters, English capitalization, numbers, symbols, punctuation, repeated deletion, and common email and URL adaptations.
_Avoid_: Functional English Keyboard, minimal keyboard, AI panel

**Keyboard Language**:
The active English or Hebrew alphabetic layout within the Systemwide AI Keyboard. It is distinct from another keyboard installed in iOS.
_Avoid_: iOS keyboard, input mode

**Local Mode**:
The keyboard's operating mode when Full Access is unavailable. Ordinary typing and Spelling Suggestions remain available, and no draft text leaves the device.
_Avoid_: Disabled keyboard, offline failure

**Companion App**:
The installed app where the user completes onboarding and configures the Systemwide AI Keyboard.
_Avoid_: Main app, host app

**Writing App**:
The eligible iOS app containing the text field currently receiving input from the Systemwide AI Keyboard.
_Avoid_: Host app, client app

**Writing Suggestion**:
An alternative wording proposed to improve a user's draft while preserving its intended meaning.
_Avoid_: Autocorrect, correction

**Grammar Suggestion**:
A Writing Suggestion that corrects grammar, spelling, and punctuation while preserving wording and tone wherever possible.
_Avoid_: Rewrite, restyle

**Clarity Suggestion**:
A Writing Suggestion that improves readability and phrasing while preserving the draft's meaning and tone.
_Avoid_: Grammar correction, tone change

**Spelling Suggestion**:
An on-device alternative for the current English word that changes text only when the user taps it.
_Avoid_: Autocorrect, Writing Suggestion

**Expired Suggestion**:
A Writing Suggestion whose source Draft Excerpt no longer matches the text currently exposed by the Writing App. It may be copied but must not replace text automatically.
_Avoid_: Stale response, invalid correction

**Improvement Request**:
The user's explicit authorization to submit a draft excerpt for Writing Suggestions.
_Avoid_: Fix, automatic correction

**Draft Excerpt**:
The text submitted by an Improvement Request: the user's selection when one exists, otherwise all surrounding text that the Writing App exposes at the cursor. A Draft Excerpt is not guaranteed to contain the entire input field.
_Avoid_: Current text, full document

**Ephemeral Content**:
A Draft Excerpt or Writing Suggestion that exists only while its Improvement Request or visible result is active and is never persisted by the product.
_Avoid_: History, saved rewrite

**Content-Free Telemetry**:
Operational measurements that never contain Draft Excerpts, Writing Suggestions, individual keystrokes, or reconstructed user text.
_Avoid_: Prompt logs, content analytics

**Private Beta**:
The invitation-only release used by external testers before the Systemwide AI Keyboard is offered publicly.
_Avoid_: Prototype, public launch
