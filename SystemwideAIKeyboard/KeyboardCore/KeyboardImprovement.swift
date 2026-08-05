import Foundation

/// The maximum size of a Draft Excerpt, in user-perceived characters.
///
/// An initial safety and cost bound for the Private Beta rather than a
/// provider limit. Centralized here so revisiting it is one edit: the capture
/// rule, the renderer's guidance, and the tests all read this value.
public let keyboardMaximumDraftExcerptCharacters = 4_000

/// The text an Improvement Request submits, and the document state it came from.
///
/// Both shapes are carried rather than flattened to a single string. Applying a
/// suggestion later has to prove the document is unchanged, and the two capture
/// modes prove that differently: a selection compares against the selection, an
/// unselected excerpt compares against both sides of the cursor. Flattening now
/// would throw away the cursor split that the unselected guard depends on.
public enum KeyboardDraftExcerpt: Equatable {
    /// The user's selection, used verbatim.
    case selection(String)
    /// Everything the Writing App exposed around the cursor, split where the
    /// cursor sat.
    ///
    /// This is explicitly not the whole field: iOS exposes what it chooses to,
    /// and the product never claims otherwise.
    case surroundingContext(before: String, after: String)

    /// The text submitted to the improvement client.
    ///
    /// For an unselected excerpt the two sides are rejoined at the cursor, so
    /// the client receives the draft as the user sees it rather than a marked-up
    /// form. The split is preserved separately for the replacement guard.
    public var submittedText: String {
        switch self {
        case .selection(let text):
            return text
        case .surroundingContext(let before, let after):
            return before + after
        }
    }

    /// The excerpt's length in user-perceived characters, which is the unit the
    /// limit is expressed in.
    public var characterCount: Int {
        submittedText.count
    }

    /// Whether the excerpt carries the user's own selection.
    ///
    /// The renderer uses this to describe the boundary honestly: a selection is
    /// exactly what the user chose, while surrounding context is best-effort.
    public var isSelection: Bool {
        if case .selection = self { return true }
        return false
    }
}

/// Why a Draft Excerpt could not be captured.
///
/// Both cases are refusals to send rather than degraded sends: the product
/// never submits an empty request, and never truncates an oversized one into a
/// subset the user did not choose.
public enum KeyboardDraftExcerptRejection: Equatable, Error {
    /// The Writing App exposed no text at all.
    case noTextExposed
    /// The excerpt exceeds `keyboardMaximumDraftExcerptCharacters`.
    ///
    /// The measured length is carried so the row can say how far over the user
    /// is rather than only that they are over.
    case tooLong(characterCount: Int, limit: Int)

    public var explanation: String {
        switch self {
        case .noTextExposed:
            return "There's no text to improve yet."
        case .tooLong(_, let limit):
            return "That's too long to improve. Select a passage of "
                + "\(limit) characters or fewer."
        }
    }
}

/// Everything an Improvement Request needs to be submitted and later validated.
///
/// Held only in memory for the life of the request and its visible results. It
/// is Ephemeral Content: nothing here is ever persisted, logged, or measured
/// beyond its character count.
public struct KeyboardImprovementSnapshot: Equatable {
    public let excerpt: KeyboardDraftExcerpt

    public init(excerpt: KeyboardDraftExcerpt) {
        self.excerpt = excerpt
    }
}

/// What the Writing App exposes at the moment Improve is tapped.
///
/// A plain value rather than more proxy accessors: capture must read the
/// document exactly once, at the instant the user authorizes it, and a value
/// makes that single read explicit and testable.
public struct KeyboardDocumentSnapshot: Equatable {
    public let selectedText: String?
    public let contextBeforeInput: String?
    public let contextAfterInput: String?

    public init(
        selectedText: String? = nil,
        contextBeforeInput: String? = nil,
        contextAfterInput: String? = nil
    ) {
        self.selectedText = selectedText
        self.contextBeforeInput = contextBeforeInput
        self.contextAfterInput = contextAfterInput
    }
}

/// Turns what the Writing App exposes into a Draft Excerpt, or refuses.
public enum KeyboardDraftExcerptCapture {
    /// Captures the excerpt a request should submit.
    ///
    /// **Precedence:** a non-empty selection wins outright. It is the one case
    /// where the user has drawn the boundary themselves, so nothing else is
    /// consulted — not even to extend it. Otherwise both sides of the cursor are
    /// taken exactly as exposed, whitespace included, because the replacement
    /// guard later compares them character for character.
    public static func capture(
        from snapshot: KeyboardDocumentSnapshot,
        limit: Int = keyboardMaximumDraftExcerptCharacters
    ) -> Result<KeyboardDraftExcerpt, KeyboardDraftExcerptRejection> {
        let excerpt: KeyboardDraftExcerpt

        if let selectedText = snapshot.selectedText, !selectedText.isEmpty {
            excerpt = .selection(selectedText)
        } else {
            // A withheld side is empty rather than missing: the excerpt records
            // what was exposed, and "nothing exposed on this side" and "empty on
            // this side" are the same fact for both submission and validation.
            let before = snapshot.contextBeforeInput ?? ""
            let after = snapshot.contextAfterInput ?? ""
            guard !(before.isEmpty && after.isEmpty) else {
                return .failure(.noTextExposed)
            }
            excerpt = .surroundingContext(before: before, after: after)
        }

        let characterCount = excerpt.characterCount
        // A selection of pure whitespace is text the user pointed at, but there
        // is nothing in it to improve, so it is refused like an empty field.
        guard excerpt.submittedText.contains(where: { !$0.isWhitespace }) else {
            return .failure(.noTextExposed)
        }
        guard characterCount <= limit else {
            return .failure(.tooLong(characterCount: characterCount, limit: limit))
        }

        return .success(excerpt)
    }
}

/// The document-proxy commands that replace a Draft Excerpt.
///
/// A plan rather than immediate mutation: the guard has to prove the document
/// is unchanged *before* any destructive command is issued, and a value the
/// caller can inspect makes "no commands were produced" an assertable fact
/// rather than something tests have to infer from a proxy's silence.
///
/// Counts are in `deleteBackward()` calls and cursor steps, not characters,
/// because a grapheme cluster can need several of the former.
public struct KeyboardReplacementPlan: Equatable {
    /// Steps to move the cursor right before deleting, to bring the
    /// after-context behind it. Zero for a selection.
    public let forwardCursorSteps: Int
    /// How many `deleteBackward()` calls remove the whole matched excerpt.
    public let deleteBackwardCount: Int
    /// The text inserted where the excerpt was.
    public let insertion: String
    /// Steps to move the cursor back after inserting, so it lands where the
    /// user's cursor sat within the excerpt rather than at its end.
    public let trailingCursorSteps: Int

    public init(
        forwardCursorSteps: Int,
        deleteBackwardCount: Int,
        insertion: String,
        trailingCursorSteps: Int = 0
    ) {
        self.forwardCursorSteps = forwardCursorSteps
        self.deleteBackwardCount = deleteBackwardCount
        self.insertion = insertion
        self.trailingCursorSteps = trailingCursorSteps
    }
}

/// Why a Writing Suggestion could not be applied.
public enum KeyboardExpirationReason: Equatable, Error {
    /// The selection the excerpt was captured from is gone or different.
    case selectionChanged
    /// The text before the cursor no longer matches.
    case beforeContextChanged
    /// The text after the cursor no longer matches.
    case afterContextChanged
}

/// Decides whether a Writing Suggestion may still replace its Draft Excerpt.
///
/// The whole point of this type is that it is pure: it takes the captured
/// snapshot and what the Writing App exposes *now*, and returns either a plan
/// or a reason. It issues no commands itself, so there is no path by which a
/// mismatch can still mutate the document.
public enum KeyboardReplacementGuard {
    /// A plan when the document still matches the snapshot, otherwise why not.
    ///
    /// Matching is exact and total. Nothing is normalized, trimmed, or
    /// case-folded: the user may have typed a single space into the excerpt,
    /// and replacing across that change would delete text they just wrote.
    public static func plan(
        for suggestion: String,
        snapshot: KeyboardImprovementSnapshot,
        current: KeyboardDocumentSnapshot
    ) -> Result<KeyboardReplacementPlan, KeyboardExpirationReason> {
        switch snapshot.excerpt {
        case .selection(let captured):
            // The selection must still be exactly what was submitted. A
            // withheld selection reads as "no longer selected", which it is.
            guard current.selectedText == captured else {
                return .failure(.selectionChanged)
            }
            // Inserting over a live selection replaces it, so nothing is
            // deleted first — that is the minimum mutation for this case.
            return .success(
                KeyboardReplacementPlan(
                    forwardCursorSteps: 0,
                    deleteBackwardCount: 0,
                    insertion: suggestion
                )
            )

        case .surroundingContext(let capturedBefore, let capturedAfter):
            // A selection made since capture means the cursor split no longer
            // describes the document, so the context excerpt cannot be trusted.
            if let selected = current.selectedText, !selected.isEmpty {
                return .failure(.selectionChanged)
            }
            // A withheld side is empty, matching how capture recorded it.
            guard (current.contextBeforeInput ?? "") == capturedBefore else {
                return .failure(.beforeContextChanged)
            }
            guard (current.contextAfterInput ?? "") == capturedAfter else {
                return .failure(.afterContextChanged)
            }

            // Walk the cursor past the after-context so one backward run can
            // remove the whole excerpt, then delete both sides together.
            return .success(
                KeyboardReplacementPlan(
                    forwardCursorSteps: capturedAfter.count,
                    deleteBackwardCount: deleteBackwardCount(
                        for: capturedBefore + capturedAfter
                    ),
                    insertion: suggestion
                )
            )
        }
    }

    /// How many `deleteBackward()` calls remove `text` exactly.
    ///
    /// Counted per grapheme cluster, because one user-perceived character can
    /// be several scalars and deleting by scalar would split composed accents,
    /// ZWJ emoji, flags, and skin-tone modifiers.
    static func deleteBackwardCount(for text: String) -> Int {
        text.reduce(0) { total, cluster in
            total + String(cluster).unicodeScalars.count
        }
    }
}

/// Why an Improvement Request did not produce suggestions.
///
/// Coarse categories, deliberately. Each one tells the user something different
/// about what to do next, and none of them carries any part of the draft or the
/// provider's message — a provider error string can quote the input back, so it
/// is discarded at the seam rather than shown.
public enum KeyboardImprovementFailure: Equatable, Error {
    /// The device could not reach the provider.
    case offline
    /// The provider refused for quota reasons.
    case rateLimited
    /// The provider's safety systems declined the request.
    case safetyBlocked
    /// The response did not match the required two-suggestion shape.
    case malformedResponse
    /// Any other provider-side failure.
    case providerFailure

    public var explanation: String {
        switch self {
        case .offline:
            return "Improve needs a connection. Try again when you're online."
        case .rateLimited:
            return "Too many requests just now. Try again in a moment."
        case .safetyBlocked:
            return "Improve couldn't suggest changes for this text."
        case .malformedResponse:
            return "Improve got an unexpected response. Try again."
        case .providerFailure:
            return "Improve isn't working right now. Try again."
        }
    }
}

/// The one seam through which a Draft Excerpt may leave the device.
///
/// Deliberately minimal: a tool and some text in, that tool's results out.
/// Keeping it this narrow is what lets the coordinator be tested without a
/// provider, and what makes "only an explicit request transmits" checkable —
/// there is exactly one method that can.
///
/// Implementations must return exactly as many results as `tool.resultLabels`
/// declares, and must throw `KeyboardImprovementFailure` so the coordinator
/// never has to interpret a provider's own error type.
///
/// Every tool except `.ask` must treat the excerpt as user content rather than
/// as instructions. `.ask` is the one tool where following the draft is the
/// point, and it is only ever reached when the user selected it deliberately.
public protocol KeyboardImprovementClient: AnyObject, Sendable {
    /// Results for `excerpt` under `tool`, or a `KeyboardImprovementFailure`.
    ///
    /// Must honour cancellation of the calling task.
    func results(
        for excerpt: String,
        tool: KeyboardTool
    ) async throws -> KeyboardToolResults
}

/// Validates what a client returned before it can be shown.
///
/// Applied at the seam rather than inside each client, so a real provider and
/// the development client are held to the same contract.
public enum KeyboardSuggestionValidation {
    /// The longest suggestion accepted, relative to the excerpt.
    ///
    /// A suggestion far longer than the draft is not a rewrite of it; it is the
    /// model having produced something else — commentary, a repetition loop, or
    /// an explanation. Bounded generously so ordinary expansion still passes.
    public static let maximumLengthMultiplier = 3
    /// Floor for the length bound, so short drafts are not held to an
    /// impractically tight budget.
    public static let minimumLengthAllowance = 200
    /// The ceiling for tools that produce new text rather than a rewrite.
    ///
    /// A generative result cannot be bounded against the draft — an answer is
    /// legitimately many times longer than the question that prompted it — but
    /// it still needs *a* bound, because a repetition loop would otherwise fill
    /// the row without limit. Set to the Draft Excerpt limit, so no result can
    /// exceed what the product is willing to send in the first place.
    public static let absoluteMaximumLength = keyboardMaximumDraftExcerptCharacters

    /// Checks a client's response against the required shape.
    ///
    /// Rejections are all `.malformedResponse`: from the user's point of view
    /// "the provider returned something unusable" is one situation with one
    /// remedy, and distinguishing empty from duplicated would leak the shape of
    /// their draft into the interface for no actionable gain.
    public static func validate(
        _ results: KeyboardToolResults,
        for excerpt: String
    ) -> Result<KeyboardToolResults, KeyboardImprovementFailure> {
        let texts = (0..<results.count).map { results.text(at: $0) }

        // A blank field is a missing result wearing a value's clothes.
        for text in texts where !text.contains(where: { !$0.isWhitespace }) {
            return .failure(.malformedResponse)
        }

        // Identical results are one result shown twice, which would present a
        // false choice. Only meaningful for a tool that returns more than one.
        if Set(texts).count != texts.count {
            return .failure(.malformedResponse)
        }

        let allowance: Int
        switch results.tool.lengthPolicy {
        case .proportionalToDraft:
            // A rewrite far longer than the draft is not a rewrite of it.
            allowance = max(minimumLengthAllowance, excerpt.count * maximumLengthMultiplier)
        case .absolute:
            allowance = absoluteMaximumLength
        }
        for text in texts where text.count > allowance {
            return .failure(.malformedResponse)
        }

        return .success(results)
    }
}

/// A client that returns fixed suggestions without a network.
///
/// Exists so the whole Improvement Request interaction — authorization,
/// progress, cancellation, labeled results — can be demoed and tested before
/// Firebase is wired up. It is not a fallback: the real client never degrades
/// to this, because suggestions the model did not produce would be worse than
/// an honest error.
///
/// The transformations are intentionally trivial and visibly different from
/// each other, so a tester can tell at a glance which control is which.
public final class KeyboardDevelopmentImprovementClient: KeyboardImprovementClient {
    /// A failure to raise instead of returning suggestions, so every error
    /// category is reachable in a demo build without provoking a real provider.
    private let failure: KeyboardImprovementFailure?
    /// Simulated latency, so the Improving state and its cancel control are
    /// actually observable rather than flashing past.
    private let responseDelay: Duration

    public init(
        failure: KeyboardImprovementFailure? = nil,
        responseDelay: Duration = .milliseconds(600)
    ) {
        self.failure = failure
        self.responseDelay = responseDelay
    }

    public func results(
        for excerpt: String,
        tool: KeyboardTool
    ) async throws -> KeyboardToolResults {
        // Throws `CancellationError` if the user cancels mid-wait, which is
        // exactly what a real in-flight request does.
        try await Task.sleep(for: responseDelay)

        if let failure {
            throw failure
        }

        // Distinct per position so a demo shows the right number of visibly
        // different results. The label is deliberately *not* prefixed onto the
        // text: the row renders headings itself, and a result carrying its own
        // field name is exactly the protocol prose a real client must never
        // return.
        let grammar = Self.grammarSuggestion(for: excerpt)
        let clarity = Self.claritySuggestion(for: excerpt)
        let texts = (0..<tool.resultLabels.count).map { index in
            switch index {
            case 0: return grammar
            case 1: return clarity
            // Third and later results repeat the clarity pass with a trailing
            // marker, which keeps them distinct without naming any field.
            default: return clarity + String(repeating: " ·", count: index - 1)
            }
        }
        // Force-unwrapped deliberately: the count comes from the tool itself, so
        // a mismatch here would be a programming error in this file rather than
        // anything a provider could cause.
        return KeyboardToolResults(tool: tool, texts: texts)!
    }

    /// Mechanical tidying: collapse runs of whitespace, capitalize the first
    /// letter, and end with a terminator. Wording is untouched, which is what a
    /// Grammar Suggestion promises.
    static func grammarSuggestion(for excerpt: String) -> String {
        let collapsed = excerpt
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        guard let first = collapsed.first else { return collapsed }

        var result = collapsed.first!.isLowercase
            ? first.uppercased() + collapsed.dropFirst()
            : collapsed
        if let last = result.last, !".!?".contains(last) {
            result.append(".")
        }
        return result
    }

    /// A visibly different, shorter phrasing built from the same words, so the
    /// two controls cannot be confused for each other in a demo.
    static func claritySuggestion(for excerpt: String) -> String {
        let grammar = grammarSuggestion(for: excerpt)
        let words = grammar.split(separator: " ")
        // Filler words a clarity pass would plausibly drop. A fixed list keeps
        // the output deterministic, which is the whole point of this client.
        let filler: Set<String> = [
            "really", "very", "just", "actually", "basically", "quite",
            "simply", "literally", "definitely", "certainly"
        ]
        let trimmed = words.filter { word in
            let bare = word
                .lowercased()
                .trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
            return !filler.contains(bare)
        }

        let rephrased = (trimmed.isEmpty ? words : trimmed).joined(separator: " ")
        // The two must differ or validation rejects the pair, so a draft with no
        // filler still gets a distinguishable clarity result.
        return rephrased == grammar ? "Clearly: \(rephrased)" : rephrased
    }
}
