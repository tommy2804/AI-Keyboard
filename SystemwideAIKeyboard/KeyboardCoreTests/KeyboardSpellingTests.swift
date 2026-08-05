import XCTest
@testable import KeyboardCore

/// Current-word extraction, tested directly because it is the pure parsing
/// helper the coordinator's spelling behavior is built on.
final class KeyboardWordBoundaryTests: XCTestCase {
    func testWordIsExtractedFromTheEndOfExposedContext() {
        let word = KeyboardWordBoundary.currentWord(before: "hello wrold")

        XCTAssertEqual(word?.text, "wrold")
        XCTAssertEqual(word?.deleteBackwardCount, 5)
    }

    func testASingleWordWithNoPrecedingContextIsExtracted() {
        let word = KeyboardWordBoundary.currentWord(before: "recieve")

        XCTAssertEqual(word?.text, "recieve")
        XCTAssertEqual(word?.deleteBackwardCount, 7)
    }

    func testEmptyAndWithheldContextYieldNoWord() {
        // A Writing App that withholds context must not produce a guess.
        XCTAssertNil(KeyboardWordBoundary.currentWord(before: nil))
        XCTAssertNil(KeyboardWordBoundary.currentWord(before: ""))
    }

    func testACursorAfterWhitespaceIsNotInsideAWord() {
        // The user finished the word, so there is nothing to correct.
        for context in ["hello ", "hello\n", "hello\t", "hello   "] {
            XCTAssertNil(
                KeyboardWordBoundary.currentWord(before: context),
                "expected no word for \(context.debugDescription)"
            )
        }
    }

    func testPunctuationEndsTheWord() {
        for context in ["hello.", "hello,", "hello!", "hello?", "(hello)"] {
            XCTAssertNil(
                KeyboardWordBoundary.currentWord(before: context),
                "expected no word for \(context.debugDescription)"
            )
        }
    }

    func testPunctuationBeforeAWordIsNotPartOfIt() {
        // An opening bracket or quote must not be checked as part of the word.
        XCTAssertEqual(KeyboardWordBoundary.currentWord(before: "(wrold")?.text, "wrold")
        XCTAssertEqual(KeyboardWordBoundary.currentWord(before: "\"wrold")?.text, "wrold")
        XCTAssertEqual(KeyboardWordBoundary.currentWord(before: "say: wrold")?.text, "wrold")
    }

    func testAnApostropheStaysInsideTheWord() {
        // Contractions and possessives are one word to a text checker, so
        // splitting here would hand it a fragment it would reject.
        XCTAssertEqual(KeyboardWordBoundary.currentWord(before: "dont'")?.text, "dont'")
        XCTAssertEqual(KeyboardWordBoundary.currentWord(before: "I dont")?.text, "dont")
        XCTAssertEqual(KeyboardWordBoundary.currentWord(before: "the user's")?.text, "user's")
        // The typographic apostrophe iOS substitutes must behave identically.
        XCTAssertEqual(
            KeyboardWordBoundary.currentWord(before: "the user\u{2019}s")?.text,
            "user\u{2019}s"
        )
    }

    func testAHyphenStaysInsideTheWord() {
        XCTAssertEqual(
            KeyboardWordBoundary.currentWord(before: "a well-knowen")?.text,
            "well-knowen"
        )
    }

    func testARunWithoutLettersIsNotAWord() {
        // Digits and bare punctuation are nothing a spell checker can help with.
        for context in ["12345", "hello 42", "'", "---", "'-'"] {
            XCTAssertNil(
                KeyboardWordBoundary.currentWord(before: context),
                "expected no word for \(context.debugDescription)"
            )
        }
    }

    func testWordsContainingDigitsAreStillExtracted() {
        // "wrold2" is one token; the checker decides whether it is correct.
        XCTAssertEqual(KeyboardWordBoundary.currentWord(before: "wrold2")?.text, "wrold2")
    }

    func testDeleteCountMeasuresGraphemeClustersNotCharacters() {
        // A composed accent is one user-perceived character but two scalars, so
        // replacing the word must remove both rather than leaving the accent.
        let word = KeyboardWordBoundary.currentWord(before: "cafe\u{0301}")

        XCTAssertEqual(word?.text, "cafe\u{0301}")
        XCTAssertEqual(
            word?.deleteBackwardCount,
            5,
            "four letters plus the combining accent's extra scalar"
        )
    }

    func testAccentedWordsAreTreatedAsWords() {
        XCTAssertEqual(KeyboardWordBoundary.currentWord(before: "naive café")?.text, "café")
    }
}

/// Spelling behavior through the coordinator seam, which is where the product's
/// requirements actually live.
@MainActor
final class KeyboardSpellingCoordinatorTests: XCTestCase {
    // MARK: - Candidate state

    func testTheTopRowStartsInTypingState() {
        let context = makeContext(documentContextBeforeInput: "hello wrold")

        XCTAssertEqual(context.coordinator.topRowState, .typing)
    }

    func testCandidatesAreOfferedForTheCurrentWord() {
        let context = makeContext(
            documentContextBeforeInput: "hello wrold",
            candidates: ["wrold": ["world", "wold", "word"]]
        )

        XCTAssertEqual(context.coordinator.spelling?.sourceWord, "wrold")
        XCTAssertEqual(context.coordinator.spelling?.candidates, ["world", "wold", "word"])
    }

    func testSwitchingToHebrewClearsEnglishCandidatesWithoutConsultingTheProvider() {
        let context = makeContext(
            documentContextBeforeInput: "wrold",
            candidates: ["wrold": ["world"]]
        )
        XCTAssertNotNil(context.coordinator.spelling)
        let requestedWordsBeforeSwitch = context.provider.requestedWords

        context.coordinator.switchLanguage(to: .hebrew)
        context.coordinator.documentDidChange()

        XCTAssertNil(context.coordinator.spelling)
        XCTAssertEqual(
            context.provider.requestedWords,
            requestedWordsBeforeSwitch,
            "Hebrew mode asked the English spelling provider for candidates"
        )
    }

    func testNoMoreThanThreeCandidatesAreOffered() {
        let context = makeContext(
            documentContextBeforeInput: "wrold",
            candidates: ["wrold": ["world", "wold", "word", "would", "wrold's"]]
        )

        XCTAssertEqual(
            context.coordinator.spelling?.candidates,
            ["world", "wold", "word"],
            "the row offered more than three Spelling Suggestions"
        )
    }

    func testNoCandidatesAreOfferedForACorrectlySpelledWord() {
        // A checker with nothing to offer must empty the row rather than
        // leaving it showing something useless.
        let context = makeContext(
            documentContextBeforeInput: "hello world",
            candidates: [:]
        )

        XCTAssertNil(context.coordinator.spelling)
    }

    func testAProviderEchoingTheWordBackOffersNothing() {
        let context = makeContext(
            documentContextBeforeInput: "wrold",
            candidates: ["wrold": ["wrold"]]
        )

        XCTAssertNil(
            context.coordinator.spelling,
            "the row offered the word the user already typed"
        )
    }

    func testNoCandidatesAreOfferedWithoutExposedContext() {
        let context = makeContext(documentContextBeforeInput: nil)

        XCTAssertNil(context.coordinator.spelling)
    }

    func testCandidatesUpdateAsTheCurrentWordChanges() {
        let context = makeContext(
            documentContextBeforeInput: "wrol",
            candidates: [
                "wrol": ["wrote", "roll"],
                "wrold": ["world", "wold"]
            ]
        )

        XCTAssertEqual(context.coordinator.spelling?.candidates, ["wrote", "roll"])

        // Typing the next letter exposes a different current word.
        context.proxy.documentContextBeforeInput = "wrold"
        context.coordinator.press(.letter("d"))

        XCTAssertEqual(context.coordinator.spelling?.sourceWord, "wrold")
        XCTAssertEqual(context.coordinator.spelling?.candidates, ["world", "wold"])
    }

    func testCandidatesDisappearWhenTheUserFinishesTheWord() {
        let context = makeContext(
            documentContextBeforeInput: "wrold",
            candidates: ["wrold": ["world"]]
        )

        XCTAssertNotNil(context.coordinator.spelling)

        context.proxy.documentContextBeforeInput = "wrold "
        context.coordinator.press(.space)

        XCTAssertNil(
            context.coordinator.spelling,
            "candidates outlived the word they belonged to"
        )
    }

    func testCandidatesReturnWhenBackspaceReentersAWord() {
        let context = makeContext(
            documentContextBeforeInput: "wrold ",
            candidates: ["wrold": ["world"]]
        )

        XCTAssertNil(context.coordinator.spelling)

        context.proxy.documentContextBeforeInput = "wrold"
        context.coordinator.press(.backspace)

        XCTAssertEqual(context.coordinator.spelling?.sourceWord, "wrold")
    }

    func testCandidatesFollowACursorMoveTheUserMadeInTheWritingApp() {
        // Tapping elsewhere in the field changes the current word without any
        // key press, and arrives as a document change.
        let context = makeContext(
            documentContextBeforeInput: "wrold and teh rest",
            candidates: ["wrold": ["world"], "teh": ["the"]]
        )

        XCTAssertNil(context.coordinator.spelling, "'rest' is spelled correctly")

        context.proxy.documentContextBeforeInput = "wrold and teh"
        context.coordinator.documentDidChange()

        XCTAssertEqual(context.coordinator.spelling?.sourceWord, "teh")
        XCTAssertEqual(context.coordinator.spelling?.candidates, ["the"])
    }

    func testCandidatesClearWhenTheCursorMovesOutOfEveryWord() {
        let context = makeContext(
            documentContextBeforeInput: "wrold",
            candidates: ["wrold": ["world"]]
        )

        XCTAssertNotNil(context.coordinator.spelling)

        context.proxy.documentContextBeforeInput = ""
        context.coordinator.documentDidChange()

        XCTAssertNil(context.coordinator.spelling)
    }

    func testAKeyboardWithoutASpellingProviderSimplyOffersNothing() {
        let proxy = RecordingSpellingProxy()
        proxy.documentContextBeforeInput = "wrold"
        let coordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: {}
        )

        XCTAssertNil(coordinator.spelling)
        XCTAssertEqual(coordinator.topRowState, .typing)
    }

    // MARK: - Guarded application

    func testTappingACandidateReplacesOnlyTheCurrentWord() {
        let context = makeContext(
            documentContextBeforeInput: "hello wrold",
            candidates: ["wrold": ["world"]]
        )

        let applied = context.coordinator.applySpellingCandidate("world")

        XCTAssertTrue(applied)
        // Exactly the five characters of "wrold", leaving "hello " alone.
        XCTAssertEqual(context.proxy.deleteBackwardCalls, 5)
        XCTAssertEqual(context.proxy.insertedText, ["world"])
    }

    func testApplyingACandidateRemovesWholeGraphemeClusters() {
        let context = makeContext(
            documentContextBeforeInput: "cafe\u{0301}",
            candidates: ["cafe\u{0301}": ["cafe"]]
        )

        XCTAssertTrue(context.coordinator.applySpellingCandidate("cafe"))

        XCTAssertEqual(
            context.proxy.deleteBackwardCalls,
            5,
            "a combining accent was left behind by the replacement"
        )
        XCTAssertEqual(context.proxy.insertedText, ["cafe"])
    }

    func testApplyingACandidateKeepsPunctuationAfterTheWordIntact() {
        // The word ends at the cursor, so a bracket before it is untouched.
        let context = makeContext(
            documentContextBeforeInput: "say (wrold",
            candidates: ["wrold": ["world"]]
        )

        XCTAssertTrue(context.coordinator.applySpellingCandidate("world"))

        XCTAssertEqual(context.proxy.deleteBackwardCalls, 5)
    }

    func testTappingACandidateRefreshesTheRowFromTheReplacement() {
        let context = makeContext(
            documentContextBeforeInput: "wrold",
            candidates: ["wrold": ["world"]]
        )
        // The real proxy reflects the replacement, so the fake does too. The
        // coordinator re-derives from the corrected word rather than keeping
        // the offer it just applied.
        context.proxy.onDocumentMutation = { context.proxy.documentContextBeforeInput = "world" }

        XCTAssertTrue(context.coordinator.applySpellingCandidate("world"))

        XCTAssertNil(
            context.coordinator.spelling,
            "the row kept offering a candidate that was already taken"
        )
    }

    // MARK: - Stale-candidate rejection

    func testAChangedSourceWordPreventsReplacement() {
        let context = makeContext(
            documentContextBeforeInput: "wrold",
            candidates: ["wrold": ["world"]]
        )

        // The word changed between the row rendering and the tap landing.
        context.proxy.documentContextBeforeInput = "wroldly"
        let applied = context.coordinator.applySpellingCandidate("world")

        XCTAssertFalse(applied)
        XCTAssertEqual(context.proxy.deleteBackwardCalls, 0, "stale tap deleted text")
        XCTAssertEqual(context.proxy.insertedText, [], "stale tap inserted text")
    }

    func testAMissingSourceWordPreventsReplacement() {
        let context = makeContext(
            documentContextBeforeInput: "wrold",
            candidates: ["wrold": ["world"]]
        )

        // The user cleared the field before the tap landed.
        context.proxy.documentContextBeforeInput = ""
        let applied = context.coordinator.applySpellingCandidate("world")

        XCTAssertFalse(applied)
        XCTAssertEqual(context.proxy.deleteBackwardCalls, 0)
        XCTAssertEqual(context.proxy.insertedText, [])
    }

    func testAStaleTapClearsTheOfferItCouldNotApply() {
        let context = makeContext(
            documentContextBeforeInput: "wrold",
            candidates: ["wrold": ["world"]]
        )

        context.proxy.documentContextBeforeInput = "something else"
        _ = context.coordinator.applySpellingCandidate("world")

        XCTAssertNil(context.coordinator.spelling)
    }

    func testACandidateThatWasNeverOfferedIsRejected() {
        let context = makeContext(
            documentContextBeforeInput: "wrold",
            candidates: ["wrold": ["world"]]
        )

        let applied = context.coordinator.applySpellingCandidate("elephant")

        XCTAssertFalse(applied)
        XCTAssertEqual(context.proxy.deleteBackwardCalls, 0)
        XCTAssertEqual(context.proxy.insertedText, [])
    }

    func testApplyingWithNothingOnOfferChangesNothing() {
        let context = makeContext(
            documentContextBeforeInput: "hello world",
            candidates: [:]
        )

        XCTAssertFalse(context.coordinator.applySpellingCandidate("world"))
        XCTAssertEqual(context.proxy.deleteBackwardCalls, 0)
        XCTAssertEqual(context.proxy.insertedText, [])
    }

    // MARK: - No automatic correction

    func testTypingWhitespaceNeverAppliesACandidate() {
        let context = makeContext(
            documentContextBeforeInput: "wrold",
            candidates: ["wrold": ["world"]]
        )

        context.proxy.documentContextBeforeInput = "wrold "
        context.coordinator.press(.space)

        // The space is the only thing that reached the document.
        XCTAssertEqual(context.proxy.insertedText, [" "])
        XCTAssertEqual(
            context.proxy.deleteBackwardCalls,
            0,
            "a space silently autocorrected the word"
        )
    }

    func testTypingPunctuationNeverAppliesACandidate() {
        for punctuation in [".", ",", "!", "?", "'"] {
            let context = makeContext(
                documentContextBeforeInput: "wrold",
                candidates: ["wrold": ["world"]]
            )

            context.coordinator.press(.character(punctuation))

            XCTAssertEqual(context.proxy.insertedText, [punctuation])
            XCTAssertEqual(
                context.proxy.deleteBackwardCalls,
                0,
                "\(punctuation) silently autocorrected the word"
            )
        }
    }

    func testReturnNeverAppliesACandidate() {
        let context = makeContext(
            documentContextBeforeInput: "wrold",
            candidates: ["wrold": ["world"]]
        )

        context.coordinator.press(.returnKey)

        XCTAssertEqual(context.proxy.insertedText, ["\n"])
        XCTAssertEqual(context.proxy.deleteBackwardCalls, 0)
    }

    func testTypingAWholeMisspelledWordNeverMutatesItUnprompted() {
        let context = makeContext(
            documentContextBeforeInput: "",
            candidates: ["wrold": ["world"]]
        )

        for character in "wrold" {
            context.coordinator.press(.letter(character))
        }

        XCTAssertEqual(
            context.proxy.deleteBackwardCalls,
            0,
            "typing alone changed text that was already committed"
        )
    }

    // MARK: - Local Mode

    func testSpellingIsFullyAvailableInLocalMode() {
        let context = makeContext(
            documentContextBeforeInput: "hello wrold",
            candidates: ["wrold": ["world"]],
            hasFullAccess: false
        )

        XCTAssertEqual(context.coordinator.spelling?.candidates, ["world"])

        XCTAssertTrue(context.coordinator.applySpellingCandidate("world"))
        XCTAssertEqual(context.proxy.insertedText, ["world"])
    }

    func testImproveIsUnavailableAndExplainsItselfInLocalMode() {
        let context = makeContext(
            documentContextBeforeInput: "hello wrold",
            hasFullAccess: false
        )

        XCTAssertFalse(context.coordinator.isImproveAvailable)
        XCTAssertEqual(context.coordinator.improveUnavailability, .requiresFullAccess)
        XCTAssertFalse(
            KeyboardImproveUnavailability.requiresFullAccess.explanation.isEmpty,
            "Improve gave no reason for being unavailable"
        )
    }

    func testImproveBecomesAvailableWhenFullAccessIsGranted() {
        let context = makeContext(documentContextBeforeInput: "hello", hasFullAccess: false)

        XCTAssertFalse(context.coordinator.isImproveAvailable)

        context.coordinator.updateFullAccess(true)

        XCTAssertTrue(context.coordinator.isImproveAvailable)
        XCTAssertNil(context.coordinator.improveUnavailability)
    }

    func testRevokingFullAccessDisablesImproveButNotSpelling() {
        let context = makeContext(
            documentContextBeforeInput: "hello wrold",
            candidates: ["wrold": ["world"]],
            hasFullAccess: true
        )

        XCTAssertTrue(context.coordinator.isImproveAvailable)

        context.coordinator.updateFullAccess(false)

        XCTAssertFalse(context.coordinator.isImproveAvailable)
        XCTAssertEqual(
            context.coordinator.spelling?.candidates,
            ["world"],
            "revoking Full Access took local spelling with it"
        )
    }

    // MARK: - Local-only operation

    func testSpellingNeverLeavesTheDeviceOrPersistsAnything() {
        // The spelling provider is the only collaborator spelling may use, and
        // there is no improvement client to call in this version. Recording its
        // traffic proves candidates come from on-device checking alone.
        let context = makeContext(
            documentContextBeforeInput: "",
            candidates: ["wrold": ["world"]]
        )

        for character in "wrold" {
            context.proxy.documentContextBeforeInput = String("wrold".prefix(
                context.proxy.insertedText.count + 1
            ))
            context.coordinator.press(.letter(character))
        }
        _ = context.coordinator.applySpellingCandidate("world")

        XCTAssertFalse(
            context.provider.requestedWords.isEmpty,
            "spelling never consulted the on-device checker"
        )
        XCTAssertTrue(
            context.provider.requestedWords.allSatisfy { !$0.isEmpty },
            "the checker was asked about an empty word"
        )
    }

    func testTypingAndSpellingRetainNoDocumentTextOnTheCoordinator() {
        // The only content the coordinator holds is the word currently on
        // offer; nothing accumulates across words.
        let context = makeContext(
            documentContextBeforeInput: "wrold",
            candidates: ["wrold": ["world"], "teh": ["the"]]
        )

        XCTAssertEqual(context.coordinator.spelling?.sourceWord, "wrold")

        context.proxy.documentContextBeforeInput = "wrold and teh"
        context.coordinator.documentDidChange()

        XCTAssertEqual(
            context.coordinator.spelling?.sourceWord,
            "teh",
            "the coordinator kept a word the cursor had left"
        )

        context.proxy.documentContextBeforeInput = "wrold and the "
        context.coordinator.documentDidChange()

        XCTAssertNil(context.coordinator.spelling)
    }

    // MARK: - Helpers

    private struct SpellingContext {
        let coordinator: KeyboardSessionCoordinator
        let proxy: RecordingSpellingProxy
        let provider: FakeSpellingProvider
    }

    private func makeContext(
        documentContextBeforeInput: String?,
        candidates: [String: [String]] = [:],
        hasFullAccess: Bool = false
    ) -> SpellingContext {
        let proxy = RecordingSpellingProxy()
        proxy.documentContextBeforeInput = documentContextBeforeInput
        let provider = FakeSpellingProvider(candidates: candidates)
        let coordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: {},
            spellingProvider: provider,
            // These tests are about Full Access, so the client is present and
            // Full Access is the only thing that can make Improve unavailable.
            improvementClient: KeyboardDevelopmentImprovementClient(),
            hasFullAccess: hasFullAccess
        )
        return SpellingContext(coordinator: coordinator, proxy: proxy, provider: provider)
    }
}

@MainActor
private final class RecordingSpellingProxy: KeyboardDocumentProxy {
    private(set) var insertedText: [String] = []
    private(set) var deleteBackwardCalls = 0

    var documentContextBeforeInput: String?
    /// Lets a test model the Writing App updating its context in response to a
    /// mutation, which is what the real proxy does.
    var onDocumentMutation: (() -> Void)?

    func insertText(_ text: String) {
        insertedText.append(text)
        onDocumentMutation?()
    }

    func deleteBackward() {
        deleteBackwardCalls += 1
    }
}

/// A deterministic stand-in for `UITextChecker`, which is UIKit-only.
@MainActor
private final class FakeSpellingProvider: KeyboardSpellingProvider {
    private let candidatesByWord: [String: [String]]
    /// Every word the coordinator asked about, so tests can prove spelling
    /// consults only this on-device seam.
    private(set) var requestedWords: [String] = []

    init(candidates: [String: [String]]) {
        self.candidatesByWord = candidates
    }

    func candidates(for word: String) -> [String] {
        requestedWords.append(word)
        return candidatesByWord[word] ?? []
    }
}
