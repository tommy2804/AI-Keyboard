import XCTest
@testable import KeyboardCore

/// Selecting a tool from the toolbox, and what that does to the main button and
/// any results already on screen.
@MainActor
final class KeyboardToolboxTests: XCTestCase {
    func testASessionStartsOnImprove() {
        // A user who never opens the toolbox has the keyboard they had before it
        // existed.
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        XCTAssertEqual(context.coordinator.selectedTool, .improve)
    }

    func testTheSelectedToolIsTheOneRequested() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        context.coordinator.selectTool(.summarize)
        await context.coordinator.requestImprovement()?.value

        XCTAssertEqual(context.client.submittedTools, [.summarize])
    }

    func testTheSelectionPersistsAcrossRequests() async {
        // "Sticky": the button keeps doing the chosen thing until changed.
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        context.coordinator.selectTool(.tone)
        await context.coordinator.requestImprovement()?.value
        context.coordinator.dismissImprovementResults()
        await context.coordinator.requestImprovement()?.value

        XCTAssertEqual(context.client.submittedTools, [.tone, .tone])
        XCTAssertEqual(context.coordinator.selectedTool, .tone)
    }

    func testResultsAreLabeledByTheToolThatProducedThem() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        context.coordinator.selectTool(.tone)
        await context.coordinator.requestImprovement()?.value

        guard case .results(let results) = context.coordinator.topRowState else {
            return XCTFail("expected results")
        }
        XCTAssertEqual(results.tool, .tone)
        XCTAssertEqual(results.count, 3, "Tone offers three registers")
    }

    func testASingleResultToolProducesAnUnpageableRow() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        context.coordinator.selectTool(.translate)
        await context.coordinator.requestImprovement()?.value

        guard case .results(let results) = context.coordinator.topRowState else {
            return XCTFail("expected results")
        }
        XCTAssertEqual(results.count, 1)
        XCTAssertFalse(results.isPageable)
    }

    // MARK: - Switching away

    func testSwitchingToolDiscardsResultsFromThePreviousTool() async {
        // A Grammar Suggestion left on screen under a button that now says
        // "Translate" would invite the user to apply one thinking it was another.
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        await context.coordinator.requestImprovement()?.value
        guard case .results = context.coordinator.topRowState else {
            return XCTFail("expected results before switching")
        }

        context.coordinator.selectTool(.translate)

        XCTAssertEqual(context.coordinator.topRowState, .typing)
        XCTAssertNil(context.coordinator.improvementSnapshot)
    }

    func testSwitchingToolCancelsARequestInFlight() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")
        context.client.suspendUntilResumed = true

        let task = context.coordinator.requestImprovement()
        XCTAssertTrue(context.coordinator.isImproving)

        context.coordinator.selectTool(.ask)
        context.client.resume()
        await task?.value

        // The abandoned request must not deliver results under the new tool.
        XCTAssertEqual(context.coordinator.topRowState, .typing)
        XCTAssertNil(context.coordinator.improvementError)
    }

    func testReselectingTheSameToolLeavesResultsAlone() async {
        // Tapping the tool that is already active is a no-op, not a reset.
        let context = makeCoordinator(documentContextBeforeInput: "a draft")

        await context.coordinator.requestImprovement()?.value
        context.coordinator.selectTool(.improve)

        guard case .results = context.coordinator.topRowState else {
            return XCTFail("results were discarded by a no-op selection")
        }
    }

    func testAnInFlightRequestKeepsTheToolItStartedWith() async {
        // The results must be labeled with the tool that produced them even if
        // the user picks another one mid-flight.
        let context = makeCoordinator(documentContextBeforeInput: "a draft")
        context.client.suspendUntilResumed = true

        context.coordinator.selectTool(.summarize)
        let task = context.coordinator.requestImprovement()
        context.coordinator.selectTool(.tone)
        context.client.resume()
        await task?.value

        XCTAssertEqual(
            context.client.submittedTools,
            [.summarize],
            "the request went out under the tool selected at the time"
        )
    }

    // MARK: - Gating applies to every tool

    func testNoToolTransmitsInLocalMode() {
        // Full Access gates the seam, not one particular tool.
        for tool in KeyboardTool.allCases {
            let context = makeCoordinator(
                documentContextBeforeInput: "a draft",
                hasFullAccess: false
            )
            context.coordinator.selectTool(tool)

            XCTAssertNil(context.coordinator.requestImprovement(), "\(tool)")
            XCTAssertEqual(context.client.requestCount, 0, "\(tool): no draft may leave")
            XCTAssertEqual(
                context.coordinator.improvementError,
                .unavailable(.requiresFullAccess),
                "\(tool)"
            )
        }
    }

    // MARK: - Paging with more than two results

    func testPagingWrapsThroughAllThreeToneResults() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")
        context.coordinator.selectTool(.tone)
        await context.coordinator.requestImprovement()?.value

        XCTAssertEqual(context.coordinator.visibleResultIndex, 0)
        context.coordinator.showNextResult()
        XCTAssertEqual(context.coordinator.visibleResultIndex, 1)
        context.coordinator.showNextResult()
        XCTAssertEqual(context.coordinator.visibleResultIndex, 2)
        context.coordinator.showNextResult()
        XCTAssertEqual(context.coordinator.visibleResultIndex, 0, "wraps rather than dead-ending")
    }

    func testPagingBackwardsWrapsToTheLastResult() async {
        let context = makeCoordinator(documentContextBeforeInput: "a draft")
        context.coordinator.selectTool(.tone)
        await context.coordinator.requestImprovement()?.value

        context.coordinator.showPreviousResult()

        XCTAssertEqual(context.coordinator.visibleResultIndex, 2)
    }

    func testAnOutOfRangeSelectionIsIgnored() async {
        // A stale control must not silently act on a different result.
        let context = makeCoordinator(documentContextBeforeInput: "a draft")
        context.coordinator.selectTool(.translate)
        await context.coordinator.requestImprovement()?.value

        context.coordinator.showResult(at: 5)

        XCTAssertEqual(context.coordinator.visibleResultIndex, 0)
    }

    // MARK: - Helpers

    private struct Context {
        let coordinator: KeyboardSessionCoordinator
        let proxy: ToolboxProxy
        let client: ToolboxClient
    }

    private func makeCoordinator(
        documentContextBeforeInput: String? = nil,
        hasFullAccess: Bool = true
    ) -> Context {
        let proxy = ToolboxProxy()
        proxy.documentContextBeforeInput = documentContextBeforeInput

        let client = ToolboxClient()
        let coordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: {},
            improvementClient: client,
            hasFullAccess: hasFullAccess
        )
        return Context(coordinator: coordinator, proxy: proxy, client: client)
    }
}

@MainActor
private final class ToolboxProxy: KeyboardDocumentProxy {
    var documentContextBeforeInput: String?
    var documentContextAfterInput: String?
    var selectedText: String?
    private(set) var insertedText: [String] = []
    func insertText(_ text: String) { insertedText.append(text) }
    func deleteBackward() {}
}

/// Records which tool each request used, and can be held mid-flight.
private final class ToolboxClient: KeyboardImprovementClient, @unchecked Sendable {
    private(set) var submittedTools: [KeyboardTool] = []
    var suspendUntilResumed = false

    private var continuations: [CheckedContinuation<Void, Never>] = []

    var requestCount: Int { submittedTools.count }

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
        submittedTools.append(tool)

        if suspendUntilResumed {
            await withCheckedContinuation { continuation in
                continuations.append(continuation)
            }
        }

        // Distinct per position, and free of field names.
        let texts = (0..<tool.resultLabels.count).map { index in
            "result \(index) for \(excerpt)"
        }
        return KeyboardToolResults(tool: tool, texts: texts)!
    }
}
