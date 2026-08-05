import XCTest
@testable import KeyboardCore

/// The variable-length results a tool returns, and how the row pages through
/// them.
final class KeyboardToolResultsTests: XCTestCase {
    func testResultsKeepTheOrderTheToolDeclared() {
        // Order is the tool's contract: Improve's first result is the Grammar
        // Suggestion, and the row opens on it.
        let results = KeyboardToolResults(
            tool: .improve,
            texts: ["Fixed grammar.", "Clearer phrasing."]
        )

        XCTAssertEqual(results?.count, 2)
        XCTAssertEqual(results?.label(at: 0), "Grammar")
        XCTAssertEqual(results?.text(at: 0), "Fixed grammar.")
        XCTAssertEqual(results?.label(at: 1), "Clarity")
        XCTAssertEqual(results?.text(at: 1), "Clearer phrasing.")
    }

    func testASingleResultToolIsRepresentable() {
        // The old two-field shape could not express this at all.
        let results = KeyboardToolResults(tool: .ask, texts: ["Chaim Laskov."])

        XCTAssertEqual(results?.count, 1)
        XCTAssertEqual(results?.label(at: 0), "Answer")
    }

    func testAThreeResultToolIsRepresentable() {
        let results = KeyboardToolResults(
            tool: .tone,
            texts: ["Formal.", "Warm.", "Terse."]
        )

        XCTAssertEqual(results?.count, 3)
        XCTAssertEqual(
            (0..<3).map { results!.label(at: $0) },
            ["Professional", "Friendly", "Concise"]
        )
    }

    func testTheWrongNumberOfTextsIsRejected() {
        // A provider that returned one field for a two-result tool has not
        // honoured the schema, and a half-populated row would be worse than an
        // honest failure.
        XCTAssertNil(KeyboardToolResults(tool: .improve, texts: ["only one"]))
        XCTAssertNil(
            KeyboardToolResults(tool: .improve, texts: ["one", "two", "three"])
        )
        XCTAssertNil(KeyboardToolResults(tool: .ask, texts: []))
    }

    // MARK: - Paging

    func testPagingWrapsAroundInBothDirections() {
        // Wrapping rather than clamping, because the row's one arrow has to be
        // able to reach every result from any starting point.
        let results = KeyboardToolResults(
            tool: .tone,
            texts: ["a", "b", "c"]
        )!

        XCTAssertEqual(results.index(after: 0), 1)
        XCTAssertEqual(results.index(after: 2), 0, "forward from the last wraps to the first")
        XCTAssertEqual(results.index(before: 0), 2, "back from the first wraps to the last")
    }

    func testPagingASingleResultStaysPut() {
        // Translate has one result, so there is nowhere to page to and the arrow
        // must not appear to do something.
        let results = KeyboardToolResults(tool: .translate, texts: ["שלום"])!

        XCTAssertEqual(results.index(after: 0), 0)
        XCTAssertEqual(results.index(before: 0), 0)
        XCTAssertFalse(results.isPageable)
    }

    func testMultipleResultsArePageable() {
        let results = KeyboardToolResults(tool: .improve, texts: ["a", "b"])!

        XCTAssertTrue(results.isPageable)
    }
}
