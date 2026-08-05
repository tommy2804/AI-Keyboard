import Foundation

public enum KeyboardVerticalProfile: Equatable {
    case regular
    case compact
}

/// Device-independent geometry used by the UIKit renderer.
///
/// The system owns the keyboard's overall size. These values reproduce the
/// proportions of the English iPhone keyboard inside the width iOS provides.
public struct KeyboardVisualMetrics: Equatable {
    public let horizontalInset: Double
    public let horizontalSpacing: Double
    public let verticalSpacing: Double
    public let topInset: Double
    public let bottomInset: Double
    public let cornerRadius: Double
    public let letterFontSize: Double
    public let actionFontSize: Double
    public let letterKeyWidth: Double
    public let secondRowSideInset: Double
    public let modifierKeyWidth: Double
    public let globeKeyWidth: Double
    public let returnKeyWidth: Double

    /// How far the press callout's bubble extends past each side of its key.
    ///
    /// The system callout is noticeably wider than the key it belongs to, which
    /// is what keeps the letter legible under a fingertip.
    public let calloutHorizontalOverhang: Double
    /// Height of the bubble above the key's top edge.
    public let calloutBubbleHeight: Double
    /// Height of the tapered neck joining the bubble to the key.
    public let calloutNeckHeight: Double
    /// How far the callout's neck overlaps into the key it points at.
    ///
    /// The system callout is one continuous shape with the key rather than a
    /// bubble floating above it, so the neck must reach *into* the key's top
    /// edge. A gap here would read as two separate surfaces.
    public let calloutKeyOverlap: Double
    public let calloutFontSize: Double
    public let calloutCornerRadius: Double

    /// Vertical space reserved above the top key row for its own callout.
    ///
    /// Every other row draws its callout over the row above it. The top row has
    /// nothing above it, and an extension cannot draw outside its own bounds, so
    /// without this inset the top row's callout is clamped flat against the
    /// keyboard's top edge. The system keyboard reserves the same gap above `q`.
    public var calloutHeadroom: Double {
        calloutBubbleHeight + calloutNeckHeight - calloutKeyOverlap
    }

    public init(availableWidth: Double, verticalProfile: KeyboardVerticalProfile) {
        let usableWidth = max(0, availableWidth)
        let isCompact = verticalProfile == .compact
        let horizontalInset = isCompact ? 4.0 : 3.0
        let horizontalSpacing = usableWidth <= 320 ? 5.0 : 6.0
        let letterKeyWidth = max(
            0,
            (usableWidth - (horizontalInset * 2) - (horizontalSpacing * 9)) / 10
        )
        let modifierKeyWidth = min(56, max(42, letterKeyWidth * 1.35))

        self.horizontalInset = horizontalInset
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = isCompact ? 5 : 8
        self.topInset = isCompact ? 4 : 8
        self.bottomInset = isCompact ? 3 : 5
        self.cornerRadius = isCompact ? 4 : 5
        // Tuned on device rather than to the system's nominal 25pt: the keys
        // here are drawn slightly narrower than the system's, so matching its
        // point size read small against them.
        self.letterFontSize = isCompact ? 24 : 28
        self.actionFontSize = isCompact ? 15 : 17
        self.letterKeyWidth = letterKeyWidth
        self.secondRowSideInset = (letterKeyWidth + horizontalSpacing) / 2
        self.modifierKeyWidth = modifierKeyWidth
        self.globeKeyWidth = modifierKeyWidth
        self.returnKeyWidth = min(88, max(72, letterKeyWidth * 2.65))

        // Landscape has little vertical room, so the callout shrinks rather
        // than overflowing the keyboard's own bounds.
        self.calloutHorizontalOverhang = isCompact ? 8 : 13
        self.calloutBubbleHeight = isCompact ? 34 : 44
        // A longer neck lifts the bubble further clear of the fingertip while
        // keeping the callout joined to its key.
        self.calloutNeckHeight = isCompact ? 18 : 28
        self.calloutKeyOverlap = isCompact ? 3 : 5
        self.calloutFontSize = isCompact ? 26 : 34
        self.calloutCornerRadius = isCompact ? 8 : 10
    }
}

@MainActor
public protocol KeyboardDocumentProxy: AnyObject {
    /// Text the Writing App exposes immediately before the cursor.
    ///
    /// Writing Apps may withhold this, so every caller must behave sensibly
    /// when it is `nil`.
    var documentContextBeforeInput: String? { get }

    /// Text the Writing App exposes immediately after the cursor.
    ///
    /// Withheld at least as often as the before-context, and never consulted by
    /// typing — only an Improvement Request reads it.
    var documentContextAfterInput: String? { get }

    /// The user's current selection, or `nil` when nothing is selected.
    var selectedText: String? { get }

    func insertText(_ text: String)
    func deleteBackward()

    /// Moves the cursor by `offset` user-perceived characters.
    ///
    /// Needed only by guarded replacement, which must reach text *after* the
    /// cursor to remove it. Typing never moves the cursor, so a Writing App
    /// that ignores this still types correctly.
    func adjustTextPosition(byCharacterOffset offset: Int)
}

public extension KeyboardDocumentProxy {
    /// Writing Apps commonly expose neither, and typing needs neither, so both
    /// default to withheld rather than forcing every conformance to say so.
    var documentContextAfterInput: String? { nil }
    var selectedText: String? { nil }

    /// Typing-only conformances never move the cursor.
    func adjustTextPosition(byCharacterOffset offset: Int) {}
}

public enum KeyboardKey: Hashable, Sendable {
    /// An alphabetic glyph. Shift changes it only when the active language has
    /// case; Hebrew letters still use this case for letter styling and speech.
    case letter(Character)
    /// A non-letter character key: digits, punctuation, and symbols.
    ///
    /// Distinct from `.letter` because letter keys take a press callout and
    /// read as "Letter x" to VoiceOver.
    case character(String)
    case shift
    case backspace
    case space
    case returnKey
    case nextKeyboard
    /// Switches to `page`, which is what makes page transitions layout data
    /// rather than controller logic.
    case switchToPage(KeyboardPage)
}

/// The character pages the keyboard can display.
///
/// Field-aware variants are adaptations of `.alphabetic` rather than pages of
/// their own: an email or URL field changes which characters sit on the
/// alphabetic bottom row, and the numeric and symbol pages stay reachable.
public enum KeyboardPage: Hashable, Sendable {
    case alphabetic
    case numeric
    case symbol
}

/// The alphabetic language rendered by this keyboard extension.
///
/// This is independent of iOS's installed-keyboard list. The extension owns
/// both layouts and tells UIKit which one is active through
/// `primaryLanguageIdentifier`.
public enum KeyboardLanguage: Hashable, Sendable {
    case english
    case hebrew

    public var alternate: KeyboardLanguage {
        switch self {
        case .english:
            return .hebrew
        case .hebrew:
            return .english
        }
    }

    public var primaryLanguageIdentifier: String {
        switch self {
        case .english:
            return "en-US"
        case .hebrew:
            return "he-IL"
        }
    }

    public var spaceBarTitle: String {
        switch self {
        case .english:
            return "English"
        case .hebrew:
            return "עברית"
        }
    }
}

public enum KeyboardSpaceSwipeDirection: Equatable, Sendable {
    case left
    case right
}

/// Classifies the direction of a horizontal gesture that began on the space
/// bar. Either accepted direction toggles to the alternate language; retaining
/// the direction lets the keyboard transition follow the user's finger.
public enum KeyboardSpaceSwipe {
    public static let minimumHorizontalTravel = 44.0
    public static let maximumVerticalTravel = 22.0

    public static func direction(
        horizontalTravel: Double,
        verticalTravel: Double
    ) -> KeyboardSpaceSwipeDirection? {
        guard abs(horizontalTravel) >= minimumHorizontalTravel,
              abs(verticalTravel) <= maximumVerticalTravel,
              abs(horizontalTravel) > abs(verticalTravel) else {
            return nil
        }

        return horizontalTravel > 0 ? .right : .left
    }
}

public enum KeyboardRowGeometry: Equatable {
    case fullWidth
    case indented
    case modifier
    case action
}

public struct KeyboardLayout: Equatable {
    public let rows: [[KeyboardKey]]
    public let geometries: [KeyboardRowGeometry]

    public init(rows: [[KeyboardKey]], geometries: [KeyboardRowGeometry] = []) {
        self.rows = rows
        self.geometries = geometries.count == rows.count
            ? geometries
            : Array(repeating: .fullWidth, count: rows.count)
    }
}

/// The adaptations a Writing App's keyboard type asks for.
///
/// Only the two the product supports are modelled. Every other keyboard type —
/// including ones added to iOS after this ships — maps to `.standard`, which is
/// what makes the fallback total rather than a list to keep up to date.
public enum KeyboardFieldAdaptation: Hashable {
    case standard
    case emailAddress
    case url
}

/// Every layout the keyboard can draw, as data.
///
/// The renderer consumes these rows; it never decides what a page contains. A
/// new page or field adaptation is a change here rather than a new controller,
/// which is what the architecture requires of layout definitions.
public enum KeyboardLayoutData {
    /// The English alphabetic rows, lowercase. Case is applied at render time from
    /// shift state, so the data stays a single source for both cases.
    static let alphabeticRows: [[KeyboardKey]] = [
        Array("qwertyuiop").map { .letter($0) },
        Array("asdfghjkl").map { .letter($0) },
        Array("zxcvbnm").map { .letter($0) }
    ]

    /// The Hebrew iPhone structure shown in the product reference.
    ///
    /// Delete ends the centered eight-letter top row, the ten-letter middle
    /// row spans the keyboard, and the nine-letter bottom row is centered.
    /// Every final-form letter has its own key and Hebrew has no Shift key.
    static let hebrewAlphabeticRows: [[KeyboardKey]] = [
        Array("קראטוןםפ").map { .letter($0) } + [.backspace],
        Array("שדגכעיחלךף").map { .letter($0) },
        Array("זסבהנמצתץ").map { .letter($0) }
    ]

    /// The numeric page, mirroring the iOS English set.
    static let numericRows: [[KeyboardKey]] = [
        "1234567890".map { .character(String($0)) },
        ["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""].map { .character($0) },
        [".", ",", "?", "!", "'"].map { .character($0) }
    ]

    /// The secondary symbol page, mirroring the iOS English set.
    static let symbolRows: [[KeyboardKey]] = [
        ["[", "]", "{", "}", "#", "%", "^", "*", "+", "="].map { .character($0) },
        ["_", "\\", "|", "~", "<", ">", "€", "£", "¥", "•"].map { .character($0) },
        [".", ",", "?", "!", "'"].map { .character($0) }
    ]

    /// Characters an email field puts on the alphabetic bottom row.
    ///
    /// `@` and `.` are the two an address cannot be typed without, so they are
    /// promoted out of the numeric page to save a page switch per address.
    static let emailBottomRowCharacters = ["@", "."]

    /// Characters a URL field puts on the alphabetic bottom row.
    ///
    /// `.` and `/` are the two a URL cannot be typed without. A `.com` key was
    /// considered and rejected: a third key here leaves the space bar below a
    /// usable width on a 375pt keyboard, and the two characters it saves are
    /// both already on this row.
    static let urlBottomRowCharacters = [".", "/"]
}

/// The three capitalization states of the shift key.
public enum KeyboardShiftState: Equatable {
    /// Letters insert lowercase.
    case off
    /// The next letter inserts uppercase, then capitalization returns to `off`.
    case oneShot
    /// Every letter inserts uppercase until shift is pressed again.
    case locked

    public var insertsUppercase: Bool {
        self != .off
    }
}

/// Drives repeated deletion while backspace is held.
///
/// The cadence is driven by an injected scheduler so the extension can use a
/// real timer while tests advance virtual time.
///
/// `action` returns how long to wait before the next tick, which is what lets
/// a held backspace accelerate: the scheduler reschedules itself from that
/// value instead of running at one fixed interval. Returning `nil` stops the
/// repeat.
@MainActor
public protocol KeyboardRepeatScheduler: AnyObject {
    /// Invokes `action` after `delay`, then again after each interval `action`
    /// returns, until it returns `nil` or `cancel()` is called.
    func start(delay: Double, action: @escaping @MainActor () -> Double?)
    /// Stops any scheduled work. Safe to call when nothing is scheduled.
    func cancel()
}

/// What one tick of a held backspace removes.
public enum KeyboardDeleteGranularity: Equatable, Sendable {
    /// One user-perceived character.
    case character
    /// Back to the previous word boundary, trailing whitespace included.
    case word
}

/// How a held backspace escalates the longer it is held.
///
/// Deletion accelerates in three stages: a normal character cadence, a faster
/// character cadence, then whole words at a cadence that keeps accelerating.
/// Expressed as a pure function of elapsed hold time so the ramp is testable
/// without running timers.
public enum KeyboardDeleteEscalation {
    /// Hold-before-repeat delay, matching the system keyboard.
    public static let startDelay = 0.5
    /// Cadence for the first stage.
    public static let characterInterval = 0.1
    /// Elapsed hold after which characters delete twice as fast.
    public static let fastCharacterThreshold = 2.0
    public static let fastCharacterInterval = 0.05
    /// Elapsed hold after which whole words go instead of characters.
    public static let wordThreshold = 3.0
    /// Cadence for the first word deletion.
    ///
    /// Matches the fast character cadence rather than being slower than it: a
    /// held delete must never visibly stall at the moment it starts removing
    /// whole words, and each tick is doing strictly more work than before.
    public static let initialWordInterval = fastCharacterInterval
    /// How much each further second of holding shortens the word cadence.
    public static let wordIntervalDecayPerSecond = 0.005
    /// Floor for the word cadence, so a long hold stays controllable rather
    /// than clearing the field faster than the user can react and release.
    public static let minimumWordInterval = 0.03

    /// What a tick removes after holding for `elapsed` seconds.
    public static func granularity(atElapsed elapsed: Double) -> KeyboardDeleteGranularity {
        elapsed >= wordThreshold ? .word : .character
    }

    /// How long until the next tick after holding for `elapsed` seconds.
    public static func interval(atElapsed elapsed: Double) -> Double {
        if elapsed >= wordThreshold {
            let secondsIntoWordStage = elapsed - wordThreshold
            let decayed = initialWordInterval
                - (secondsIntoWordStage * wordIntervalDecayPerSecond)
            return max(minimumWordInterval, decayed)
        }
        if elapsed >= fastCharacterThreshold {
            return fastCharacterInterval
        }
        return characterInterval
    }
}

/// The single top row's state.
///
/// The row is one surface with three appearances rather than three surfaces.
/// Every exit — dismissal, cancellation, a terminal error, or applying a
/// suggestion — returns to `.typing`, so the row can never strand the user
/// somewhere they cannot type from.
public enum KeyboardTopRowState: Equatable {
    /// Local Spelling Suggestions alongside the Improve control.
    case typing
    /// A request is in flight: progress and a cancel control, nothing else.
    case improving
    /// Labeled Grammar and Clarity controls for a completed request.
    case results(KeyboardToolResults)
}

/// What happened when the user acted on a Writing Suggestion.
///
/// `expired` carries the text rather than copying it here, because the
/// coordinator has no UIKit dependency and the pasteboard is the caller's to
/// touch. That also keeps "what would be copied" assertable in tests without a
/// real pasteboard.
public enum KeyboardSuggestionOutcome: Equatable {
    /// The Draft Excerpt was replaced. Nothing was copied.
    case applied
    /// The document had changed, so nothing was touched. Copy this text.
    case expired(text: String, reason: KeyboardExpirationReason)
    /// There was no visible suggestion to act on.
    case nothingToApply
}

/// Why an Improvement Request could not be started or did not finish.
///
/// One type for both, because the row shows them identically: a short
/// explanation and a return to Typing. Splitting capture problems from provider
/// problems would be a distinction the interface never makes.
public enum KeyboardImprovementError: Equatable {
    /// Improve was tapped while it was unavailable.
    case unavailable(KeyboardImproveUnavailability)
    /// The excerpt could not be captured.
    case rejected(KeyboardDraftExcerptRejection)
    /// The request reached the client and failed.
    case failed(KeyboardImprovementFailure)

    public var explanation: String {
        switch self {
        case .unavailable(let unavailability):
            return unavailability.explanation
        case .rejected(let rejection):
            return rejection.explanation
        case .failed(let failure):
            return failure.explanation
        }
    }
}

/// Why the Improve control cannot be used.
///
/// The control stays visible and explains itself rather than disappearing, so a
/// tester never reads missing AI as a defect.
public enum KeyboardImproveUnavailability: Equatable {
    /// Full Access is off, so no draft text may leave the device.
    case requiresFullAccess
    /// The build has no improvement client, so there is nowhere to send a
    /// Draft Excerpt. Distinct from Local Mode: this one is not the user's to
    /// fix, so it must not tell them to change a setting.
    case notConfigured

    public var explanation: String {
        switch self {
        case .requiresFullAccess:
            return "Improve needs Full Access. Typing and spelling still work."
        case .notConfigured:
            return "Improve isn't available in this build."
        }
    }
}

@MainActor
public final class KeyboardSessionCoordinator {
    public static let defaultReturnKeyTitle = "return"

    /// Matches the system keyboard's hold-before-repeat delay and cadence.
    public static let deleteRepeatDelay = KeyboardDeleteEscalation.startDelay
    public static let deleteRepeatInterval = KeyboardDeleteEscalation.characterInterval

    /// Two shift taps within this window engage caps lock.
    public static let capsLockTapWindow = 0.3

    private static let sentenceTerminators: Set<Character> = [".", "!", "?"]

    private let documentProxy: any KeyboardDocumentProxy
    private let onNextKeyboard: @MainActor () -> Void
    private let deleteRepeatScheduler: (any KeyboardRepeatScheduler)?
    /// Absent when the host cannot offer on-device checking, which leaves the
    /// row with no candidates rather than failing.
    private let spellingProvider: (any KeyboardSpellingProvider)?
    /// The only route a Draft Excerpt can take off the device.
    ///
    /// Absent leaves Improve permanently unavailable rather than failing at tap
    /// time, which is what lets a build ship without a provider configured.
    private let improvementClient: (any KeyboardImprovementClient)?

    public let needsInputModeSwitchKey: Bool
    public private(set) var shiftState: KeyboardShiftState = .off
    public private(set) var returnKeyTitle: String
    public private(set) var isDeleteRepeating = false
    /// The character page on display. Only English `.alphabetic` shows Shift.
    public private(set) var page: KeyboardPage = .alphabetic
    /// The alphabetic layout active inside this keyboard extension.
    public private(set) var language: KeyboardLanguage = .english
    /// The adaptation the current field asks for, which reshapes the alphabetic
    /// bottom row without removing navigation or deletion controls.
    public private(set) var fieldAdaptation: KeyboardFieldAdaptation
    /// The top row's state, which drives everything the row renders.
    public private(set) var topRowState: KeyboardTopRowState = .typing
    /// The most recent error, cleared as soon as the user acts again.
    ///
    /// Held beside the state rather than as a state case: an error returns the
    /// row to Typing immediately — the user must be able to keep writing — and
    /// this is the message shown alongside it until they do.
    public private(set) var improvementError: KeyboardImprovementError?
    /// The in-memory snapshot behind the active request or visible results.
    ///
    /// Ephemeral Content. Cleared on every exit from the workflow, and never
    /// written anywhere by this type.
    public private(set) var improvementSnapshot: KeyboardImprovementSnapshot?
    /// Which suggestion the results row is showing.
    ///
    /// The row has one line and a suggestion is a whole sentence, so the two
    /// are paged rather than shown side by side. This lives here rather than in
    /// the view because it decides what a tap acts on, and that is a decision
    /// the coordinator owns.
    public private(set) var visibleResultIndex = 0
    /// The tool the main button will run.
    ///
    /// Sticky for the life of the session: picking a tool from the toolbox
    /// changes what the button does and says until the user changes it again.
    /// A fresh session starts on `KeyboardTool.default`, so a user who never
    /// opens the toolbox has the keyboard they had before it existed.
    public private(set) var selectedTool = KeyboardTool.default
    /// The Spelling Suggestions on offer, or `nil` when the current word has no
    /// useful candidate. The row shows no spelling controls when this is `nil`.
    public private(set) var spelling: KeyboardSpellingState?
    /// Whether the keyboard may submit a Draft Excerpt.
    ///
    /// Read from runtime Full Access by the extension rather than from stored
    /// onboarding state, and re-read whenever the session refreshes.
    public private(set) var hasFullAccess: Bool

    /// The in-flight request, retained so cancellation can stop it.
    private var improvementTask: Task<Void, Never>?
    /// Identifies the request a completion belongs to.
    ///
    /// A cancelled `Task` can already be past its last suspension point when
    /// cancellation lands, so checking `isCancelled` is not enough to prove a
    /// late result is ignored. Every completion compares this token against the
    /// one it started with and drops itself if the session has moved on.
    private var improvementRequestToken = 0

    private var lastShiftPressTimestamp: Double?
    /// Seconds the current backspace hold has been running, which drives the
    /// deletion ramp. Zero when no hold is active.
    private var deleteHoldElapsed = 0.0

    public var isShifted: Bool {
        shiftState.insertsUppercase
    }

    public var isCapsLocked: Bool {
        shiftState == .locked
    }

    public var primaryLanguageIdentifier: String {
        language.primaryLanguageIdentifier
    }

    /// Whether the Improve control can be tapped.
    public var isImproveAvailable: Bool {
        improveUnavailability == nil
    }

    /// Why Improve cannot be used, or `nil` when it can.
    ///
    /// The control is always rendered; this is what it says when disabled.
    public var improveUnavailability: KeyboardImproveUnavailability? {
        // Full Access is checked first: it is the reason a user can act on, and
        // a build without a client is a configuration fault they cannot.
        if !hasFullAccess { return .requiresFullAccess }
        return improvementClient == nil ? .notConfigured : nil
    }

    /// Whether a request is in flight.
    public var isImproving: Bool {
        topRowState == .improving
    }

    public init(
        documentProxy: any KeyboardDocumentProxy,
        onNextKeyboard: @escaping @MainActor () -> Void,
        needsInputModeSwitchKey: Bool = true,
        returnKeyTitle: String = "return",
        fieldAdaptation: KeyboardFieldAdaptation = .standard,
        deleteRepeatScheduler: (any KeyboardRepeatScheduler)? = nil,
        spellingProvider: (any KeyboardSpellingProvider)? = nil,
        improvementClient: (any KeyboardImprovementClient)? = nil,
        hasFullAccess: Bool = false
    ) {
        self.improvementClient = improvementClient
        self.documentProxy = documentProxy
        self.onNextKeyboard = onNextKeyboard
        self.needsInputModeSwitchKey = needsInputModeSwitchKey
        self.fieldAdaptation = fieldAdaptation
        self.deleteRepeatScheduler = deleteRepeatScheduler
        self.spellingProvider = spellingProvider
        self.hasFullAccess = hasFullAccess
        self.returnKeyTitle = returnKeyTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? Self.defaultReturnKeyTitle
            : returnKeyTitle

        applyAutocapitalization()
        refreshSpelling()
    }

    /// Re-reads runtime Full Access.
    ///
    /// Full Access can be granted or revoked while this extension's process is
    /// alive, so availability is pushed in on every session refresh rather than
    /// captured once. Spelling is deliberately untouched: it is local, so it
    /// stays available either way.
    public func updateFullAccess(_ hasFullAccess: Bool) {
        self.hasFullAccess = hasFullAccess
    }

    /// Selects one of the layouts owned by this extension.
    ///
    /// A real change returns to alphabetic input, clears capitalization, and
    /// re-derives only the language-appropriate local typing state. It never
    /// inserts, deletes, or otherwise inspects more document content than those
    /// local features already use.
    @discardableResult
    public func switchLanguage(to language: KeyboardLanguage) -> Bool {
        guard language != self.language else { return false }

        self.language = language
        page = .alphabetic
        shiftState = .off
        lastShiftPressTimestamp = nil
        improvementError = nil
        // Hebrew has no case. Enter it directly without consulting English
        // sentence capitalization or briefly restoring an English Shift state.
        if language == .english {
            applyAutocapitalization()
        }
        refreshSpelling()
        return true
    }

    /// The rows for the current page and field adaptation.
    ///
    /// Assembled from `KeyboardLayoutData`; Hebrew moves Delete to its top row
    /// and omits English Shift while keeping the same four-row shape.
    public var layout: KeyboardLayout {
        let characterRows: [[KeyboardKey]]
        let thirdRow: [KeyboardKey]
        let firstRowGeometry: KeyboardRowGeometry
        let secondRowGeometry: KeyboardRowGeometry
        let thirdRowGeometry: KeyboardRowGeometry

        switch page {
        case .alphabetic:
            switch language {
            case .english:
                characterRows = Array(KeyboardLayoutData.alphabeticRows.prefix(2))
                thirdRow = [.shift] + KeyboardLayoutData.alphabeticRows[2] + [.backspace]
                firstRowGeometry = .fullWidth
                secondRowGeometry = .indented
                thirdRowGeometry = .modifier
            case .hebrew:
                characterRows = Array(KeyboardLayoutData.hebrewAlphabeticRows.prefix(2))
                thirdRow = KeyboardLayoutData.hebrewAlphabeticRows[2]
                firstRowGeometry = .indented
                secondRowGeometry = .fullWidth
                thirdRowGeometry = .indented
            }
        case .numeric:
            characterRows = Array(KeyboardLayoutData.numericRows.prefix(2))
            thirdRow = [.switchToPage(.symbol)]
                + KeyboardLayoutData.numericRows[2]
                + [.backspace]
            firstRowGeometry = .fullWidth
            secondRowGeometry = .indented
            thirdRowGeometry = .modifier
        case .symbol:
            characterRows = Array(KeyboardLayoutData.symbolRows.prefix(2))
            thirdRow = [.switchToPage(.numeric)]
                + KeyboardLayoutData.symbolRows[2]
                + [.backspace]
            firstRowGeometry = .fullWidth
            secondRowGeometry = .indented
            thirdRowGeometry = .modifier
        }

        return KeyboardLayout(
            rows: characterRows + [thirdRow, actionRow],
            geometries: [
                firstRowGeometry,
                secondRowGeometry,
                thirdRowGeometry,
                .action
            ]
        )
    }

    /// The bottom row: the page switch, globe, field-specific characters,
    /// space, and return.
    ///
    /// Every variant keeps the page switch, space, and return, so no adaptation
    /// can strip the route back to letters or the ability to commit the field.
    /// Deletion lives in the row above and is likewise never removed.
    private var actionRow: [KeyboardKey] {
        // From a character page the switch returns to letters; from letters it
        // opens the numeric page.
        var row: [KeyboardKey] = [
            .switchToPage(page == .alphabetic ? .numeric : .alphabetic)
        ]
        if needsInputModeSwitchKey {
            row.append(.nextKeyboard)
        }
        // Field characters sit beside space only on the alphabetic page: the
        // numeric and symbol pages already carry them.
        if page == .alphabetic {
            row.append(contentsOf: adaptationCharacters.map { .character($0) })
        }
        row.append(contentsOf: [.space, .returnKey])
        return row
    }

    private var adaptationCharacters: [String] {
        switch fieldAdaptation {
        case .standard:
            return []
        case .emailAddress:
            return KeyboardLayoutData.emailBottomRowCharacters
        case .url:
            return KeyboardLayoutData.urlBottomRowCharacters
        }
    }

    /// Handles the Writing App reporting that its text or cursor changed.
    ///
    /// The user can move the cursor without touching this keyboard — by tapping
    /// elsewhere in the field — which silently changes the current word. Both
    /// the pending capital and the Spelling Suggestions are re-derived so the
    /// row can never offer candidates for a word the cursor has left.
    public func documentDidChange() {
        applyAutocapitalization()
        refreshSpelling()
        // The user has moved on, so a previous request's explanation stops
        // being the most useful thing the row can say. The request state itself
        // is untouched: typing during a request is allowed.
        improvementError = nil
    }

    /// Applies the Writing App's field adaptation.
    ///
    /// Switching fields returns to the alphabetic page: the adaptation only
    /// reshapes that page, so staying on a character page would hide it.
    public func updateFieldAdaptation(_ adaptation: KeyboardFieldAdaptation) {
        guard adaptation != fieldAdaptation else { return }
        fieldAdaptation = adaptation
        switchToPage(.alphabetic)
    }

    /// Moves to `page`.
    ///
    /// **Case rule:** leaving the alphabetic page clears shift and caps lock,
    /// and returning re-derives one-shot shift from the cursor's context. Case
    /// is meaningless on a character page, and a caps lock left on before a
    /// digit must not silently return uppercase afterwards. Document content is
    /// never touched by a page switch.
    public func switchToPage(_ page: KeyboardPage) {
        self.page = page
        shiftState = .off
        // The tap that switched pages must not also count toward caps lock.
        lastShiftPressTimestamp = nil

        if page == .alphabetic {
            applyAutocapitalization()
        }
    }

    public func title(for key: KeyboardKey) -> String {
        switch key {
        case .letter(let character):
            let lowercase = String(character).lowercased()
            return isShifted ? lowercase.uppercased() : lowercase
        case .character(let text):
            return text
        case .shift:
            return "⇧"
        case .backspace:
            return "⌫"
        case .space:
            return language.spaceBarTitle
        case .returnKey:
            return returnKeyTitle
        case .nextKeyboard:
            return "globe"
        case .switchToPage(let target):
            // The label names where the key goes, matching the system's
            // "123" / "#+=" / "ABC".
            switch target {
            case .alphabetic:
                return language == .english ? "ABC" : "אבג"
            case .numeric:
                return "123"
            case .symbol:
                return "#+="
            }
        }
    }

    public func updateReturnKeyTitle(_ title: String) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        returnKeyTitle = trimmedTitle.isEmpty ? Self.defaultReturnKeyTitle : title
    }

    /// Handles a key press.
    ///
    /// `timestamp` is supplied by the caller — the extension passes the touch
    /// event's time — so double-tap detection never reads the wall clock.
    public func press(_ key: KeyboardKey, timestamp: Double = 0) {
        // Any key is the user moving on from a previous request's explanation.
        // Cleared here rather than waiting for the Writing App to report the
        // change back, which it is not obliged to do promptly. The request
        // state itself is untouched: typing during a request is allowed.
        improvementError = nil

        switch key {
        case .letter:
            documentProxy.insertText(title(for: key))
            if shiftState == .oneShot {
                shiftState = .off
            }
        case .character(let text):
            // Punctuation and digits ignore shift and never consume a one-shot,
            // so "Hi. " then "1" leaves the pending capital for the next letter.
            documentProxy.insertText(text)
            // Match the system keyboard's fast punctuation flow: Question Mark
            // completes the temporary numbers-page visit and restores letters.
            if text == "?", page != .alphabetic {
                switchToPage(.alphabetic)
            }
        case .shift:
            pressShift(timestamp: timestamp)
            return
        case .switchToPage(let target):
            switchToPage(target)
            return
        case .backspace:
            deleteOneGraphemeCluster()
            applyAutocapitalization()
            refreshSpelling()
            return
        case .space:
            documentProxy.insertText(" ")
        case .returnKey:
            documentProxy.insertText("\n")
        case .nextKeyboard:
            pressNextKeyboard()
            return
        }

        applyAutocapitalization()
        // Whitespace and punctuation end the word rather than correcting it:
        // this only re-derives what is offered and never applies a candidate.
        refreshSpelling()
    }

    public func pressNextKeyboard() {
        guard needsInputModeSwitchKey else { return }
        onNextKeyboard()
    }

    // MARK: - Spelling Suggestions

    /// Recomputes the Spelling Suggestions for the word at the cursor.
    ///
    /// Called after anything that can move the cursor or change the current
    /// word. Candidates are cleared when the cursor is not inside a word, so a
    /// space or punctuation mark empties the row rather than leaving stale
    /// alternatives for a word the user has finished.
    ///
    /// Recomputing does not apply anything: this is the whole of the automatic
    /// behavior, and it only ever changes what is *offered*.
    public func refreshSpelling() {
        guard language == .english,
              let spellingProvider,
              let currentWord = KeyboardWordBoundary.currentWord(
                before: documentProxy.documentContextBeforeInput
              ) else {
            spelling = nil
            return
        }

        let candidates = spellingProvider
            .candidates(for: currentWord.text)
            // A provider that echoes the word back is offering nothing.
            .filter { $0 != currentWord.text }
            .prefix(keyboardMaximumSpellingCandidates)

        guard !candidates.isEmpty else {
            spelling = nil
            return
        }

        spelling = KeyboardSpellingState(
            sourceWord: currentWord.text,
            candidates: Array(candidates)
        )
    }

    /// Replaces the current word with `candidate`, if it is still safe to do so.
    ///
    /// The document is re-read first and the replacement is abandoned unless the
    /// word at the cursor still exactly matches the one the candidates were
    /// produced for. A word that changed or vanished between the row rendering
    /// and the tap landing therefore leaves the document untouched rather than
    /// overwriting whatever is now there.
    ///
    /// Returns whether the document was changed, which is what lets the caller
    /// distinguish a rejected stale tap from an applied one.
    @discardableResult
    public func applySpellingCandidate(_ candidate: String) -> Bool {
        guard let spelling, spelling.candidates.contains(candidate) else { return false }

        // Re-read rather than trusting the word captured when the row rendered.
        guard let currentWord = KeyboardWordBoundary.currentWord(
            before: documentProxy.documentContextBeforeInput
        ), currentWord.text == spelling.sourceWord else {
            // The source word is gone, so the offer no longer applies.
            self.spelling = nil
            return false
        }

        for _ in 0..<currentWord.deleteBackwardCount {
            documentProxy.deleteBackward()
        }
        documentProxy.insertText(candidate)

        // The replacement is now the current word, so the row re-derives from
        // it rather than keeping the offer that was just taken.
        refreshSpelling()
        applyAutocapitalization()
        return true
    }

    // MARK: - Improvement Request

    /// Submits a Draft Excerpt for Writing Suggestions.
    ///
    /// **This is the only method that can transmit writing content.** Nothing
    /// else in this type touches `improvementClient`, so typing, pausing,
    /// spelling, page switches, and document observation cannot reach the
    /// network no matter what they do.
    ///
    /// Returns the started `Task` so callers — tests, and the extension's
    /// teardown — can await or drop it. Returns `nil` when no request began.
    @discardableResult
    public func requestImprovement() -> Task<Void, Never>? {
        if let improveUnavailability {
            fail(with: .unavailable(improveUnavailability))
            return nil
        }
        // Unreachable once available: `improveUnavailability` reports
        // `.notConfigured` when this is absent.
        guard let improvementClient else { return nil }
        // One request per session. A second tap is ignored outright rather than
        // replacing the first: the first is already transmitting, and silently
        // abandoning it would leave the user's authorization spent on a result
        // they never see.
        guard !isImproving else { return nil }

        // The document is read exactly once, here, at the moment the user
        // authorizes it.
        let documentSnapshot = KeyboardDocumentSnapshot(
            selectedText: documentProxy.selectedText,
            contextBeforeInput: documentProxy.documentContextBeforeInput,
            contextAfterInput: documentProxy.documentContextAfterInput
        )

        let excerpt: KeyboardDraftExcerpt
        switch KeyboardDraftExcerptCapture.capture(from: documentSnapshot) {
        case .success(let captured):
            excerpt = captured
        case .failure(let rejection):
            fail(with: .rejected(rejection))
            return nil
        }

        improvementRequestToken += 1
        let token = improvementRequestToken
        improvementSnapshot = KeyboardImprovementSnapshot(excerpt: excerpt)
        improvementError = nil
        // Every result set opens on Grammar, so the row never inherits the page
        // a previous request happened to be left on.
        visibleResultIndex = 0
        topRowState = .improving

        let submittedText = excerpt.submittedText
        // Captured now rather than read in the completion: the user may pick a
        // different tool while this request is in flight, and the results must
        // be labeled with the tool that actually produced them.
        let tool = selectedTool
        let task = Task { [weak self] in
            do {
                let results = try await improvementClient.results(
                    for: submittedText,
                    tool: tool
                )
                self?.finishImprovement(
                    token: token,
                    result: KeyboardSuggestionValidation.validate(
                        results,
                        for: submittedText
                    )
                )
            } catch is CancellationError {
                // Cancellation already cleared the state; a late arrival here
                // must not resurrect it.
                return
            } catch let failure as KeyboardImprovementFailure {
                self?.finishImprovement(token: token, result: .failure(failure))
            } catch {
                // A client that threw something outside the contract is still a
                // provider failure, not a crash.
                self?.finishImprovement(token: token, result: .failure(.providerFailure))
            }
        }
        improvementTask = task
        return task
    }

    /// Applies a completed request's outcome, unless the session moved on.
    ///
    /// The token check is what makes a cancelled or superseded request's late
    /// completion a no-op rather than a surprise state change.
    private func finishImprovement(
        token: Int,
        result: Result<KeyboardToolResults, KeyboardImprovementFailure>
    ) {
        guard token == improvementRequestToken, isImproving else { return }

        improvementTask = nil

        switch result {
        case .success(let suggestions):
            topRowState = .results(suggestions)
        case .failure(let failure):
            // A terminal error discards the excerpt with it: the request is
            // over, so the content has no reason to stay in memory.
            improvementSnapshot = nil
            topRowState = .typing
            improvementError = .failed(failure)
        }
    }

    /// Abandons an in-flight request at the user's request.
    ///
    /// Clears the Ephemeral Content immediately rather than waiting for the
    /// task to notice: the user asked for it gone, and the token bump
    /// guarantees a completion already in flight is discarded.
    public func cancelImprovement() {
        guard isImproving else { return }
        improvementTask?.cancel()
        clearImprovement()
    }

    /// Dismisses visible results without applying them.
    public func dismissImprovementResults() {
        guard case .results = topRowState else { return }
        clearImprovement()
    }

    /// Shows the result at `index` in the results row.
    ///
    /// Paging only changes what is displayed; it never touches the document or
    /// the snapshot, so moving between results is free. An out-of-range index is
    /// ignored rather than clamped, so a stale control cannot silently act on a
    /// different result than the one it names.
    public func showResult(at index: Int) {
        guard case .results(let results) = topRowState,
              index >= 0, index < results.count else { return }
        visibleResultIndex = index
    }

    /// Moves to the next result, wrapping at the end.
    public func showNextResult() {
        guard case .results(let results) = topRowState else { return }
        visibleResultIndex = results.index(after: visibleResultIndex)
    }

    /// Moves to the previous result, wrapping at the start.
    public func showPreviousResult() {
        guard case .results(let results) = topRowState else { return }
        visibleResultIndex = results.index(before: visibleResultIndex)
    }

    /// Picks the tool the main button runs.
    ///
    /// Any visible results belong to the previous tool, so they are cleared:
    /// leaving a Grammar Suggestion on screen under a button that now says
    /// "Translate" would invite the user to apply one thinking it was the other.
    /// A request already in flight is abandoned for the same reason.
    public func selectTool(_ tool: KeyboardTool) {
        guard tool != selectedTool else { return }
        selectedTool = tool
        clearImprovement()
    }

    /// Acts on the visible Writing Suggestion.
    ///
    /// Replaces the Draft Excerpt when the document still matches the snapshot
    /// that produced the suggestion. When anything has changed the suggestion
    /// is an Expired Suggestion: it is returned for the caller to copy, and the
    /// document is left completely alone.
    ///
    /// **The guard runs before any command is issued.** There is no partial
    /// application and no best-effort fallback — a mismatch means the user's
    /// text is not touched at all, because the alternative is deleting
    /// something they wrote after the request went out.
    ///
    /// Either outcome ends the workflow and returns the row to Typing, so the
    /// Ephemeral Content does not outlive the decision.
    @discardableResult
    public func applyVisibleSuggestion() -> KeyboardSuggestionOutcome {
        guard case .results(let results) = topRowState,
              let snapshot = improvementSnapshot,
              visibleResultIndex < results.count else {
            return .nothingToApply
        }

        let suggestion = results.text(at: visibleResultIndex)
        let current = KeyboardDocumentSnapshot(
            selectedText: documentProxy.selectedText,
            contextBeforeInput: documentProxy.documentContextBeforeInput,
            contextAfterInput: documentProxy.documentContextAfterInput
        )

        switch KeyboardReplacementGuard.plan(
            for: suggestion,
            snapshot: snapshot,
            current: current
        ) {
        case .success(let plan):
            perform(plan)
            clearImprovement()
            // Spelling and capitalization are derived from a document that just
            // changed underneath them.
            refreshSpelling()
            applyAutocapitalization()
            return .applied

        case .failure(let reason):
            // Nothing was mutated: the guard failed before `perform` was
            // reached. The text goes to the caller for the clipboard instead.
            clearImprovement()
            return .expired(text: suggestion, reason: reason)
        }
    }

    /// Issues a plan's commands in the only order that is safe.
    ///
    /// Cursor first, then deletion, then insertion. Doing this any other way
    /// would either delete from the wrong place or insert into text that is
    /// about to be removed.
    private func perform(_ plan: KeyboardReplacementPlan) {
        if plan.forwardCursorSteps != 0 {
            documentProxy.adjustTextPosition(byCharacterOffset: plan.forwardCursorSteps)
        }
        for _ in 0..<plan.deleteBackwardCount {
            documentProxy.deleteBackward()
        }
        documentProxy.insertText(plan.insertion)
        if plan.trailingCursorSteps != 0 {
            documentProxy.adjustTextPosition(byCharacterOffset: -plan.trailingCursorSteps)
        }
    }

    /// Clears every trace of the workflow and returns the row to Typing.
    ///
    /// The single exit used by cancellation, dismissal, applying a suggestion,
    /// view disappearance, and session teardown, so no path can clear part of
    /// the state and leave the rest behind.
    public func clearImprovement() {
        improvementTask?.cancel()
        improvementTask = nil
        // Invalidates any completion still in flight.
        improvementRequestToken += 1
        improvementSnapshot = nil
        improvementError = nil
        visibleResultIndex = 0
        topRowState = .typing
    }

    /// Clears the error message once the user has moved on from it.
    public func clearImprovementError() {
        improvementError = nil
    }

    private func fail(with error: KeyboardImprovementError) {
        improvementSnapshot = nil
        topRowState = .typing
        improvementError = error
    }

    // MARK: - Capitalization

    private func pressShift(timestamp: Double) {
        guard language == .english else { return }

        let isDoubleTap = lastShiftPressTimestamp.map {
            timestamp - $0 <= Self.capsLockTapWindow
        } ?? false
        lastShiftPressTimestamp = timestamp

        if isDoubleTap {
            // A double tap always locks, including the taps that pass through
            // `.oneShot` on the way there.
            shiftState = .locked
            return
        }

        switch shiftState {
        case .off:
            shiftState = .oneShot
        case .oneShot, .locked:
            shiftState = .off
        }
    }

    /// Turns on `.oneShot` when the cursor sits at a sentence start.
    ///
    /// Caps lock outranks auto-capitalization, and an explicit `.oneShot` is
    /// never downgraded — only `.off` is promoted.
    private func applyAutocapitalization() {
        guard language == .english else {
            shiftState = .off
            lastShiftPressTimestamp = nil
            return
        }
        guard shiftState == .off else { return }
        guard Self.shouldAutocapitalize(before: documentProxy.documentContextBeforeInput) else { return }
        shiftState = .oneShot
    }

    /// True when text inserted at this cursor begins a sentence.
    ///
    /// A `nil` context means the Writing App withheld it; we leave
    /// capitalization alone rather than guess.
    public static func shouldAutocapitalize(before context: String?) -> Bool {
        guard let context else { return false }
        if context.isEmpty { return true }

        // Trailing spaces and tabs separate a sentence terminator from the
        // cursor. A newline is itself a boundary.
        var sawSeparator = false
        for character in context.reversed() {
            if character.isNewline {
                return true
            }
            if character == " " || character == "\t" {
                sawSeparator = true
                continue
            }
            if Self.sentenceTerminators.contains(character) {
                return sawSeparator
            }
            return false
        }

        // The context held only spaces, so the cursor follows nothing but
        // whitespace at the start of the field.
        return true
    }

    // MARK: - Deletion

    /// Deletes one user-perceived character.
    ///
    /// `deleteBackward()` removes a single grapheme cluster on modern iOS, but
    /// Writing Apps that expose context let us confirm the cluster length and
    /// delete the exact remainder, keeping composed accents, ZWJ emoji, flags,
    /// and skin-tone modifiers intact.
    private func deleteOneGraphemeCluster() {
        for _ in 0..<Self.deleteBackwardCount(for: documentProxy.documentContextBeforeInput) {
            documentProxy.deleteBackward()
        }
    }

    /// How many `deleteBackward()` calls remove exactly one grapheme cluster.
    ///
    /// Returns 1 when the context is unavailable or already empty, so deletion
    /// still works in Writing Apps that withhold context.
    public static func deleteBackwardCount(for context: String?) -> Int {
        guard let context, let lastCluster = context.last else { return 1 }
        return max(1, String(lastCluster).unicodeScalars.count)
    }

    /// Deletes back to the previous word boundary.
    private func deleteOneWord() {
        for _ in 0..<Self.deleteBackwardCountForWord(
            before: documentProxy.documentContextBeforeInput
        ) {
            documentProxy.deleteBackward()
        }
    }

    /// How many `deleteBackward()` calls remove one word.
    ///
    /// Trailing whitespace is consumed along with the word, so holding delete
    /// walks back through text one word per tick rather than alternating
    /// between a word and the gap behind it.
    ///
    /// The count is in `deleteBackward()` calls rather than characters, because
    /// a grapheme cluster can need several. Falls back to one call when the
    /// Writing App withholds context, which degrades to character deletion
    /// rather than doing nothing.
    public static func deleteBackwardCountForWord(before context: String?) -> Int {
        guard let context, !context.isEmpty else { return 1 }

        var clusters = Array(context)
        var calls = 0

        func popCluster() {
            let cluster = clusters.removeLast()
            calls += String(cluster).unicodeScalars.count
        }

        // A newline is its own boundary: stop rather than joining two lines.
        if clusters.last?.isNewline == true {
            popCluster()
            return max(1, calls)
        }

        // Trailing spaces first, then the word they follow.
        while let last = clusters.last, last.isWhitespace, !last.isNewline {
            popCluster()
        }
        while let last = clusters.last, !last.isWhitespace {
            popCluster()
        }

        return max(1, calls)
    }

    // MARK: - Repeated deletion

    /// Deletes once immediately, then repeats — and accelerates — while held.
    ///
    /// The hold runs through three stages: characters at a normal cadence,
    /// characters at double speed, then whole words at an accelerating cadence.
    /// See `KeyboardDeleteEscalation` for the thresholds.
    public func beginDeleteRepeat() {
        guard let deleteRepeatScheduler else {
            press(.backspace)
            return
        }

        press(.backspace)
        isDeleteRepeating = true
        // Elapsed hold time, accumulated from the intervals actually scheduled
        // rather than read from a clock, so the ramp stays deterministic and
        // testable under a virtual scheduler.
        deleteHoldElapsed = KeyboardDeleteEscalation.startDelay
        deleteRepeatScheduler.start(
            delay: KeyboardDeleteEscalation.startDelay
        ) { [weak self] in
            guard let self, self.isDeleteRepeating else { return nil }
            return self.performDeleteRepeatTick()
        }
    }

    /// Deletes at the granularity the current hold has escalated to, and
    /// returns how long to wait before the next tick.
    private func performDeleteRepeatTick() -> Double {
        let elapsed = deleteHoldElapsed

        switch KeyboardDeleteEscalation.granularity(atElapsed: elapsed) {
        case .character:
            deleteOneGraphemeCluster()
        case .word:
            deleteOneWord()
        }
        applyAutocapitalization()
        refreshSpelling()

        let nextInterval = KeyboardDeleteEscalation.interval(atElapsed: elapsed)
        deleteHoldElapsed = elapsed + nextInterval
        return nextInterval
    }

    /// Stops repeating. Safe to call when no repeat is running, which lets the
    /// extension cancel from touch-up, touch-cancel, and view disappearance
    /// without tracking which one fired first.
    public func endDeleteRepeat() {
        isDeleteRepeating = false
        deleteHoldElapsed = 0
        deleteRepeatScheduler?.cancel()
    }
}

// MARK: - Touch resolution

/// One key's drawn rectangle, in the coordinate space of the whole keyboard.
public struct KeyboardKeyFrame: Equatable {
    public let key: KeyboardKey
    public let minX: Double
    public let maxX: Double
    public let minY: Double
    public let maxY: Double

    public init(key: KeyboardKey, minX: Double, minY: Double, width: Double, height: Double) {
        self.key = key
        self.minX = minX
        self.maxX = minX + width
        self.minY = minY
        self.maxY = minY + height
    }

    public var centerX: Double { (minX + maxX) / 2 }
    public var centerY: Double { (minY + maxY) / 2 }
}

/// Resolves a touch point to the key the user meant, the way the system
/// keyboard does.
///
/// The drawn key rectangles do not tile the keyboard — there are gaps between
/// keys, an inset above the top row, and strips beside the edge keys. Treating
/// those as dead space makes edge letters feel small and drops touches that
/// land between keys. Instead every point claims the nearest key.
///
/// Resolution is row-bounded: the touch picks its row first, then the nearest
/// key within that row. A touch in the gap below `g` therefore stays in the
/// home row instead of falling through to `b`, which is what keeps vertical
/// slop from producing cross-row typos.
public struct KeyboardHitResolver {
    /// Keys grouped by the row they are drawn in, top row first.
    private let rows: [[KeyboardKeyFrame]]

    public init(rows: [[KeyboardKeyFrame]]) {
        self.rows = rows.filter { !$0.isEmpty }
    }

    /// The key a touch at `x`, `y` should operate, or `nil` when the keyboard
    /// has no keys at all.
    public func key(atX x: Double, y: Double) -> KeyboardKey? {
        frame(atX: x, y: y)?.key
    }

    /// The resolved key's frame, which the renderer uses to place the
    /// highlight and the key preview.
    public func frame(atX x: Double, y: Double) -> KeyboardKeyFrame? {
        guard let row = nearestRow(toY: y) else { return nil }
        return nearestFrame(inRow: row, toX: x)
    }

    /// Picks the row whose vertical band contains `y`, or the closest band
    /// when `y` falls above the first row or below the last.
    private func nearestRow(toY y: Double) -> [KeyboardKeyFrame]? {
        guard !rows.isEmpty else { return nil }

        // A touch in the gap between two rows is equidistant from both bands,
        // so the upper row wins by array order. That matches the system
        // keyboard, where the seam belongs to the row above it.
        return rows.min { lhs, rhs in
            verticalDistance(from: y, to: lhs) < verticalDistance(from: y, to: rhs)
        }
    }

    /// Zero when `y` is inside the row's band, otherwise the gap to its nearer
    /// edge. Using the band rather than the row's center keeps tall rows from
    /// losing touches near their top and bottom edges.
    private func verticalDistance(from y: Double, to row: [KeyboardKeyFrame]) -> Double {
        let top = row.map(\.minY).min() ?? 0
        let bottom = row.map(\.maxY).max() ?? 0

        if y < top { return top - y }
        if y > bottom { return y - bottom }
        return 0
    }

    /// Within a row, a touch inside a key's horizontal span belongs to that
    /// key; anywhere else — a gap between keys or the strip beyond an edge
    /// key — goes to whichever key's span is nearest.
    ///
    /// A touch at the exact midpoint of a gap is equidistant from both
    /// neighbours, so center proximity breaks the tie and the narrower key
    /// wins. Without that, the result would depend on row ordering.
    private func nearestFrame(inRow row: [KeyboardKeyFrame], toX x: Double) -> KeyboardKeyFrame? {
        row.min { lhs, rhs in
            let lhsDistance = horizontalDistance(from: x, to: lhs)
            let rhsDistance = horizontalDistance(from: x, to: rhs)
            if lhsDistance != rhsDistance { return lhsDistance < rhsDistance }
            return abs(x - lhs.centerX) < abs(x - rhs.centerX)
        }
    }

    private func horizontalDistance(from x: Double, to frame: KeyboardKeyFrame) -> Double {
        if x < frame.minX { return frame.minX - x }
        if x > frame.maxX { return x - frame.maxX }
        return 0
    }
}
