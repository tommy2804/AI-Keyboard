import AppIntents
import KeyboardCore
import SwiftUI
import WidgetKit

/// Control Center tile for the Voice Dictation Session.
///
/// A `ControlWidgetToggle` (not a stateless button) so the tile renders the real
/// session state read from the App Group. A button has no on/off notion, so a
/// working session still looked inactive in Control Center.
struct DictationControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(
            kind: VoicePrototypeConfiguration.dictationControlKind,
            provider: DictationControlValueProvider()
        ) { isActive in
            ControlWidgetToggle(
                "Voice Dictation",
                isOn: isActive,
                action: SetVoiceDictationIntent()
            ) { isOn in
                Label(
                    isOn ? "Listening" : "Voice Dictation",
                    systemImage: isOn ? "mic.fill" : "mic"
                )
            }
        }
        .displayName("Voice Dictation")
        .description("Start or stop a Voice Dictation Session.")
    }
}

struct DictationControlValueProvider: ControlValueProvider {
    /// Shown in the Control Center gallery before any session has run.
    var previewValue: Bool { false }

    func currentValue() async throws -> Bool {
        VoiceDictationSharedStore.loadSnapshot().isActive
    }
}
