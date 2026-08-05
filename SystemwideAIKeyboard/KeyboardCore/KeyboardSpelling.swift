import Foundation

/// The word the cursor currently sits in, taken from the text before it.
///
/// `length` is carried in `deleteBackward()` calls rather than characters,
/// because a grapheme cluster can need several — the same unit the deletion
/// helpers already speak in. That is what makes replacement safe for composed
/// accents and emoji rather than leaving half a cluster behind.
public struct KeyboardCurrentWord: Equatable {
    /// The word's text, exactly as it appears in the document.
    public let text: String
    /// How many `deleteBackward()` calls remove exactly this word.
    public let deleteBackwardCount: Int

    public init(text: String, deleteBackwardCount: Int) {
        self.text = text
        self.deleteBackwardCount = deleteBackwardCount
    }
}

/// Finds the English word the cursor is currently inside.
///
/// Only the text *before* the cursor is consulted, because that is the one
/// side every Writing App exposes. A word the user is still typing therefore
/// ends at the cursor, which is exactly the word Spelling Suggestions are for.
public enum KeyboardWordBoundary {
    /// Characters that belong inside a word rather than ending it.
    ///
    /// An apostrophe joins contractions and possessives ("don't", "user's") and
    /// a hyphen joins compounds ("well-known"). Both are word-internal to
    /// `UITextChecker`, so splitting on them here would ask it to check a
    /// fragment it would reject.
    private static let wordJoiners: Set<Character> = ["'", "\u{2019}", "-"]

    /// The word immediately before the cursor, or `nil` when there is none.
    ///
    /// Returns `nil` when the Writing App withholds context, when the cursor
    /// follows whitespace or punctuation, and when the run before the cursor
    /// holds no letters at all — a bare "123" or "..." is not a word to check.
    public static func currentWord(before context: String?) -> KeyboardCurrentWord? {
        guard let context, !context.isEmpty else { return nil }

        var clusters: [Character] = []
        var deleteBackwardCount = 0

        for character in context.reversed() {
            guard isWordCharacter(character) else { break }
            clusters.append(character)
            deleteBackwardCount += String(character).unicodeScalars.count
        }

        guard !clusters.isEmpty else { return nil }

        let text = String(clusters.reversed())
        // A run of joiners or digits alone is not a word worth checking.
        guard text.contains(where: { $0.isLetter }) else { return nil }

        return KeyboardCurrentWord(text: text, deleteBackwardCount: deleteBackwardCount)
    }

    private static func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || wordJoiners.contains(character)
    }
}

/// Produces on-device alternatives for a word.
///
/// Injected so the coordinator can be tested without `UITextChecker`, which is
/// UIKit-only. The real implementation lives in the keyboard extension.
///
/// Implementations must be local: this seam never reaches the network, which is
/// what keeps Spelling Suggestions available in Local Mode.
///
/// Main-actor isolated to match the coordinator that drives it, and because
/// `UITextChecker` — the real implementation's engine — is itself isolated.
@MainActor
public protocol KeyboardSpellingProvider: AnyObject {
    /// Alternatives for `word`, best first. Returns an empty array when the
    /// word is already correct or nothing useful can be offered.
    func candidates(for word: String) -> [String]
}

/// The Spelling Suggestions currently on offer, and the word they came from.
///
/// The source word is carried alongside the candidates because applying one
/// must first confirm the document still holds that exact word. Without it a
/// candidate produced for an earlier word could overwrite a later one.
public struct KeyboardSpellingState: Equatable {
    /// The word the candidates were produced for.
    public let sourceWord: String
    /// Up to three alternatives, best first.
    public let candidates: [String]

    public init(sourceWord: String, candidates: [String]) {
        self.sourceWord = sourceWord
        self.candidates = candidates
    }
}

/// How many Spelling Suggestions the top row can show at once.
public let keyboardMaximumSpellingCandidates = 3
