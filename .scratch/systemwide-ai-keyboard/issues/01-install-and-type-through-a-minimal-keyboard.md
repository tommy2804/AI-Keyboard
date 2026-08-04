# 01 — Install and type through a minimal keyboard

**What to build:** Create the smallest complete Systemwide AI Keyboard project that installs a Companion App and embedded keyboard extension, appears in an eligible Writing App, and inserts a visible character through the document proxy. Establish the keyboard session coordinator and its deterministic test seam now so later typing and AI behavior can grow without moving rules into UIKit views.

**Blocked by:** None — can start immediately

**Status:** in-progress

**Implementation note:** The Xcode project, Companion App, embedded UIKit keyboard extension, injected coordinator seam, and deterministic tests are implemented. Device-SDK builds and direct coordinator test execution pass; physical-iPhone installation and Writing App smoke verification remain pending.

- [ ] The new project builds with Xcode 26 or later, uses the iOS 26 SDK or later, and targets iOS 18 or later on iPhone.
- [ ] The project contains a SwiftUI Companion App target and an embedded UIKit custom-keyboard target based on `UIInputViewController`.
- [ ] Both targets have compatible signing, bundle, extension, App Group, and open-access configuration without storing any secret.
- [ ] After installation and enablement, the custom keyboard appears in an eligible Writing App on a physical iPhone.
- [ ] A visible minimal key inserts its documented character through `UITextDocumentProxy`.
- [ ] A next-keyboard control is present when iOS requires it and invokes the public input-mode switching behavior.
- [ ] The keyboard session coordinator accepts an injected document proxy, and a deterministic XCTest proves the key action produces the expected document command.
- [ ] The UIKit view only renders state and forwards actions; it does not own document-mutation rules.
- [ ] KeyboardKit, Firebase, Gemini credentials, Soniox, microphone support, and speculative features are absent from this slice.
