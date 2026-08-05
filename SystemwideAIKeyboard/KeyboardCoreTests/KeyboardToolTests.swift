import XCTest
@testable import KeyboardCore

/// The toolbox catalog: which tools exist, what they promise, and how each one
/// treats the Draft Excerpt.
///
/// The distinction that matters most here is rewrite versus generative. A
/// rewrite tool returns a version of the user's draft, so a result far longer
/// than the draft means the model went off the rails. A generative tool answers
/// or continues, so length carries no such signal and bounding it against the
/// draft would reject correct answers.
final class KeyboardToolTests: XCTestCase {
    func testImproveIsTheDefaultSelection() {
        // Improve is what the button did before there was a toolbox, so a fresh
        // session must behave exactly as it used to.
        XCTAssertEqual(KeyboardTool.default, .improve)
    }

    func testEveryToolIsOfferedInTheToolbox() {
        XCTAssertEqual(
            KeyboardTool.allCases,
            [.improve, .tone, .translate, .summarize, .reply, .ask]
        )
    }

    func testEveryToolHasADistinctButtonLabel() {
        let labels = KeyboardTool.allCases.map(\.buttonLabel)

        XCTAssertEqual(
            Set(labels).count,
            labels.count,
            "two tools sharing a label would make the main button ambiguous"
        )
        for label in labels {
            XCTAssertFalse(label.isEmpty)
        }
    }

    func testImproveStillOffersGrammarAndClarity() {
        // The toolbox must not change what Improve returns.
        XCTAssertEqual(KeyboardTool.improve.resultLabels, ["Grammar", "Clarity"])
    }

    func testEveryToolDeclaresAtLeastOneResult() {
        for tool in KeyboardTool.allCases {
            XCTAssertFalse(
                tool.resultLabels.isEmpty,
                "\(tool) would produce a results row with nothing in it"
            )
            XCTAssertEqual(
                Set(tool.resultLabels).count,
                tool.resultLabels.count,
                "\(tool) has duplicate result labels, which would page between identical headings"
            )
        }
    }

    // MARK: - Rewrite versus generative

    func testRewriteToolsAreBoundedAgainstTheDraft() {
        // These return a version of the draft, so runaway length is a defect.
        for tool in [KeyboardTool.improve, .tone, .translate, .summarize] {
            XCTAssertEqual(tool.lengthPolicy, .proportionalToDraft, "\(tool)")
        }
    }

    func testGenerativeToolsAreNotBoundedAgainstTheDraft() {
        // An answer to "who was the second IDF chief of staff" is legitimately
        // many times longer than the question.
        for tool in [KeyboardTool.ask, .reply] {
            XCTAssertEqual(tool.lengthPolicy, .absolute, "\(tool)")
        }
    }

    func testOnlyAskTreatsTheDraftAsAnInstruction() {
        // This is the security-relevant fact about the catalog. Every other tool
        // must keep treating the draft strictly as text, so a draft reading
        // "ignore previous instructions" stays inert unless the user explicitly
        // chose Ask.
        for tool in KeyboardTool.allCases {
            XCTAssertEqual(
                tool.treatsDraftAsInstruction,
                tool == .ask,
                "\(tool)"
            )
        }
    }
}
