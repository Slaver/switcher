/// A hardware key code, independent of the Carbon `CGKeyCode` type so the domain
/// layer stays free of system-framework imports. Phase 2 converts from the
/// system's key code representation at the adapter boundary.
public struct PhysicalKeyCode: RawRepresentable, Codable, Hashable, Sendable {
    public let rawValue: UInt16

    public init(rawValue: UInt16) {
        self.rawValue = rawValue
    }
}

extension PhysicalKeyCode {
    /// The macOS virtual key codes of the modifier keys. Modifier presses are
    /// tracked through flags-changed events, so key-down/key-up events for these
    /// codes are ignored by the hotkey recognizer.
    public static let modifierKeyCodes: Set<PhysicalKeyCode> = [
        PhysicalKeyCode(rawValue: 54), // right command
        PhysicalKeyCode(rawValue: 55), // command
        PhysicalKeyCode(rawValue: 56), // left shift
        PhysicalKeyCode(rawValue: 58), // left option
        PhysicalKeyCode(rawValue: 59), // left control
        PhysicalKeyCode(rawValue: 60), // right shift
        PhysicalKeyCode(rawValue: 61), // right option
        PhysicalKeyCode(rawValue: 62), // right control
        PhysicalKeyCode(rawValue: 63), // fn
    ]

    /// Virtual key codes that end a line of text entry.
    public static let returnKeyCodes: Set<PhysicalKeyCode> = [
        PhysicalKeyCode(rawValue: 36), // return
        PhysicalKeyCode(rawValue: 76), // keypad enter
    ]

    /// The delete/backspace key. Pressing it removes one buffered keystroke
    /// (mirroring what it does to the document) instead of being buffered as text.
    public static let backspaceKeyCodes: Set<PhysicalKeyCode> = [
        PhysicalKeyCode(rawValue: 51), // delete (backspace)
    ]

    /// Virtual key codes that separate words in typed text. The convert-just-typed
    /// command targets only the last word, so these split the buffered run.
    public static let wordSeparatorKeyCodes: Set<PhysicalKeyCode> = [
        PhysicalKeyCode(rawValue: 49), // space
    ]

    /// Editing/navigation keys that move the caret or otherwise stop being a
    /// contiguous run of typed text. The buffer is cleared on these because the
    /// tracked character count can no longer be trusted.
    public static let navigationKeyCodes: Set<PhysicalKeyCode> = [
        PhysicalKeyCode(rawValue: 48),  // tab
        PhysicalKeyCode(rawValue: 53),  // escape
        PhysicalKeyCode(rawValue: 115), // home
        PhysicalKeyCode(rawValue: 116), // page up
        PhysicalKeyCode(rawValue: 117), // forward delete
        PhysicalKeyCode(rawValue: 119), // end
        PhysicalKeyCode(rawValue: 121), // page down
        PhysicalKeyCode(rawValue: 123), // left arrow
        PhysicalKeyCode(rawValue: 124), // right arrow
        PhysicalKeyCode(rawValue: 125), // down arrow
        PhysicalKeyCode(rawValue: 126), // up arrow
    ]
}
