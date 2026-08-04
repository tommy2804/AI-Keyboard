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
        self.letterFontSize = isCompact ? 18 : 22
        self.actionFontSize = isCompact ? 14 : 16
        self.letterKeyWidth = letterKeyWidth
        self.secondRowSideInset = (letterKeyWidth + horizontalSpacing) / 2
        self.modifierKeyWidth = modifierKeyWidth
        self.globeKeyWidth = modifierKeyWidth
        self.returnKeyWidth = min(88, max(72, letterKeyWidth * 2.65))
    }
}

@MainActor
public protocol KeyboardDocumentProxy: AnyObject {
    func insertText(_ text: String)
    func deleteBackward()
}

public enum KeyboardKey: Equatable {
    case letter(Character)
    case shift
    case backspace
    case space
    case returnKey
    case nextKeyboard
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

@MainActor
public final class KeyboardSessionCoordinator {
    public static let defaultReturnKeyTitle = "return"

    private static let letterRows: [[KeyboardKey]] = [
        Array("qwertyuiop").map { .letter($0) },
        Array("asdfghjkl").map { .letter($0) },
        Array("zxcvbnm").map { .letter($0) }
    ]

    private let documentProxy: any KeyboardDocumentProxy
    private let onNextKeyboard: @MainActor () -> Void

    public let needsInputModeSwitchKey: Bool
    public private(set) var isShifted = false
    public private(set) var returnKeyTitle: String

    public init(
        documentProxy: any KeyboardDocumentProxy,
        onNextKeyboard: @escaping @MainActor () -> Void,
        needsInputModeSwitchKey: Bool = true,
        returnKeyTitle: String = "return"
    ) {
        self.documentProxy = documentProxy
        self.onNextKeyboard = onNextKeyboard
        self.needsInputModeSwitchKey = needsInputModeSwitchKey
        self.returnKeyTitle = returnKeyTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? Self.defaultReturnKeyTitle
            : returnKeyTitle
    }

    public var layout: KeyboardLayout {
        var rows = Array(Self.letterRows.prefix(2))
        rows.append([.shift] + Self.letterRows[2] + [.backspace])

        var bottomRow: [KeyboardKey] = []
        if needsInputModeSwitchKey {
            bottomRow.append(.nextKeyboard)
        }
        bottomRow.append(contentsOf: [.space, .returnKey])
        rows.append(bottomRow)

        return KeyboardLayout(
            rows: rows,
            geometries: [.fullWidth, .indented, .modifier, .action]
        )
    }

    public func title(for key: KeyboardKey) -> String {
        switch key {
        case .letter(let character):
            let lowercase = String(character).lowercased()
            return isShifted ? lowercase.uppercased() : lowercase
        case .shift:
            return "⇧"
        case .backspace:
            return "⌫"
        case .space:
            return "space"
        case .returnKey:
            return returnKeyTitle
        case .nextKeyboard:
            return "globe"
        }
    }

    public func updateReturnKeyTitle(_ title: String) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        returnKeyTitle = trimmedTitle.isEmpty ? Self.defaultReturnKeyTitle : title
    }

    public func press(_ key: KeyboardKey) {
        switch key {
        case .letter:
            documentProxy.insertText(title(for: key))
            if isShifted {
                isShifted = false
            }
        case .shift:
            isShifted.toggle()
        case .backspace:
            documentProxy.deleteBackward()
        case .space:
            documentProxy.insertText(" ")
        case .returnKey:
            documentProxy.insertText("\n")
        case .nextKeyboard:
            pressNextKeyboard()
        }
    }

    public func pressNextKeyboard() {
        guard needsInputModeSwitchKey else { return }
        onNextKeyboard()
    }
}
