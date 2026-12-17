/// The user-facing action a recognized hotkey maps onto.
public enum HotkeyCommand: Equatable, Sendable {
    case cycleLayout
    case convertText
    case changeSelectionCase
}

/// A pure state machine that turns a stream of `KeyEvent`s into recognized
/// hotkey commands.
///
/// - `modifierChord` fires once when the exact modifier combination becomes
///   active (edge-triggered on a modifier press, never on release).
/// - `modifierSequence` fires after `count` quick press-and-release taps of the
///   same modifier, each held no longer than `maximumTapDuration` and separated
///   by a gap no longer than `min(configuredMaximumInterval, maximumTapGap)`.
///   Holding the modifier, pausing too long between taps, pressing another key
///   or modifier, or cancelling (e.g. on a mouse click) aborts the sequence.
/// - Synthetic events are ignored so the app's own injected events never
///   retrigger a hotkey.
public struct HotkeyRecognizer: Sendable {
    /// Maximum time a single modifier press may be held and still count as a
    /// tap rather than a hold (e.g. holding Ctrl before a shortcut or click).
    public static let defaultMaximumTapDuration: Duration = .milliseconds(220)

    /// Maximum gap between releasing one tap and pressing the next. Caps wider
    /// intervals from older saved settings so unrelated presses never fire.
    public static let defaultMaximumTapGap: Duration = .milliseconds(250)

    private struct SequenceState: Sendable {
        let key: ModifierKey
        let count: Int
        let maximumGap: Duration
        var completedTaps: Int
        var pressInstant: ContinuousClock.Instant?
        var lastReleaseInstant: ContinuousClock.Instant?
    }

    private let settings: HotkeySettings
    private let maximumTapDuration: Duration
    private let maximumTapGap: Duration
    private var activeModifiers: KeyboardModifiers = []
    private var sequence: SequenceState?

    public init(
        settings: HotkeySettings = HotkeySettings(),
        maximumTapDuration: Duration = defaultMaximumTapDuration,
        maximumTapGap: Duration = defaultMaximumTapGap
    ) {
        self.settings = settings
        self.maximumTapDuration = maximumTapDuration
        self.maximumTapGap = maximumTapGap
    }

    /// Cancels any in-progress modifier tap sequence (for example after a mouse
    /// click such as Ctrl+Click or an application switch).
    public mutating func cancelPendingSequence() {
        sequence = nil
    }

    public mutating func process(_ event: KeyEvent) -> HotkeyCommand? {
        guard !event.isSynthetic else { return nil }

        switch event.kind {
        case .flagsChanged:
            return handleFlagsChanged(event)
        case .keyDown:
            cancelPendingSequenceIfNeeded(for: event)
            return nil
        case .keyUp:
            return nil
        }
    }

    // MARK: - Flags handling

    private mutating func handleFlagsChanged(_ event: KeyEvent) -> HotkeyCommand? {
        let previous = activeModifiers
        activeModifiers = event.modifiers
        let added = activeModifiers.subtracting(previous)
        let removed = previous.subtracting(activeModifiers)
        let changed = added.union(removed)

        if let command = advanceSequence(
            added: added,
            removed: removed,
            changed: changed,
            timestamp: event.timestamp
        ) {
            return command
        }

        // A chord fires only on a press (not a release) that completes the exact
        // combination, so releasing a modifier never retriggers it.
        guard !added.isEmpty else { return nil }
        for (modifiers, command) in chordHotkeys where activeModifiers == modifiers {
            return command
        }
        return nil
    }

    private mutating func advanceSequence(
        added: KeyboardModifiers,
        removed: KeyboardModifiers,
        changed: KeyboardModifiers,
        timestamp: ContinuousClock.Instant
    ) -> HotkeyCommand? {
        if var current = sequence {
            let target = KeyboardModifiers(current.key)

            if !changed.subtracting(target).isEmpty {
                // Another modifier was pressed or released: abort the current
                // sequence, but allow a clean standalone press of a different
                // sequence modifier to start its own sequence below.
                sequence = nil
            } else if removed.contains(target) {
                guard let pressedAt = current.pressInstant,
                      timestamp - pressedAt <= maximumTapDuration else {
                    sequence = nil
                    return nil
                }
                current.pressInstant = nil
                current.completedTaps += 1
                current.lastReleaseInstant = timestamp
                if current.completedTaps >= current.count {
                    sequence = nil
                    return command(forSequence: current.key)
                }
                sequence = current
                return nil
            } else if added.contains(target) {
                guard activeModifiers == target else {
                    sequence = nil
                    return nil
                }
                if let releasedAt = current.lastReleaseInstant,
                   timestamp - releasedAt <= current.maximumGap {
                    current.pressInstant = timestamp
                    current.lastReleaseInstant = nil
                    sequence = current
                } else {
                    // Gap expired: treat this press as the first tap of a fresh sequence.
                    sequence = SequenceState(
                        key: current.key,
                        count: current.count,
                        maximumGap: current.maximumGap,
                        completedTaps: 0,
                        pressInstant: timestamp,
                        lastReleaseInstant: nil
                    )
                }
                return nil
            } else {
                return nil
            }
        }

        if !added.isEmpty,
           let config = sequenceHotkeys.first(where: { activeModifiers == KeyboardModifiers($0.key) }) {
            sequence = SequenceState(
                key: config.key,
                count: config.count,
                maximumGap: min(config.maximumInterval, maximumTapGap),
                completedTaps: 0,
                pressInstant: timestamp,
                lastReleaseInstant: nil
            )
        }
        return nil
    }

    private mutating func cancelPendingSequenceIfNeeded(for event: KeyEvent) {
        guard sequence != nil else { return }
        guard !PhysicalKeyCode.modifierKeyCodes.contains(event.keyCode) else { return }
        sequence = nil
    }

    private func command(forSequence key: ModifierKey) -> HotkeyCommand? {
        for entry in hotkeys {
            if case .modifierSequence(let configured, _, _) = entry.hotkey, configured == key {
                return entry.command
            }
        }
        return nil
    }

    // MARK: - Configuration views

    private var hotkeys: [(command: HotkeyCommand, hotkey: Hotkey)] {
        [
            (.cycleLayout, settings.cycleLayout),
            (.convertText, settings.convertText),
            (.changeSelectionCase, settings.changeSelectionCase),
        ]
    }

    private var chordHotkeys: [(modifiers: KeyboardModifiers, command: HotkeyCommand)] {
        hotkeys.compactMap { entry in
            guard case .modifierChord(let modifiers) = entry.hotkey else { return nil }
            return (modifiers, entry.command)
        }
    }

    private var sequenceHotkeys: [(key: ModifierKey, count: Int, maximumInterval: Duration)] {
        hotkeys.compactMap { entry in
            guard case .modifierSequence(let key, let count, let interval) = entry.hotkey else { return nil }
            return (key, count, interval)
        }
    }
}
