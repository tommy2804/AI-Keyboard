# iOS Custom Keyboard Recording and STT Options

Research date: 2026-08-05  
Scope: public iOS APIs and App Store distribution; primary Apple and Soniox sources only.

## Bottom line

A custom keyboard extension still cannot access any microphone, including an external microphone. Full Access adds networking and shared-container capabilities; it does not add microphone access. A keyboard button also cannot legally cold-launch the containing app. Apple states both the technical microphone restriction and the App Review prohibition directly ([App Extension Programming Guide](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/ExtensionOverview.html), [Custom Keyboard guide](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/CustomKeyboard.html), [Full Access](https://developer.apple.com/documentation/uikit/configuring-open-access-for-a-custom-keyboard), [App Review 4.4.1](https://developer.apple.com/app-store/review/guidelines/)). `Speech`, `AVAudioEngine`, Soniox, a different SDK, or a Bluetooth mic cannot remove that sandbox boundary.

There are, however, two production-grade no-app-switch experiences:

1. **Apple Dictation:** let iOS expose its system dictation button beside the custom keyboard, or let the user switch to an Apple keyboard with the Globe key. This is the smoothest and lowest-risk route, but it is Apple STT, not Soniox, and the app cannot intercept the audio.
2. **Custom/Soniox STT through a system recording control:** capture audio in the containing app, expose an iOS `AudioRecordingIntent` through Control Center, the Lock Screen, Action Button, or Siri, keep an explicit Live Activity/recording indicator active, stream audio to Soniox, then send transcript state to the visible keyboard through an App Group. This keeps the user in the current writing app, but the start gesture is a system control rather than the keyboard mic button. Apple documents all of these primitives, but not this exact composition, so it needs a physical-device proof of concept before committing the product to it ([AudioRecordingIntent](https://developer.apple.com/documentation/appintents/audiorecordingintent), [LiveActivityIntent](https://developer.apple.com/documentation/appintents/liveactivityintent), [WidgetKit Controls](https://developer.apple.com/documentation/widgetkit/controls-collection)).

The best product plan is to ship Apple Dictation as a zero-friction fallback and prototype the second route first. Once the companion recorder is active, the on-keyboard mic can become a real push-to-talk/commit control through App Group IPC. It just cannot start a cold or suspended recorder itself.

## Ranked options

Scores are relative to this product: UX 5 is best; feasibility 5 is most proven; review risk is lower when safer. “Coverage” distinguishes systemwide keyboard use from experiences that only work in cooperating apps or on configured devices.

| Rank | Experience | No app switch | Soniox | UX | Feasibility | Review risk | Latency | Effort | Coverage |
|---:|---|:---:|:---:|:---:|:---:|---|---|---|---|
| 1 | Host app integrates an AI Keyboard SDK and records in its own process | Yes | Yes | 5 | 5 | Low | Low | High | Cooperating apps only |
| 2 | iOS system Dictation button alongside the custom keyboard | Yes | No | 5 | 5 | Low | Low | Very low | Where iOS exposes the button |
| 3 | `AudioRecordingIntent` from Action Button + Live Activity + App Group | Yes | Yes | 4.5 | 3 pending PoC | Low–medium | Low | High | Supported/configured iPhones |
| 4 | `AudioRecordingIntent` from Control Center or Lock Screen control | Yes | Yes | 4 | 3 pending PoC | Low–medium | Low | High | iOS 18+ after one-time setup |
| 5 | Explicitly pre-started companion recording; keyboard controls segments by App Group | During the active session | Yes | 3.5 | 4 | Medium | Low | High | Systemwide until interrupted/killed |
| 6 | Globe key to Apple keyboard, then Apple Dictation | Yes | No | 3 | 5 | Low | Low | Very low | Systemwide where custom keyboards work |
| 7 | System Voice Control | Yes | No | 2.5 | 5 | Low | Low | None | User-configured accessibility mode |
| 8 | Manual companion-app dictation and return | No | Yes | 1 | 5 | Low | Low | Medium | Systemwide with a round trip |

The host-integrated SDK is ranked first for pure UX, but it cannot satisfy a systemwide keyboard promise unless major writing apps voluntarily integrate it. For the actual systemwide Soniox product, ranks 3 and 4 are the strongest compliant options.

## Recommended custom/Soniox architecture

### Start and stop without leaving the writing app

- During onboarding in the containing app, request microphone permission, obtain explicit permission to send voice/transcript data to Soniox, and help the user add the app’s Control Center control or App Shortcut. Action Button and Back Tap can be optional accelerators. Apple allows controls in Control Center, on the Lock Screen, and on the Action Button; Shortcuts can also run from the Action Button or Back Tap ([Controls](https://developer.apple.com/documentation/widgetkit/controls-collection), [Action Button shortcuts](https://support.apple.com/guide/shortcuts/apdfea15680b/ios), [Back Tap shortcuts](https://support.apple.com/en-au/guide/shortcuts/apd897693606/ios)).
- Implement the recording operation as an `AudioRecordingIntent`. Apple defines it specifically for starting, stopping, or changing audio recording. It must start and keep a Live Activity active for the recording duration; otherwise iOS stops the recording. `LiveActivityIntent` can launch the app process without opening its UI, and Apple explicitly gives a Control Center control as an example ([AudioRecordingIntent](https://developer.apple.com/documentation/appintents/audiorecordingintent), [LiveActivityIntent](https://developer.apple.com/documentation/appintents/liveactivityintent)).
- Treat cold-start/background microphone activation as the first PoC gate. Apple documents the individual APIs, but does not publish a complete example combining `AudioRecordingIntent`, background AVAudio capture, live cloud STT, an App Group, and a custom keyboard.
- While recording is active, use the Live Activity/Dynamic Island for unambiguous state and stop/pause/resume controls. Interactive Live Activity buttons can run intents without opening the app ([ActivityKit](https://developer.apple.com/documentation/activitykit), [Live Activity interactivity](https://developer.apple.com/documentation/widgetkit/adding-interactivity-to-widgets-and-live-activities)). A Live Activity is a companion control/status surface, not a way to place microphone access inside the keyboard.

### Capture and transcribe in the containing app

- Configure the app’s `AVAudioSession` for recording and enable the `audio` background mode. Apple explicitly says an active recording can continue after the app transitions to the background when that mode is present; microphone permission is still mandatory ([record category](https://developer.apple.com/documentation/avfaudio/avaudiosession/category-swift.struct/record), [AVAudioRecorder](https://developer.apple.com/documentation/avfaudio/avaudiorecorder), [NSMicrophoneUsageDescription](https://developer.apple.com/documentation/bundleresources/information-property-list/nsmicrophoneusagedescription)).
- Capture PCM using `AVAudioEngine` or `AVAudioRecorder` in the app process. `Speech` and Soniox consume supplied audio; neither framework grants microphone access. For example, `SFSpeechAudioBufferRecognitionRequest` starts empty and requires the app to append captured buffers ([Speech request](https://developer.apple.com/documentation/speech/sfspeechaudiobufferrecognitionrequest), [AVAudioEngine input](https://developer.apple.com/documentation/avfaudio/avaudioengine/inputnode)).
- The containing app should own both audio capture and the Soniox connection. Sending raw audio through the shared container to the keyboard would add latency, disk/IPC churn, and extension-lifecycle risk for no benefit.

### Deliver transcript to the keyboard

- Use an App Group, not the general pasteboard. Apple describes App Groups as the same-team mechanism for shared containers and IPC between an app and extension; general-pasteboard reads may notify or prompt the user, and Apple recommends App Groups for same-team sharing ([App Groups](https://developer.apple.com/documentation/xcode/configuring-app-groups/), [UIPasteboard](https://developer.apple.com/documentation/uikit/uipasteboard)).
- Publish small, atomic session snapshots such as `{sessionID, revision, state, finalText, partialText}`. The keyboard can display provisional text in its own UI, but should normally insert only finalized segments through `textDocumentProxy.insertText`; Soniox provisional tokens can change or disappear ([Soniox realtime behavior](https://soniox.com/docs/stt/rt/real-time-transcription), [keyboard text insertion](https://developer.apple.com/documentation/uikit/handling-text-interactions-in-custom-keyboards)).
- Use a lightweight notification/IPC signal plus bounded polling while the keyboard is visible. Persist enough revision state to recover if either process is recreated. App Groups provide shared containers and several IPC mechanisms, but they do not themselves launch a suspended app.
- A non-Full-Access keyboard can read the containing app’s shared container, while Full Access enables keyboard writes and network use. Therefore transcript-only app-to-keyboard flow may work without Full Access, but keyboard-to-app start/stop commands require Full Access and must be proven on devices ([Full Access](https://developer.apple.com/documentation/uikit/configuring-open-access-for-a-custom-keyboard)).
- If the keyboard disappears, loses the current field, or is replaced by a secure/system keyboard, it cannot keep inserting into that document. Retain the finalized session transiently and offer Insert when the keyboard next appears; never assume the original cursor still exists.

### What an already-running background companion can do

**Technically yes:** if the user started a legitimate recording in the app foreground—or the recording intent successfully started it—and the audio session remains active with the background audio mode, the app can continue microphone capture, Soniox streaming, and App Group publication while another app owns the screen. The visible keyboard can read those updates and insert text.

**It is not a durable wake mechanism:** an App Group command does not cold-launch or wake a suspended/terminated companion. A force quit, restart, memory termination, audio interruption, call, route change, or revoked permission can end the path. The keyboard must show an honest “Recorder inactive” state and route the user to the system control or Apple Dictation fallback.

**Do not keep the app secretly “armed”:** continuous microphone capture merely to prevent suspension would consume battery and create an always-on orange recording indicator. Apple requires explicit consent and a clear visible/audible indication for recording, and background modes may only be used for their intended purposes ([App Review 2.5.4 and 2.5.14](https://developer.apple.com/app-store/review/guidelines/)). A finite, user-started dictation session is much safer than an indefinite listener. Silent audio, fake playback, or an idle WebSocket does not create a legitimate background entitlement.

## Apple Dictation fallback

Apple says Dictation works anywhere the user can type and keeps the keyboard open while dictating ([iPhone Dictation](https://support.apple.com/guide/iphone/dictate-text-iph2c0651d2/ios)). Current keyboard documentation says iOS may automatically show a system dictation button, for example on Face ID phones. Leave `hasDictationKey` false unless the product truly provides a working custom voice path; setting it true suppresses that system affordance ([keyboard interface](https://developer.apple.com/documentation/uikit/configuring-a-custom-keyboard-interface), [`hasDictationKey`](https://developer.apple.com/documentation/uikit/uiinputviewcontroller/hasdictationkey)).

If the system mic does not appear, the required input-mode/Globe key can switch to another enabled keyboard. Apple only exposes “next” or the input-mode list—there is no API to jump directly to Apple Dictation or choose a particular enabled keyboard ([UIInputViewController](https://developer.apple.com/documentation/uikit/uiinputviewcontroller), [Custom Keyboard guide](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/CustomKeyboard.html)).

This provides excellent UX and low review risk, but the product cannot route Apple Dictation audio to Soniox, customize its recognition, receive its partial-token stream, or guarantee the system mic’s presence on every layout/device. The keyboard can only observe the resulting document context like other inserted text and apply later writing improvements.

## Why the apparent loopholes do not solve it

| Workaround | Technical result | Production verdict |
|---|---|---|
| Direct `AVAudioSession`, `AVAudioEngine`, `AVAudioRecorder`, Speech framework, Soniox, or another SDK inside the keyboard | The extension still has no microphone and cannot perform long-running background work. Speech/STT APIs require audio supplied by a permitted capture process. | **Impossible.** Full Access does not change it. |
| External/Bluetooth/USB/AirPods microphone | It changes the audio route, not the process entitlement. The keyboard still cannot open any input route. | **Impossible inside the keyboard.** A separate app or hardware STT device must own capture. |
| Keyboard opens companion with a URL scheme, universal link, responder-chain trick, or `NSExtensionContext.open` | URL routing does not override extension-point rules. Apple’s extension guide does not list keyboards as supporting containing-app opens, and App Review 4.4.1 expressly forbids keyboards from launching apps other than Settings. | **Reject/avoid.** Private/responder-chain variants add 2.5.1 risk. |
| Background companion waiting for App Group command | Works only while the companion already has legitimate runtime. Shared storage/IPC is not a wake entitlement. | **Useful only after a recording session is active.** |
| Live Activity / Dynamic Island alone | Displays state and runs intents; it does not capture audio or place UI inside a keyboard. | **Use with the recording intent, not alone.** |
| Generic notification action | A background action gets limited handling; a foreground action explicitly opens the app. It grants no continuous microphone entitlement. | **Stop/update helper at most; not a cold-start recorder.** ([notifications](https://developer.apple.com/documentation/usernotifications/handling-notifications-and-notification-related-actions), [foreground action](https://developer.apple.com/documentation/usernotifications/unnotificationactionoptions/foreground)) |
| CallKit, VoIP, or VoIP PushKit | Can support background audio for a real call. Apple defines these APIs for actual VoIP calling and requires incoming VoIP pushes to report calls. A fake call creates misleading system call UI. | **Noncompliant for STT.** ([CallKit](https://developer.apple.com/documentation/callkit), [PushKit VoIP](https://developer.apple.com/documentation/pushkit/responding-to-voip-notifications-from-pushkit)) |
| Push to Talk framework | Can activate the app and mic in the background from system UI or a supported accessory, but is explicitly for walkie-talkie communication channels between participants. | **Technically powerful, wrong purpose for standalone STT; high rejection risk.** ([Push to Talk](https://developer.apple.com/documentation/pushtotalk/creating-a-push-to-talk-app/), [WWDC22](https://developer.apple.com/videos/play/wwdc2022/10117/)) |
| ReplayKit / Broadcast Upload / ScreenCaptureKit | Captures or broadcasts screen plus app/microphone audio through conspicuous system capture UI. ReplayKit broadcast APIs are deprecated; repurposing screen capture solely to obtain mic audio exposes far more private data than needed. | **Do not ship.** Wrong API purpose under 2.5.1/2.5.4 and severe privacy risk. ([ReplayKit](https://developer.apple.com/documentation/replaykit), [broadcast picker](https://developer.apple.com/documentation/replaykit/rpsystembroadcastpickerview)) |
| Audio Unit extension | Generates or transforms streams supplied by an audio host. Each extension has one extension point; an Audio Unit is not a microphone service for another keyboard extension. | **Not applicable.** ([App extension types](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/)) |
| Accessibility/private automation | The app cannot use accessibility privileges to drive other apps or invoke private system dictation. User-enabled Voice Control can dictate systemwide, but the product cannot control or brand it. | **System fallback only.** ([Voice Control](https://support.apple.com/guide/iphone/use-voice-control-iph2c21a3c88/ios)) |
| General pasteboard | Can transport text but does not wake the app, capture audio, or insert without keyboard code. Programmatic cross-app reads can prompt/notify users. | **Use App Group instead.** |
| Second device or hardware STT keyboard | A separate watch/phone/accessory can capture and send a transcript. A Bluetooth HID device that performs STT can inject keystrokes independently. | **Possible as a different hardware/multi-device product, not an iPhone keyboard fix.** |

## Host-app-integrated SDK option

For an app that integrates the product’s SDK, audio capture runs in that host app’s normal process, so the host can request microphone permission, show a recording UI, stream to Soniox, and insert directly into its own text field. This is the only route to a true in-keyboard mic tap with no system-control setup and custom STT. It is App Store-safe when transparent, fast, and reliable—but only in partner apps. WhatsApp, Messages, Mail, Notes, and other unmodified apps will not gain it.

This can be a valuable B2B offering or the architecture inside the companion app’s own editor, but it cannot replace the systemwide keyboard strategy.

## Soniox implementation facts

- Real-time STT uses `wss://stt-rt.soniox.com/transcribe-websocket`. Send a JSON configuration first, binary audio frames afterward, and consume JSON tokens with `is_final`; an empty frame ends the stream ([WebSocket API](https://soniox.com/docs/api-reference/stt/websocket-api)).
- Soniox’s official SDK list currently includes Python, Node, Web, React, and React Native—not native Swift. Native iOS should use Apple’s `URLSessionWebSocketTask` or Network framework directly ([Soniox SDKs](https://soniox.com/docs/sdk), [URLSessionWebSocketTask](https://developer.apple.com/documentation/foundation/urlsessionwebsockettask)).
- Do not embed a permanent Soniox API key. The backend should mint a short-lived `transcribe_websocket` temporary key; Soniox recommends direct client-to-WebSocket streaming with that temporary key for lowest latency ([direct stream](https://soniox.com/docs/guides/direct-stream)). This requirement means the current specification’s “no custom backend” constraint must change if Soniox ships.
- English (`en`) and Hebrew (`he`) are supported in both real-time and async STT ([supported languages](https://soniox.com/docs/stt/concepts/supported-languages)).
- Soniox states it does not train on audio/transcripts, does not retain them unless a storage-capable service is explicitly selected, and excludes raw audio/transcript content from logs. It still records usage metadata and remains a third party receiving highly sensitive content ([Soniox security and privacy](https://soniox.com/docs/security-and-privacy)).

## App Review and privacy requirements

- **Recording transparency:** request explicit consent and show a clear visual and/or audible recording indication. The Live Activity and iOS microphone indicator help but do not replace clear in-product state and stop controls ([App Review 2.5.14](https://developer.apple.com/app-store/review/guidelines/)).
- **Third-party AI consent:** clearly identify Soniox, what audio/transcript data is sent, where it is used, and obtain explicit permission before transmission. Apple now calls out sharing with third-party AI specifically ([App Review 5.1.2](https://developer.apple.com/app-store/review/guidelines/)).
- **Purpose and minimization:** store no raw audio or transcript beyond the active task unless the user explicitly chooses it. Document retention/deletion, withdrawal of consent, and failure behavior. Apple’s Full Access guidance says keyboard voice data should not be retained beyond what is needed to return text or provide an explained feature ([Full Access](https://developer.apple.com/documentation/uikit/configuring-open-access-for-a-custom-keyboard)).
- **Keyboard independence:** the keyboard must remain useful without Full Access/network and may collect activity only to improve on-device keyboard functionality under 4.4.1. Voice can be an optional capability; basic typing must still work.
- **Unavailable contexts:** secure fields and phone-pad fields replace custom keyboards, and any host app may reject custom keyboards entirely ([keyboard interface](https://developer.apple.com/documentation/uikit/configuring-a-custom-keyboard-interface)). Never promise universal availability.
- **Review notes:** explain the `AudioRecordingIntent`, background audio mode, Live Activity, App Group handoff, Soniox data flow, and why each background capability is necessary. Give App Review exact steps to test both Action Button/Control Center and the fallback.

## Prototype decision gates

Before changing the production architecture, build a narrow physical-device spike and require all of the following:

1. A Control Center control can cold-run the recording intent without foregrounding the app, with already-granted microphone permission.
2. The intent starts the required Live Activity and an `AVAudioEngine` microphone tap, and the capture remains live while Notes, Messages, Safari, and a third-party app are foreground.
3. Soniox partial/final tokens reach the keyboard through the App Group with acceptable end-to-end latency.
4. Finalized segments insert safely through `textDocumentProxy`; cursor changes, keyboard dismissal, secure fields, interruption, app termination, and network loss fail closed without deleting user text.
5. Action Button, Control Center, Lock Screen, and Siri start/stop behavior is understandable without an app switch. The on-keyboard mic clearly distinguishes “recorder inactive,” “ready,” “listening,” “finalizing,” and “failed.”
6. A TestFlight/App Review consultation confirms that the background recording and recording intent match the disclosed core function.

If gate 1 fails on supported OS/device versions, the honest choices are Apple Dictation, a pre-started finite companion session, partner-app SDK integration, or accepting an app round trip. There is no compliant direct-keyboard microphone fallback.
