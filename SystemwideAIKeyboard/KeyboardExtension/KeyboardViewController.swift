import UIKit
import KeyboardCore

@MainActor
private final class KeyboardInputView: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }

    override init(frame: CGRect, inputViewStyle: UIInputView.Style) {
        super.init(frame: frame, inputViewStyle: inputViewStyle)
        backgroundColor = .clear
        isOpaque = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// Key-press haptics.
///
/// A keyboard extension only gets haptics with Full Access: without it every
/// call is silently dropped, so the generator is not even created. The system's
/// own key tap is a private Taptic pattern, so `.rigid` is the closest public
/// approximation rather than an exact match; its strength was then tuned by feel
/// on device rather than to any documented value.
///
/// iOS gives no way to read the user's Keyboard Feedback → Haptic setting, so
/// this cannot mirror it and instead plays whenever Full Access is granted.
@MainActor
private final class KeyboardFeedback {
    private let generator: UIImpactFeedbackGenerator?

    /// Tuned on device: full strength read harsher than the tap wants to feel.
    ///
    /// Kept on `.rigid` so the tap stays short and crisp. Heavier styles hit
    /// harder but ring longer, which smears together during fast typing.
    private let intensity: CGFloat = 0.8

    init(hasFullAccess: Bool) {
        generator = hasFullAccess
            ? UIImpactFeedbackGenerator(style: .rigid)
            : nil
    }

    /// Warms the Taptic Engine so the tap on release is not late.
    ///
    /// Called on touch-down: the engine takes a few milliseconds to spin up, and
    /// without this the first key of a burst feels delayed against its own click.
    func prepare() {
        generator?.prepare()
    }

    func keyPressed() {
        generator?.impactOccurred(intensity: intensity)
    }
}

/// On-device spelling candidates from `UITextChecker`.
///
/// `UITextChecker` is Apple's public text-checking API and runs entirely
/// locally, which is what keeps Spelling Suggestions available in Local Mode.
/// The instance is reused across words because it carries the loaded lexicon;
/// rebuilding it per keystroke is measurably slower.
@MainActor
private final class TextCheckerSpellingProvider: KeyboardSpellingProvider {
    private let checker = UITextChecker()
    /// English only. The coordinator suppresses this provider in Hebrew mode.
    private let language = "en_US"

    func candidates(for word: String) -> [String] {
        let range = NSRange(location: 0, length: (word as NSString).length)

        // Guesses are only meaningful for a word the checker considers wrong.
        // Asking for them unconditionally would offer alternatives for words
        // the user spelled correctly.
        let misspelledRange = checker.rangeOfMisspelledWord(
            in: word,
            range: range,
            startingAt: 0,
            wrap: false,
            language: language
        )
        guard misspelledRange.location != NSNotFound else { return [] }

        return checker.guesses(forWordRange: range, in: word, language: language) ?? []
    }
}

@MainActor
private enum NativeKeyboardPalette {
    static let letterKey = UIColor.tertiarySystemBackground
    static let modifierKey = UIColor.secondarySystemFill
    static let pressedKey = UIColor.systemGray3
    static let foreground = UIColor.label
    static let action = UIColor.systemBlue
    static let pressedAction = UIColor.systemBlue.withAlphaComponent(0.72)

    /// The press callout reads as raised above the keyboard, so it uses the
    /// lightest surface in both appearances rather than the key's own fill.
    static let calloutKey = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.systemGray3
            : UIColor.systemBackground
    }
}

/// The tool picker, shown over the key area.
///
/// An overlay rather than a wider top row: the row has one line and already
/// shares it with Spelling Suggestions, so there is nowhere to put six labeled
/// tools. Covering the keys is acceptable because picking a tool is a brief,
/// deliberate detour from typing — and it dismisses on the first tap either way.
///
/// The panel holds no state. It is handed the current selection, renders it, and
/// reports taps; the coordinator remains the only thing that knows which tool is
/// selected.
@MainActor
private final class KeyboardToolboxView: UIView {
    var onSelect: ((KeyboardTool) -> Void)?
    var onDismiss: (() -> Void)?

    private let rowStack = UIStackView()
    /// Scrolls the rows when the panel cannot show them all.
    ///
    /// Six rows need roughly 290pt, which portrait has and landscape does not:
    /// the keyboard's vertical room is smallest exactly where `.compact` shortens
    /// the top row. Without this the last rows would be squeezed or clipped, and
    /// a tool the user cannot reach is a tool that does not exist.
    private let scrollView = UIScrollView()
    /// How far below this view's top the panel starts.
    ///
    /// The backdrop spans the whole keyboard so that every tap outside the panel
    /// dismisses, but the panel itself must still hang below the top row rather
    /// than cover it. This is that offset.
    var contentTopInset: CGFloat = 0 {
        didSet { panelTopConstraint?.constant = contentTopInset + 4 }
    }

    private var panelTopConstraint: NSLayoutConstraint?

    init(selectedTool: KeyboardTool) {
        super.init(frame: .zero)

        // A dimmed backdrop that swallows taps, so a tap outside the panel
        // dismisses rather than reaching a key underneath it.
        backgroundColor = UIColor.black.withAlphaComponent(0.28)
        let backdropTap = UITapGestureRecognizer(target: self, action: #selector(handleBackdropTap))
        addGestureRecognizer(backdropTap)

        let panel = UIView()
        panel.backgroundColor = NativeKeyboardPalette.calloutKey
        panel.layer.cornerRadius = 12
        panel.layer.cornerCurve = .continuous
        panel.layer.shadowColor = UIColor.black.cgColor
        panel.layer.shadowOpacity = 0.2
        panel.layer.shadowRadius = 8
        panel.layer.shadowOffset = CGSize(width: 0, height: 2)
        panel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(panel)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        // Bouncing on a six-item list reads as sloppiness rather than polish, and
        // the indicator is the honest signal that there is more below.
        scrollView.alwaysBounceVertical = false
        scrollView.showsVerticalScrollIndicator = true
        panel.addSubview(scrollView)

        rowStack.axis = .vertical
        rowStack.spacing = 0
        rowStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(rowStack)

        for tool in KeyboardTool.allCases {
            rowStack.addArrangedSubview(makeRow(for: tool, isSelected: tool == selectedTool))
        }

        // The panel grows to fit its rows but never past the space it was given,
        // at which point the scroll view takes over. Low priority so the
        // less-than-or-equal ceiling wins when the two disagree.
        let fitsContent = panel.heightAnchor.constraint(
            equalTo: scrollView.contentLayoutGuide.heightAnchor,
            constant: 8
        )
        fitsContent.priority = .defaultHigh

        // Held so `contentTopInset` can move the panel below the top row.
        let panelTop = panel.topAnchor.constraint(equalTo: topAnchor, constant: 4)
        panelTopConstraint = panelTop

        NSLayoutConstraint.activate([
            // Anchored to the trailing edge, under the control that opened it.
            panel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            panelTop,
            panel.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -24),
            panel.widthAnchor.constraint(greaterThanOrEqualToConstant: 240),
            // Never taller than the room below the top row, less a small margin.
            panel.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -6),
            fitsContent,

            scrollView.leadingAnchor.constraint(equalTo: panel.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: panel.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: panel.topAnchor, constant: 4),
            scrollView.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -4),

            rowStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            rowStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            rowStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            rowStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            // Pins the scrollable width to the visible width, so the list scrolls
            // vertically only and rows never slide sideways.
            rowStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        ])

        // Opens with the active tool already on screen, which matters once the
        // list scrolls: Ask is last, and a user who chose it should see it.
        selectedRow = rowStack.arrangedSubviews.indices.first {
            KeyboardTool.allCases[$0] == selectedTool
        }
    }

    /// The row to reveal once the panel has been laid out, if any.
    private var selectedRow: Int?

    override func layoutSubviews() {
        super.layoutSubviews()

        // Deferred to here because scrolling needs real bounds, and done once so
        // a later layout pass cannot yank the list back under the user's finger.
        guard let row = selectedRow, row < rowStack.arrangedSubviews.count else { return }
        selectedRow = nil
        scrollView.layoutIfNeeded()
        scrollView.scrollRectToVisible(rowStack.arrangedSubviews[row].frame, animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// One tappable row: the tool's name, what it does, and a check when active.
    private func makeRow(for tool: KeyboardTool, isSelected: Bool) -> UIButton {
        let button = UIButton(type: .system)

        var configuration = UIButton.Configuration.plain()
        configuration.contentInsets = NSDirectionalEdgeInsets(
            top: 7, leading: 12, bottom: 7, trailing: 12
        )
        configuration.titleAlignment = .leading

        var title = AttributedString(tool.buttonLabel)
        title.font = .systemFont(ofSize: 15, weight: isSelected ? .semibold : .regular)
        title.foregroundColor = NativeKeyboardPalette.foreground

        var subtitle = AttributedString("\n\(tool.toolboxDescription)")
        subtitle.font = .systemFont(ofSize: 11, weight: .regular)
        subtitle.foregroundColor = .secondaryLabel

        title.append(subtitle)
        configuration.attributedTitle = title
        // The check is the only selection indicator that is not colour, so the
        // active tool is identifiable without relying on weight alone.
        configuration.image = isSelected
            ? UIImage(systemName: "checkmark")
            : nil
        configuration.imagePadding = 8
        configuration.imagePlacement = .trailing

        button.configuration = configuration
        button.contentHorizontalAlignment = .leading
        button.accessibilityLabel = "\(tool.buttonLabel). \(tool.toolboxDescription)"
        button.accessibilityTraits = isSelected ? [.button, .selected] : .button
        button.addAction(
            UIAction { [weak self] _ in self?.onSelect?(tool) },
            for: .touchUpInside
        )
        return button
    }

    @objc private func handleBackdropTap(_ recognizer: UITapGestureRecognizer) {
        // Asks UIKit which view the tap actually landed on rather than comparing
        // rectangles by hand. A manual test against the scroll view's bounds got
        // this wrong: with the panel at its height ceiling, empty space below the
        // last row is still inside those bounds, so taps there were treated as
        // hitting the panel and did not dismiss.
        let location = recognizer.location(in: self)
        guard let hit = hitTest(location, with: nil) else {
            onDismiss?()
            return
        }
        // Anything inside the panel is the panel's business; only the backdrop
        // itself dismisses.
        guard hit === self else { return }
        onDismiss?()
    }
}

/// Carries the full text separately from the one-line button that may truncate
/// it, so the row can decide at gesture time whether a preview is useful.
@MainActor
private final class SuggestionPreviewLongPressGestureRecognizer: UILongPressGestureRecognizer {
    let previewText: String
    let measuredText: String

    init(
        previewText: String,
        measuredText: String,
        target: Any?,
        action: Selector?
    ) {
        self.previewText = previewText
        self.measuredText = measuredText
        super.init(target: target, action: action)
        minimumPressDuration = 0.38
        allowableMovement = 10
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// The single top row.
///
/// One surface for both local Spelling Suggestions and Improve, rather than
/// stacked rows: the keyboard has little vertical room, and a second row would
/// cost more of it than the suggestions are worth.
///
/// The row renders coordinator state and forwards taps. It holds no rule about
/// what may be replaced — the coordinator re-validates every tap against the
/// document before touching it.
@MainActor
private final class KeyboardTopRowView: UIView, UIGestureRecognizerDelegate {
    /// A Spelling Suggestion was tapped.
    var onSpellingCandidate: ((String) -> Void)?
    /// Improve was tapped while available, which submits a Draft Excerpt.
    var onImprove: (() -> Void)?
    /// Improve was tapped while unavailable, which explains rather than acts.
    var onUnavailableImprove: (() -> Void)?
    /// Cancel was tapped during a request.
    var onCancelImprovement: (() -> Void)?
    /// The visible Writing Suggestion was tapped.
    var onWritingSuggestion: (() -> Void)?
    /// The user asked for the next result.
    var onPageSuggestion: (() -> Void)?
    /// The user asked for the previous result.
    var onPageBackSuggestion: (() -> Void)?
    /// The results were dismissed without being taken.
    var onDismissResults: (() -> Void)?
    /// The toolbox control was tapped, which opens the tool picker.
    var onOpenToolbox: (() -> Void)?

    /// Holds whichever state's controls are on screen.
    ///
    /// The three states are mutually exclusive by construction — the stack is
    /// emptied and refilled — so no combination of them can be visible at once.
    private let contentStack = UIStackView()
    private var fontSize: CGFloat = 16
    /// The temporary full-text bubble shown while a truncated suggestion is
    /// held. It lives in the keyboard root so it can expand beyond this row.
    private weak var expandedSuggestionPopup: UIView?
    /// The state the last announcement was made for, so entering a state
    /// announces once rather than on every re-render.
    private var lastAnnouncedState: KeyboardTopRowState?

    override init(frame: CGRect) {
        super.init(frame: frame)

        contentStack.axis = .horizontal
        contentStack.alignment = .fill
        contentStack.distribution = .fill
        contentStack.spacing = 4
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(contentStack)

        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            contentStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            contentStack.topAnchor.constraint(equalTo: topAnchor),
            contentStack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func apply(metrics: KeyboardVisualMetrics) {
        fontSize = metrics.actionFontSize
    }

    /// Renders the row for the coordinator's current state.
    ///
    /// One entry point for all three states rather than one per state, so the
    /// row cannot be left showing a mixture — every call rebuilds it whole.
    func update(
        topRowState: KeyboardTopRowState,
        spelling: KeyboardSpellingState?,
        improveUnavailability: KeyboardImproveUnavailability?,
        improvementError: KeyboardImprovementError?,
        visibleResultIndex: Int,
        selectedTool: KeyboardTool
    ) {
        dismissExpandedSuggestion(animated: false)
        for view in contentStack.arrangedSubviews {
            contentStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        // The swipe recognizers belong to the results state only, so they go
        // with it rather than accumulating on every rebuild.
        for recognizer in contentStack.gestureRecognizers ?? [] {
            contentStack.removeGestureRecognizer(recognizer)
        }

        // Announced on entry only. Typing during a request re-renders this row
        // on every keystroke, and announcing each time would talk over the user
        // rather than inform them.
        if topRowState != lastAnnouncedState {
            lastAnnouncedState = topRowState
            if topRowState == .improving {
                UIAccessibility.post(notification: .announcement, argument: "Improving")
            }
        }

        switch topRowState {
        case .typing:
            buildTypingState(
                spelling: spelling,
                improveUnavailability: improveUnavailability,
                improvementError: improvementError,
                selectedTool: selectedTool
            )
        case .improving:
            buildImprovingState()
        case .results(let results):
            buildResultsState(results, visibleIndex: visibleResultIndex)
        }
    }

    // MARK: - Typing

    private func buildTypingState(
        spelling: KeyboardSpellingState?,
        improveUnavailability: KeyboardImproveUnavailability?,
        improvementError: KeyboardImprovementError?,
        selectedTool: KeyboardTool
    ) {
        // An error takes the spelling candidates' place rather than sitting
        // beside them: the row has one line, and the reason a request failed
        // matters more in that moment than three alternative spellings.
        if let improvementError {
            contentStack.addArrangedSubview(makeMessageLabel(improvementError.explanation))
        } else {
            let candidateStack = UIStackView()
            candidateStack.axis = .horizontal
            candidateStack.distribution = .fillEqually
            // No useful candidate means no controls at all: an empty row is
            // honest, where a disabled-looking one would suggest something is
            // missing.
            for candidate in spelling?.candidates ?? [] {
                candidateStack.addArrangedSubview(makeCandidateButton(candidate))
            }
            contentStack.addArrangedSubview(candidateStack)
        }

        contentStack.addArrangedSubview(makeSeparator())

        let isImproveAvailable = improveUnavailability == nil
        // The main button is named for the selected tool, which is what makes the
        // toolbox legible: the row always says what a tap will actually do.
        let improveButton = makeActionButton(
            title: selectedTool.buttonLabel,
            color: isImproveAvailable ? NativeKeyboardPalette.action : .tertiaryLabel
        )
        improveButton.accessibilityLabel = isImproveAvailable
            ? selectedTool.buttonLabel
            // Availability must not be conveyed by color alone, so the reason
            // is spoken as part of the label.
            : "\(selectedTool.buttonLabel), unavailable. "
                + (improveUnavailability?.explanation ?? "")
        improveButton.accessibilityTraits = isImproveAvailable
            ? .button
            : [.button, .notEnabled]
        improveButton.addAction(
            UIAction { [weak self] _ in
                guard let self else { return }
                if isImproveAvailable {
                    self.onImprove?()
                } else {
                    self.onUnavailableImprove?()
                }
            },
            for: .touchUpInside
        )
        improveButton.widthAnchor.constraint(equalToConstant: 88).isActive = true
        contentStack.addArrangedSubview(improveButton)

        // The toolbox sits at the trailing edge, outside the main button, so the
        // control that changes the action is never mistaken for the action.
        let toolboxButton = makeActionButton(
            title: "⌄",
            color: isImproveAvailable ? NativeKeyboardPalette.action : .tertiaryLabel
        )
        toolboxButton.titleLabel?.font = .systemFont(ofSize: fontSize + 2, weight: .semibold)
        toolboxButton.accessibilityLabel = "Choose tool"
        toolboxButton.accessibilityValue = selectedTool.buttonLabel
        toolboxButton.accessibilityHint = "Double tap to pick what the button does"
        toolboxButton.addAction(
            UIAction { [weak self] _ in self?.onOpenToolbox?() },
            for: .touchUpInside
        )
        toolboxButton.widthAnchor.constraint(equalToConstant: 30).isActive = true
        contentStack.addArrangedSubview(toolboxButton)
    }

    // MARK: - Improving

    /// Progress plus a cancel control, and nothing else.
    ///
    /// The normal controls are replaced rather than disabled: a request is
    /// transmitting, and leaving Improve on screen would invite a second tap
    /// the coordinator would only refuse.
    private func buildImprovingState() {
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.startAnimating()
        spinner.setContentHuggingPriority(.required, for: .horizontal)
        contentStack.addArrangedSubview(spinner)

        let label = makeMessageLabel("Improving…")
        // Announced so a VoiceOver user knows the request is running without
        // having to find the spinner.
        label.accessibilityTraits.insert(.updatesFrequently)
        contentStack.addArrangedSubview(label)

        let cancelButton = makeActionButton(
            title: "Cancel",
            color: NativeKeyboardPalette.action
        )
        cancelButton.accessibilityLabel = "Cancel improvement request"
        cancelButton.addAction(
            UIAction { [weak self] _ in self?.onCancelImprovement?() },
            for: .touchUpInside
        )
        cancelButton.widthAnchor.constraint(equalToConstant: 76).isActive = true
        contentStack.addArrangedSubview(cancelButton)
    }

    // MARK: - Results

    /// One suggestion at a time, with paging and dismissal.
    ///
    /// A Writing Suggestion is a whole sentence on a single-line row, so
    /// showing both at once left each about 150pt — too narrow to read and too
    /// cramped to hit. Paging gives the visible one every point the two small
    /// controls do not need.
    private func buildResultsState(
        _ results: KeyboardToolResults,
        visibleIndex: Int
    ) {
        // Defensive: the coordinator resets the index with every state change, so
        // this only guards against a render racing a tool switch.
        let index = min(max(0, visibleIndex), results.count - 1)

        contentStack.addArrangedSubview(
            makeSuggestionButton(
                label: results.label(at: index),
                text: results.text(at: index),
                position: index + 1,
                of: results.count
            )
        )

        // Paging is one forward control rather than a pair: it wraps, so every
        // result is reachable, and a second arrow would cost width the sentence
        // needs. A single-result tool gets no arrow at all.
        if results.isPageable {
            let pageButton = makeActionButton(title: "›", color: NativeKeyboardPalette.action)
            pageButton.titleLabel?.font = .systemFont(ofSize: fontSize + 4, weight: .semibold)
            let nextIndex = results.index(after: index)
            pageButton.accessibilityLabel = "Show \(results.label(at: nextIndex)) suggestion"
            pageButton.addAction(
                UIAction { [weak self] _ in self?.onPageSuggestion?() },
                for: .touchUpInside
            )
            pageButton.widthAnchor.constraint(equalToConstant: 32).isActive = true
            contentStack.addArrangedSubview(pageButton)
        }

        let dismissButton = makeActionButton(title: "✕", color: .secondaryLabel)
        dismissButton.accessibilityLabel = "Dismiss suggestions"
        dismissButton.addAction(
            UIAction { [weak self] _ in self?.onDismissResults?() },
            for: .touchUpInside
        )
        dismissButton.widthAnchor.constraint(equalToConstant: 32).isActive = true
        contentStack.addArrangedSubview(dismissButton)

        // Swiping is the gesture the paged layout invites, so it works too
        // rather than leaving the arrow as the only route. With three results the
        // two directions are no longer equivalent, so each maps to its own way.
        guard results.isPageable else { return }
        let swipeLeft = UISwipeGestureRecognizer(
            target: self,
            action: #selector(handleForwardSwipe)
        )
        swipeLeft.direction = .left
        contentStack.addGestureRecognizer(swipeLeft)

        let swipeRight = UISwipeGestureRecognizer(
            target: self,
            action: #selector(handleBackwardSwipe)
        )
        swipeRight.direction = .right
        contentStack.addGestureRecognizer(swipeRight)
    }

    @objc private func handleForwardSwipe() {
        onPageSuggestion?()
    }

    @objc private func handleBackwardSwipe() {
        onPageBackSuggestion?()
    }

    /// Replaces the row's contents with a short confirmation.
    ///
    /// The caller re-renders to restore the real state, so this holds no timer
    /// of its own and cannot leave the row stuck showing a stale message.
    func showTransientMessage(_ message: String) {
        dismissExpandedSuggestion(animated: false)
        for view in contentStack.arrangedSubviews {
            contentStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        for recognizer in contentStack.gestureRecognizers ?? [] {
            contentStack.removeGestureRecognizer(recognizer)
        }
        contentStack.addArrangedSubview(makeMessageLabel(message))
    }

    /// The visible suggestion, as one full-width tap target.
    ///
    /// Everything sits on a single line: a small label, then the sentence. The
    /// two-line form this replaced needed 35pt of type before padding, which
    /// forced a taller row than the content deserved. Inline, the label costs a
    /// few points of width instead of a whole line of height.
    ///
    /// The full text is also the accessibility label, because the visible line
    /// truncates and a screen-reader user must hear all of it before choosing.
    private func makeSuggestionButton(
        label: String,
        text: String,
        position: Int,
        of total: Int
    ) -> UIButton {
        let button = UIButton(type: .system)

        var configuration = UIButton.Configuration.plain()
        // Vertical insets stay tight; the row's own height sets the breathing
        // room, and duplicating it here would only re-inflate the control.
        configuration.contentInsets = NSDirectionalEdgeInsets(
            top: 0, leading: 8, bottom: 0, trailing: 2
        )
        configuration.titleAlignment = .leading

        // The label reads as a quiet prefix rather than a heading, so it does
        // not compete with the sentence for attention.
        // A one-result tool has no position to report, so it shows only its
        // label rather than a pointless "1/1".
        let prefix = total > 1
            ? "\(label) \(position)/\(total)  "
            : "\(label)  "
        var title = AttributedString(prefix)
        title.font = .systemFont(ofSize: max(10, fontSize - 5), weight: .semibold)
        title.foregroundColor = .secondaryLabel

        var sentence = AttributedString(text)
        sentence.font = .systemFont(ofSize: fontSize - 2, weight: .regular)
        sentence.foregroundColor = NativeKeyboardPalette.foreground

        title.append(sentence)
        configuration.attributedTitle = title
        configuration.titleLineBreakMode = .byTruncatingTail

        button.configuration = configuration
        button.contentHorizontalAlignment = .leading
        // Takes every point the paging and dismiss controls do not need.
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        button.accessibilityLabel = "\(label) suggestion, \(text)"
        // Both outcomes are named: which one happens depends on whether the
        // text changed since the request, which the user cannot see from here.
        button.accessibilityHint = "Double tap to use this suggestion, "
            + "or copy it if the text has changed"
        button.addAction(
            UIAction { [weak self] _ in self?.onWritingSuggestion?() },
            for: .touchUpInside
        )
        addLongPressPreview(
            to: button,
            previewText: text,
            measuredText: prefix + text
        )
        return button
    }

    // MARK: - Shared pieces

    private func makeCandidateButton(_ candidate: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(candidate, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: fontSize, weight: .regular)
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.7
        button.setTitleColor(NativeKeyboardPalette.foreground, for: .normal)
        button.accessibilityLabel = "Spelling suggestion, \(candidate)"
        button.addAction(
            UIAction { [weak self] _ in self?.onSpellingCandidate?(candidate) },
            for: .touchUpInside
        )
        addLongPressPreview(
            to: button,
            previewText: candidate,
            measuredText: candidate
        )
        return button
    }

    private func addLongPressPreview(
        to button: UIButton,
        previewText: String,
        measuredText: String
    ) {
        let recognizer = SuggestionPreviewLongPressGestureRecognizer(
            previewText: previewText,
            measuredText: measuredText,
            target: self,
            action: #selector(handleSuggestionPreview(_:))
        )
        recognizer.delegate = self
        button.addGestureRecognizer(recognizer)
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let recognizer = gestureRecognizer
                as? SuggestionPreviewLongPressGestureRecognizer,
              let button = recognizer.view as? UIButton else {
            return true
        }

        button.layoutIfNeeded()
        guard let titleLabel = button.titleLabel,
              titleLabel.bounds.width > 0 else {
            return true
        }

        let measuredWidth: CGFloat
        if let attributedText = titleLabel.attributedText {
            measuredWidth = attributedText.boundingRect(
                with: CGSize(width: 10_000, height: max(1, titleLabel.bounds.height)),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            ).width
        } else {
            measuredWidth = (recognizer.measuredText as NSString).size(
                withAttributes: [
                    .font: titleLabel.font
                        ?? UIFont.systemFont(ofSize: fontSize)
                ]
            ).width
        }

        return measuredWidth > titleLabel.bounds.width + 1
    }

    @objc private func handleSuggestionPreview(
        _ gestureRecognizer: UILongPressGestureRecognizer
    ) {
        guard let recognizer = gestureRecognizer
                as? SuggestionPreviewLongPressGestureRecognizer,
              let button = recognizer.view as? UIButton else {
            return
        }

        switch recognizer.state {
        case .began:
            showExpandedSuggestion(recognizer.previewText, anchoredTo: button)
        case .ended, .cancelled, .failed:
            dismissExpandedSuggestion(animated: true)
        case .possible, .changed:
            break
        @unknown default:
            dismissExpandedSuggestion(animated: false)
        }
    }

    private func showExpandedSuggestion(_ text: String, anchoredTo button: UIButton) {
        guard let container = superview else { return }
        dismissExpandedSuggestion(animated: false)
        container.layoutIfNeeded()

        let anchorFrame = button.convert(button.bounds, to: container)
        let horizontalMargin: CGFloat = 8
        let availableWidth = container.bounds.width - (horizontalMargin * 2)
        guard availableWidth > 0 else { return }

        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: max(15, fontSize - 1), weight: .regular)
        label.textColor = NativeKeyboardPalette.foreground
        label.numberOfLines = 0
        label.lineBreakMode = .byTruncatingTail

        let singleLineWidth = (text as NSString).size(
            withAttributes: [.font: label.font as Any]
        ).width
        let popupWidth = min(
            availableWidth,
            max(180, min(340, ceil(singleLineWidth) + 24))
        )
        let textSize = label.sizeThatFits(
            CGSize(width: popupWidth - 24, height: .greatestFiniteMagnitude)
        )
        let maximumHeight = min(
            144,
            max(52, container.bounds.height - anchorFrame.maxY - 12)
        )
        let popupHeight = min(maximumHeight, max(48, ceil(textSize.height) + 20))
        let popupX = min(
            max(horizontalMargin, anchorFrame.midX - (popupWidth / 2)),
            container.bounds.width - horizontalMargin - popupWidth
        )
        let popupY = min(
            anchorFrame.maxY + 5,
            container.bounds.height - popupHeight - 6
        )

        let popup = UIView(
            frame: CGRect(
                x: popupX,
                y: max(4, popupY),
                width: popupWidth,
                height: popupHeight
            )
        )
        popup.backgroundColor = NativeKeyboardPalette.calloutKey
        popup.layer.cornerRadius = 12
        popup.layer.cornerCurve = .continuous
        popup.layer.shadowColor = UIColor.black.cgColor
        popup.layer.shadowOpacity = 0.22
        popup.layer.shadowRadius = 7
        popup.layer.shadowOffset = CGSize(width: 0, height: 2)
        popup.isUserInteractionEnabled = false
        popup.accessibilityElementsHidden = true

        label.frame = popup.bounds.insetBy(dx: 12, dy: 10)
        popup.addSubview(label)
        container.addSubview(popup)
        container.bringSubviewToFront(popup)
        expandedSuggestionPopup = popup

        popup.alpha = 0
        popup.transform = CGAffineTransform(scaleX: 0.96, y: 0.96)
        UIView.animate(
            withDuration: 0.12,
            delay: 0,
            options: [.curveEaseOut, .beginFromCurrentState]
        ) {
            popup.alpha = 1
            popup.transform = .identity
        }
    }

    private func dismissExpandedSuggestion(animated: Bool) {
        guard let popup = expandedSuggestionPopup else { return }
        expandedSuggestionPopup = nil
        popup.layer.removeAllAnimations()

        guard animated, !UIAccessibility.isReduceMotionEnabled else {
            popup.removeFromSuperview()
            return
        }

        UIView.animate(
            withDuration: 0.1,
            delay: 0,
            options: [.curveEaseIn, .beginFromCurrentState]
        ) {
            popup.alpha = 0
            popup.transform = CGAffineTransform(scaleX: 0.98, y: 0.98)
        } completion: { _ in
            popup.removeFromSuperview()
        }
    }

    private func makeActionButton(title: String, color: UIColor) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: fontSize, weight: .semibold)
        button.setTitleColor(color, for: .normal)
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        return button
    }

    private func makeMessageLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: fontSize - 2, weight: .regular)
        label.textColor = .secondaryLabel
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7
        return label
    }

    private func makeSeparator() -> UIView {
        let container = UIView()
        let separator = UIView()
        separator.backgroundColor = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(separator)
        container.setContentHuggingPriority(.required, for: .horizontal)

        NSLayoutConstraint.activate([
            container.widthAnchor.constraint(equalToConstant: 9),
            separator.widthAnchor.constraint(equalToConstant: 1),
            separator.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            // Inset from the row's edges rather than a fixed 8pt, which was
            // most of a shorter row's height and left a stub of a rule.
            separator.topAnchor.constraint(equalTo: container.topAnchor, constant: 6),
            separator.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -6)
        ])
        return container
    }
}

/// The press callout shown above a letter key while it is held.
///
/// The system callout is a single continuous shape: a rounded bubble wider than
/// the key, joined to the key's own width by a neck whose shoulders curve
/// *inward*. Those concave shoulders are what make it read as one piece of
/// glass being pulled upward rather than a speech bubble sitting on a stalk.
@MainActor
private final class KeyboardKeyPreviewView: UIView {
    private let label = UILabel()

    /// Width of the key the callout points at, which sets the neck's width.
    private var neckWidth: CGFloat = 32
    private var bubbleHeight: CGFloat = 44
    private var neckHeight: CGFloat = 14
    private var cornerRadius: CGFloat = 10

    override init(frame: CGRect) {
        super.init(frame: frame)

        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOffset = CGSize(width: 0, height: 2)
        layer.shadowRadius = 5
        layer.shadowOpacity = 0.22

        label.textAlignment = .center
        label.textColor = NativeKeyboardPalette.foreground
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // The glyph is centred in the bubble only, ignoring the neck, so it
        // sits optically centred rather than dragged low by the stalk. Cap
        // height sits a little above the box's centre, so nudging down by a
        // fraction of the descender centres it to the eye.
        let opticalOffset = (label.font.ascender - label.font.capHeight) / 2
        label.frame = CGRect(
            x: 0,
            y: opticalOffset,
            width: bounds.width,
            height: bubbleHeight
        )
        layer.shadowPath = calloutPath(in: bounds).cgPath
    }

    override func draw(_ rect: CGRect) {
        NativeKeyboardPalette.calloutKey.setFill()
        calloutPath(in: bounds).fill()
    }

    /// The callout's total size for a given key width.
    static func size(
        forKeyWidth keyWidth: CGFloat,
        metrics: KeyboardVisualMetrics
    ) -> CGSize {
        CGSize(
            width: keyWidth + (metrics.calloutHorizontalOverhang * 2),
            height: metrics.calloutBubbleHeight + metrics.calloutNeckHeight
        )
    }

    func configure(title: String, metrics: KeyboardVisualMetrics, keyWidth: CGFloat) {
        neckWidth = keyWidth
        bubbleHeight = metrics.calloutBubbleHeight
        neckHeight = metrics.calloutNeckHeight
        cornerRadius = metrics.calloutCornerRadius
        label.text = title
        label.font = .systemFont(ofSize: metrics.calloutFontSize, weight: .regular)
        setNeedsDisplay()
        setNeedsLayout()
    }

    /// Traces the bubble, then flares outward into the neck with concave
    /// shoulders before meeting the key's width at the bottom.
    private func calloutPath(in rect: CGRect) -> UIBezierPath {
        let bubbleBottom = rect.minY + bubbleHeight
        let radius = min(cornerRadius, min(rect.width, bubbleHeight) / 2)
        let halfNeck = min(neckWidth, rect.width) / 2
        let neckLeft = rect.midX - halfNeck
        let neckRight = rect.midX + halfNeck
        // How far the shoulder curve reaches vertically, above and below the
        // bubble's bottom edge. Capped at a third of the bubble so a long neck
        // cannot stretch the taper up through the whole bubble and bow its
        // sides into an hourglass; the bubble keeps flat flanks and the taper
        // stays a short transition into the neck.
        let shoulder = min(neckHeight * 0.45, bubbleHeight / 3)
        let path = UIBezierPath()

        // Bubble top edge, left to right.
        path.move(to: CGPoint(x: rect.minX + radius, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + radius),
            controlPoint: CGPoint(x: rect.maxX, y: rect.minY)
        )

        // Right side down to where the taper starts.
        path.addLine(to: CGPoint(x: rect.maxX, y: bubbleBottom - shoulder))
        // Concave right shoulder: both control points pull toward the bubble's
        // own corner, so the edge sweeps *inward* to the neck instead of
        // bulging out below the bubble.
        path.addCurve(
            to: CGPoint(x: neckRight, y: bubbleBottom + shoulder),
            controlPoint1: CGPoint(x: rect.maxX, y: bubbleBottom),
            controlPoint2: CGPoint(x: neckRight, y: bubbleBottom)
        )
        // Straight run down the neck to the key.
        path.addLine(to: CGPoint(x: neckRight, y: rect.maxY))

        // Bottom edge, sitting flush on the key.
        path.addLine(to: CGPoint(x: neckLeft, y: rect.maxY))

        // Left neck and concave left shoulder, mirroring the right.
        path.addLine(to: CGPoint(x: neckLeft, y: bubbleBottom + shoulder))
        path.addCurve(
            to: CGPoint(x: rect.minX, y: bubbleBottom - shoulder),
            controlPoint1: CGPoint(x: neckLeft, y: bubbleBottom),
            controlPoint2: CGPoint(x: rect.minX, y: bubbleBottom)
        )

        // Left side back up to the bubble's top corner.
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + radius, y: rect.minY),
            controlPoint: CGPoint(x: rect.minX, y: rect.minY)
        )
        path.close()
        return path
    }
}

/// A key's visual surface.
///
/// Touch handling belongs to the keyboard's single touch surface, not to the
/// individual keys, so these views never receive touches themselves. The globe
/// key is the one exception: iOS requires the input-mode switcher to be driven
/// by a real control, so that key alone keeps interaction enabled.
@MainActor
private final class KeyboardKeyButton: UIButton {
    let key: KeyboardKey
    var onInputModeSwitchTap: (() -> Void)?

    /// Space uses a small native-symbol affordance rather than baking arrows
    /// into its title, so the language name can still shrink independently on
    /// narrow URL and email layouts.
    private let languageHintStack = UIStackView()
    private let languageTitleLabel = UILabel()
    private let languageLeftArrow = UIImageView()
    private let languageRightArrow = UIImageView()
    private var metrics = KeyboardVisualMetrics(
        availableWidth: 375,
        verticalProfile: .regular
    )
    private var inputModeTouchStartedAt: TimeInterval?
    private var inputModeTouchMoved = false
    private var usesActionReturnStyle = false
    private var languageSwipeTravel: CGFloat = 0

    override var isHighlighted: Bool {
        didSet { updateAppearance() }
    }

    override var isSelected: Bool {
        didSet {
            updateSymbol()
            updateAppearance()
        }
    }

    /// Caps lock shows a distinct glyph so it is not mistaken for a one-shot
    /// shift, which looks identical otherwise.
    var isCapsLocked = false {
        didSet {
            guard isCapsLocked != oldValue else { return }
            updateSymbol()
            updateAppearance()
        }
    }

    init(key: KeyboardKey) {
        self.key = key
        super.init(frame: .zero)

        contentHorizontalAlignment = .center
        contentVerticalAlignment = .center
        titleLabel?.adjustsFontSizeToFitWidth = true
        titleLabel?.minimumScaleFactor = 0.72
        titleLabel?.lineBreakMode = .byClipping
        layer.cornerCurve = .continuous
        layer.shadowOffset = CGSize(width: 0, height: 1)
        layer.shadowRadius = 0
        layer.shadowColor = UIColor.black.cgColor
        accessibilityTraits = .button
        // The touch surface resolves every key except the globe.
        isUserInteractionEnabled = key == .nextKeyboard

        if key == .space {
            configureLanguageHint()
        }
        updateSymbol()
        updateAppearance()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.shadowPath = UIBezierPath(
            roundedRect: bounds,
            cornerRadius: layer.cornerRadius
        ).cgPath
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if key == .nextKeyboard {
            inputModeTouchStartedAt = event?.timestamp
            inputModeTouchMoved = false
        }
        super.touchesBegan(touches, with: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if key == .nextKeyboard {
            inputModeTouchMoved = true
        }
        super.touchesMoved(touches, with: event)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        resetInputModeTouchState()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        resetInputModeTouchState()
    }

    override func sendAction(_ action: Selector, to target: Any?, for event: UIEvent?) {
        let touchDuration = inputModeTouchStartedAt.map {
            (event?.timestamp ?? $0) - $0
        } ?? .greatestFiniteMagnitude
        let isShortInputModeSwitchTap = key == .nextKeyboard
            && action == #selector(UIInputViewController.handleInputModeList(from:with:))
            && event?.allTouches?.contains(where: { $0.phase == .ended }) == true
            && !inputModeTouchMoved
            && touchDuration < 0.5

        if isShortInputModeSwitchTap {
            onInputModeSwitchTap?()
            return
        }

        super.sendAction(action, to: target, for: event)
    }

    func apply(metrics: KeyboardVisualMetrics) {
        self.metrics = metrics
        layer.cornerRadius = metrics.cornerRadius
        updateFont()
        updateSymbol()
        updateAppearance()
        setNeedsLayout()
    }

    func setDisplayTitle(_ title: String) {
        usesActionReturnStyle = key == .returnKey
            && title.caseInsensitiveCompare(KeyboardSessionCoordinator.defaultReturnKeyTitle) != .orderedSame
        let usesDefaultReturnSymbol = key == .returnKey && !usesActionReturnStyle

        if key == .space {
            setTitle(nil, for: .normal)
            languageTitleLabel.text = title
        } else {
            setTitle(key.usesSymbol || usesDefaultReturnSymbol ? nil : title, for: .normal)
        }

        updateSymbol()
        updateAppearance()
    }

    /// Highlights the arrow that follows the user's finger while a gesture is
    /// still on space. Crossing the activation distance brings it to full
    /// opacity; the opposite arrow stays visible as a persistent discoverability
    /// hint.
    func updateLanguageSwipeHint(horizontalTravel: CGFloat) {
        guard key == .space else { return }
        languageSwipeTravel = horizontalTravel
        updateLanguageHintAppearance(foreground: NativeKeyboardPalette.foreground)
    }

    func resetLanguageSwipeHint(animated: Bool) {
        guard key == .space else { return }
        languageSwipeTravel = 0

        let changes = { [self] in
            updateLanguageHintAppearance(foreground: NativeKeyboardPalette.foreground)
        }
        if animated {
            UIView.animate(
                withDuration: 0.14,
                delay: 0,
                options: [.curveEaseOut, .beginFromCurrentState],
                animations: changes
            )
        } else {
            changes()
        }
    }

    private func updateFont() {
        titleLabel?.font = .systemFont(
            ofSize: key.isTypingKey ? metrics.letterFontSize : metrics.actionFontSize,
            weight: .regular
        )
        languageTitleLabel.font = .systemFont(
            ofSize: metrics.actionFontSize,
            weight: .regular
        )

        let arrowConfiguration = UIImage.SymbolConfiguration(
            pointSize: max(10, metrics.actionFontSize - 4),
            weight: .semibold
        )
        languageLeftArrow.image = UIImage(
            systemName: "arrow.left",
            withConfiguration: arrowConfiguration
        )
        languageRightArrow.image = UIImage(
            systemName: "arrow.right",
            withConfiguration: arrowConfiguration
        )
    }

    private func updateSymbol() {
        let usesDefaultReturnSymbol = key == .returnKey && !usesActionReturnStyle
        let symbolName = usesDefaultReturnSymbol
            ? "return"
            : key.symbolName(isSelected: isSelected, isCapsLocked: isCapsLocked)
        guard let symbolName else {
            setImage(nil, for: .normal)
            return
        }

        let pointSize = metrics.actionFontSize + (key == .nextKeyboard ? 4 : 3)
        let weight: UIImage.SymbolWeight = key == .shift ? .medium : .regular
        let configuration = UIImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
        setImage(UIImage(systemName: symbolName, withConfiguration: configuration), for: .normal)
    }

    private func updateAppearance() {
        let baseBackground: UIColor
        let foreground: UIColor

        if usesActionReturnStyle {
            baseBackground = isHighlighted
                ? NativeKeyboardPalette.pressedAction
                : NativeKeyboardPalette.action
            foreground = .white
        } else {
            let usesLetterSurface = key.usesLetterSurface || (key == .shift && isSelected)
            // A held letter keeps its normal fill: the callout above it is the
            // press feedback, and darkening both would double up. Keys without
            // a callout — modifiers, space, return — darken instead.
            let showsPressedFill = isHighlighted && !key.isTypingKey
            baseBackground = showsPressedFill
                ? NativeKeyboardPalette.pressedKey
                : usesLetterSurface
                    ? NativeKeyboardPalette.letterKey
                    : NativeKeyboardPalette.modifierKey
            foreground = NativeKeyboardPalette.foreground
        }

        backgroundColor = baseBackground
        tintColor = foreground
        setTitleColor(foreground, for: .normal)
        updateLanguageHintAppearance(foreground: foreground)
        layer.shadowOpacity = isHighlighted ? 0 : 0.35
    }

    private func configureLanguageHint() {
        languageHintStack.axis = .horizontal
        languageHintStack.alignment = .center
        languageHintStack.spacing = 9
        languageHintStack.isUserInteractionEnabled = false
        languageHintStack.translatesAutoresizingMaskIntoConstraints = false

        languageTitleLabel.adjustsFontSizeToFitWidth = true
        languageTitleLabel.minimumScaleFactor = 0.72
        languageTitleLabel.lineBreakMode = .byClipping
        languageTitleLabel.textAlignment = .center
        languageTitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        languageLeftArrow.contentMode = .scaleAspectFit
        languageRightArrow.contentMode = .scaleAspectFit
        languageLeftArrow.setContentCompressionResistancePriority(.required, for: .horizontal)
        languageRightArrow.setContentCompressionResistancePriority(.required, for: .horizontal)

        languageHintStack.addArrangedSubview(languageLeftArrow)
        languageHintStack.addArrangedSubview(languageTitleLabel)
        languageHintStack.addArrangedSubview(languageRightArrow)
        addSubview(languageHintStack)

        NSLayoutConstraint.activate([
            languageHintStack.centerXAnchor.constraint(equalTo: centerXAnchor),
            languageHintStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            languageHintStack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 8),
            languageHintStack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8)
        ])
    }

    private func updateLanguageHintAppearance(foreground: UIColor) {
        guard key == .space else { return }

        languageTitleLabel.textColor = foreground
        languageLeftArrow.tintColor = foreground
        languageRightArrow.tintColor = foreground

        let activationDistance = CGFloat(KeyboardSpaceSwipe.minimumHorizontalTravel)
        let progress = min(abs(languageSwipeTravel) / activationDistance, 1)
        let baseAlpha: CGFloat = 0.34

        languageLeftArrow.alpha = languageSwipeTravel < 0
            ? baseAlpha + ((1 - baseAlpha) * progress)
            : baseAlpha
        languageRightArrow.alpha = languageSwipeTravel > 0
            ? baseAlpha + ((1 - baseAlpha) * progress)
            : baseAlpha

        let scale = 1 + (0.14 * progress)
        if languageSwipeTravel < 0 {
            languageLeftArrow.transform = CGAffineTransform(
                translationX: -3 * progress,
                y: 0
            ).scaledBy(x: scale, y: scale)
            languageRightArrow.transform = .identity
        } else if languageSwipeTravel > 0 {
            languageLeftArrow.transform = .identity
            languageRightArrow.transform = CGAffineTransform(
                translationX: 3 * progress,
                y: 0
            ).scaledBy(x: scale, y: scale)
        } else {
            languageLeftArrow.transform = .identity
            languageRightArrow.transform = .identity
        }
    }

    private func resetInputModeTouchState() {
        inputModeTouchStartedAt = nil
        inputModeTouchMoved = false
    }
}

/// Drives repeated deletion with a real run-loop timer.
///
/// Each tick schedules the next one from the interval `action` returns, which
/// is how a held backspace accelerates. A repeating timer cannot express that,
/// so every tick uses a fresh one-shot timer.
///
/// The timer is the only long-lived resource the keyboard creates per touch,
/// so `cancel()` must be idempotent and must run on every path that ends a
/// hold — release, cancellation, and view disappearance.
@MainActor
private final class TimerRepeatScheduler: KeyboardRepeatScheduler {
    private var timer: Timer?
    /// Distinguishes "this run is still live" from "cancelled mid-tick", so an
    /// `action` that cancels the repeat cannot be rescheduled by its own return
    /// value.
    private var runToken = 0

    func start(delay: Double, action: @escaping @MainActor () -> Double?) {
        cancel()
        runToken += 1
        schedule(after: delay, token: runToken, action: action)
    }

    private func schedule(
        after delay: Double,
        token: Int,
        action: @escaping @MainActor () -> Double?
    ) {
        timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, token == self.runToken else { return }
                self.timer = nil

                guard let nextDelay = action() else { return }
                // The action may have cancelled the hold, which bumps the token.
                guard token == self.runToken else { return }
                self.schedule(after: nextDelay, token: token, action: action)
            }
        }
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
        // Invalidates any tick already in flight.
        runToken += 1
    }
}

@MainActor
final class KeyboardViewController: UIInputViewController {
    private struct RowView {
        let geometry: KeyboardRowGeometry
        let leadingConstraint: NSLayoutConstraint
        let trailingConstraint: NSLayoutConstraint
    }

    private struct LayoutSignature: Equatable {
        let width: Int
        let verticalProfile: KeyboardVerticalProfile
    }

    /// Height of the single top row.
    ///
    /// Measured, not picked. The row's tallest content is one line of 15pt
    /// text with a 12pt label beside it, which lays out at 18pt. 30pt leaves
    /// 6pt of padding above and below — enough to read as deliberate rather
    /// than cramped — and gives the keyboard back 14pt against the 44pt this
    /// row used to take, when it stacked the label above the sentence and
    /// needed 36pt of type.
    ///
    /// Deliberately not smaller. Below 30pt the padding gets too close to the
    /// each further step buys only about 1% of the keyboard's stack, which is
    /// a poor trade for a control that rewrites the user's text when tapped.
    private static let topRowHeight: CGFloat = 30
    /// The same row in landscape, where vertical room is scarcest and the type
    /// is smaller: 15.7pt of content inside 27pt, so padding stays near 5pt.
    private static let compactTopRowHeight: CGFloat = 27

    private var topRowHeightConstraint: NSLayoutConstraint!

    private var coordinator: KeyboardSessionCoordinator!
    private let topRow = KeyboardTopRowView(frame: .zero)
    /// The tool picker while it is on screen, and `nil` otherwise.
    private var toolbox: KeyboardToolboxView?
    private let keyboardStack = UIStackView()
    private let keyPreview = KeyboardKeyPreviewView(frame: .zero)
    private var keyButtons: [KeyboardKeyButton] = []
    private var rowViews: [RowView] = []
    private var horizontalStacks: [UIStackView] = []
    private var modifierWidthConstraints: [NSLayoutConstraint] = []
    private var modifierLetterWidthConstraints: [NSLayoutConstraint] = []
    private var modifierGapMinimumConstraints: [NSLayoutConstraint] = []
    private var globeWidthConstraint: NSLayoutConstraint?
    private var returnWidthConstraint: NSLayoutConstraint?
    private var keyboardLeadingConstraint: NSLayoutConstraint!
    private var keyboardTrailingConstraint: NSLayoutConstraint!
    private var keyboardTopConstraint: NSLayoutConstraint!
    private var keyboardBottomConstraint: NSLayoutConstraint!
    private var lastLayoutSignature: LayoutSignature?
    private var currentMetrics = KeyboardVisualMetrics(
        availableWidth: 375,
        verticalProfile: .regular
    )
    private weak var previewedButton: KeyboardKeyButton?
    private let deleteRepeatScheduler = TimerRepeatScheduler()
    private let spellingProvider = TextCheckerSpellingProvider()
    /// The provider Improve sends Draft Excerpts to, or `nil` when no key is
    /// configured — which leaves Improve visibly unavailable rather than
    /// returning canned text that looks like a real suggestion.
    ///
    /// Built lazily rather than in a stored-property initializer. Extension
    /// startup is the worst moment to construct anything that can fail or
    /// allocate: the memory budget is small and a throw there kills the process
    /// before any of this class's own code runs.
    private lazy var improvementClient: (any KeyboardImprovementClient)? = {
        let key = LocalSecrets.openRouterAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return nil }

        return KeyboardOpenRouterClient(
            apiKey: key,
            model: LocalSecrets.openRouterModel
        )
    }()
    /// Restores the results row after a copy confirmation has been shown.
    private var copyConfirmationTask: Task<Void, Never>?
    /// Rebuilt whenever Full Access changes, which can happen mid-process.
    private var feedback = KeyboardFeedback(hasFullAccess: false)
    private var feedbackIsAuthorized = false

    /// Maps touch points to keys. Rebuilt whenever the layout geometry changes,
    /// because it caches the drawn key rectangles.
    private var hitResolver = KeyboardHitResolver(rows: [])
    /// The key currently under the active touch, re-resolved as the finger
    /// slides so the highlight and preview follow it.
    private weak var activeButton: KeyboardKeyButton?
    /// Ignores extra fingers: the keyboard commits one key per gesture.
    private var activeTouch: UITouch?
    /// The origin of a gesture that began on space, in the root view's
    /// coordinate space. Other keys never populate it.
    private var spaceSwipeStartPoint: CGPoint?
    /// Set once a space gesture crosses the horizontal threshold. Recognition
    /// is sticky until release so reversing the finger at the end cannot turn
    /// one deliberate swipe into a different action.
    /// A language transition owns the key surface for its short duration. This
    /// prevents a second gesture from committing against rows that are midway
    /// between layouts.
    private var isLanguageTransitioning = false
    private var languageTransitionSnapshot: UIView?

    override func loadView() {
        let keyboardView = KeyboardInputView(frame: .zero, inputViewStyle: .keyboard)
        keyboardView.clipsToBounds = true
        view = keyboardView
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        refreshFeedbackAuthorization()

        let proxy = UITextDocumentProxyAdapter(proxy: textDocumentProxy)
        coordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: { [weak self] in self?.advanceToNextInputMode() },
            needsInputModeSwitchKey: needsInputModeSwitchKey,
            returnKeyTitle: Self.returnKeyTitle(for: textDocumentProxy.returnKeyType ?? .default),
            fieldAdaptation: Self.fieldAdaptation(for: textDocumentProxy.keyboardType ?? .default),
            deleteRepeatScheduler: deleteRepeatScheduler,
            spellingProvider: spellingProvider,
            improvementClient: improvementClient,
            // Runtime Full Access, not stored onboarding state.
            hasFullAccess: hasFullAccess
        )
        primaryLanguage = coordinator.primaryLanguageIdentifier

        configureTopRow()
        // `configureKeyboardStack` builds the rows, which renders and applies
        // the current metrics itself.
        configureKeyboardStack()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // Full Access can be granted or revoked while this extension's process
        // is still alive, and the process outlives any single appearance. Reading
        // it only in `viewDidLoad` would leave haptics permanently dead for a
        // user who enabled the setting after first showing the keyboard.
        refreshFeedbackAuthorization()
        VoiceDictationSharedStore.recordKeyboardAppearance(hasFullAccess: hasFullAccess)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        applyCurrentMetrics()
        rebuildHitResolver()
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        applyCurrentMetrics(force: true)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        // Deletion must not survive the keyboard going away.
        endActiveTouch(commit: false)
        hideKeyPreview(animated: false)
        // Neither may a Draft Excerpt or its suggestions: they are Ephemeral
        // Content, and the keyboard leaving the screen ends their lifetime.
        copyConfirmationTask?.cancel()
        copyConfirmationTask = nil
        coordinator?.clearImprovement()
        renderTopRow()
        finishLanguageTransition()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // Belt and braces: the repeat timer and an in-flight request are the
        // two resources that could outlive the view, and iOS may skip
        // `viewWillDisappear` when the extension is torn down abruptly.
        coordinator?.endDeleteRepeat()
        coordinator?.clearImprovement()
        copyConfirmationTask?.cancel()
        copyConfirmationTask = nil
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        coordinator.updateReturnKeyTitle(Self.returnKeyTitle(for: textDocumentProxy.returnKeyType ?? .default))

        // The user may have moved the cursor without touching this keyboard,
        // which changes the current word.
        coordinator.documentDidChange()
        renderTopRow()

        // Moving between fields in the same Writing App arrives here rather
        // than through a fresh `viewDidLoad`, so the adaptation is re-read.
        let adaptation = Self.fieldAdaptation(for: textDocumentProxy.keyboardType ?? .default)
        if adaptation != coordinator.fieldAdaptation {
            coordinator.updateFieldAdaptation(adaptation)
            rebuildRows()
            return
        }

        render()
    }

    private func configureTopRow() {
        topRow.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topRow)

        let safeArea = view.safeAreaLayoutGuide
        topRowHeightConstraint = topRow.heightAnchor.constraint(
            equalToConstant: Self.topRowHeight
        )
        NSLayoutConstraint.activate([
            topRow.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            topRow.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
            topRow.topAnchor.constraint(equalTo: safeArea.topAnchor),
            topRowHeightConstraint
        ])

        topRow.onSpellingCandidate = { [weak self] candidate in
            guard let self else { return }
            UIDevice.current.playInputClick()
            self.feedback.keyPressed()
            // The coordinator re-validates against the document and rejects the
            // tap if the source word has changed since the row was drawn.
            self.coordinator.applySpellingCandidate(candidate)
            self.renderTopRow()
        }
        topRow.onImprove = { [weak self] in
            guard let self else { return }
            UIDevice.current.playInputClick()
            self.feedback.keyPressed()
            // The one call that can transmit a Draft Excerpt, and it happens
            // only here — in the handler for an explicit tap.
            let request = self.coordinator.requestImprovement()
            self.renderTopRow()

            // Re-render when the request settles. The task is owned by the
            // coordinator; this only observes it.
            guard let request else { return }
            Task { [weak self] in
                await request.value
                self?.renderTopRow()
            }
        }
        topRow.onUnavailableImprove = { [weak self] in
            self?.renderTopRow()
        }
        topRow.onCancelImprovement = { [weak self] in
            guard let self else { return }
            self.coordinator.cancelImprovement()
            self.renderTopRow()
        }
        topRow.onDismissResults = { [weak self] in
            guard let self else { return }
            self.coordinator.dismissImprovementResults()
            self.renderTopRow()
        }
        topRow.onPageSuggestion = { [weak self] in
            guard let self else { return }
            self.coordinator.showNextResult()
            self.renderTopRow()
        }
        topRow.onPageBackSuggestion = { [weak self] in
            guard let self else { return }
            self.coordinator.showPreviousResult()
            self.renderTopRow()
        }
        topRow.onOpenToolbox = { [weak self] in
            guard let self else { return }
            self.feedback.keyPressed()
            self.presentToolbox()
        }
        topRow.onWritingSuggestion = { [weak self] in
            guard let self else { return }
            UIDevice.current.playInputClick()
            self.feedback.keyPressed()

            // The coordinator proves the document still matches before it
            // issues a single command; a mismatch leaves the text untouched
            // and hands back the suggestion to copy instead.
            switch self.coordinator.applyVisibleSuggestion() {
            case .applied:
                self.renderTopRow()
                self.render()
            case .expired(let text, _):
                UIPasteboard.general.string = text
                self.showExpiredConfirmation()
            case .nothingToApply:
                self.renderTopRow()
            }
        }

        renderTopRow()
    }

    /// Shows the tool picker over the key area.
    ///
    /// Built fresh each time and torn down on dismissal rather than kept around
    /// hidden: it holds no state worth preserving, and a keyboard extension has
    /// no memory to spare on a view that is almost never on screen.
    private func presentToolbox() {
        // The control that opens the picker also closes it. Without this a second
        // tap on it would land on the backdrop's cutout and do nothing, which
        // reads as the button having broken.
        if toolbox != nil {
            dismissToolbox()
            return
        }

        let panel = KeyboardToolboxView(selectedTool: coordinator.selectedTool)
        panel.translatesAutoresizingMaskIntoConstraints = false
        panel.onSelect = { [weak self] tool in
            guard let self else { return }
            self.feedback.keyPressed()
            self.coordinator.selectTool(tool)
            self.dismissToolbox()
            // Selecting clears any visible results, so the row has to re-render.
            self.renderTopRow()
        }
        panel.onDismiss = { [weak self] in self?.dismissToolbox() }

        view.addSubview(panel)
        NSLayoutConstraint.activate([
            // Covers the whole keyboard, top row included. Anchoring below the row
            // left that strip live, so a tap there — the most likely place to aim,
            // since it is where the control that opened the picker sits — reached
            // the row underneath instead of dismissing.
            panel.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            panel.topAnchor.constraint(equalTo: view.topAnchor),
            panel.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        // The panel lays itself out below the top row, so the row stays visible
        // under the dimming rather than being hidden by it.
        panel.contentTopInset = topRow.frame.height
        toolbox = panel
    }

    private func dismissToolbox() {
        toolbox?.removeFromSuperview()
        toolbox = nil
    }

    private func renderTopRow() {
        topRow.update(
            topRowState: coordinator.topRowState,
            spelling: coordinator.spelling,
            improveUnavailability: coordinator.improveUnavailability,
            improvementError: coordinator.improvementError,
            visibleResultIndex: coordinator.visibleResultIndex,
            selectedTool: coordinator.selectedTool
        )
    }

    /// Explains that an Expired Suggestion was copied instead of applied.
    ///
    /// Manual paste is named explicitly. The user tapped expecting their text
    /// to change, and it did not — saying only "copied" would leave them
    /// wondering why nothing happened in the field.
    private func showExpiredConfirmation() {
        let message = "Text changed. Copied — paste to use it."
        topRow.showTransientMessage(message)
        UIAccessibility.post(notification: .announcement, argument: message)

        copyConfirmationTask?.cancel()
        copyConfirmationTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            // The workflow already ended, so this returns the row to Typing.
            self?.renderTopRow()
        }
    }

    private func configureKeyboardStack() {
        keyboardStack.axis = .vertical
        keyboardStack.alignment = .fill
        keyboardStack.distribution = .fillEqually
        keyboardStack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(keyboardStack)

        let safeArea = view.safeAreaLayoutGuide
        keyboardLeadingConstraint = keyboardStack.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor)
        keyboardTrailingConstraint = keyboardStack.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor)
        // The keys start below the top row, which owns the space the callout
        // headroom used to reserve against the safe area.
        keyboardTopConstraint = keyboardStack.topAnchor.constraint(equalTo: topRow.bottomAnchor)
        keyboardBottomConstraint = keyboardStack.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor)

        NSLayoutConstraint.activate([
            keyboardLeadingConstraint,
            keyboardTrailingConstraint,
            keyboardTopConstraint,
            keyboardBottomConstraint
        ])

        rebuildRows()
    }

    /// Builds the key rows for the coordinator's current layout.
    ///
    /// Called again on every page switch and field adaptation. The rows and
    /// their per-key constraints are all discarded first, because a page change
    /// alters both the key set and the widths those constraints describe.
    private func rebuildRows() {
        for rowContainer in keyboardStack.arrangedSubviews {
            keyboardStack.removeArrangedSubview(rowContainer)
            rowContainer.removeFromSuperview()
        }

        keyButtons.removeAll()
        rowViews.removeAll()
        horizontalStacks.removeAll()
        modifierWidthConstraints.removeAll()
        modifierLetterWidthConstraints.removeAll()
        modifierGapMinimumConstraints.removeAll()
        globeWidthConstraint = nil
        returnWidthConstraint = nil
        // These point into the views just torn down.
        activeButton = nil
        previewedButton = nil
        spaceSwipeStartPoint = nil

        for (keys, geometry) in zip(coordinator.layout.rows, coordinator.layout.geometries) {
            keyboardStack.addArrangedSubview(makeRow(keys: keys, geometry: geometry))
        }

        render()
        // Fresh constraints start at their placeholder constants, so the current
        // metrics have to be pushed back into them.
        applyCurrentMetrics(force: true)
        // The new buttons have no frames until a layout pass runs, and the hit
        // resolver caches frames. Laying out now means the next touch resolves
        // against the page just built rather than against zero-size rectangles.
        view.layoutIfNeeded()
        rebuildHitResolver()
    }

    private func makeRow(keys: [KeyboardKey], geometry: KeyboardRowGeometry) -> UIView {
        let container = UIView()
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .fill
        row.distribution = geometry == .action
            || geometry == .modifier
            ? .fill
            : .fillEqually
        // Layout arrays describe physical left-to-right key positions even
        // when their glyphs are Hebrew. Do not let inherited text direction
        // reverse those positions a second time.
        row.semanticContentAttribute = .forceLeftToRight
        row.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(row)
        if geometry != .modifier {
            horizontalStacks.append(row)
        }

        let leadingConstraint = row.leadingAnchor.constraint(equalTo: container.leadingAnchor)
        let trailingConstraint = row.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        NSLayoutConstraint.activate([
            leadingConstraint,
            trailingConstraint,
            row.topAnchor.constraint(equalTo: container.topAnchor),
            row.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        rowViews.append(
            RowView(
                geometry: geometry,
                leadingConstraint: leadingConstraint,
                trailingConstraint: trailingConstraint
            )
        )

        if geometry == .modifier,
           let firstKey = keys.first,
           let lastKey = keys.last {
            let leadingButton = makeButton(for: firstKey)
            let trailingButton = makeButton(for: lastKey)
            let leadingGap = UIView()
            let trailingGap = UIView()
            let letters = UIStackView()
            letters.axis = .horizontal
            letters.alignment = .fill
            letters.distribution = .fillEqually
            letters.semanticContentAttribute = .forceLeftToRight
            horizontalStacks.append(letters)

            let letterButtons = keys.dropFirst().dropLast().map { makeButton(for: $0) }
            letterButtons.forEach { letters.addArrangedSubview($0) }
            row.addArrangedSubview(leadingButton)
            row.addArrangedSubview(leadingGap)
            row.addArrangedSubview(letters)
            row.addArrangedSubview(trailingGap)
            row.addArrangedSubview(trailingButton)
            keyButtons.append(leadingButton)
            keyButtons.append(contentsOf: letterButtons)
            keyButtons.append(trailingButton)

            let leadingWidth = leadingButton.widthAnchor.constraint(equalToConstant: 42)
            let trailingWidth = trailingButton.widthAnchor.constraint(equalToConstant: 42)
            modifierWidthConstraints.append(contentsOf: [leadingWidth, trailingWidth])
            let letterWidths = letterButtons.map { $0.widthAnchor.constraint(equalToConstant: 32) }
            modifierLetterWidthConstraints.append(contentsOf: letterWidths)
            let leadingGapMinimum = leadingGap.widthAnchor.constraint(greaterThanOrEqualToConstant: 6)
            let trailingGapMinimum = trailingGap.widthAnchor.constraint(greaterThanOrEqualToConstant: 6)
            modifierGapMinimumConstraints.append(contentsOf: [leadingGapMinimum, trailingGapMinimum])
            NSLayoutConstraint.activate(
                [
                    leadingWidth,
                    trailingWidth,
                    leadingGap.widthAnchor.constraint(equalTo: trailingGap.widthAnchor),
                    leadingGapMinimum,
                    trailingGapMinimum
                ] + letterWidths
            )
        } else {
            for key in keys {
                let button = makeButton(for: key)
                row.addArrangedSubview(button)
                keyButtons.append(button)
            }
        }

        if geometry == .action,
           let returnButton = row.arrangedSubviews
            .compactMap({ $0 as? KeyboardKeyButton })
            .last(where: { $0.key == .returnKey }) {
            let constraint = returnButton.widthAnchor.constraint(equalToConstant: 84)
            constraint.isActive = true
            returnWidthConstraint = constraint
        }

        if geometry == .action,
           let nextKeyboardButton = row.arrangedSubviews
            .compactMap({ $0 as? KeyboardKeyButton })
            .last(where: { $0.key == .nextKeyboard }) {
            let constraint = nextKeyboardButton.widthAnchor.constraint(equalToConstant: 43)
            constraint.isActive = true
            globeWidthConstraint = constraint
        }

        // The action row's page switch and any field-specific characters are
        // sized like modifiers, leaving space to absorb the remaining width.
        if geometry == .action {
            let widths = row.arrangedSubviews
                .compactMap { $0 as? KeyboardKeyButton }
                .filter { $0.key.isPageSwitch || $0.key.isCharacter }
                .map { $0.widthAnchor.constraint(equalToConstant: 42) }
            modifierWidthConstraints.append(contentsOf: widths)
            NSLayoutConstraint.activate(widths)
        }

        return container
    }

    private func makeButton(for key: KeyboardKey) -> KeyboardKeyButton {
        let button = KeyboardKeyButton(key: key)
        button.accessibilityLabel = accessibilityLabel(for: key)

        if key == .nextKeyboard {
            button.onInputModeSwitchTap = { [weak self] in
                guard let self else { return }
                UIDevice.current.playInputClick()
                self.feedback.keyPressed()
                self.coordinator.press(.nextKeyboard)
            }
            button.addTarget(
                self,
                action: #selector(handleInputModeList(from:with:)),
                for: .allTouchEvents
            )
        }

        return button
    }

    // MARK: - Touch surface

    /// Caches each key's drawn rectangle in the root view's coordinate space,
    /// grouped by row so resolution can stay row-bounded.
    private func rebuildHitResolver() {
        let rows = keyboardStack.arrangedSubviews.map { rowContainer in
            keyButtons
                .filter { $0.isDescendant(of: rowContainer) }
                .map { button in
                    let frame = button.convert(button.bounds, to: view)
                    return KeyboardKeyFrame(
                        key: button.key,
                        minX: frame.minX,
                        minY: frame.minY,
                        width: frame.width,
                        height: frame.height
                    )
                }
        }

        hitResolver = KeyboardHitResolver(rows: rows)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)

        guard !isLanguageTransitioning,
              activeTouch == nil,
              let touch = touches.first else { return }
        guard let button = button(under: touch) else { return }

        activeTouch = touch
        setActiveButton(button)
        spaceSwipeStartPoint = button.key == .space
            ? touch.location(in: view)
            : nil
        // Warm the engine now so the tap on release lands with the click.
        feedback.prepare()

        if button.key == .backspace {
            UIDevice.current.playInputClick()
            feedback.keyPressed()
            coordinator.beginDeleteRepeat()
            render()
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)

        guard let activeTouch, touches.contains(activeTouch) else { return }
        // Backspace owns the touch once held, so sliding off it stops deleting
        // and ends the gesture rather than re-resolving to another key.
        if coordinator.isDeleteRepeating {
            if button(under: activeTouch)?.key != .backspace {
                endActiveTouch(commit: false)
            }
            return
        }

        if commitSpaceSwipeIfRecognized(for: activeTouch) {
            return
        }

        guard let button = button(under: activeTouch) else { return }
        setActiveButton(button)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)

        guard let activeTouch, touches.contains(activeTouch) else { return }
        // A fast flick may move from start to finish without delivering an
        // intermediate move event, so classify the final translation too.
        if commitSpaceSwipeIfRecognized(for: activeTouch) {
            return
        }
        // `UIEvent.timestamp` is seconds since boot, which is the monotonic
        // clock the coordinator's double-tap window expects. Falling back to
        // the touch's own timestamp keeps that baseline consistent; a zero here
        // would make the following tap's delta enormous and silently disable
        // caps lock.
        endActiveTouch(
            commit: true,
            timestamp: event?.timestamp ?? activeTouch.timestamp
        )
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)

        guard let activeTouch, touches.contains(activeTouch) else { return }
        endActiveTouch(commit: false)
    }

    private func button(under touch: UITouch) -> KeyboardKeyButton? {
        let location = touch.location(in: view)
        guard let key = hitResolver.key(atX: location.x, y: location.y) else { return nil }
        // The globe key drives the system input-mode switcher itself.
        guard key != .nextKeyboard else { return nil }
        return keyButtons.first { $0.key == key }
    }

    /// Commits a language-toggle gesture as soon as a drag that began on Space
    /// has moved far enough horizontally.
    @discardableResult
    private func commitSpaceSwipeIfRecognized(for touch: UITouch) -> Bool {
        guard let startPoint = spaceSwipeStartPoint else { return false }

        let point = touch.location(in: view)
        let horizontalTravel = point.x - startPoint.x
        let verticalTravel = point.y - startPoint.y
        let staysInHorizontalBand = abs(verticalTravel)
            <= CGFloat(KeyboardSpaceSwipe.maximumVerticalTravel)
        let spaceButton = keyButtons.first(where: { $0.key == .space })
        spaceButton?.updateLanguageSwipeHint(
            horizontalTravel: staysInHorizontalBand ? horizontalTravel : 0
        )

        guard let direction = KeyboardSpaceSwipe.direction(
            horizontalTravel: Double(horizontalTravel),
            verticalTravel: Double(verticalTravel)
        ) else { return false }

        // Commit at the threshold instead of waiting for touch-up. Ending our
        // touch state here prevents the same drag from landing on Shift or an
        // adjacent key after the language has already changed.
        if let spaceButton {
            setActiveButton(spaceButton)
        }
        endActiveTouch(commit: true, spaceSwipeDirection: direction)
        return true
    }

    /// Moves the highlight and key preview to `button`, leaving the previous
    /// key unhighlighted.
    private func setActiveButton(_ button: KeyboardKeyButton) {
        guard activeButton !== button else { return }

        activeButton?.isHighlighted = false
        activeButton = button
        button.isHighlighted = true

        if button.key.isTypingKey {
            showKeyPreview(for: button)
        } else {
            // Modifiers, space, and return get no callout on iOS — just the
            // flat pressed fill. Sliding onto one drops the callout at once
            // rather than leaving it fading behind the finger.
            hideKeyPreview(animated: false)
        }
    }

    /// Finishes the active gesture, optionally typing the key under the finger.
    private func endActiveTouch(
        commit: Bool,
        timestamp: TimeInterval = 0,
        spaceSwipeDirection: KeyboardSpaceSwipeDirection? = nil
    ) {
        let button = activeButton
        let wasDeleting = coordinator.isDeleteRepeating
        let spaceButton = keyButtons.first(where: { $0.key == .space })

        coordinator.endDeleteRepeat()
        activeButton?.isHighlighted = false
        activeButton = nil
        activeTouch = nil
        spaceSwipeStartPoint = nil
        hideKeyPreview()

        // A held backspace already deleted on touch-down and while repeating.
        guard commit, !wasDeleting, let button else {
            spaceButton?.resetLanguageSwipeHint(animated: true)
            return
        }

        UIDevice.current.playInputClick()
        feedback.keyPressed()

        if let spaceSwipeDirection {
            transitionLanguage(
                to: coordinator.language.alternate,
                swipeDirection: spaceSwipeDirection
            )
            return
        }

        spaceButton?.resetLanguageSwipeHint(animated: true)
        let previousPage = coordinator.page
        coordinator.press(button.key, timestamp: timestamp)

        // Page switches and punctuation auto-return replace the key set, so
        // the rows are rebuilt rather than merely re-titled.
        if coordinator.page != previousPage {
            rebuildRows()
            return
        }

        render()
    }

    /// Rebuilds the rows behind a snapshot of the outgoing keyboard, then
    /// slides the two surfaces in the same direction as the user's gesture.
    /// The suggestion row stays fixed because language affects typing keys,
    /// not the current Improvement Request state.
    private func transitionLanguage(
        to language: KeyboardLanguage,
        swipeDirection: KeyboardSpaceSwipeDirection
    ) {
        guard language != coordinator.language else { return }

        let shouldAnimate = !UIAccessibility.isReduceMotionEnabled
        let oldFrame = keyboardStack.convert(keyboardStack.bounds, to: view)
        let snapshot = shouldAnimate
            ? keyboardStack.snapshotView(afterScreenUpdates: false)
            : nil
        snapshot?.frame = oldFrame
        snapshot?.isUserInteractionEnabled = false

        guard coordinator.switchLanguage(to: language) else { return }
        primaryLanguage = coordinator.primaryLanguageIdentifier

        if let snapshot {
            languageTransitionSnapshot?.removeFromSuperview()
            languageTransitionSnapshot = snapshot
            view.addSubview(snapshot)
        }

        rebuildRows()

        let announcement = language == .hebrew
            ? "Hebrew keyboard"
            : "English keyboard"
        UIAccessibility.post(notification: .announcement, argument: announcement)

        guard let snapshot else { return }

        isLanguageTransitioning = true
        let travelDirection: CGFloat = swipeDirection == .right ? 1 : -1
        let travelDistance = max(view.bounds.width, oldFrame.width)
        keyboardStack.transform = CGAffineTransform(
            translationX: -travelDirection * travelDistance,
            y: 0
        )

        UIView.animate(
            withDuration: 0.28,
            delay: 0,
            options: [.curveEaseInOut, .beginFromCurrentState]
        ) {
            self.keyboardStack.transform = .identity
            snapshot.transform = CGAffineTransform(
                translationX: travelDirection * travelDistance,
                y: 0
            )
        } completion: { [weak self, weak snapshot] _ in
            snapshot?.removeFromSuperview()
            guard let self else { return }
            if self.languageTransitionSnapshot === snapshot {
                self.languageTransitionSnapshot = nil
            }
            self.isLanguageTransitioning = false
        }
    }

    private func finishLanguageTransition() {
        keyboardStack.layer.removeAllAnimations()
        keyboardStack.transform = .identity
        languageTransitionSnapshot?.layer.removeAllAnimations()
        languageTransitionSnapshot?.removeFromSuperview()
        languageTransitionSnapshot = nil
        isLanguageTransitioning = false
    }

    /// Rebuilds the feedback generator when the Full Access setting has changed.
    ///
    /// Rebuilding unconditionally would discard a prepared generator on every
    /// appearance, so the current authorization is tracked and compared.
    private func refreshFeedbackAuthorization() {
        let isAuthorized = hasFullAccess
        guard isAuthorized != feedbackIsAuthorized else { return }

        feedbackIsAuthorized = isAuthorized
        feedback = KeyboardFeedback(hasFullAccess: isAuthorized)
        // Improve follows the same runtime setting, so a tester who grants or
        // revokes Full Access mid-session sees the row update on return.
        coordinator?.updateFullAccess(isAuthorized)
        if coordinator != nil {
            renderTopRow()
        }
    }

    private func applyCurrentMetrics(force: Bool = false) {
        let availableWidth = view.bounds.width - view.safeAreaInsets.left - view.safeAreaInsets.right
        guard availableWidth > 0 else { return }

        let verticalProfile: KeyboardVerticalProfile = traitCollection.verticalSizeClass == .compact
            ? .compact
            : .regular
        let signature = LayoutSignature(
            width: Int(availableWidth.rounded()),
            verticalProfile: verticalProfile
        )
        guard force || signature != lastLayoutSignature else { return }
        lastLayoutSignature = signature

        let metrics = KeyboardVisualMetrics(
            availableWidth: availableWidth,
            verticalProfile: verticalProfile
        )
        currentMetrics = metrics
        // Rotation invalidates the callout's geometry, so drop it immediately
        // rather than animating a stale shape.
        hideKeyPreview(animated: false)

        // Landscape has the least vertical room, so the row compresses there
        // rather than holding a portrait height the keyboard cannot spare.
        let topRowHeight = verticalProfile == .compact
            ? Self.compactTopRowHeight
            : Self.topRowHeight
        topRowHeightConstraint.constant = topRowHeight

        keyboardLeadingConstraint.constant = metrics.horizontalInset
        keyboardTrailingConstraint.constant = -metrics.horizontalInset
        // The keys hang below the top row, whose height the top row's callout
        // now draws over. Only the reserved band the row does not cover still
        // has to be inset, so the callout is never clipped by the extension's
        // own bounds. A shorter row covers less, so this reads the live height.
        keyboardTopConstraint.constant = metrics.topInset
            + max(0, metrics.calloutHeadroom - topRowHeight)
        keyboardBottomConstraint.constant = -metrics.bottomInset
        keyboardStack.spacing = metrics.verticalSpacing
        horizontalStacks.forEach { $0.spacing = metrics.horizontalSpacing }

        for rowView in rowViews {
            let inset = rowView.geometry == .indented ? metrics.secondRowSideInset : 0
            rowView.leadingConstraint.constant = inset
            rowView.trailingConstraint.constant = -inset
        }

        modifierWidthConstraints.forEach { $0.constant = metrics.modifierKeyWidth }
        modifierLetterWidthConstraints.forEach { $0.constant = metrics.letterKeyWidth }
        modifierGapMinimumConstraints.forEach { $0.constant = metrics.horizontalSpacing }
        globeWidthConstraint?.constant = metrics.globeKeyWidth
        returnWidthConstraint?.constant = metrics.returnKeyWidth
        keyButtons.forEach { $0.apply(metrics: metrics) }
        topRow.apply(metrics: metrics)
        renderTopRow()
    }

    private func showKeyPreview(for button: KeyboardKeyButton) {
        let buttonFrame = button.convert(button.bounds, to: view)
        let size = KeyboardKeyPreviewView.size(
            forKeyWidth: buttonFrame.width,
            metrics: currentMetrics
        )
        let horizontalMargin: CGFloat = 2

        // Centre on the key, then clamp so an edge key's callout stays inside
        // the extension's own bounds. Drawing outside them gets clipped by the
        // host app, so the callout must never rely on overflow.
        let x = min(
            max(horizontalMargin, buttonFrame.midX - (size.width / 2)),
            max(horizontalMargin, view.bounds.width - size.width - horizontalMargin)
        )
        // Overlap the neck into the key so the callout and key read as one
        // continuous shape, the way the system's does. The reserved headroom
        // above the top row means this never needs clamping, so the shape keeps
        // its full height instead of being squashed against the top edge.
        let y = buttonFrame.minY - size.height + currentMetrics.calloutKeyOverlap

        keyPreview.configure(
            title: button.currentTitle ?? coordinator.title(for: button.key),
            metrics: currentMetrics,
            keyWidth: buttonFrame.width
        )
        keyPreview.frame = CGRect(origin: CGPoint(x: x, y: y), size: size)

        if keyPreview.superview == nil {
            view.addSubview(keyPreview)
        }
        view.bringSubviewToFront(keyPreview)

        // Re-show instantly when sliding between keys; only a fresh press
        // animates in.
        keyPreview.layer.removeAllAnimations()
        if previewedButton == nil {
            keyPreview.alpha = 0
            keyPreview.transform = CGAffineTransform(scaleX: 0.86, y: 0.86)
            UIView.animate(
                withDuration: 0.07,
                delay: 0,
                options: [.curveEaseOut, .beginFromCurrentState]
            ) {
                self.keyPreview.alpha = 1
                self.keyPreview.transform = .identity
            }
        } else {
            keyPreview.alpha = 1
            keyPreview.transform = .identity
        }

        previewedButton = button
    }

    /// Fades the callout out on release, matching the system's brief dissolve.
    ///
    /// `animated: false` is used for teardown paths — rotation and the keyboard
    /// disappearing — where the callout must vanish at once.
    private func hideKeyPreview(animated: Bool = true) {
        previewedButton = nil
        keyPreview.layer.removeAllAnimations()

        guard animated, keyPreview.superview != nil else {
            keyPreview.removeFromSuperview()
            keyPreview.alpha = 1
            keyPreview.transform = .identity
            return
        }

        UIView.animate(
            withDuration: 0.09,
            delay: 0,
            options: [.curveEaseIn, .beginFromCurrentState]
        ) {
            self.keyPreview.alpha = 0
        } completion: { _ in
            // A new press may have re-shown the callout mid-fade; only tear it
            // down if it is still unclaimed.
            guard self.previewedButton == nil else { return }
            self.keyPreview.removeFromSuperview()
            self.keyPreview.alpha = 1
            self.keyPreview.transform = .identity
        }
    }

    private func render() {
        for button in keyButtons {
            button.setDisplayTitle(coordinator.title(for: button.key))
            button.isSelected = button.key == .shift && coordinator.isShifted
            button.isCapsLocked = button.key == .shift && coordinator.isCapsLocked
            button.accessibilityLabel = accessibilityLabel(for: button.key)
            button.accessibilityTraits = .button
            if button.isSelected {
                button.accessibilityTraits.insert(.selected)
            }
        }

        renderTopRow()
    }

    private func accessibilityLabel(for key: KeyboardKey) -> String {
        switch key {
        case .letter:
            return "Letter \(coordinator.title(for: key))"
        case .character(let text):
            // VoiceOver reads most punctuation, but a bare glyph is ambiguous
            // spoken aloud, so each key gets a spoken name.
            return Self.spokenNames[text] ?? text
        case .switchToPage(let target):
            switch target {
            case .alphabetic:
                return "Letters"
            case .numeric:
                return "Numbers"
            case .symbol:
                return "Symbols"
            }
        case .shift:
            // Caps lock and a one-shot shift both read as "on" visually, so
            // they must be distinguishable to VoiceOver.
            if coordinator.isCapsLocked { return "Caps lock on" }
            return coordinator.isShifted ? "Shift on" : "Shift"
        case .backspace:
            return "Delete"
        case .space:
            switch coordinator.language {
            case .english:
                return "Space. English keyboard. Swipe left or right for Hebrew."
            case .hebrew:
                return "Space. Hebrew keyboard. Swipe left or right for English."
            }
        case .returnKey:
            return coordinator.title(for: key).capitalized
        case .nextKeyboard:
            return "Next keyboard"
        }
    }

    /// Spoken names for the non-letter keys.
    ///
    /// Digits and `.com` speak correctly on their own and are absent here; the
    /// label falls back to the key's own text for anything unlisted.
    private static let spokenNames: [String: String] = [
        "-": "Hyphen",
        "/": "Slash",
        ":": "Colon",
        ";": "Semicolon",
        "(": "Left parenthesis",
        ")": "Right parenthesis",
        "$": "Dollar sign",
        "&": "Ampersand",
        "@": "At sign",
        "\"": "Double quote",
        ".": "Period",
        ",": "Comma",
        "?": "Question mark",
        "!": "Exclamation mark",
        "'": "Apostrophe",
        "[": "Left bracket",
        "]": "Right bracket",
        "{": "Left brace",
        "}": "Right brace",
        "#": "Number sign",
        "%": "Percent",
        "^": "Caret",
        "*": "Asterisk",
        "+": "Plus",
        "=": "Equals",
        "_": "Underscore",
        "\\": "Backslash",
        "|": "Vertical bar",
        "~": "Tilde",
        "<": "Less than",
        ">": "Greater than",
        "€": "Euro sign",
        "£": "Pound sign",
        "¥": "Yen sign",
        "•": "Bullet"
    ]

    /// Maps the Writing App's keyboard type to a supported adaptation.
    ///
    /// Anything other than the two email and URL types — including types added
    /// to iOS later — falls back to the standard layout.
    private static func fieldAdaptation(for keyboardType: UIKeyboardType) -> KeyboardFieldAdaptation {
        switch keyboardType {
        case .emailAddress:
            return .emailAddress
        case .URL, .webSearch:
            return .url
        default:
            return .standard
        }
    }

    private static func returnKeyTitle(for returnKeyType: UIReturnKeyType) -> String {
        switch returnKeyType {
        case .default:
            return KeyboardSessionCoordinator.defaultReturnKeyTitle
        case .go:
            return "go"
        case .google:
            return "Google"
        case .join:
            return "join"
        case .next:
            return "next"
        case .route:
            return "route"
        case .search:
            return "search"
        case .send:
            return "send"
        case .yahoo:
            return "Yahoo"
        case .done:
            return "done"
        case .emergencyCall:
            return "call"
        case .continue:
            return "continue"
        @unknown default:
            return KeyboardSessionCoordinator.defaultReturnKeyTitle
        }
    }
}

@MainActor
private final class UITextDocumentProxyAdapter: KeyboardDocumentProxy {
    private let proxy: UITextDocumentProxy

    init(proxy: UITextDocumentProxy) {
        self.proxy = proxy
    }

    var documentContextBeforeInput: String? {
        proxy.documentContextBeforeInput
    }

    var documentContextAfterInput: String? {
        proxy.documentContextAfterInput
    }

    var selectedText: String? {
        proxy.selectedText
    }

    func insertText(_ text: String) {
        proxy.insertText(text)
    }

    func deleteBackward() {
        proxy.deleteBackward()
    }

    func adjustTextPosition(byCharacterOffset offset: Int) {
        proxy.adjustTextPosition(byCharacterOffset: offset)
    }
}

private extension KeyboardKey {
    var isLetter: Bool {
        if case .letter = self { return true }
        return false
    }

    var isCharacter: Bool {
        if case .character = self { return true }
        return false
    }

    var isPageSwitch: Bool {
        if case .switchToPage = self { return true }
        return false
    }

    /// True for keys that type a character, which are the keys drawn with a
    /// large glyph and given a press callout instead of a pressed fill.
    var isTypingKey: Bool {
        isLetter || isCharacter
    }

    var usesSymbol: Bool {
        switch self {
        case .shift, .backspace, .nextKeyboard:
            return true
        default:
            return false
        }
    }

    var usesLetterSurface: Bool {
        switch self {
        // Digits and symbols sit on the same light surface as letters: they are
        // characters being typed, not modifiers.
        case .letter, .character, .space:
            return true
        default:
            return false
        }
    }

    func symbolName(isSelected: Bool, isCapsLocked: Bool = false) -> String? {
        switch self {
        case .shift:
            if isCapsLocked { return "capslock.fill" }
            return isSelected ? "shift.fill" : "shift"
        case .backspace:
            return "delete.left"
        case .nextKeyboard:
            return "globe"
        default:
            return nil
        }
    }
}
