/// Turns a stream of key events into a freshly recorded `Hotkey`, used by the
/// Settings hotkey recorder.
///
/// - A **chord** commits when two or more modifiers are held together and then
///   released (e.g. press and release ⌃⇧), or when a non-modifier key is
///   pressed while two or more modifiers are held.
/// - A **sequence** commits as soon as the same modifier is pressed twice
///   within `maximumInterval` (e.g. tap ⇧ twice).
public struct HotkeyRecorder: Sendable {
    public let maximumInterval: Duration
    public let recordedSequenceInterval: Duration

    private var held: KeyboardModifiers = []
    private var peakHeld: KeyboardModifiers = []
    private var sequenceKey: ModifierKey?
    private var sequenceCount = 0
    private var lastSequenceInstant: ContinuousClock.Instant?

    public init(
        maximumInterval: Duration = .milliseconds(500),
        recordedSequenceInterval: Duration = HotkeyRecognizer.defaultMaximumTapGap
    ) {
        self.maximumInterval = maximumInterval
        self.recordedSequenceInterval = recordedSequenceInterval
    }

    public mutating func process(_ event: KeyEvent) -> Hotkey? {
        guard !event.isSynthetic else { return nil }

        switch event.kind {
        case .flagsChanged:
            return handleFlagsChanged(event)
        case .keyDown:
            // A non-modifier key confirms a chord of two or more held modifiers.
            guard !PhysicalKeyCode.modifierKeyCodes.contains(event.keyCode) else { return nil }
            guard held.count >= 2 else { return nil }
            let chord = Hotkey.modifierChord(held)
            reset()
            return chord
        case .keyUp:
            return nil
        }
    }

    private mutating func handleFlagsChanged(_ event: KeyEvent) -> Hotkey? {
        let previous = held
        held = event.modifiers
        let added = held.subtracting(previous)

        // Remember the widest set of modifiers held simultaneously.
        if held.count >= peakHeld.count {
            peakHeld = held
        }

        if !added.isEmpty {
            let now = event.timestamp
            if let last = lastSequenceInstant, now - last > maximumInterval {
                sequenceKey = nil
                sequenceCount = 0
            }

            for key in ModifierKey.allCases where added.contains(KeyboardModifiers(key)) {
                if sequenceKey == key {
                    sequenceCount += 1
                } else {
                    sequenceKey = key
                    sequenceCount = 1
                }
                lastSequenceInstant = now
            }

            if let key = sequenceKey, sequenceCount >= 2 {
                let sequence = Hotkey.modifierSequence(
                    key: key,
                    count: sequenceCount,
                    maximumInterval: recordedSequenceInterval
                )
                reset()
                return sequence
            }
        }

        // Once every modifier is released, commit the chord if at least two
        // modifiers were held together; otherwise reset the peak and keep
        // waiting (so a single modifier can still become a sequence).
        if held.isEmpty {
            if peakHeld.count >= 2 {
                let chord = Hotkey.modifierChord(peakHeld)
                reset()
                return chord
            }
            peakHeld = []
        }

        return nil
    }

    private mutating func reset() {
        held = []
        peakHeld = []
        sequenceKey = nil
        sequenceCount = 0
        lastSequenceInstant = nil
    }
}
