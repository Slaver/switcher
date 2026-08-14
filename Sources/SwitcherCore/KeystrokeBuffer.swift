/// A single physical key press captured for the recent-input buffer.
public struct Keystroke: Hashable, Sendable {
    public let keyCode: PhysicalKeyCode
    public let modifiers: KeyboardModifiers

    public init(keyCode: PhysicalKeyCode, modifiers: KeyboardModifiers = []) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    public var isShifted: Bool { modifiers.contains(.shift) }
}

/// The reason a hard boundary was crossed. Every listed boundary clears the
/// buffer because just-typed text must not survive it.
public enum KeystrokeBoundary: Sendable {
    case applicationChanged
    case focusChanged
    case mouseClick
    case carriageReturn
    case secureInput
}

/// Buffers recently typed physical keystrokes so they can be converted to another
/// layout. Text never survives an application, focus, click, Return, or
/// secure-input boundary.
public struct KeystrokeBuffer: Sendable {
    public private(set) var keystrokes: [Keystroke]

    public init(keystrokes: [Keystroke] = []) {
        self.keystrokes = keystrokes
    }

    public var isEmpty: Bool { keystrokes.isEmpty }
    public var count: Int { keystrokes.count }

    /// Chords with command, control, or function are shortcuts/system keys and are
    /// ignored rather than buffered. Shift and option are kept because they affect
    /// case and alternate characters.
    private static let shortcutModifiers: KeyboardModifiers = [.command, .control, .function]

    /// Records a text-producing keystroke. Backspace removes the previous
    /// keystroke (as it removes the previous character in the document), and
    /// navigation/editing keys clear the buffer because they move the caret out
    /// of the tracked run.
    public mutating func record(_ keystroke: Keystroke) {
        guard keystroke.modifiers.isDisjoint(with: Self.shortcutModifiers) else { return }

        if PhysicalKeyCode.backspaceKeyCodes.contains(keystroke.keyCode) {
            if !keystrokes.isEmpty {
                keystrokes.removeLast()
            }
            return
        }
        if PhysicalKeyCode.navigationKeyCodes.contains(keystroke.keyCode) {
            keystrokes.removeAll()
            return
        }
        keystrokes.append(keystroke)
    }

    /// Clears the buffered text when a hard boundary is crossed.
    public mutating func reset(after boundary: KeystrokeBoundary) {
        keystrokes.removeAll()
    }
}
