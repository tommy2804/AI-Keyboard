import XCTest
@testable import KeyboardCore

// MARK: - Draft Excerpt capture

final class KeyboardDraftExcerptCaptureTests: XCTestCase {
    func testANonEmptySelectionBecomesTheExcerptExactly() {
        let snapshot = KeyboardDocumentSnapshot(
            selectedText: "the exact words I chose",
            contextBeforeInput: "surrounding text before ",
            contextAfterInput: " and after"
        )

        let excerpt = capture(snapshot)

        XCTAssertEqual(excerpt, .selection("the exact words I chose"))
        XCTAssertEqual(excerpt?.submittedText, "the exact words I chose")
    }

    func testSelectionWinsEvenWhenItIsShorterThanTheSurroundingContext() {
        let snapshot = KeyboardDocumentSnapshot(
            selectedText: "hi",
            contextBeforeInput: String(repeating: "a", count: 500),
            contextAfterInput: String(repeating: "b", count: 500)
        )

        // The user drew the boundary. Nothing extends it.
        XCTAssertEqual(capture(snapshot), .selection("hi"))
    }

    func testAnEmptySelectionFallsBackToSurroundingContext() {
        let snapshot = KeyboardDocumentSnapshot(
            selectedText: "",
            contextBeforeInput: "before ",
            contextAfterInput: "after"
        )

        XCTAssertEqual(
            capture(snapshot),
            .surroundingContext(before: "before ", after: "after")
        )
    }

    func testWithoutASelectionBothSidesAndTheCursorSplitArePreserved() {
        let snapshot = KeyboardDocumentSnapshot(
            contextBeforeInput: "The quick brown ",
            contextAfterInput: "fox jumps."
        )

        let excerpt = capture(snapshot)

        // The split survives capture: replacement later depends on it.
        XCTAssertEqual(
            excerpt,
            .surroundingContext(before: "The quick brown ", after: "fox jumps.")
        )
        // What is submitted is the draft as the user sees it, unmarked.
        XCTAssertEqual(excerpt?.submittedText, "The quick brown fox jumps.")
    }

    func testAWithheldSideIsCapturedAsEmptyRatherThanBlockingTheRequest() {
        let snapshot = KeyboardDocumentSnapshot(
            contextBeforeInput: "all I can see",
            contextAfterInput: nil
        )

        XCTAssertEqual(
            capture(snapshot),
            .surroundingContext(before: "all I can see", after: "")
        )
    }

    func testAnExcerptIsNeverDescribedAsASelectionUnlessItIsOne() {
        let selected = capture(KeyboardDocumentSnapshot(selectedText: "picked"))
        let surrounding = capture(KeyboardDocumentSnapshot(contextBeforeInput: "typed"))

        XCTAssertEqual(selected?.isSelection, true)
        XCTAssertEqual(surrounding?.isSelection, false)
    }

    // MARK: Rejections

    func testAnEmptyDocumentIsRejected() {
        let snapshot = KeyboardDocumentSnapshot()

        XCTAssertEqual(rejection(snapshot), .noTextExposed)
    }

    func testBothSidesEmptyIsRejected() {
        let snapshot = KeyboardDocumentSnapshot(
            selectedText: "",
            contextBeforeInput: "",
            contextAfterInput: ""
        )

        XCTAssertEqual(rejection(snapshot), .noTextExposed)
    }

    func testWhitespaceOnlyTextIsRejectedRatherThanSubmitted() {
        let snapshot = KeyboardDocumentSnapshot(contextBeforeInput: "   \n\t ")

        XCTAssertEqual(rejection(snapshot), .noTextExposed)
    }

    func testAnExcerptAtTheLimitIsAccepted() {
        let atLimit = String(
            repeating: "a",
            count: keyboardMaximumDraftExcerptCharacters
        )
        let snapshot = KeyboardDocumentSnapshot(selectedText: atLimit)

        XCTAssertEqual(capture(snapshot)?.characterCount, keyboardMaximumDraftExcerptCharacters)
    }

    func testAnExcerptOneCharacterOverTheLimitIsRejected() {
        let overLimit = String(
            repeating: "a",
            count: keyboardMaximumDraftExcerptCharacters + 1
        )
        let snapshot = KeyboardDocumentSnapshot(selectedText: overLimit)

        XCTAssertEqual(
            rejection(snapshot),
            .tooLong(
                characterCount: keyboardMaximumDraftExcerptCharacters + 1,
                limit: keyboardMaximumDraftExcerptCharacters
            )
        )
    }

    func testAnOversizedExcerptIsRejectedRatherThanTruncated() {
        let overLimit = String(
            repeating: "a",
            count: keyboardMaximumDraftExcerptCharacters + 100
        )
        let snapshot = KeyboardDocumentSnapshot(selectedText: overLimit)

        // Nothing came back to send. A truncated excerpt would be a subset the
        // user never chose.
        XCTAssertNil(capture(snapshot))
        XCTAssertNotNil(rejection(snapshot))
    }

    func testTheLimitCountsUserPerceivedCharactersNotUnicodeScalars() {
        // Each family emoji is one grapheme cluster built from many scalars.
        let family = "👨‍👩‍👧‍👦"
        XCTAssertGreaterThan(family.unicodeScalars.count, 1)

        let excerpt = String(
            repeating: family,
            count: keyboardMaximumDraftExcerptCharacters
        )
        let snapshot = KeyboardDocumentSnapshot(selectedText: excerpt)

        // Scalar counting would reject this; grapheme counting accepts it.
        XCTAssertEqual(capture(snapshot)?.characterCount, keyboardMaximumDraftExcerptCharacters)
    }

    func testTheCombinedBeforeAndAfterContextIsMeasuredAgainstTheLimit() {
        let half = keyboardMaximumDraftExcerptCharacters / 2
        let snapshot = KeyboardDocumentSnapshot(
            contextBeforeInput: String(repeating: "a", count: half + 1),
            contextAfterInput: String(repeating: "b", count: half + 1)
        )

        // Neither side alone exceeds the limit, but the excerpt is both.
        XCTAssertNotNil(rejection(snapshot))
    }

    // MARK: Helpers

    private func capture(_ snapshot: KeyboardDocumentSnapshot) -> KeyboardDraftExcerpt? {
        try? KeyboardDraftExcerptCapture.capture(from: snapshot).get()
    }

    private func rejection(
        _ snapshot: KeyboardDocumentSnapshot
    ) -> KeyboardDraftExcerptRejection? {
        guard case .failure(let rejection) = KeyboardDraftExcerptCapture.capture(from: snapshot) else {
            return nil
        }
        return rejection
    }
}

// MARK: - Response validation

final class KeyboardSuggestionValidationTests: XCTestCase {
    private let excerpt = "i dont think this sentance is very clear"

    func testAValidPairIsAccepted() {
        let results = makeResults(
            "I don't think this sentence is very clear.",
            "This sentence is unclear."
        )

        XCTAssertEqual(validate(results), results)
    }

    func testAnEmptyGrammarSuggestionIsRejected() {
        XCTAssertEqual(
            failure(makeResults("", "This sentence is unclear.")),
            .malformedResponse
        )
    }

    func testAnEmptyClaritySuggestionIsRejected() {
        XCTAssertEqual(
            failure(makeResults("I don't think so.", "")),
            .malformedResponse
        )
    }

    func testAWhitespaceOnlySuggestionIsRejected() {
        XCTAssertEqual(failure(makeResults("   \n ", "Fine.")), .malformedResponse)
    }

    func testDuplicatedSuggestionsAreRejected() {
        // Two identical controls would present a false choice.
        XCTAssertEqual(
            failure(makeResults("Same text.", "Same text.")),
            .malformedResponse
        )
    }

    func testAnOversizedSuggestionIsRejected() {
        let runaway = String(repeating: "x", count: 10_000)

        XCTAssertEqual(failure(makeResults(runaway, "Short.")), .malformedResponse)
    }

    func testAShortDraftStillAllowsAReasonablyLongerSuggestion() {
        // The floor keeps a two-word draft from being held to a six-character
        // budget.
        let results = makeResults(
            String(repeating: "a", count: 150),
            String(repeating: "b", count: 150)
        )

        XCTAssertNotNil(
            try? KeyboardSuggestionValidation.validate(results, for: "hi").get()
        )
    }

    // MARK: - Per-tool length policy

    func testAGenerativeToolMayAnswerAtLengthFromAShortDraft() {
        // "who was the second IDF chief of staff" is a short draft with a long
        // correct answer. Holding Ask to the rewrite bound would reject it.
        let answer = String(repeating: "a", count: 2_000)
        let results = KeyboardToolResults(tool: .ask, texts: [answer])!

        XCTAssertNotNil(
            try? KeyboardSuggestionValidation.validate(results, for: "who?").get()
        )
    }

    func testAGenerativeToolIsStillBoundedByAnAbsoluteCeiling() {
        // Unbounded would let a repetition loop fill the row forever.
        let runaway = String(
            repeating: "x",
            count: KeyboardSuggestionValidation.absoluteMaximumLength + 1
        )
        let results = KeyboardToolResults(tool: .ask, texts: [runaway])!

        guard case .failure(let failure) = KeyboardSuggestionValidation.validate(
            results,
            for: "who?"
        ) else {
            return XCTFail("expected a failure")
        }
        XCTAssertEqual(failure, .malformedResponse)
    }

    func testASingleResultToolIsNotRejectedForLackOfADistinctSibling() {
        // The duplicate check compares results against each other. With one
        // result there is nothing to compare, and it must not fail by default.
        let results = KeyboardToolResults(tool: .translate, texts: ["שלום עולם"])!

        XCTAssertNotNil(
            try? KeyboardSuggestionValidation.validate(results, for: "hello world").get()
        )
    }

    func testDuplicatesAmongThreeResultsAreRejected() {
        // Tone returns three; two identical registers is still a false choice.
        let results = KeyboardToolResults(
            tool: .tone,
            texts: ["Formal wording.", "Warm wording.", "Formal wording."]
        )!

        guard case .failure(let failure) = KeyboardSuggestionValidation.validate(
            results,
            for: excerpt
        ) else {
            return XCTFail("expected a failure")
        }
        XCTAssertEqual(failure, .malformedResponse)
    }

    private func makeResults(_ grammar: String, _ clarity: String) -> KeyboardToolResults {
        KeyboardToolResults(tool: .improve, texts: [grammar, clarity])!
    }

    private func validate(_ results: KeyboardToolResults) -> KeyboardToolResults? {
        try? KeyboardSuggestionValidation.validate(results, for: excerpt).get()
    }

    private func failure(_ results: KeyboardToolResults) -> KeyboardImprovementFailure? {
        guard case .failure(let failure) = KeyboardSuggestionValidation.validate(
            results,
            for: excerpt
        ) else {
            return nil
        }
        return failure
    }
}

// MARK: - Development client

final class KeyboardDevelopmentImprovementClientTests: XCTestCase {
    func testItReturnsExactlyOneGrammarAndOneClaritySuggestion() async throws {
        let client = KeyboardDevelopmentImprovementClient(responseDelay: .zero)

        let suggestions = try await client.results(
            for: "i really think  this is  basically fine",
            tool: .improve
        )

        XCTAssertFalse(suggestions.text(at: 0).isEmpty)
        XCTAssertFalse(suggestions.text(at: 1).isEmpty)
        XCTAssertNotEqual(suggestions.text(at: 0), suggestions.text(at: 1))
    }

    func testItsResultsAlwaysPassValidation() async throws {
        let client = KeyboardDevelopmentImprovementClient(responseDelay: .zero)

        for excerpt in [
            "hello",
            "i dont know",
            "A sentence that is already perfectly fine.",
            "really very just actually basically",
            "one",
            "multiple    spaces   collapse"
        ] {
            let suggestions = try await client.results(for: excerpt, tool: .improve)
            XCTAssertNotNil(
                try? KeyboardSuggestionValidation.validate(suggestions, for: excerpt).get(),
                "the development client must never produce a result the seam rejects: \(excerpt)"
            )
        }
    }

    func testItIsDeterministic() async throws {
        let client = KeyboardDevelopmentImprovementClient(responseDelay: .zero)
        let excerpt = "this is  the same draft every time"

        let first = try await client.results(for: excerpt, tool: .improve)
        let second = try await client.results(for: excerpt, tool: .improve)

        XCTAssertEqual(first, second)
    }

    func testItContainsNoProtocolProseOrMarkdown() async throws {
        let client = KeyboardDevelopmentImprovementClient(responseDelay: .zero)

        let suggestions = try await client.results(for: "fix this sentance please", tool: .improve)

        for text in [suggestions.text(at: 0), suggestions.text(at: 1)] {
            XCTAssertFalse(text.contains("```"), "no Markdown fences")
            XCTAssertFalse(text.lowercased().contains("grammar:"), "no field labels")
            XCTAssertFalse(text.lowercased().contains("clarity:"), "no field labels")
            XCTAssertFalse(text.contains("{"), "no raw structured output")
        }
    }

    func testTheGrammarSuggestionPreservesTheDraftsWords() async throws {
        let client = KeyboardDevelopmentImprovementClient(responseDelay: .zero)

        let suggestions = try await client.results(for: "the meeting is on tuesday", tool: .improve)

        // Mechanics change; wording does not.
        XCTAssertEqual(suggestions.text(at: 0), "The meeting is on tuesday.")
    }

    func testEveryFailureCategoryIsReachable() async {
        for expected: KeyboardImprovementFailure in [
            .offline, .rateLimited, .safetyBlocked, .malformedResponse, .providerFailure
        ] {
            let client = KeyboardDevelopmentImprovementClient(
                failure: expected,
                responseDelay: .zero
            )

            do {
                _ = try await client.results(for: "anything", tool: .improve)
                XCTFail("expected \(expected)")
            } catch let failure as KeyboardImprovementFailure {
                XCTAssertEqual(failure, expected)
            } catch {
                XCTFail("expected a KeyboardImprovementFailure, got \(error)")
            }
        }
    }

    func testEveryFailureCategoryExplainsItselfDistinctly() {
        let explanations = [
            KeyboardImprovementFailure.offline,
            .rateLimited,
            .safetyBlocked,
            .malformedResponse,
            .providerFailure
        ].map(\.explanation)

        XCTAssertEqual(
            Set(explanations).count,
            explanations.count,
            "each category must tell the user something different"
        )
        for explanation in explanations {
            XCTAssertFalse(explanation.isEmpty)
        }
    }
}

// MARK: - Coordinator workflow

@MainActor
final class KeyboardImprovementWorkflowTests: XCTestCase {

    // MARK: Explicit authorization

    func testTypingNeverCallsTheImprovementClient() async {
        let context = makeCoordinator(documentContextBeforeInput: "hello")

        for character in "the quick brown fox" {
            context.coordinator.press(.letter(character))
        }
        context.coordinator.press(.space)
        context.coordinator.press(.backspace)
        context.coordinator.press(.returnKey)
        context.coordinator.press(.shift)

        XCTAssertEqual(context.client.requestCount, 0)
    }

    func testPausingAndDocumentObservationNeverCallTheImprovementClient() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        // Whatever the Writing App reports, observation is not authorization.
        for _ in 0..<10 {
            context.coordinator.documentDidChange()
        }
        context.coordinator.refreshSpelling()

        XCTAssertEqual(context.client.requestCount, 0)
    }

    func testLayoutChangesNeverCallTheImprovementClient() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        context.coordinator.switchToPage(.numeric)
        context.coordinator.switchToPage(.symbol)
        context.coordinator.switchToPage(.alphabetic)
        context.coordinator.updateFieldAdaptation(.emailAddress)
        context.coordinator.updateFieldAdaptation(.url)

        XCTAssertEqual(context.client.requestCount, 0)
    }

    func testApplyingASpellingSuggestionNeverCallsTheImprovementClient() async {
        let provider = StubSpellingProvider(candidates: ["hello"])
        let context = makeCoordinator(
            documentContextBeforeInput: "helo",
            spellingProvider: provider
        )

        context.coordinator.applySpellingCandidate("hello")

        XCTAssertEqual(context.client.requestCount, 0)
    }

    func testOnlyTappingImproveCallsTheClient() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        await context.coordinator.requestImprovement()?.value

        XCTAssertEqual(context.client.requestCount, 1)
    }

    func testImproveIsRefusedInLocalMode() async {
        let context = makeCoordinator(
            documentContextBeforeInput: "a draft",
            hasFullAccess: false
        )

        let task = context.coordinator.requestImprovement()

        XCTAssertNil(task)
        XCTAssertEqual(context.client.requestCount, 0, "no draft text may leave the device")
        XCTAssertEqual(context.coordinator.topRowState, .typing)
        XCTAssertEqual(
            context.coordinator.improvementError,
            .unavailable(.requiresFullAccess)
        )
    }

    func testImproveIsUnavailableWithoutAConfiguredClient() {
        let proxy = RecordingImprovementProxy()
        proxy.documentContextBeforeInput = "a draft"
        let coordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: {},
            improvementClient: nil,
            hasFullAccess: true
        )

        XCTAssertFalse(coordinator.isImproveAvailable)
        XCTAssertNil(coordinator.requestImprovement())
        // A user with Full Access already on must not be told to enable it.
        XCTAssertEqual(coordinator.improveUnavailability, .notConfigured)
    }

    func testLocalModeOutranksAMissingClientInTheExplanation() {
        let proxy = RecordingImprovementProxy()
        let coordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: {},
            improvementClient: nil,
            hasFullAccess: false
        )

        XCTAssertEqual(coordinator.improveUnavailability, .requiresFullAccess)
    }

    // MARK: Capture precedence and limits

    func testARequestSubmitsTheSelectionWhenOneExists() async {
        let context = makeCoordinator(
            selectedText: "just these words",
            documentContextBeforeInput: "everything before ",
            documentContextAfterInput: " and everything after"
        )

        await context.coordinator.requestImprovement()?.value

        XCTAssertEqual(context.client.submittedExcerpts, ["just these words"])
        XCTAssertEqual(
            context.coordinator.improvementSnapshot?.excerpt,
            .selection("just these words")
        )
    }

    func testARequestWithoutASelectionSubmitsTheExposedContextAroundTheCursor() async {
        let context = makeCoordinator(
            documentContextBeforeInput: "The quick brown ",
            documentContextAfterInput: "fox jumps."
        )

        await context.coordinator.requestImprovement()?.value

        XCTAssertEqual(context.client.submittedExcerpts, ["The quick brown fox jumps."])
        XCTAssertEqual(
            context.coordinator.improvementSnapshot?.excerpt,
            .surroundingContext(before: "The quick brown ", after: "fox jumps.")
        )
    }

    func testAnEmptyFieldIsRejectedWithoutCallingTheClient() async {
        let context = makeCoordinator(documentContextBeforeInput: "")

        let task = context.coordinator.requestImprovement()

        XCTAssertNil(task)
        XCTAssertEqual(context.client.requestCount, 0)
        XCTAssertEqual(context.coordinator.improvementError, .rejected(.noTextExposed))
        XCTAssertEqual(context.coordinator.topRowState, .typing)
    }

    func testAnOversizedExcerptIsRejectedWithoutCallingTheClient() async {
        let context = makeCoordinator(
            selectedText: String(
                repeating: "a",
                count: keyboardMaximumDraftExcerptCharacters + 1
            )
        )

        let task = context.coordinator.requestImprovement()

        XCTAssertNil(task)
        XCTAssertEqual(context.client.requestCount, 0, "nothing oversized is transmitted")
        XCTAssertEqual(
            context.coordinator.improvementError,
            .rejected(
                .tooLong(
                    characterCount: keyboardMaximumDraftExcerptCharacters + 1,
                    limit: keyboardMaximumDraftExcerptCharacters
                )
            )
        )
    }

    func testARejectedRequestLeavesNoSnapshotBehind() async {
        let context = makeCoordinator(documentContextBeforeInput: "")

        context.coordinator.requestImprovement()

        XCTAssertNil(context.coordinator.improvementSnapshot)
    }

    // MARK: State transitions

    func testTheRowFollowsTypingImprovingResultsTyping() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        XCTAssertEqual(context.coordinator.topRowState, .typing)

        let task = context.coordinator.requestImprovement()
        XCTAssertEqual(context.coordinator.topRowState, .improving)

        await task?.value
        guard case .results = context.coordinator.topRowState else {
            return XCTFail("expected results, got \(context.coordinator.topRowState)")
        }

        context.coordinator.dismissImprovementResults()
        XCTAssertEqual(context.coordinator.topRowState, .typing)
    }

    func testOnlyOneRequestCanBeActiveAtATime() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")
        context.client.suspendUntilResumed = true

        let first = context.coordinator.requestImprovement()
        let second = context.coordinator.requestImprovement()
        let third = context.coordinator.requestImprovement()

        XCTAssertNotNil(first)
        XCTAssertNil(second, "a second tap must not start a second request")
        XCTAssertNil(third)

        context.client.resume()
        await first?.value

        XCTAssertEqual(context.client.requestCount, 1)
    }

    func testASecondRequestIsAllowedOnceTheFirstIsDone() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        await context.coordinator.requestImprovement()?.value
        context.coordinator.dismissImprovementResults()
        await context.coordinator.requestImprovement()?.value

        XCTAssertEqual(context.client.requestCount, 2)
    }

    func testTypingIsPermittedWhileARequestIsInFlight() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")
        context.client.suspendUntilResumed = true

        let task = context.coordinator.requestImprovement()
        context.coordinator.press(.letter("x"))
        context.coordinator.press(.space)

        XCTAssertEqual(context.proxy.insertedText, ["x", " "])
        XCTAssertEqual(context.coordinator.topRowState, .improving, "typing does not end the request")

        context.client.resume()
        await task?.value
    }

    func testAFreshRequestClearsThePreviousError() async {
        let context = makeCoordinator(documentContextBeforeInput: "")

        context.coordinator.requestImprovement()
        XCTAssertNotNil(context.coordinator.improvementError)

        context.proxy.documentContextBeforeInput = "now there is a draft"
        await context.coordinator.requestImprovement()?.value

        XCTAssertNil(context.coordinator.improvementError)
    }

    // MARK: Cancellation

    func testCancellationReturnsTheRowToTyping() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")
        context.client.suspendUntilResumed = true

        let task = context.coordinator.requestImprovement()
        context.coordinator.cancelImprovement()

        XCTAssertEqual(context.coordinator.topRowState, .typing)

        context.client.resume()
        await task?.value
    }

    func testCancellationClearsTheEphemeralSnapshot() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")
        context.client.suspendUntilResumed = true

        let task = context.coordinator.requestImprovement()
        XCTAssertNotNil(context.coordinator.improvementSnapshot)

        context.coordinator.cancelImprovement()

        XCTAssertNil(context.coordinator.improvementSnapshot)

        context.client.resume()
        await task?.value
    }

    func testALateCompletionAfterCancellationIsIgnored() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")
        context.client.suspendUntilResumed = true

        let task = context.coordinator.requestImprovement()
        context.coordinator.cancelImprovement()

        // The provider answers anyway, as a real in-flight request can.
        context.client.resume()
        await task?.value

        XCTAssertEqual(context.coordinator.topRowState, .typing, "a cancelled request shows nothing")
        XCTAssertNil(context.coordinator.improvementSnapshot)
        XCTAssertNil(context.coordinator.improvementError, "cancellation is not an error")
    }

    func testALateFailureAfterCancellationIsIgnored() async {
        let context = makeCoordinator(
            documentContextBeforeInput: "a draft",
            failure: .providerFailure
        )
        context.client.suspendUntilResumed = true

        let task = context.coordinator.requestImprovement()
        context.coordinator.cancelImprovement()
        context.client.resume()
        await task?.value

        XCTAssertNil(
            context.coordinator.improvementError,
            "a cancelled request must not surface its own failure later"
        )
    }

    func testCancellingWhenNothingIsRunningDoesNothing() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        context.coordinator.cancelImprovement()

        XCTAssertEqual(context.coordinator.topRowState, .typing)
        XCTAssertEqual(context.client.requestCount, 0)
    }

    func testAnotherRequestCanStartAfterCancellation() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")
        context.client.suspendUntilResumed = true

        let first = context.coordinator.requestImprovement()
        context.coordinator.cancelImprovement()
        context.client.resume()
        await first?.value

        context.client.suspendUntilResumed = false
        await context.coordinator.requestImprovement()?.value

        guard case .results = context.coordinator.topRowState else {
            return XCTFail("a cancelled request must not block the next one")
        }
    }

    // MARK: Valid results

    func testASuccessfulRequestYieldsOneGrammarAndOneClaritySuggestion() async {
        let context = makeCoordinator(documentContextBeforeInput: "i dont think its clear")

        await context.coordinator.requestImprovement()?.value

        guard case .results(let suggestions) = context.coordinator.topRowState else {
            return XCTFail("expected results, got \(context.coordinator.topRowState)")
        }
        XCTAssertFalse(suggestions.text(at: 0).isEmpty)
        XCTAssertFalse(suggestions.text(at: 1).isEmpty)
        XCTAssertNotEqual(
            suggestions.text(at: 0),
            suggestions.text(at: 1),
            "the two controls must be distinguishable"
        )
    }

    func testResultsKeepTheirSnapshotSoReplacementCanBeValidatedLater() async {
        let context = makeCoordinator(selectedText: "the chosen words")

        await context.coordinator.requestImprovement()?.value

        XCTAssertEqual(
            context.coordinator.improvementSnapshot?.excerpt,
            .selection("the chosen words")
        )
    }

    func testNothingIsInsertedIntoTheWritingAppAutomatically() async {
        let context = makeCoordinator(documentContextBeforeInput: "i dont think its clear")

        await context.coordinator.requestImprovement()?.value

        XCTAssertEqual(context.proxy.insertedText, [], "results are offered, never applied")
        XCTAssertEqual(context.proxy.deleteBackwardCalls, 0)
    }

    func testResultsCarryNoProtocolProse() async {
        let context = makeCoordinator(documentContextBeforeInput: "fix this sentance")

        await context.coordinator.requestImprovement()?.value

        guard case .results(let suggestions) = context.coordinator.topRowState else {
            return XCTFail("expected results")
        }
        for text in [suggestions.text(at: 0), suggestions.text(at: 1)] {
            XCTAssertFalse(text.contains("```"))
            XCTAssertFalse(text.contains("\"grammar\""))
            XCTAssertFalse(text.contains("\"clarity\""))
        }
    }

    // MARK: Paging and copying

    func testResultsOpenOnTheGrammarSuggestion() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        await context.coordinator.requestImprovement()?.value

        XCTAssertEqual(context.coordinator.visibleResultIndex, 0)
    }

    func testPagingMovesBetweenTheTwoSuggestions() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        await context.coordinator.requestImprovement()?.value

        context.coordinator.showNextResult()
        XCTAssertEqual(context.coordinator.visibleResultIndex, 1)

        // Two suggestions, so paging wraps back rather than dead-ending.
        context.coordinator.showNextResult()
        XCTAssertEqual(context.coordinator.visibleResultIndex, 0)
    }

    func testPagingCanSelectASuggestionDirectly() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        await context.coordinator.requestImprovement()?.value
        context.coordinator.showResult(at: 1)

        XCTAssertEqual(context.coordinator.visibleResultIndex, 1)
    }

    func testPagingNeverTouchesTheDocumentOrTheSnapshot() async {
        let context = makeCoordinator(selectedText: "the chosen words")

        await context.coordinator.requestImprovement()?.value
        context.coordinator.showNextResult()

        XCTAssertEqual(context.proxy.insertedText, [])
        XCTAssertEqual(context.proxy.deleteBackwardCalls, 0)
        XCTAssertEqual(
            context.coordinator.improvementSnapshot?.excerpt,
            .selection("the chosen words")
        )
    }

    func testPagingIsIgnoredOutsideTheResultsState() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        context.coordinator.showNextResult()
        context.coordinator.showResult(at: 1)

        XCTAssertEqual(context.coordinator.visibleResultIndex, 0)
    }

    func testTheVisibleSuggestionIsTheOneApplied() async {
        let context = makeCoordinator(selectedText: "the draft")

        await context.coordinator.requestImprovement()?.value
        guard case .results(let suggestions) = context.coordinator.topRowState else {
            return XCTFail("expected results")
        }
        context.coordinator.showNextResult()

        XCTAssertEqual(context.coordinator.applyVisibleSuggestion(), .applied)
        XCTAssertEqual(context.proxy.insertedText, [suggestions.text(at: 1)])
    }

    func testApplyingOutsideTheResultsStateDoesNothing() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        XCTAssertEqual(context.coordinator.applyVisibleSuggestion(), .nothingToApply)
        XCTAssertEqual(context.proxy.insertedText, [])
        XCTAssertEqual(context.proxy.deleteBackwardCalls, 0)
    }

    func testANewRequestOpensOnGrammarAgain() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        await context.coordinator.requestImprovement()?.value
        context.coordinator.showNextResult()
        context.coordinator.dismissImprovementResults()

        await context.coordinator.requestImprovement()?.value

        XCTAssertEqual(
            context.coordinator.visibleResultIndex,
            0,
            "a new result set must not inherit the previous page"
        )
    }

    func testClearingResetsTheVisibleSuggestion() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        await context.coordinator.requestImprovement()?.value
        context.coordinator.showNextResult()
        context.coordinator.clearImprovement()

        XCTAssertEqual(context.coordinator.visibleResultIndex, 0)
    }

    // MARK: Failure categories

    func testEveryFailureCategoryReturnsTheRowToTypingWithAnExplanation() async {
        for failure: KeyboardImprovementFailure in [
            .offline, .rateLimited, .safetyBlocked, .malformedResponse, .providerFailure
        ] {
            let context = makeCoordinator(
                documentContextBeforeInput: "a draft",
                failure: failure
            )

            await context.coordinator.requestImprovement()?.value

            XCTAssertEqual(
                context.coordinator.topRowState,
                .typing,
                "\(failure) must leave the user able to keep writing"
            )
            XCTAssertEqual(context.coordinator.improvementError, .failed(failure))
            XCTAssertFalse(context.coordinator.improvementError?.explanation.isEmpty ?? true)
        }
    }

    func testAMalformedResponseIsRejectedRatherThanShown() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")
        // A client that answers with two identical suggestions.
        context.client.cannedSuggestions = KeyboardToolResults(
            tool: .improve,
            texts: ["Same.", "Same."]
        )

        await context.coordinator.requestImprovement()?.value

        XCTAssertEqual(context.coordinator.topRowState, .typing)
        XCTAssertEqual(context.coordinator.improvementError, .failed(.malformedResponse))
    }

    func testAnEmptySuggestionIsRejectedRatherThanShown() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")
        context.client.cannedSuggestions = KeyboardToolResults(
            tool: .improve,
            texts: ["", "Fine."]
        )

        await context.coordinator.requestImprovement()?.value

        XCTAssertEqual(context.coordinator.improvementError, .failed(.malformedResponse))
    }

    func testAnUnexpectedClientErrorBecomesAProviderFailure() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")
        context.client.unexpectedError = true

        await context.coordinator.requestImprovement()?.value

        XCTAssertEqual(context.coordinator.improvementError, .failed(.providerFailure))
    }

    func testATerminalFailureClearsTheEphemeralSnapshot() async {
        let context = makeCoordinator(
            documentContextBeforeInput: "a draft",
            failure: .offline
        )

        await context.coordinator.requestImprovement()?.value

        XCTAssertNil(context.coordinator.improvementSnapshot)
    }

    func testEveryImprovementErrorExplainsItselfDistinctly() {
        let explanations: [String] = [
            KeyboardImprovementError.unavailable(.requiresFullAccess),
            .unavailable(.notConfigured),
            .rejected(.noTextExposed),
            .rejected(.tooLong(characterCount: 5_000, limit: 4_000)),
            .failed(.offline),
            .failed(.rateLimited),
            .failed(.safetyBlocked),
            .failed(.malformedResponse),
            .failed(.providerFailure)
        ].map(\.explanation)

        XCTAssertEqual(Set(explanations).count, explanations.count)
    }

    // MARK: Ephemeral state clearing

    func testClearingRemovesEveryTraceOfTheWorkflow() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        await context.coordinator.requestImprovement()?.value
        context.coordinator.clearImprovement()

        XCTAssertEqual(context.coordinator.topRowState, .typing)
        XCTAssertNil(context.coordinator.improvementSnapshot)
        XCTAssertNil(context.coordinator.improvementError)
    }

    func testClearingDuringAnInFlightRequestDropsItsLateResult() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")
        context.client.suspendUntilResumed = true

        let task = context.coordinator.requestImprovement()
        // Stands in for view disappearance or session teardown.
        context.coordinator.clearImprovement()
        context.client.resume()
        await task?.value

        XCTAssertEqual(context.coordinator.topRowState, .typing)
        XCTAssertNil(context.coordinator.improvementSnapshot)
    }

    func testDismissingResultsClearsTheSnapshot() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        await context.coordinator.requestImprovement()?.value
        context.coordinator.dismissImprovementResults()

        XCTAssertNil(context.coordinator.improvementSnapshot)
        XCTAssertEqual(context.coordinator.topRowState, .typing)
    }

    func testDismissingDoesNothingWhileImproving() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")
        context.client.suspendUntilResumed = true

        let task = context.coordinator.requestImprovement()
        context.coordinator.dismissImprovementResults()

        XCTAssertEqual(
            context.coordinator.topRowState,
            .improving,
            "dismiss is for results; cancel is for a request in flight"
        )

        context.client.resume()
        await task?.value
    }

    func testTypingClearsAPreviousRequestsError() async {
        let context = makeCoordinator(
            documentContextBeforeInput: "a draft",
            failure: .offline
        )

        await context.coordinator.requestImprovement()?.value
        XCTAssertNotNil(context.coordinator.improvementError)

        context.coordinator.documentDidChange()

        XCTAssertNil(context.coordinator.improvementError)
    }

    func testAKeyPressClearsAPreviousRequestsErrorWithoutWaitingOnTheWritingApp() async {
        let context = makeCoordinator(
            documentContextBeforeInput: "a draft",
            failure: .offline
        )

        await context.coordinator.requestImprovement()?.value
        context.coordinator.press(.letter("x"))

        XCTAssertNil(context.coordinator.improvementError)
    }

    func testTypingDuringARequestDoesNotDisturbIt() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")
        context.client.suspendUntilResumed = true

        let task = context.coordinator.requestImprovement()
        context.coordinator.documentDidChange()

        XCTAssertEqual(context.coordinator.topRowState, .improving)
        XCTAssertNotNil(context.coordinator.improvementSnapshot)

        context.client.resume()
        await task?.value

        guard case .results = context.coordinator.topRowState else {
            return XCTFail("typing must not cancel a request in flight")
        }
    }

    func testTheErrorCanBeClearedOnceTheUserMovesOn() async {
        let context = makeCoordinator(documentContextBeforeInput: "")

        context.coordinator.requestImprovement()
        context.coordinator.clearImprovementError()

        XCTAssertNil(context.coordinator.improvementError)
    }

    // MARK: Helpers

    private struct WorkflowContext {
        let coordinator: KeyboardSessionCoordinator
        let proxy: RecordingImprovementProxy
        let client: FakeImprovementClient
    }

    private func makeCoordinator(
        selectedText: String? = nil,
        documentContextBeforeInput: String? = nil,
        documentContextAfterInput: String? = nil,
        spellingProvider: (any KeyboardSpellingProvider)? = nil,
        failure: KeyboardImprovementFailure? = nil,
        hasFullAccess: Bool = true
    ) -> WorkflowContext {
        let proxy = RecordingImprovementProxy()
        proxy.selectedText = selectedText
        proxy.documentContextBeforeInput = documentContextBeforeInput
        proxy.documentContextAfterInput = documentContextAfterInput

        let client = FakeImprovementClient(failure: failure)
        let coordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: {},
            spellingProvider: spellingProvider,
            improvementClient: client,
            hasFullAccess: hasFullAccess
        )
        return WorkflowContext(coordinator: coordinator, proxy: proxy, client: client)
    }
}

// MARK: - Fakes

// `RecordingImprovementProxy` lives in KeyboardReplacementTests.swift, where
// its document-editing behavior is the subject rather than a detail.

/// An improvement client that records every call and can be held mid-flight.
///
/// Suspension is explicit rather than time-based so tests can observe the
/// Improving state and cancel from it without sleeping.
private final class FakeImprovementClient: KeyboardImprovementClient, @unchecked Sendable {
    private let failure: KeyboardImprovementFailure?

    /// Overrides the returned results, so malformed responses are reachable.
    var cannedSuggestions: KeyboardToolResults?
    /// Throws something outside the failure contract.
    var unexpectedError = false
    /// Holds each call until `resume()`.
    var suspendUntilResumed = false

    private(set) var submittedExcerpts: [String] = []
    /// The tool each call was made with, so sticky selection is assertable.
    private(set) var submittedTools: [KeyboardTool] = []
    private var continuations: [CheckedContinuation<Void, Never>] = []

    var requestCount: Int { submittedExcerpts.count }

    init(failure: KeyboardImprovementFailure? = nil) {
        self.failure = failure
    }

    func resume() {
        suspendUntilResumed = false
        let pending = continuations
        continuations.removeAll()
        for continuation in pending {
            continuation.resume()
        }
    }

    func results(
        for excerpt: String,
        tool: KeyboardTool
    ) async throws -> KeyboardToolResults {
        submittedExcerpts.append(excerpt)
        submittedTools.append(tool)

        if suspendUntilResumed {
            await withCheckedContinuation { continuation in
                continuations.append(continuation)
            }
        }

        if unexpectedError {
            struct UnexpectedError: Error {}
            throw UnexpectedError()
        }
        if let failure {
            throw failure
        }
        if let cannedSuggestions {
            return cannedSuggestions
        }

        // One distinct value per declared result, so any tool is usable here.
        // No field names in the text: the tests assert results carry no protocol
        // prose, and a fake that violated that would hide a real defect.
        let grammar = KeyboardDevelopmentImprovementClient.grammarSuggestion(for: excerpt)
        let clarity = KeyboardDevelopmentImprovementClient.claritySuggestion(for: excerpt)
        let texts = (0..<tool.resultLabels.count).map { index in
            switch index {
            case 0: return grammar
            case 1: return clarity
            default: return clarity + String(repeating: " ·", count: index - 1)
            }
        }
        return KeyboardToolResults(tool: tool, texts: texts)!
    }
}

@MainActor
private final class StubSpellingProvider: KeyboardSpellingProvider {
    private let candidates: [String]

    init(candidates: [String]) {
        self.candidates = candidates
    }

    func candidates(for word: String) -> [String] {
        candidates
    }
}
