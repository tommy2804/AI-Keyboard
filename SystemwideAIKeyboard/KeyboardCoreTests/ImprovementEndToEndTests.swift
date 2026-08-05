import XCTest
@testable import KeyboardCore

/// Drives the real development client — real Task.sleep, real async path —
/// rather than the suspend-on-demand fake the workflow tests use.
@MainActor
final class ImprovementEndToEndTests: XCTestCase {
    func testTheWholeFlowRunsAgainstTheRealDevelopmentClient() async {
        let proxy = E2EProxy()
        proxy.documentContextBeforeInput = "i really think this  sentance is "
        proxy.documentContextAfterInput = "basically fine"

        let coordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: {},
            improvementClient: KeyboardDevelopmentImprovementClient(
                responseDelay: .milliseconds(50)
            ),
            hasFullAccess: true
        )

        XCTAssertEqual(coordinator.topRowState, .typing)

        let task = coordinator.requestImprovement()
        XCTAssertEqual(coordinator.topRowState, .improving, "progress state is observable")

        await task?.value

        guard case .results(let results) = coordinator.topRowState else {
            return XCTFail("expected results, got \(coordinator.topRowState)")
        }
        XCTAssertEqual(results.tool, .improve, "the default tool ran")
        XCTAssertEqual(results.count, 2)
        XCTAssertNotEqual(results.text(at: 0), results.text(at: 1))
        XCTAssertEqual(proxy.insertedText, [], "nothing was inserted automatically")

        coordinator.dismissImprovementResults()
        XCTAssertEqual(coordinator.topRowState, .typing)
    }

    func testCancellingARealInFlightRequestLeavesNothingBehind() async {
        let proxy = E2EProxy()
        proxy.documentContextBeforeInput = "a draft worth improving"

        let coordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: {},
            improvementClient: KeyboardDevelopmentImprovementClient(
                responseDelay: .milliseconds(400)
            ),
            hasFullAccess: true
        )

        let task = coordinator.requestImprovement()
        XCTAssertEqual(coordinator.topRowState, .improving)

        // Cancel while the real client is genuinely mid-sleep.
        try? await Task.sleep(for: .milliseconds(50))
        coordinator.cancelImprovement()
        await task?.value

        XCTAssertEqual(coordinator.topRowState, .typing)
        XCTAssertNil(coordinator.improvementSnapshot)
        XCTAssertNil(coordinator.improvementError)
    }
}

@MainActor
private final class E2EProxy: KeyboardDocumentProxy {
    var documentContextBeforeInput: String?
    var documentContextAfterInput: String?
    var selectedText: String?
    private(set) var insertedText: [String] = []
    func insertText(_ text: String) { insertedText.append(text) }
    func deleteBackward() {}
}
