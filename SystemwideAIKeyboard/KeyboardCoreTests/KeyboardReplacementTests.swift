import XCTest
@testable import KeyboardCore

// MARK: - The guard, in isolation

/// The guard is pure, so these tests state the rule directly: given a captured
/// snapshot and what the document looks like now, may the text be replaced?
final class KeyboardReplacementGuardTests: XCTestCase {
    private let suggestion = "The improved sentence."

    // MARK: Selection

    func testAnUnchangedSelectionMayBeReplaced() {
        let plan = plan(
            snapshot: .selection("the original words"),
            current: KeyboardDocumentSnapshot(selectedText: "the original words")
        )

        XCTAssertNotNil(plan)
        // Inserting over a live selection replaces it, so nothing is deleted.
        XCTAssertEqual(plan?.deleteBackwardCount, 0)
        XCTAssertEqual(plan?.forwardCursorSteps, 0)
        XCTAssertEqual(plan?.insertion, suggestion)
    }

    func testAChangedSelectionExpires() {
        XCTAssertEqual(
            reason(
                snapshot: .selection("the original words"),
                current: KeyboardDocumentSnapshot(selectedText: "the original word")
            ),
            .selectionChanged
        )
    }

    func testADroppedSelectionExpires() {
        XCTAssertEqual(
            reason(
                snapshot: .selection("the original words"),
                current: KeyboardDocumentSnapshot(selectedText: nil)
            ),
            .selectionChanged
        )
    }

    func testAnEmptiedSelectionExpires() {
        XCTAssertEqual(
            reason(
                snapshot: .selection("the original words"),
                current: KeyboardDocumentSnapshot(selectedText: "")
            ),
            .selectionChanged
        )
    }

    func testSelectionMatchingIsExactRatherThanTrimmed() {
        // A single trailing space is a real difference: replacing across it
        // would eat a character the user typed.
        XCTAssertEqual(
            reason(
                snapshot: .selection("the original words"),
                current: KeyboardDocumentSnapshot(selectedText: "the original words ")
            ),
            .selectionChanged
        )
    }

    func testSelectionMatchingIsCaseSensitive() {
        XCTAssertEqual(
            reason(
                snapshot: .selection("the original words"),
                current: KeyboardDocumentSnapshot(selectedText: "The Original Words")
            ),
            .selectionChanged
        )
    }

    // MARK: Surrounding context

    func testUnchangedContextOnBothSidesMayBeReplaced() {
        let plan = plan(
            snapshot: .surroundingContext(before: "Hello ", after: "world."),
            current: KeyboardDocumentSnapshot(
                contextBeforeInput: "Hello ",
                contextAfterInput: "world."
            )
        )

        XCTAssertNotNil(plan)
        // The cursor walks past the after-context so one backward run removes
        // the whole excerpt.
        XCTAssertEqual(plan?.forwardCursorSteps, 6)
        XCTAssertEqual(plan?.deleteBackwardCount, 12)
        XCTAssertEqual(plan?.insertion, suggestion)
    }

    func testAChangedBeforeContextExpires() {
        XCTAssertEqual(
            reason(
                snapshot: .surroundingContext(before: "Hello ", after: "world."),
                current: KeyboardDocumentSnapshot(
                    contextBeforeInput: "Hello there ",
                    contextAfterInput: "world."
                )
            ),
            .beforeContextChanged
        )
    }

    func testAChangedAfterContextExpires() {
        XCTAssertEqual(
            reason(
                snapshot: .surroundingContext(before: "Hello ", after: "world."),
                current: KeyboardDocumentSnapshot(
                    contextBeforeInput: "Hello ",
                    contextAfterInput: "world!"
                )
            ),
            .afterContextChanged
        )
    }

    func testAMovedCursorExpiresEvenWhenTheTextIsIdentical() {
        // "Hello world." either way — only the split moved. Replacing here
        // would insert at the wrong place.
        XCTAssertEqual(
            reason(
                snapshot: .surroundingContext(before: "Hello ", after: "world."),
                current: KeyboardDocumentSnapshot(
                    contextBeforeInput: "Hello w",
                    contextAfterInput: "orld."
                )
            ),
            .beforeContextChanged
        )
    }

    func testMakingASelectionAfterCaptureExpiresAContextExcerpt() {
        // The cursor split no longer describes the document.
        XCTAssertEqual(
            reason(
                snapshot: .surroundingContext(before: "Hello ", after: "world."),
                current: KeyboardDocumentSnapshot(
                    selectedText: "world",
                    contextBeforeInput: "Hello ",
                    contextAfterInput: "."
                )
            ),
            .selectionChanged
        )
    }

    func testAWithheldSideMatchesTheEmptyStringItWasCapturedAs() {
        let plan = plan(
            snapshot: .surroundingContext(before: "All there is", after: ""),
            current: KeyboardDocumentSnapshot(
                contextBeforeInput: "All there is",
                contextAfterInput: nil
            )
        )

        XCTAssertNotNil(plan, "nil and empty are the same fact for a withheld side")
        XCTAssertEqual(plan?.forwardCursorSteps, 0)
    }

    func testAnEmptyAfterContextNeedsNoCursorMove() {
        let plan = plan(
            snapshot: .surroundingContext(before: "At the end", after: ""),
            current: KeyboardDocumentSnapshot(
                contextBeforeInput: "At the end",
                contextAfterInput: ""
            )
        )

        XCTAssertEqual(plan?.forwardCursorSteps, 0)
        XCTAssertEqual(plan?.deleteBackwardCount, 10)
    }

    // MARK: Unicode

    func testDeletionCountsScalarsSoComposedCharactersSurvive() {
        // "é" as e + combining acute is one user-perceived character built
        // from two scalars, and needs two deleteBackward() calls.
        let composed = "cafe\u{0301}"
        XCTAssertEqual(composed.count, 4)
        XCTAssertEqual(composed.unicodeScalars.count, 5)

        let plan = plan(
            snapshot: .surroundingContext(before: composed, after: ""),
            current: KeyboardDocumentSnapshot(contextBeforeInput: composed)
        )

        XCTAssertEqual(
            plan?.deleteBackwardCount,
            5,
            "counting by character would leave the combining accent behind"
        )
    }

    func testDeletionCountsEmojiAsWholeClusters() {
        let family = "👨‍👩‍👧‍👦"
        XCTAssertEqual(family.count, 1)

        let plan = plan(
            snapshot: .surroundingContext(before: family, after: ""),
            current: KeyboardDocumentSnapshot(contextBeforeInput: family)
        )

        XCTAssertEqual(
            plan?.deleteBackwardCount,
            family.unicodeScalars.count,
            "one deleteBackward() per scalar removes the whole ZWJ sequence"
        )
    }

    func testCursorStepsCountUserPerceivedCharactersNotScalars() {
        // Cursor offsets are in characters, unlike deletion counts.
        let flags = "🇮🇱🇺🇸"
        XCTAssertEqual(flags.count, 2)
        XCTAssertGreaterThan(flags.unicodeScalars.count, 2)

        let plan = plan(
            snapshot: .surroundingContext(before: "flags: ", after: flags),
            current: KeyboardDocumentSnapshot(
                contextBeforeInput: "flags: ",
                contextAfterInput: flags
            )
        )

        XCTAssertEqual(plan?.forwardCursorSteps, 2)
    }

    func testSkinToneModifiersAreNotSplit() {
        let waving = "👋🏽"
        XCTAssertEqual(waving.count, 1)

        let plan = plan(
            snapshot: .surroundingContext(before: "hi \(waving)", after: ""),
            current: KeyboardDocumentSnapshot(contextBeforeInput: "hi \(waving)")
        )

        XCTAssertEqual(plan?.deleteBackwardCount, "hi \(waving)".unicodeScalars.count)
    }

    // MARK: Helpers

    private func plan(
        snapshot excerpt: KeyboardDraftExcerpt,
        current: KeyboardDocumentSnapshot
    ) -> KeyboardReplacementPlan? {
        try? KeyboardReplacementGuard.plan(
            for: suggestion,
            snapshot: KeyboardImprovementSnapshot(excerpt: excerpt),
            current: current
        ).get()
    }

    private func reason(
        snapshot excerpt: KeyboardDraftExcerpt,
        current: KeyboardDocumentSnapshot
    ) -> KeyboardExpirationReason? {
        guard case .failure(let reason) = KeyboardReplacementGuard.plan(
            for: suggestion,
            snapshot: KeyboardImprovementSnapshot(excerpt: excerpt),
            current: current
        ) else {
            return nil
        }
        return reason
    }
}

// MARK: - Applying through the coordinator

@MainActor
final class KeyboardSuggestionApplicationTests: XCTestCase {

    // MARK: Successful replacement

    func testApplyingReplacesAnUnchangedSelection() async {
        let context = await makeResults(selectedText: "i dont think its clear")

        XCTAssertEqual(context.coordinator.applyVisibleSuggestion(), .applied)

        XCTAssertEqual(context.proxy.documentText, context.grammar)
        XCTAssertEqual(context.proxy.insertedText, [context.grammar])
        // Inserting over the selection replaces it; nothing needed deleting.
        XCTAssertEqual(context.proxy.deleteBackwardCalls, 0)
    }

    func testApplyingReplacesUnchangedSurroundingContext() async {
        let context = await makeResults(
            documentContextBeforeInput: "i really think this ",
            documentContextAfterInput: "is basically fine"
        )

        XCTAssertEqual(context.coordinator.applyVisibleSuggestion(), .applied)

        // The whole excerpt is gone and the suggestion stands in its place.
        XCTAssertEqual(context.proxy.documentText, context.grammar)
        XCTAssertEqual(context.proxy.insertedText, [context.grammar])
    }

    func testReplacementRemovesExactlyTheExcerptAndNothingAround() async {
        // The Writing App exposes only part of the field. Text outside the
        // excerpt must be untouched, so it is tracked separately here.
        let context = await makeResults(
            documentContextBeforeInput: "hello ",
            documentContextAfterInput: "world"
        )
        let expectedDeletes = "hello world".unicodeScalars.count

        context.coordinator.applyVisibleSuggestion()

        XCTAssertEqual(
            context.proxy.deleteBackwardCalls,
            expectedDeletes,
            "deleting more or fewer would reach outside the Draft Excerpt"
        )
    }

    func testTheCursorWalksForwardBeforeDeletingContext() async {
        let context = await makeResults(
            documentContextBeforeInput: "before ",
            documentContextAfterInput: "after"
        )

        context.coordinator.applyVisibleSuggestion()

        // Forward past the after-context, and no move back afterwards.
        XCTAssertEqual(context.proxy.cursorOffsets, [5])
    }

    func testApplyingASelectionIssuesNoCursorMove() async {
        let context = await makeResults(selectedText: "the selection")

        context.coordinator.applyVisibleSuggestion()

        XCTAssertEqual(context.proxy.cursorOffsets, [])
    }

    func testApplyingPreservesGraphemeClusters() async {
        let context = await makeResults(
            documentContextBeforeInput: "cafe\u{0301} ",
            documentContextAfterInput: "is 👨‍👩‍👧‍👦 open"
        )

        context.coordinator.applyVisibleSuggestion()

        // Every scalar of the excerpt went, leaving no orphaned accent or
        // half-formed emoji behind.
        XCTAssertEqual(context.proxy.documentText, context.grammar)
    }

    func testApplyingReturnsTheRowToTyping() async {
        let context = await makeResults(selectedText: "a draft")

        context.coordinator.applyVisibleSuggestion()

        XCTAssertEqual(context.coordinator.topRowState, .typing)
    }

    func testApplyingClearsEveryTraceOfTheWorkflow() async {
        let context = await makeResults(selectedText: "a draft")

        context.coordinator.applyVisibleSuggestion()

        XCTAssertNil(context.coordinator.improvementSnapshot)
        XCTAssertNil(context.coordinator.improvementError)
        XCTAssertEqual(context.coordinator.visibleResultIndex, 0)
    }

    func testApplyingTheSameResultTwiceCannotHappen() async {
        let context = await makeResults(selectedText: "a draft")

        XCTAssertEqual(context.coordinator.applyVisibleSuggestion(), .applied)
        let insertsAfterFirst = context.proxy.insertedText.count

        // The results are gone, so a second tap has nothing to act on.
        XCTAssertEqual(context.coordinator.applyVisibleSuggestion(), .nothingToApply)
        XCTAssertEqual(context.proxy.insertedText.count, insertsAfterFirst)
    }

    func testApplyingLeavesTheCursorAfterTheInsertedText() async {
        let context = await makeResults(
            documentContextBeforeInput: "hello ",
            documentContextAfterInput: "world"
        )

        context.coordinator.applyVisibleSuggestion()

        // The whole document sits before the cursor, so the user carries on
        // typing at the end of what was just inserted rather than inside it.
        XCTAssertEqual(context.proxy.documentContextBeforeInput, context.grammar)
        XCTAssertEqual(context.proxy.documentContextAfterInput, "")
    }

    func testSuccessfulReplacementReportsNothingToCopy() async {
        let context = await makeResults(selectedText: "a draft")

        // `.applied` carries no text, so a caller has nothing to put on the
        // pasteboard — replacement and copying cannot both happen.
        XCTAssertEqual(context.coordinator.applyVisibleSuggestion(), .applied)
    }

    // MARK: Expiration

    func testAChangedSelectionExpiresWithoutTouchingTheDocument() async {
        let context = await makeResults(selectedText: "the original")

        context.proxy.selectedText = "the original text"
        let before = context.proxy.documentText

        guard case .expired(let text, let reason) =
                context.coordinator.applyVisibleSuggestion() else {
            return XCTFail("expected expiration")
        }

        XCTAssertEqual(reason, .selectionChanged)
        XCTAssertEqual(text, context.grammar, "the full text is offered for copying")
        XCTAssertEqual(context.proxy.documentText, before)
    }

    func testExpirationIssuesNoDestructiveProxyCommand() async {
        let context = await makeResults(
            documentContextBeforeInput: "hello ",
            documentContextAfterInput: "world"
        )

        context.proxy.documentContextBeforeInput = "hello there "

        context.coordinator.applyVisibleSuggestion()

        // The guard runs first, so not one command was issued.
        XCTAssertEqual(context.proxy.deleteBackwardCalls, 0)
        XCTAssertEqual(context.proxy.insertedText, [])
        XCTAssertEqual(context.proxy.cursorOffsets, [])
    }

    func testEveryMismatchDimensionExpiresWithoutMutation() async {
        // before, after, cursor split, and a new selection — each alone.
        let mutations: [(String, (RecordingImprovementProxy) -> Void)] = [
            ("before context", { $0.documentContextBeforeInput = "changed " }),
            ("after context", { $0.documentContextAfterInput = "changed" }),
            ("cursor moved", {
                $0.documentContextBeforeInput = "hello w"
                $0.documentContextAfterInput = "orld"
            }),
            ("selection made", { $0.selectedText = "hello" })
        ]

        for (name, mutate) in mutations {
            let context = await makeResults(
                documentContextBeforeInput: "hello ",
                documentContextAfterInput: "world"
            )
            mutate(context.proxy)

            guard case .expired = context.coordinator.applyVisibleSuggestion() else {
                return XCTFail("\(name) should have expired the suggestion")
            }
            XCTAssertEqual(context.proxy.deleteBackwardCalls, 0, "\(name) deleted text")
            XCTAssertEqual(context.proxy.insertedText, [], "\(name) inserted text")
        }
    }

    func testTypingDuringARequestExpiresTheResult() async {
        let context = await makeResults(
            documentContextBeforeInput: "the draft ",
            documentContextAfterInput: ""
        )

        // The user kept writing while the request was in flight.
        context.coordinator.press(.letter("x"))

        guard case .expired(_, let reason) =
                context.coordinator.applyVisibleSuggestion() else {
            return XCTFail("typing changed the document, so the result expired")
        }
        XCTAssertEqual(reason, .beforeContextChanged)
    }

    func testAnExpiredSuggestionOffersItsFullTextNotAPreview() async {
        let context = await makeResults(
            selectedText: "a much longer draft that will be truncated on screen "
                + "but must be copied whole"
        )

        context.proxy.selectedText = "something else"

        guard case .expired(let text, _) =
                context.coordinator.applyVisibleSuggestion() else {
            return XCTFail("expected expiration")
        }
        XCTAssertEqual(text, context.grammar)
        XCTAssertFalse(text.hasSuffix("…"), "the copied text is never elided")
    }

    func testExpirationReturnsTheRowToTypingAndClearsContent() async {
        let context = await makeResults(selectedText: "a draft")

        context.proxy.selectedText = "changed"
        context.coordinator.applyVisibleSuggestion()

        XCTAssertEqual(context.coordinator.topRowState, .typing)
        XCTAssertNil(context.coordinator.improvementSnapshot)
    }

    func testTheExpiredSuggestionIsWhicheverWasVisible() async {
        let context = await makeResults(selectedText: "a draft")

        context.coordinator.showNextResult()
        context.proxy.selectedText = "changed"

        guard case .expired(let text, _) =
                context.coordinator.applyVisibleSuggestion() else {
            return XCTFail("expected expiration")
        }
        XCTAssertEqual(text, context.clarity)
    }

    // MARK: Helpers

    private struct ResultsContext {
        let coordinator: KeyboardSessionCoordinator
        let proxy: RecordingImprovementProxy
        let grammar: String
        let clarity: String
    }

    /// Runs a real request to completion so the snapshot and suggestions are
    /// the ones the workflow actually produced.
    private func makeResults(
        selectedText: String? = nil,
        documentContextBeforeInput: String? = nil,
        documentContextAfterInput: String? = nil
    ) async -> ResultsContext {
        let proxy = RecordingImprovementProxy()
        proxy.selectedText = selectedText
        proxy.documentContextBeforeInput = documentContextBeforeInput
        proxy.documentContextAfterInput = documentContextAfterInput

        let coordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: {},
            improvementClient: KeyboardDevelopmentImprovementClient(responseDelay: .zero),
            hasFullAccess: true
        )

        await coordinator.requestImprovement()?.value
        guard case .results(let suggestions) = coordinator.topRowState else {
            XCTFail("the request did not produce results")
            return ResultsContext(
                coordinator: coordinator, proxy: proxy, grammar: "", clarity: ""
            )
        }

        return ResultsContext(
            coordinator: coordinator,
            proxy: proxy,
            grammar: suggestions.text(at: 0),
            clarity: suggestions.text(at: 1)
        )
    }
}

/// Shared with the workflow tests: a document the coordinator can truly edit.
@MainActor
final class RecordingImprovementProxy: KeyboardDocumentProxy {
    var documentContextBeforeInput: String?
    var documentContextAfterInput: String?
    var selectedText: String?

    private(set) var insertedText: [String] = []
    private(set) var deleteBackwardCalls = 0
    private(set) var cursorOffsets: [Int] = []

    /// The whole document, cursor split rejoined.
    var documentText: String {
        (documentContextBeforeInput ?? "")
            + (selectedText ?? "")
            + (documentContextAfterInput ?? "")
    }

    func insertText(_ text: String) {
        insertedText.append(text)
        // Inserting over a selection replaces it, matching UIKit.
        if let selected = selectedText, !selected.isEmpty {
            selectedText = nil
        }
        documentContextBeforeInput = (documentContextBeforeInput ?? "") + text
    }

    func deleteBackward() {
        deleteBackwardCalls += 1
        guard var before = documentContextBeforeInput, !before.isEmpty else { return }
        // One call removes one scalar, which is what the coordinator's
        // per-cluster counts are calibrated against.
        before.unicodeScalars.removeLast()
        documentContextBeforeInput = before
    }

    func adjustTextPosition(byCharacterOffset offset: Int) {
        cursorOffsets.append(offset)

        var before = documentContextBeforeInput ?? ""
        var after = documentContextAfterInput ?? ""

        if offset > 0 {
            let moved = String(after.prefix(offset))
            before += moved
            after = String(after.dropFirst(offset))
        } else if offset < 0 {
            let moved = String(before.suffix(-offset))
            after = moved + after
            before = String(before.dropLast(-offset))
        }

        documentContextBeforeInput = before
        documentContextAfterInput = after
    }
}
