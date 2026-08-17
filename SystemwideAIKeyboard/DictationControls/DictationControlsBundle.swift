import SwiftUI
import WidgetKit

@main
struct DictationControlsBundle: WidgetBundle {
    var body: some Widget {
        DictationControlWidget()
        VoiceDictationLiveActivity()
    }
}
