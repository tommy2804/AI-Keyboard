import ActivityKit
import Foundation

/// Live Activity payload for an in-progress Voice Dictation Session.
public struct VoiceDictationAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var presentation: VoiceDictationPresentation
        public var frameCount: Int
        public var failureReason: VoiceDictationFailureReason?
        public var revision: Int

        public init(
            presentation: VoiceDictationPresentation,
            frameCount: Int,
            failureReason: VoiceDictationFailureReason? = nil,
            revision: Int
        ) {
            self.presentation = presentation
            self.frameCount = frameCount
            self.failureReason = failureReason
            self.revision = revision
        }
    }

    public var sessionID: String

    public init(sessionID: String) {
        self.sessionID = sessionID
    }
}
