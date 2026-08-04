import UIKit
import KeyboardCore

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

final class KeyboardViewController: UIInputViewController {
    private var coordinator: KeyboardSessionCoordinator!

    override func viewDidLoad() {
        super.viewDidLoad()

        let proxy = UITextDocumentProxyAdapter(proxy: textDocumentProxy)
        coordinator = KeyboardSessionCoordinator(
            documentProxy: proxy,
            onNextKeyboard: { [weak self] in self?.advanceToNextInputMode() }
        )

        let key = makeButton(
            title: KeyboardSessionCoordinator.minimalKeyCharacter,
            accessibilityLabel: "Letter a",
            action: #selector(minimalKeyPressed)
        )
        let row = UIStackView(arrangedSubviews: [key])
        row.axis = .horizontal
        row.alignment = .fill
        row.distribution = .fillEqually
        row.spacing = 8

        if needsInputModeSwitchKey {
            let nextKeyboard = makeButton(
                title: "🌐",
                accessibilityLabel: "Next keyboard",
                action: #selector(nextKeyboardPressed)
            )
            row.addArrangedSubview(nextKeyboard)
        }

        row.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            row.topAnchor.constraint(equalTo: view.topAnchor, constant: 12),
            row.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -12),
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 56)
        ])
    }

    private func makeButton(title: String, accessibilityLabel: String, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 24)
        button.accessibilityLabel = accessibilityLabel
        button.addTarget(self, action: action, for: .touchUpInside)
        button.backgroundColor = .secondarySystemBackground
        button.layer.cornerRadius = 8
        return button
    }

    @objc private func minimalKeyPressed() {
        coordinator.pressMinimalKey()
    }

    @objc private func nextKeyboardPressed() {
        coordinator.pressNextKeyboard()
    }
}
