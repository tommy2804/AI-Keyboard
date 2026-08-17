import SwiftUI
import UIKit
import KeyboardCore

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Cold Control Center launches must bootstrap the recorder before the
        // AudioRecordingIntent perform() body needs it.
        _ = VoiceDictationController.shared
        IntentDiagnostics.record("app_did_finish_launching")
        return true
    }
}

@main
struct SystemwideAIKeyboardApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        _ = VoiceDictationController.shared
        IntentDiagnostics.record("app_init")
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
