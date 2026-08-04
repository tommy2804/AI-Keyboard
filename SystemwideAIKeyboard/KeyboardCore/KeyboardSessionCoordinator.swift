import Foundation

@MainActor
public protocol KeyboardDocumentProxy: AnyObject {
    func insertText(_ text: String)
    func deleteBackward()
}

@MainActor
public final class KeyboardSessionCoordinator {
    public static let minimalKeyCharacter = "a"

    private let documentProxy: any KeyboardDocumentProxy
    private let onNextKeyboard: () -> Void

    public init(
        documentProxy: any KeyboardDocumentProxy,
        onNextKeyboard: @escaping @MainActor () -> Void
    ) {
        self.documentProxy = documentProxy
        self.onNextKeyboard = onNextKeyboard
    }

    public func pressMinimalKey() {
        documentProxy.insertText(Self.minimalKeyCharacter)
    }

    public func pressNextKeyboard() {
        onNextKeyboard()
    }
}
