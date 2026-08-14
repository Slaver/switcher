import Testing
@testable import SwitcherCore

@Test func recordsTextKeystrokesInOrder() {
    var buffer = KeystrokeBuffer()

    buffer.record(Keystroke(keyCode: PhysicalKeyCode(rawValue: 1)))
    buffer.record(Keystroke(keyCode: PhysicalKeyCode(rawValue: 2), modifiers: .shift))

    #expect(buffer.count == 2)
    #expect(buffer.keystrokes[0].keyCode == PhysicalKeyCode(rawValue: 1))
    #expect(buffer.keystrokes[0].isShifted == false)
    #expect(buffer.keystrokes[1].keyCode == PhysicalKeyCode(rawValue: 2))
    #expect(buffer.keystrokes[1].isShifted)
}

@Test func ignoresShortcutChordsButKeepsOptionAndShift() {
    var buffer = KeystrokeBuffer()

    buffer.record(Keystroke(keyCode: PhysicalKeyCode(rawValue: 1), modifiers: [.command, .shift]))
    buffer.record(Keystroke(keyCode: PhysicalKeyCode(rawValue: 2), modifiers: .control))
    buffer.record(Keystroke(keyCode: PhysicalKeyCode(rawValue: 3), modifiers: .function))
    buffer.record(Keystroke(keyCode: PhysicalKeyCode(rawValue: 4), modifiers: .option))

    #expect(buffer.count == 1)
    #expect(buffer.keystrokes.first?.keyCode == PhysicalKeyCode(rawValue: 4))
}

@Test func clearsOnEveryHardBoundary() {
    let boundaries: [KeystrokeBoundary] = [
        .applicationChanged,
        .focusChanged,
        .mouseClick,
        .carriageReturn,
        .secureInput,
    ]

    for boundary in boundaries {
        var buffer = KeystrokeBuffer(keystrokes: [
            Keystroke(keyCode: PhysicalKeyCode(rawValue: 1)),
        ])
        buffer.reset(after: boundary)
        #expect(buffer.isEmpty)
    }
}

@Test func backspaceRemovesPreviousKeystroke() {
    var buffer = KeystrokeBuffer()

    buffer.record(Keystroke(keyCode: PhysicalKeyCode(rawValue: 1))) // "a"
    buffer.record(Keystroke(keyCode: PhysicalKeyCode(rawValue: 2))) // "b"
    buffer.record(Keystroke(keyCode: PhysicalKeyCode(rawValue: 51))) // backspace

    #expect(buffer.count == 1)
    #expect(buffer.keystrokes.first?.keyCode == PhysicalKeyCode(rawValue: 1))
}

@Test func backspaceOnEmptyBufferIsNoop() {
    var buffer = KeystrokeBuffer()
    buffer.record(Keystroke(keyCode: PhysicalKeyCode(rawValue: 51))) // backspace
    #expect(buffer.isEmpty)
}

@Test func navigationKeysClearTheBuffer() {
    let navigation: [UInt16] = [48, 53, 115, 116, 117, 119, 121, 123, 124, 125, 126]

    for code in navigation {
        var buffer = KeystrokeBuffer(keystrokes: [
            Keystroke(keyCode: PhysicalKeyCode(rawValue: 1)),
            Keystroke(keyCode: PhysicalKeyCode(rawValue: 2)),
        ])
        buffer.record(Keystroke(keyCode: PhysicalKeyCode(rawValue: code)))
        #expect(buffer.isEmpty, "key \(code) should clear the buffer")
    }
}
