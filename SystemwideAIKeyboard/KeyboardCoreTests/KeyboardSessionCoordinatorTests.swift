import XCTest
@testable import KeyboardCore

@MainActor
final class KeyboardSessionCoordinatorTests: XCTestCase {
    func testMinimalKeyInsertsItsDocumentedCharacterThroughTheInjectedProxy() {
        let proxy = RecordingDocumentProxy()
        let coordinator = KeyboardSessionCoordinator(documentProxy: proxy, onNextKeyboard: {})

        coordinator.pressMinimalKey()

        XCTAssertEqual(proxy.insertedText, ["a"])
    }

    func testNextKeyboardActionUsesTheInjectedSwitcher() {
        let proxy = RecordingDocumentProxy()
        var nextKeyboardCalls = 0
        let coordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: { nextKeyboardCalls += 1 }
        )

        coordinator.pressNextKeyboard()

        XCTAssertEqual(nextKeyboardCalls, 1)
    }
}

@MainActor
private final class RecordingDocumentProxy: KeyboardDocumentProxy {
    private(set) var insertedText: [String] = []

    func insertText(_ text: String) {
        insertedText.append(text)
    }

    func deleteBackward() {}
}
