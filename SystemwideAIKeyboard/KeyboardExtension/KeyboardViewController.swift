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

@MainActor
private enum NativeKeyboardPalette {
    static let letterKey = UIColor.tertiarySystemBackground
    static let modifierKey = UIColor.secondarySystemFill
    static let pressedKey = UIColor.systemGray3
    static let foreground = UIColor.label
    static let action = UIColor.systemBlue
    static let pressedAction = UIColor.systemBlue.withAlphaComponent(0.72)
}

@MainActor
private final class KeyboardKeyPreviewView: UIView {
    private let label = UILabel()
    private var neckWidth: CGFloat = 32

    override init(frame: CGRect) {
        super.init(frame: frame)

        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOffset = CGSize(width: 0, height: 1)
        layer.shadowRadius = 1
        layer.shadowOpacity = 0.32

        label.textAlignment = .center
        label.textColor = NativeKeyboardPalette.foreground
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height - 14)
        layer.shadowPath = calloutPath(in: bounds).cgPath
    }

    override func draw(_ rect: CGRect) {
        NativeKeyboardPalette.letterKey.setFill()
        calloutPath(in: bounds).fill()
    }

    func configure(title: String, metrics: KeyboardVisualMetrics, keyWidth: CGFloat) {
        neckWidth = keyWidth
        label.text = title
        label.font = .systemFont(ofSize: metrics.letterFontSize + 8, weight: .regular)
        setNeedsDisplay()
        setNeedsLayout()
    }

    private func calloutPath(in rect: CGRect) -> UIBezierPath {
        let bubbleBottom = rect.maxY - 14
        let radius: CGFloat = 7
        let neckLeft = rect.midX - (neckWidth / 2)
        let neckRight = rect.midX + (neckWidth / 2)
        let path = UIBezierPath()

        path.move(to: CGPoint(x: rect.minX + radius, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + radius),
            controlPoint: CGPoint(x: rect.maxX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: bubbleBottom - radius))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - radius, y: bubbleBottom),
            controlPoint: CGPoint(x: rect.maxX, y: bubbleBottom)
        )
        path.addLine(to: CGPoint(x: neckRight, y: bubbleBottom))
        path.addLine(to: CGPoint(x: neckRight, y: rect.maxY - radius))
        path.addQuadCurve(
            to: CGPoint(x: neckRight - radius, y: rect.maxY),
            controlPoint: CGPoint(x: neckRight, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: neckLeft + radius, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: neckLeft, y: rect.maxY - radius),
            controlPoint: CGPoint(x: neckLeft, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: neckLeft, y: bubbleBottom))
        path.addLine(to: CGPoint(x: rect.minX + radius, y: bubbleBottom))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: bubbleBottom - radius),
            controlPoint: CGPoint(x: rect.minX, y: bubbleBottom)
        )
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + radius, y: rect.minY),
            controlPoint: CGPoint(x: rect.minX, y: rect.minY)
        )
        path.close()
        return path
    }
}

@MainActor
private final class KeyboardKeyButton: UIButton {
    let key: KeyboardKey
    var onInputModeSwitchTap: (() -> Void)?
    var onPreviewVisibilityChange: ((KeyboardKeyButton, Bool) -> Void)?

    private var metrics = KeyboardVisualMetrics(
        availableWidth: 375,
        verticalProfile: .regular
    )
    private var inputModeTouchStartedAt: TimeInterval?
    private var inputModeTouchMoved = false
    private var usesActionReturnStyle = false

    override var isHighlighted: Bool {
        didSet {
            updateAppearance()
            if key.isLetter {
                onPreviewVisibilityChange?(self, isHighlighted)
            }
        }
    }

    override var isSelected: Bool {
        didSet {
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
        titleLabel?.font = .systemFont(
            ofSize: key.isLetter ? metrics.letterFontSize : metrics.actionFontSize,
            weight: .regular
        )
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

    private func updateSymbol() {
        guard let symbolName = key.symbolName(isSelected: isSelected) else {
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
            baseBackground = isHighlighted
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

    private var coordinator: KeyboardSessionCoordinator!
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

    override func loadView() {
        view = KeyboardInputView(frame: .zero, inputViewStyle: .keyboard)
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        let proxy = UITextDocumentProxyAdapter(proxy: textDocumentProxy)
        coordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: { [weak self] in self?.advanceToNextInputMode() },
            needsInputModeSwitchKey: needsInputModeSwitchKey,
            returnKeyTitle: Self.returnKeyTitle(for: textDocumentProxy.returnKeyType ?? .default)
        )

        configureKeyboardStack()
        render()
        applyCurrentMetrics(force: true)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        applyCurrentMetrics()
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        applyCurrentMetrics(force: true)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        hideKeyPreview()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        coordinator.updateReturnKeyTitle(Self.returnKeyTitle(for: textDocumentProxy.returnKeyType ?? .default))
        render()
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
        keyboardTopConstraint = keyboardStack.topAnchor.constraint(equalTo: safeArea.topAnchor)
        keyboardBottomConstraint = keyboardStack.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor)

        NSLayoutConstraint.activate([
            keyboardLeadingConstraint,
            keyboardTrailingConstraint,
            keyboardTopConstraint,
            keyboardBottomConstraint
        ])

        for (keys, geometry) in zip(coordinator.layout.rows, coordinator.layout.geometries) {
            keyboardStack.addArrangedSubview(makeRow(keys: keys, geometry: geometry))
        }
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

        return container
    }

    private func makeButton(for key: KeyboardKey) -> KeyboardKeyButton {
        let button = KeyboardKeyButton(key: key)
        button.accessibilityLabel = accessibilityLabel(for: key)

        if key.isLetter {
            button.onPreviewVisibilityChange = { [weak self] button, isVisible in
                guard let self else { return }
                if isVisible {
                    self.showKeyPreview(for: button)
                } else if self.previewedButton === button {
                    self.hideKeyPreview()
                }
            }
        }

        if key == .nextKeyboard {
            button.onInputModeSwitchTap = { [weak self] in
                guard let self else { return }
                UIDevice.current.playInputClick()
                self.coordinator.press(.nextKeyboard)
            }
            button.addTarget(
                self,
                action: #selector(handleInputModeList(from:with:)),
                for: .allTouchEvents
            )
        } else {
            button.addTarget(self, action: #selector(keyPressed(_:)), for: .touchUpInside)
        }

        return button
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
        hideKeyPreview()

        keyboardLeadingConstraint.constant = metrics.horizontalInset
        keyboardTrailingConstraint.constant = -metrics.horizontalInset
        keyboardTopConstraint.constant = metrics.topInset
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
    }

    private func showKeyPreview(for button: KeyboardKeyButton) {
        previewedButton = button
        let buttonFrame = button.convert(button.bounds, to: view)
        let previewWidth = max(54, buttonFrame.width + 20)
        let previewHeight: CGFloat = 66
        let horizontalMargin: CGFloat = 2
        let idealX = buttonFrame.midX - (previewWidth / 2)
        let x = min(
            max(horizontalMargin, idealX),
            view.bounds.width - previewWidth - horizontalMargin
        )
        let idealY = buttonFrame.minY - previewHeight + 14
        let y = max(1, idealY)

        keyPreview.frame = CGRect(x: x, y: y, width: previewWidth, height: previewHeight)
        keyPreview.configure(
            title: button.currentTitle ?? coordinator.title(for: button.key),
            metrics: currentMetrics,
            keyWidth: buttonFrame.width
        )
        if keyPreview.superview == nil {
            view.addSubview(keyPreview)
        }
        view.bringSubviewToFront(keyPreview)
    }

    private func hideKeyPreview() {
        previewedButton = nil
        keyPreview.removeFromSuperview()
    }

    private func render() {
        for button in keyButtons {
            button.setDisplayTitle(coordinator.title(for: button.key))
            button.isSelected = button.key == .shift && coordinator.isShifted
            button.accessibilityLabel = accessibilityLabel(for: button.key)
            button.accessibilityTraits = .button
            if button.isSelected {
                button.accessibilityTraits.insert(.selected)
            }
        }
    }

    @objc private func keyPressed(_ sender: KeyboardKeyButton) {
        UIDevice.current.playInputClick()
        coordinator.press(sender.key)
        render()
    }

    private func accessibilityLabel(for key: KeyboardKey) -> String {
        switch key {
        case .letter:
            return "Letter \(coordinator.title(for: key))"
        case .shift:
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
        case .letter, .space:
            return true
        default:
            return false
        }
    }

    func symbolName(isSelected: Bool) -> String? {
        switch self {
        case .shift:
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
