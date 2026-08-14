import Testing
@testable import SwitcherCore

private let clock = ContinuousClock()

private func instant(_ offsetMs: Int) -> ContinuousClock.Instant {
    clock.now.advanced(by: .milliseconds(offsetMs))
}

private func flags(
    _ modifiers: KeyboardModifiers,
    at offsetMs: Int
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
    at offsetMs: Int
) -> KeyEvent {
    KeyEvent(
        kind: .keyDown,
        keyCode: PhysicalKeyCode(rawValue: keyCode),
        modifiers: modifiers,
        timestamp: instant(offsetMs)
    )
}

@Test func recordsChordWhenNonModifierKeyPressed() {
    var recorder = HotkeyRecorder()

    #expect(recorder.process(flags(.control, at: 0)) == nil)
    #expect(recorder.process(flags([.control, .shift], at: 100)) == nil)
    #expect(recorder.process(keyDown(0, modifiers: [.control, .shift], at: 200)) == .modifierChord([.control, .shift]))
}

@Test func recordsChordWhenModifiersReleased() {
    var recorder = HotkeyRecorder()

    #expect(recorder.process(flags(.control, at: 0)) == nil)
    #expect(recorder.process(flags([.control, .shift], at: 100)) == nil)
    // Releasing both modifiers commits the two-modifier chord.
    #expect(recorder.process(flags([], at: 200)) == .modifierChord([.control, .shift]))
}

@Test func singleModifierReleaseDoesNotCommitChord() {
    var recorder = HotkeyRecorder()

    #expect(recorder.process(flags(.shift, at: 0)) == nil)
    #expect(recorder.process(flags([], at: 100)) == nil)
}

@Test func recordsSequenceOnSecondTap() {
    var recorder = HotkeyRecorder()

    #expect(recorder.process(flags(.shift, at: 0)) == nil)
    #expect(recorder.process(flags([], at: 100)) == nil)
    #expect(
        recorder.process(flags(.shift, at: 200))
            == .modifierSequence(key: .shift, count: 2, maximumInterval: .milliseconds(500))
    )
}

@Test func sequenceDoesNotCommitAfterIntervalExpires() {
    var recorder = HotkeyRecorder()

    #expect(recorder.process(flags(.shift, at: 0)) == nil)
    #expect(recorder.process(flags([], at: 100)) == nil)
    // 700 ms after the first press exceeds the 500 ms recording interval.
    #expect(recorder.process(flags(.shift, at: 700)) == nil)
}

@Test func nonModifierKeyWithoutModifiersDoesNotCommit() {
    var recorder = HotkeyRecorder()
    #expect(recorder.process(keyDown(0, at: 0)) == nil)
}

@Test func recorderIgnoresSyntheticEvents() {
    var recorder = HotkeyRecorder()
    let synthetic = KeyEvent(
        kind: .flagsChanged,
        keyCode: PhysicalKeyCode(rawValue: 0),
        modifiers: [.control, .shift],
        isSynthetic: true,
        timestamp: instant(0)
    )
    #expect(recorder.process(synthetic) == nil)
}

@Test func hotkeyDisplayStringsUseMacSymbols() {
    #expect(Hotkey.modifierChord([.control, .shift]).displayString == "⌃⇧")
    #expect(Hotkey.modifierChord([.shift, .function]).displayString == "⇧fn")
    #expect(Hotkey.modifierSequence(key: .shift, count: 2, maximumInterval: .milliseconds(350)).displayString == "⇧⇧")
}
