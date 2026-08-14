public enum KeyEventKind: Equatable, Sendable {
    case keyDown
    case keyUp
    case flagsChanged
}

/// A minimal, copy-only description of a keyboard event, produced by the event
/// tap and consumed by the hotkey recognizer and the recent-input buffer. It
/// carries no system objects so it can cross the tap boundary without retaining
/// anything.
public struct KeyEvent: Equatable, Sendable {
    public let kind: KeyEventKind
    public let keyCode: PhysicalKeyCode
    public let modifiers: KeyboardModifiers
    public let isRepeat: Bool
    /// Events the app injected itself (for example text replacement). Marked so
    /// the recognizer can ignore them and avoid recursive triggering.
    public let isSynthetic: Bool
    public let timestamp: ContinuousClock.Instant

    public init(
        kind: KeyEventKind,
        keyCode: PhysicalKeyCode,
        modifiers: KeyboardModifiers = [],
        isRepeat: Bool = false,
        isSynthetic: Bool = false,
        timestamp: ContinuousClock.Instant
    ) {
        self.kind = kind
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.isRepeat = isRepeat
        self.isSynthetic = isSynthetic
        self.timestamp = timestamp
    }
}
