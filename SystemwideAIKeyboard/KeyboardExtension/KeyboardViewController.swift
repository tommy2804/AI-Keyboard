import UIKit
import KeyboardCore

@MainActor
private final class KeyboardKeyButton: UIButton {
    let key: KeyboardKey
    var onInputModeSwitchTap: (() -> Void)?

    private var inputModeTouchStartedAt: TimeInterval?
    private var inputModeTouchMoved = false

    init(key: KeyboardKey) {
        self.key = key
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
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
        let touchDuration = inputModeTouchStartedAt.map { (event?.timestamp ?? $0) - $0 } ?? .greatestFiniteMagnitude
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

    private func resetInputModeTouchState() {
        inputModeTouchStartedAt = nil
        inputModeTouchMoved = false
    }
}

@MainActor
final class KeyboardViewController: UIInputViewController {
    private var coordinator: KeyboardSessionCoordinator!
    private var keyButtons: [KeyboardKeyButton] = []

    override func viewDidLoad() {
        super.viewDidLoad()

        let proxy = UITextDocumentProxyAdapter(proxy: textDocumentProxy)
        coordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: { [weak self] in self?.advanceToNextInputMode() },
            needsInputModeSwitchKey: needsInputModeSwitchKey,
            returnKeyTitle: Self.returnKeyTitle(for: textDocumentProxy.returnKeyType ?? .default)
        )

        view.backgroundColor = .systemBackground

        let keyboard = UIStackView()
        keyboard.axis = .vertical
        keyboard.alignment = .fill
        keyboard.distribution = .fillEqually
        keyboard.spacing = 6
        keyboard.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(keyboard)

        NSLayoutConstraint.activate([
            keyboard.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 6),
            keyboard.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -6),
            keyboard.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            keyboard.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -8),
            view.heightAnchor.constraint(greaterThanOrEqualToConstant: 230)
        ])

        for (keys, geometry) in zip(coordinator.layout.rows, coordinator.layout.geometries) {
            keyboard.addArrangedSubview(makeRow(keys: keys, geometry: geometry))
        }

        render()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        coordinator.updateReturnKeyTitle(Self.returnKeyTitle(for: textDocumentProxy.returnKeyType ?? .default))
        render()
    }

    private func makeRow(keys: [KeyboardKey], geometry: KeyboardRowGeometry) -> UIView {
        let container = UIView()
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .fill
        row.spacing = 6
        row.distribution = geometry == .action || geometry == .modifier ? .fill : .fillEqually
        row.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(row)

        let widthMultiplier: CGFloat = geometry == .indented ? 0.9 : 1.0

        NSLayoutConstraint.activate([
            row.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            row.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            row.widthAnchor.constraint(equalTo: container.widthAnchor, multiplier: widthMultiplier),
            row.heightAnchor.constraint(equalTo: container.heightAnchor)
        ])

        if geometry == .modifier,
           let firstKey = keys.first,
           let lastKey = keys.last {
            let leadingButton = makeButton(for: firstKey)
            let trailingButton = makeButton(for: lastKey)
            let letters = UIStackView()
            letters.axis = .horizontal
            letters.alignment = .fill
            letters.distribution = .fillEqually
            letters.spacing = row.spacing
            let letterButtons = keys.dropFirst().dropLast().map { makeButton(for: $0) }
            letterButtons.forEach { letters.addArrangedSubview($0) }

            row.addArrangedSubview(leadingButton)
            row.addArrangedSubview(letters)
            row.addArrangedSubview(trailingButton)
            keyButtons.append(leadingButton)
            keyButtons.append(contentsOf: letterButtons)
            keyButtons.append(trailingButton)

            leadingButton.widthAnchor.constraint(equalTo: row.widthAnchor, multiplier: 0.14).isActive = true
            trailingButton.widthAnchor.constraint(equalTo: row.widthAnchor, multiplier: 0.14).isActive = true
        } else {
            for key in keys {
                let button = makeButton(for: key)
                row.addArrangedSubview(button)
                keyButtons.append(button)
            }
        }

        if geometry == .action,
           let returnButton = row.arrangedSubviews.compactMap({ $0 as? KeyboardKeyButton }).last(where: { $0.key == .returnKey }) {
            returnButton.widthAnchor.constraint(equalTo: container.heightAnchor, multiplier: 1.9).isActive = true
        }

        if geometry == .action,
           let nextKeyboardButton = row.arrangedSubviews.compactMap({ $0 as? KeyboardKeyButton }).last(where: { $0.key == .nextKeyboard }) {
            nextKeyboardButton.widthAnchor.constraint(equalTo: container.heightAnchor, multiplier: 1.1).isActive = true
        }

        return container
    }

    private func makeButton(for key: KeyboardKey) -> KeyboardKeyButton {
        let button = KeyboardKeyButton(key: key)
        var configuration = UIButton.Configuration.gray()
        configuration.cornerStyle = .medium
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4)
        configuration.title = coordinator.title(for: key)
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var transformed = attributes
            transformed.font = .systemFont(ofSize: key.isLetter ? 22 : 17, weight: .regular)
            return transformed
        }

        switch key {
        case .shift:
            configuration.image = UIImage(systemName: "shift")
            configuration.title = nil
        case .backspace:
            configuration.image = UIImage(systemName: "delete.left")
            configuration.title = nil
        case .nextKeyboard:
            configuration.image = UIImage(systemName: "globe")
            configuration.title = nil
        default:
            break
        }

        button.configuration = configuration
        button.configurationUpdateHandler = { button in
            var updated = button.configuration
            updated?.baseBackgroundColor = button.isSelected ? .tintColor : .secondarySystemBackground
            updated?.baseForegroundColor = button.isSelected ? .white : .label
            button.configuration = updated
        }
        button.accessibilityTraits = .button
        button.accessibilityLabel = accessibilityLabel(for: key)

        if key == .nextKeyboard {
            // Apple handles the long-press/swipe input-mode list through this
            // public action. KeyboardKeyButton routes the terminal short tap
            // through the coordinator so there is one owner for switching.
            button.onInputModeSwitchTap = { [weak self] in
                self?.coordinator.press(.nextKeyboard)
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

    private func render() {
        for button in keyButtons {
            var configuration = button.configuration
            if button.key == .shift {
                configuration?.title = nil
            } else if button.key == .backspace || button.key == .nextKeyboard {
                configuration?.title = nil
            } else {
                configuration?.title = coordinator.title(for: button.key)
            }
            button.configuration = configuration

            button.isSelected = button.key == .shift && coordinator.isShifted
            button.accessibilityLabel = accessibilityLabel(for: button.key)
            button.accessibilityTraits = .button
            if button.isSelected {
                button.accessibilityTraits.insert(.selected)
            }
        }
    }

    @objc private func keyPressed(_ sender: KeyboardKeyButton) {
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
}
