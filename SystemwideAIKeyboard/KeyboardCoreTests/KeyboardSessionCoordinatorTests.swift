import XCTest
@testable import KeyboardCore

@MainActor
final class KeyboardSessionCoordinatorTests: XCTestCase {
    func testNativeVisualMetricsMatchThePortraitReferenceGeometry() {
        let metrics = KeyboardVisualMetrics(
            availableWidth: 375,
            verticalProfile: .regular
        )

        XCTAssertEqual(metrics.horizontalInset, 3)
        XCTAssertEqual(metrics.horizontalSpacing, 6)
        XCTAssertEqual(metrics.verticalSpacing, 8)
        XCTAssertEqual(metrics.topInset, 8)
        XCTAssertEqual(metrics.bottomInset, 5)
        XCTAssertEqual(metrics.cornerRadius, 5)
        XCTAssertEqual(metrics.letterFontSize, 22)
        XCTAssertEqual(metrics.actionFontSize, 16)
        XCTAssertEqual(metrics.letterKeyWidth, 31.5, accuracy: 0.001)
        XCTAssertEqual(metrics.secondRowSideInset, 18.75, accuracy: 0.001)
        XCTAssertEqual(metrics.modifierKeyWidth, 42.525, accuracy: 0.001)
        XCTAssertEqual(metrics.globeKeyWidth, 42.525, accuracy: 0.001)
        XCTAssertEqual(metrics.returnKeyWidth, 83.475, accuracy: 0.001)
    }

    func testNativeVisualMetricsCompressVerticallyInLandscape() {
        let portrait = KeyboardVisualMetrics(
            availableWidth: 375,
            verticalProfile: .regular
        )
        let landscape = KeyboardVisualMetrics(
            availableWidth: 724,
            verticalProfile: .compact
        )

        XCTAssertLessThan(landscape.verticalSpacing, portrait.verticalSpacing)
        XCTAssertLessThan(landscape.topInset, portrait.topInset)
        XCTAssertLessThan(landscape.letterFontSize, portrait.letterFontSize)
        XCTAssertEqual(landscape.cornerRadius, 4)
        XCTAssertEqual(landscape.modifierKeyWidth, 56)
        XCTAssertEqual(landscape.returnKeyWidth, 88)
    }

    func testAlphabeticLayoutContainsEveryEnglishQWERTYLetter() {
        let proxy = RecordingDocumentProxy()
        let coordinator = KeyboardSessionCoordinator(documentProxy: proxy, onNextKeyboard: {})

        let letters = coordinator.layout.rows
            .flatMap { $0 }
            .compactMap { key -> Character? in
                guard case let .letter(character) = key else { return nil }
                return character
            }

        XCTAssertEqual(String(letters), "qwertyuiopasdfghjklzxcvbnm")
        XCTAssertEqual(
            coordinator.layout.geometries,
            [.fullWidth, .indented, .modifier, .action]
        )
    }

    func testEveryLetterInsertsItsVisibleLowercaseCharacterThroughTheProxy() {
        let proxy = RecordingDocumentProxy()
        let coordinator = KeyboardSessionCoordinator(documentProxy: proxy, onNextKeyboard: {})

        for character in "qwertyuiopasdfghjklzxcvbnm" {
            coordinator.press(.letter(character))
        }

        XCTAssertEqual(proxy.insertedText.joined(), "qwertyuiopasdfghjklzxcvbnm")
    }

    func testShiftInsertsOneUppercaseLetterThenReturnsToLowercase() {
        let proxy = RecordingDocumentProxy()
        let coordinator = KeyboardSessionCoordinator(documentProxy: proxy, onNextKeyboard: {})

        coordinator.press(.shift)
        XCTAssertTrue(coordinator.isShifted)

        coordinator.press(.letter("a"))

        XCTAssertEqual(proxy.insertedText, ["A"])
        XCTAssertFalse(coordinator.isShifted)

        coordinator.press(.letter("b"))

        XCTAssertEqual(proxy.insertedText, ["A", "b"])
    }

    func testPressingShiftAgainTurnsTheOneShotStateOff() {
        let proxy = RecordingDocumentProxy()
        let coordinator = KeyboardSessionCoordinator(documentProxy: proxy, onNextKeyboard: {})

        coordinator.press(.shift)
        coordinator.press(.shift)

        XCTAssertFalse(coordinator.isShifted)
    }

    func testBackspaceDeletesOneCharacterThroughTheProxy() {
        let proxy = RecordingDocumentProxy()
        let coordinator = KeyboardSessionCoordinator(documentProxy: proxy, onNextKeyboard: {})

        coordinator.press(.backspace)

        XCTAssertEqual(proxy.deleteBackwardCalls, 1)
    }

    func testSpaceAndReturnInsertTheirExpectedTextThroughTheProxy() {
        let proxy = RecordingDocumentProxy()
        let coordinator = KeyboardSessionCoordinator(documentProxy: proxy, onNextKeyboard: {})

        coordinator.press(.space)
        coordinator.press(.returnKey)

        XCTAssertEqual(proxy.insertedText, [" ", "\n"])
    }

    func testReturnTitleCanReflectTheWritingAppsReturnKeyTrait() {
        let proxy = RecordingDocumentProxy()
        let coordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: {},
            returnKeyTitle: "send"
        )

        XCTAssertEqual(coordinator.title(for: .returnKey), "send")
    }

    func testNextKeyboardActionUsesTheInjectedSwitcherAndAppearsOnlyWhenNeeded() {
        let proxy = RecordingDocumentProxy()
        var nextKeyboardCalls = 0
        let coordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: { nextKeyboardCalls += 1 },
            needsInputModeSwitchKey: true
        )

        XCTAssertTrue(coordinator.layout.rows.flatMap { $0 }.contains(.nextKeyboard))

        coordinator.press(.nextKeyboard)

        XCTAssertEqual(nextKeyboardCalls, 1)

        let noGlobeCoordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: { nextKeyboardCalls += 1 },
            needsInputModeSwitchKey: false
        )

        XCTAssertFalse(noGlobeCoordinator.layout.rows.flatMap { $0 }.contains(.nextKeyboard))
        noGlobeCoordinator.press(.nextKeyboard)
        XCTAssertEqual(nextKeyboardCalls, 1)
    }
}

@MainActor
private final class RecordingDocumentProxy: KeyboardDocumentProxy {
    private(set) var insertedText: [String] = []
    private(set) var deleteBackwardCalls = 0

    func insertText(_ text: String) {
        insertedText.append(text)
    }

    func deleteBackward() {
        deleteBackwardCalls += 1
    }
}
