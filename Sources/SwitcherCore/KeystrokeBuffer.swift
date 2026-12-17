/// A single physical key press captured for the recent-input buffer.
public struct Keystroke: Hashable, Sendable {
    public let keyCode: PhysicalKeyCode
    public let modifiers: KeyboardModifiers
    public let timestamp: ContinuousClock.Instant

    public init(
        keyCode: PhysicalKeyCode,
        modifiers: KeyboardModifiers = [],
        timestamp: ContinuousClock.Instant = ContinuousClock().now
    ) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.timestamp = timestamp
    }

    public var isShifted: Bool { modifiers.contains(.shift) }
}

/// The reason a hard boundary was crossed. Every listed boundary clears the
/// buffer because just-typed text must not survive it.
public enum KeystrokeBoundary: Sendable {
    case applicationChanged
    case focusChanged
    case layoutChanged
    case mouseClick
    case carriageReturn
    case secureInput
}

/// Buffers recently typed physical keystrokes so they can be converted to another
/// layout. Text never survives an application, focus, click, Return, or
/// secure-input boundary, or a pause longer than `recentTypingGap`.
public struct KeystrokeBuffer: Sendable {
    /// A pause longer than this ends the phrase being typed. The next keystroke
    /// starts a new phrase, so a convert command cannot pull an earlier field's
    /// text into the one the user is typing now. Two seconds is inside the
    /// 1–3s window where a previous phrase has gone stale but a word typed with
    /// a short hesitation is still one phrase.
    public static let recentTypingGap: Duration = .seconds(2)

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

    /// Records a text-producing keystroke. Shortcut chords (`Cmd`, `Ctrl`, `Fn`)
    /// clear the buffer because they switch windows/tabs, paste, or move focus;
    /// Backspace removes the previous keystroke (mirroring the document), and
    /// navigation/editing keys clear the buffer because they move the caret out
    /// of the tracked run.
    public mutating func record(_ keystroke: Keystroke) {
        if !keystroke.modifiers.isDisjoint(with: Self.shortcutModifiers) {
            keystrokes.removeAll()
            return
        }

        // A pause means the buffered characters belong to an earlier phrase.
        // Drop them before applying backspace or appending, so a delete in the
        // new field cannot erase a character we are no longer tracking.
        if let last = keystrokes.last, keystroke.timestamp - last.timestamp > Self.recentTypingGap {
            keystrokes.removeAll()
        }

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

    /// The last word of the phrase still being typed.
    ///
    /// The phrase is the suffix after the most recent pause (`recentTypingGap`)
    /// and the word is the suffix of that phrase after the last space. A space
    /// typed right after the word is excluded from the word and returned as
    /// `trailingSeparatorCount` so the caller can restore it after replacing
    /// the word. Text before the pause is a previous phrase and is not returned,
    /// even when no space was typed between them.
    public var lastWord: (keystrokes: [Keystroke], trailingSeparatorCount: Int) {
        let burstStart = startOfRecentBurst()

        var end = keystrokes.count
        while end > burstStart,
              PhysicalKeyCode.wordSeparatorKeyCodes.contains(keystrokes[end - 1].keyCode) {
            end -= 1
        }
        let trailingSeparatorCount = keystrokes.count - end

        var start = end
        while start > burstStart,
              !PhysicalKeyCode.wordSeparatorKeyCodes.contains(keystrokes[start - 1].keyCode) {
            start -= 1
        }
        return (Array(keystrokes[start..<end]), trailingSeparatorCount)
    }

    /// Index of the first keystroke that still belongs to the phrase ending at
    /// the caret. Walking backward, a gap longer than `recentTypingGap` is an
    /// earlier phrase.
    private func startOfRecentBurst() -> Int {
        var index = keystrokes.count
        while index > 0 {
            if index < keystrokes.count {
                let gap = keystrokes[index].timestamp - keystrokes[index - 1].timestamp
                if gap > Self.recentTypingGap {
                    break
                }
            }
            index -= 1
        }
        return index
    }
}
