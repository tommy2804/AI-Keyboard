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
    /// English only, matching the keyboard this version ships.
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
private final class KeyboardTopRowView: UIView {
    /// A Spelling Suggestion was tapped.
    var onSpellingCandidate: ((String) -> Void)?
    /// Improve was tapped while unavailable, which explains rather than acts.
    var onUnavailableImprove: (() -> Void)?

    private let candidateStack = UIStackView()
    private let improveButton = UIButton(type: .system)
    private let separator = UIView()
    private var fontSize: CGFloat = 16

    override init(frame: CGRect) {
        super.init(frame: frame)

        candidateStack.axis = .horizontal
        candidateStack.alignment = .fill
        candidateStack.distribution = .fillEqually
        candidateStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(candidateStack)

        improveButton.translatesAutoresizingMaskIntoConstraints = false
        improveButton.addTarget(self, action: #selector(improveTapped), for: .touchUpInside)
        addSubview(improveButton)

        separator.backgroundColor = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false
        addSubview(separator)

        NSLayoutConstraint.activate([
            candidateStack.leadingAnchor.constraint(equalTo: leadingAnchor),
            candidateStack.topAnchor.constraint(equalTo: topAnchor),
            candidateStack.bottomAnchor.constraint(equalTo: bottomAnchor),
            candidateStack.trailingAnchor.constraint(equalTo: separator.leadingAnchor),

            separator.widthAnchor.constraint(equalToConstant: 1),
            separator.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            separator.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            separator.trailingAnchor.constraint(equalTo: improveButton.leadingAnchor, constant: -4),

            improveButton.trailingAnchor.constraint(equalTo: trailingAnchor),
            improveButton.topAnchor.constraint(equalTo: topAnchor),
            improveButton.bottomAnchor.constraint(equalTo: bottomAnchor),
            improveButton.widthAnchor.constraint(equalToConstant: 88)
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
    func update(
        spelling: KeyboardSpellingState?,
        improveUnavailability: KeyboardImproveUnavailability?
    ) {
        for view in candidateStack.arrangedSubviews {
            candidateStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        // No useful candidate means no controls at all: an empty row is honest,
        // where a disabled-looking one would suggest something is missing.
        for candidate in spelling?.candidates ?? [] {
            candidateStack.addArrangedSubview(makeCandidateButton(candidate))
        }

        let isImproveAvailable = improveUnavailability == nil
        improveButton.setTitle("Improve", for: .normal)
        improveButton.titleLabel?.font = .systemFont(ofSize: fontSize, weight: .semibold)
        improveButton.setTitleColor(
            isImproveAvailable ? NativeKeyboardPalette.action : .tertiaryLabel,
            for: .normal
        )
        improveButton.accessibilityLabel = isImproveAvailable
            ? "Improve"
            // Availability must not be conveyed by color alone, so the reason
            // is spoken as part of the label.
            : "Improve, unavailable. \(improveUnavailability?.explanation ?? "")"
        improveButton.accessibilityTraits = isImproveAvailable
            ? .button
            : [.button, .notEnabled]
    }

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
        return button
    }

    @objc private func improveTapped() {
        // Improve does nothing else in this version: the request workflow is
        // not built yet, so an available tap has no action to take.
        onUnavailableImprove?()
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

    private var metrics = KeyboardVisualMetrics(
        availableWidth: 375,
        verticalProfile: .regular
    )
    private var inputModeTouchStartedAt: TimeInterval?
    private var inputModeTouchMoved = false
    private var usesActionReturnStyle = false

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
        setTitle(key.usesSymbol ? nil : title, for: .normal)

        usesActionReturnStyle = key == .returnKey
            && title.caseInsensitiveCompare(KeyboardSessionCoordinator.defaultReturnKeyTitle) != .orderedSame
        updateAppearance()
    }

    private func updateFont() {
        titleLabel?.font = .systemFont(
            ofSize: key.isTypingKey ? metrics.letterFontSize : metrics.actionFontSize,
            weight: .regular
        )
    }

    private func updateSymbol() {
        guard let symbolName = key.symbolName(isSelected: isSelected, isCapsLocked: isCapsLocked) else {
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
        layer.shadowOpacity = isHighlighted ? 0 : 0.35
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
    /// Matches the system's own suggestion strip closely enough to feel
    /// familiar without eating a key row's worth of space.
    private static let topRowHeight: CGFloat = 44

    private var coordinator: KeyboardSessionCoordinator!
    private let topRow = KeyboardTopRowView(frame: .zero)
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

    override func loadView() {
        view = KeyboardInputView(frame: .zero, inputViewStyle: .keyboard)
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
            // Runtime Full Access, not stored onboarding state.
            hasFullAccess: hasFullAccess
        )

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
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // Belt and braces: the repeat timer is the one resource that could
        // outlive the view, and iOS may skip `viewWillDisappear` when the
        // extension is torn down abruptly.
        coordinator?.endDeleteRepeat()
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
        NSLayoutConstraint.activate([
            topRow.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            topRow.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
            topRow.topAnchor.constraint(equalTo: safeArea.topAnchor),
            topRow.heightAnchor.constraint(equalToConstant: Self.topRowHeight)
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
        topRow.onUnavailableImprove = { [weak self] in
            self?.renderTopRow()
        }

        renderTopRow()
    }

    private func renderTopRow() {
        topRow.update(
            spelling: coordinator.spelling,
            improveUnavailability: coordinator.improveUnavailability
        )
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
        row.distribution = geometry == .action || geometry == .modifier ? .fill : .fillEqually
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

        guard activeTouch == nil, let touch = touches.first else { return }
        guard let button = button(under: touch) else { return }

        activeTouch = touch
        setActiveButton(button)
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

        guard let button = button(under: activeTouch) else { return }
        setActiveButton(button)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)

        guard let activeTouch, touches.contains(activeTouch) else { return }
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
    private func endActiveTouch(commit: Bool, timestamp: TimeInterval = 0) {
        let button = activeButton
        let wasDeleting = coordinator.isDeleteRepeating

        coordinator.endDeleteRepeat()
        activeButton?.isHighlighted = false
        activeButton = nil
        activeTouch = nil
        hideKeyPreview()

        // A held backspace already deleted on touch-down and while repeating.
        guard commit, !wasDeleting, let button else { return }

        UIDevice.current.playInputClick()
        feedback.keyPressed()
        coordinator.press(button.key, timestamp: timestamp)

        // A page switch replaces the key set, so the rows are rebuilt rather
        // than just re-titled. Rebuilding also discards `button`.
        if button.key.isPageSwitch {
            rebuildRows()
            return
        }

        render()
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

        keyboardLeadingConstraint.constant = metrics.horizontalInset
        keyboardTrailingConstraint.constant = -metrics.horizontalInset
        // The keys hang below the top row, whose height the top row's callout
        // now draws over. Only the reserved band the row does not cover still
        // has to be inset, so the callout is never clipped by the extension's
        // own bounds.
        keyboardTopConstraint.constant = metrics.topInset
            + max(0, metrics.calloutHeadroom - Self.topRowHeight)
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
            return "Space"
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

    func insertText(_ text: String) {
        proxy.insertText(text)
    }

    func deleteBackward() {
        proxy.deleteBackward()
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
