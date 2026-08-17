import Foundation

/// Tiny breadcrumb writer so Control Center intent delivery can be proven
/// even when the recorder never starts.
///
/// Writes to App Group (shared with Companion) and, when running in the app
/// process, also to the app's standard defaults as a fallback.
public enum IntentDiagnostics {
    public static func record(_ message: String) {
        let line = "\(ISO8601DateFormatter().string(from: Date())) | intent | \(message)"

        if let defaults = VoicePrototypeConfiguration.appGroupDefaults() {
            defaults.set(line, forKey: VoiceSharedKeys.lastDiagnosticLine)
            defaults.synchronize()
        }

        // Also drop a file — survives some UserDefaults flushes and is easy to verify.
        if let url = VoicePrototypeConfiguration.appGroupContainerURL()?
            .appendingPathComponent("voice-last-diagnostic.txt") {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }

        UserDefaults.standard.set(line, forKey: "voice.diagnostics.lastLine.fallback")
        UserDefaults.standard.set(message, forKey: "voice.lastOutcome")
        UserDefaults.standard.synchronize()

        #if DEBUG
        print(line)
        #endif
    }
}
