import Testing
@testable import SwitcherCore

private let clock = ContinuousClock()

private func instant(_ offsetMs: Int) -> ContinuousClock.Instant {
    clock.now.advanced(by: .milliseconds(offsetMs))
}

private func flags(
    _ modifiers: KeyboardModifiers,
    at offsetMs: Int = 0
) -> KeyEvent {
    KeyEvent(
        kind: .flagsChanged,
        keyCode: PhysicalKeyCode(rawValue: 0),
        modifiers: modifiers,
        timestamp: instant(offsetMs)
    )
}

private func keyDown(
    _ keyCode: UInt16,
    modifiers: KeyboardModifiers = [],
    isRepeat: Bool = false,
    at offsetMs: Int = 0
) -> KeyEvent {
    KeyEvent(
        kind: .keyDown,
        keyCode: PhysicalKeyCode(rawValue: keyCode),
        modifiers: modifiers,
        isRepeat: isRepeat,
        timestamp: instant(offsetMs)
    )
}

@Test func controlShiftChordFiresCycleLayout() {
    var recognizer = HotkeyRecognizer()

    #expect(recognizer.process(flags(.control)) == nil)
    #expect(recognizer.process(flags([.control, .shift])) == .cycleLayout)
}

@Test func chordDoesNotFireOnReleaseOrSuperset() {
    var recognizer = HotkeyRecognizer()

    _ = recognizer.process(flags(.control))
    _ = recognizer.process(flags([.control, .shift]))
    // Releasing shift must not retrigger the chord.
    #expect(recognizer.process(flags(.control)) == nil)
    // A superset is not the exact chord.
    _ = recognizer.process(flags([.control, .shift]))
    #expect(recognizer.process(flags([.control, .shift, .option])) == nil)
}

@Test func doubleShiftFiresConvertTextWithinInterval() {
    var recognizer = HotkeyRecognizer()

    #expect(recognizer.process(flags(.shift, at: 0)) == nil)
    #expect(recognizer.process(flags([], at: 100)) == nil)
    #expect(recognizer.process(flags(.shift, at: 200)) == nil)
    #expect(recognizer.process(flags([], at: 280)) == .convertText)
}

@Test func doubleShiftDoesNotFireWhenTooSlow() {
    var recognizer = HotkeyRecognizer()

    #expect(recognizer.process(flags(.shift, at: 0)) == nil)
    #expect(recognizer.process(flags([], at: 100)) == nil)
    // 300 ms gap after release exceeds the 250 ms maximum gap.
    #expect(recognizer.process(flags(.shift, at: 400)) == nil)
    #expect(recognizer.process(flags([], at: 480)) == nil)
}

@Test func holdingFirstModifierPreventsDoubleTap() {
    let settings = HotkeySettings(
        cycleLayout: .modifierChord([.control, .shift]),
        convertText: .modifierSequence(key: .control, count: 2, maximumInterval: .milliseconds(500)),
        changeSelectionCase: .modifierChord([.shift, .function])
    )
    var recognizer = HotkeyRecognizer(settings: settings)

    // Holding Ctrl for 300 ms is a hold, not a tap.
    #expect(recognizer.process(flags(.control, at: 0)) == nil)
    #expect(recognizer.process(flags([], at: 300)) == nil)
    // Pressing Ctrl again right afterwards must not trigger conversion.
    #expect(recognizer.process(flags(.control, at: 360)) == nil)
    #expect(recognizer.process(flags([], at: 430)) == nil)
}

@Test func holdingSecondModifierPreventsDoubleTap() {
    let settings = HotkeySettings(
        cycleLayout: .modifierChord([.control, .shift]),
        convertText: .modifierSequence(key: .control, count: 2, maximumInterval: .milliseconds(500)),
        changeSelectionCase: .modifierChord([.shift, .function])
    )
    var recognizer = HotkeyRecognizer(settings: settings)

    #expect(recognizer.process(flags(.control, at: 0)) == nil)
    #expect(recognizer.process(flags([], at: 80)) == nil)
    // Second press is held (300 ms) rather than tapped.
    #expect(recognizer.process(flags(.control, at: 160)) == nil)
    #expect(recognizer.process(flags([], at: 460)) == nil)
}

@Test func legacyWideSequenceIntervalIsClampedToTightGap() {
    let settings = HotkeySettings(
        cycleLayout: .modifierChord([.control, .shift]),
        convertText: .modifierSequence(key: .control, count: 2, maximumInterval: .milliseconds(500)),
        changeSelectionCase: .modifierChord([.shift, .function])
    )
    var recognizer = HotkeyRecognizer(settings: settings)

    #expect(recognizer.process(flags(.control, at: 0)) == nil)
    #expect(recognizer.process(flags([], at: 80)) == nil)
    // 300 ms gap is under the legacy 500 ms interval but beyond the 250 ms cap.
    #expect(recognizer.process(flags(.control, at: 380)) == nil)
    #expect(recognizer.process(flags([], at: 450)) == nil)
}

@Test func startingShortcutAfterQuickTapDoesNotFireDoubleTap() {
    let settings = HotkeySettings(
        cycleLayout: .modifierChord([.control, .shift]),
        convertText: .modifierSequence(key: .control, count: 2, maximumInterval: .milliseconds(250)),
        changeSelectionCase: .modifierChord([.shift, .function])
    )
    var recognizer = HotkeyRecognizer(settings: settings)

    #expect(recognizer.process(flags(.control, at: 0)) == nil)
    #expect(recognizer.process(flags([], at: 80)) == nil)
    // Starting Ctrl+C shortly after a Ctrl tap must not trigger conversion.
    #expect(recognizer.process(flags(.control, at: 160)) == nil)
    #expect(recognizer.process(keyDown(8, modifiers: [.control], at: 190)) == nil)
    #expect(recognizer.process(flags([], at: 230)) == nil)
}

@Test func cancelPendingSequencePreventsTriggerAfterMouseClick() {
    let settings = HotkeySettings(
        cycleLayout: .modifierChord([.control, .shift]),
        convertText: .modifierSequence(key: .control, count: 2, maximumInterval: .milliseconds(250)),
        changeSelectionCase: .modifierChord([.shift, .function])
    )
    var recognizer = HotkeyRecognizer(settings: settings)

    #expect(recognizer.process(flags(.control, at: 0)) == nil)
    #expect(recognizer.process(flags([], at: 80)) == nil)
    recognizer.cancelPendingSequence()
    #expect(recognizer.process(flags(.control, at: 150)) == nil)
    #expect(recognizer.process(flags([], at: 220)) == nil)
}

@Test func expiredTapStartsFreshDoubleTapSequence() {
    var recognizer = HotkeyRecognizer()

    #expect(recognizer.process(flags(.shift, at: 0)) == nil)
    #expect(recognizer.process(flags([], at: 80)) == nil)
    // After a long pause, a genuine double-tap must still work on the first try.
    #expect(recognizer.process(flags(.shift, at: 600)) == nil)
    #expect(recognizer.process(flags([], at: 680)) == nil)
    #expect(recognizer.process(flags(.shift, at: 780)) == nil)
    #expect(recognizer.process(flags([], at: 850)) == .convertText)
}

@Test func shiftFnChordFiresChangeSelectionCase() {
    var recognizer = HotkeyRecognizer()

    #expect(recognizer.process(flags(.shift)) == nil)
    #expect(recognizer.process(flags([.shift, .function])) == .changeSelectionCase)
}

@Test func nonModifierKeyCancelsPendingSequence() {
    var recognizer = HotkeyRecognizer()

    _ = recognizer.process(flags(.shift, at: 0))
    // Pressing a text key between the two shifts cancels the sequence.
    _ = recognizer.process(keyDown(0, at: 50)) // ANSI 'a'
    _ = recognizer.process(flags([], at: 100))
    #expect(recognizer.process(flags(.shift, at: 150)) == nil)
}

@Test func keyRepeatCancelsPendingSequenceWithoutRetriggering() {
    var recognizer = HotkeyRecognizer()

    _ = recognizer.process(flags(.shift, at: 0))
    _ = recognizer.process(keyDown(0, isRepeat: true, at: 40))
    _ = recognizer.process(keyDown(0, isRepeat: true, at: 60))
    _ = recognizer.process(flags([], at: 100))
    #expect(recognizer.process(flags(.shift, at: 150)) == nil)
}

@Test func syntheticEventsAreIgnored() {
    var recognizer = HotkeyRecognizer()

    let synthetic = KeyEvent(
        kind: .flagsChanged,
        keyCode: PhysicalKeyCode(rawValue: 0),
        modifiers: [.control, .shift],
        isSynthetic: true,
        timestamp: instant(0)
    )
    #expect(recognizer.process(synthetic) == nil)
}

@Test func cyclesThreeLayoutsWhenCycleHotkeyFires() {
    var recognizer = HotkeyRecognizer()
    let cycle = LayoutCycle(["en", "ru", "pl"])
    var current = "en"
    var visited: [String] = []

    for _ in 0..<3 {
        _ = recognizer.process(flags(.control))
        let command = recognizer.process(flags([.control, .shift]))
        #expect(command == .cycleLayout)

        if let next = cycle.next(after: current) {
            current = next
            visited.append(current)
        }
        // Release both modifiers before the next press.
        _ = recognizer.process(flags([]))
    }

    #expect(visited == ["ru", "pl", "en"])
}
