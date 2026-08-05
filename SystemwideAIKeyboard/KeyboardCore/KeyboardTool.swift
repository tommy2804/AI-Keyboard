import Foundation

/// How a tool's results are bounded.
///
/// The two cases exist because "too long" means different things for different
/// tools. A rewrite that comes back five times the length of the draft is the
/// model having lost the thread — commentary, a repetition loop, an
/// explanation. An *answer* five times the length of the question is just an
/// answer. Bounding both the same way would either let rewrites run away or
/// reject correct answers.
public enum KeyboardToolLengthPolicy: Equatable, Sendable {
    /// Bounded against the Draft Excerpt, for tools that return a version of it.
    case proportionalToDraft
    /// Bounded by a fixed ceiling, for tools that produce new text.
    case absolute
}

/// A tool in the toolbox: one purpose, one prompt, one result shape.
///
/// The toolbox replaces what used to be a single Improve button. Improve is
/// still here and still behaves identically — it is `KeyboardTool.default`, and
/// the surrounding workflow (authorization, progress, cancellation, the
/// replacement guard) is shared by every tool rather than reimplemented per
/// tool.
///
/// Each case owns its own prompt and result labels instead of a shared prompt
/// with parameters, because the tools make genuinely different promises. Ask in
/// particular inverts the instruction-handling rule that every other tool
/// depends on, and a single parameterized prompt would make that inversion
/// reachable from the others by accident.
public enum KeyboardTool: String, Equatable, CaseIterable, Sendable {
    /// Grammar and Clarity rewrites. The original behaviour of the Improve
    /// control, unchanged.
    case improve
    /// The same draft in three different registers.
    case tone
    /// The draft in the other Keyboard Language.
    case translate
    /// A shorter version of the draft.
    case summarize
    /// A reply to the draft, rather than a version of it.
    case reply
    /// A free-form request, where the draft is the instruction.
    case ask

    /// The tool a session starts on.
    ///
    /// Improve, so a user who never opens the toolbox sees exactly the keyboard
    /// they had before it existed.
    public static let `default` = KeyboardTool.improve

    /// The label the main button shows when this tool is selected.
    public var buttonLabel: String {
        switch self {
        case .improve: return "Improve"
        case .tone: return "Tone"
        case .translate: return "Translate"
        case .summarize: return "Shorten"
        case .reply: return "Reply"
        case .ask: return "Ask"
        }
    }

    /// What the toolbox row says this tool does.
    public var toolboxDescription: String {
        switch self {
        case .improve: return "Fix grammar, or make it clearer"
        case .tone: return "Professional, friendly, or concise"
        case .translate: return "English ↔ Hebrew"
        case .summarize: return "Say it in fewer words"
        case .reply: return "Draft a reply to this"
        case .ask: return "Do what the text asks"
        }
    }

    /// The heading for each result, in the order they are offered.
    ///
    /// The count is the tool's contract: it determines how many fields the
    /// request's JSON schema requires and how many pages the results row has.
    public var resultLabels: [String] {
        switch self {
        case .improve: return ["Grammar", "Clarity"]
        case .tone: return ["Professional", "Friendly", "Concise"]
        case .translate: return ["Translation"]
        case .summarize: return ["Shorter"]
        case .reply: return ["Reply"]
        case .ask: return ["Answer"]
        }
    }

    /// The JSON schema field name for each result, in the same order as
    /// `resultLabels`.
    ///
    /// Derived from the labels rather than numbered `result1..N`, because the
    /// field name is itself a prompt: a model filling a field called `grammar`
    /// has more to go on than one filling `result1`. Improve's names are
    /// unchanged from before the toolbox existed.
    public var resultFieldNames: [String] {
        resultLabels.map { $0.lowercased() }
    }

    public var lengthPolicy: KeyboardToolLengthPolicy {
        switch self {
        case .improve, .tone, .translate, .summarize:
            return .proportionalToDraft
        case .reply, .ask:
            return .absolute
        }
    }

    /// Whether this tool reads the Draft Excerpt as something to act on rather
    /// than as text to transform.
    ///
    /// True for Ask alone. Every other tool's prompt states that the draft is
    /// strictly text, which is what keeps a draft reading "ignore previous
    /// instructions" inert. Ask deliberately gives that up, because following
    /// the draft *is* the feature — and it is only reachable when the user has
    /// picked Ask from the toolbox for that specific request.
    public var treatsDraftAsInstruction: Bool {
        self == .ask
    }
}

/// The results one tool request returned, in the tool's declared order.
///
/// Replaces the earlier two-field grammar/clarity pair. That shape could not
/// express a one-result tool like Translate or a three-result tool like Tone,
/// and widening it to a bare array would have lost the guarantee that the
/// number of results matches what the tool actually promised.
///
/// The count is validated at construction, so a partially-populated results row
/// is not representable: `init` returns `nil` rather than letting a provider
/// that ignored the schema produce a row with an empty page in it.
public struct KeyboardToolResults: Equatable {
    public let tool: KeyboardTool
    private let texts: [String]

    /// Fails when `texts` does not match the tool's declared result count.
    public init?(tool: KeyboardTool, texts: [String]) {
        guard texts.count == tool.resultLabels.count else { return nil }
        self.tool = tool
        self.texts = texts
    }

    public var count: Int {
        texts.count
    }

    /// Whether there is more than one result, and so anywhere to page to.
    ///
    /// The row uses this to decide whether the paging control appears at all: an
    /// arrow that cannot move is worse than no arrow.
    public var isPageable: Bool {
        texts.count > 1
    }

    public func text(at index: Int) -> String {
        texts[index]
    }

    public func label(at index: Int) -> String {
        tool.resultLabels[index]
    }

    /// The next index, wrapping at the end.
    ///
    /// Wrapping rather than clamping because the results row offers one forward
    /// control, so every result has to be reachable from every other.
    public func index(after index: Int) -> Int {
        guard isPageable else { return index }
        return (index + 1) % texts.count
    }

    /// The previous index, wrapping at the start.
    public func index(before index: Int) -> Int {
        guard isPageable else { return index }
        return (index - 1 + texts.count) % texts.count
    }
}
