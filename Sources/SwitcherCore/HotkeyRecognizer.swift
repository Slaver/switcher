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
/// - `modifierSequence` fires when one modifier is pressed `count` times within
///   `maximumInterval` between consecutive presses. A non-modifier key press, a
///   different modifier, or an expired interval cancels the pending sequence.
/// - Synthetic events are ignored so the app's own injected events never
///   retrigger a hotkey.
public struct HotkeyRecognizer: Sendable {
    private struct SequenceState: Sendable {
        let key: ModifierKey
        let count: Int
        let maximumInterval: Duration
        var presses: Int
        var lastPressInstant: ContinuousClock.Instant?
    }

    private let settings: HotkeySettings
    private var activeModifiers: KeyboardModifiers = []
    private var sequence: SequenceState?

    public init(settings: HotkeySettings = HotkeySettings()) {
        self.settings = settings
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
        let changed = added.union(previous.subtracting(activeModifiers))

        if let command = advanceSequence(added: added, changed: changed, timestamp: event.timestamp) {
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
        changed: KeyboardModifiers,
        timestamp: ContinuousClock.Instant
    ) -> HotkeyCommand? {
        if var current = sequence {
            if let last = current.lastPressInstant, timestamp - last > current.maximumInterval {
                sequence = nil
            } else if added.contains(KeyboardModifiers(current.key)) {
                current.presses += 1
                current.lastPressInstant = timestamp
                if current.presses >= current.count {
                    sequence = nil
                    return command(forSequence: current.key)
                }
                sequence = current
            } else if !changed.subtracting(KeyboardModifiers(current.key)).isEmpty {
                sequence = nil
            }
        } else if let config = sequenceHotkeys.first(where: { added.contains(KeyboardModifiers($0.key)) }) {
            sequence = SequenceState(
                key: config.key,
                count: config.count,
                maximumInterval: config.maximumInterval,
                presses: 1,
                lastPressInstant: timestamp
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
