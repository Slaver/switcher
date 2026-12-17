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

@Test func shortcutChordClearsPreviouslyBufferedText() {
    let shortcutModifiers: [KeyboardModifiers] = [.command, .control, .function, [.command, .shift]]

    for modifiers in shortcutModifiers {
        var buffer = KeystrokeBuffer()
        buffer.record(Keystroke(keyCode: PhysicalKeyCode(rawValue: 1)))
        buffer.record(Keystroke(keyCode: PhysicalKeyCode(rawValue: 2)))
        // Switching windows/tabs (Cmd+~, Ctrl+Tab) or pasting (Cmd+V) must drop earlier text.
        buffer.record(Keystroke(keyCode: PhysicalKeyCode(rawValue: 50), modifiers: modifiers))
        #expect(buffer.isEmpty, "shortcut with \(modifiers) should clear the buffer")

        buffer.record(Keystroke(keyCode: PhysicalKeyCode(rawValue: 3)))
        #expect(keyCodes(buffer.keystrokes) == [3])
    }
}

@Test func clearsOnEveryHardBoundary() {
    let boundaries: [KeystrokeBoundary] = [
        .applicationChanged,
        .focusChanged,
        .layoutChanged,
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

private let spaceKey = PhysicalKeyCode(rawValue: 49)

private func wordBuffer(_ word: [UInt16]) -> KeystrokeBuffer {
    KeystrokeBuffer(keystrokes: word.map { Keystroke(keyCode: PhysicalKeyCode(rawValue: $0)) })
}

private func keyCodes(_ keystrokes: [Keystroke]) -> [UInt16] {
    keystrokes.map(\.keyCode.rawValue)
}

@Test func lastWordOfSingleWordIsTheWholeBuffer() {
    let buffer = wordBuffer([1, 2, 3])

    let (word, trailing) = buffer.lastWord

    #expect(trailing == 0)
    #expect(keyCodes(word) == [1, 2, 3])
}

@Test func lastWordIsTheSuffixAfterTheFinalSpace() {
    let buffer = KeystrokeBuffer(keystrokes: [
        Keystroke(keyCode: PhysicalKeyCode(rawValue: 1)),
        Keystroke(keyCode: PhysicalKeyCode(rawValue: 2)),
        Keystroke(keyCode: spaceKey),
        Keystroke(keyCode: PhysicalKeyCode(rawValue: 3)),
        Keystroke(keyCode: PhysicalKeyCode(rawValue: 4)),
    ])

    let (word, trailing) = buffer.lastWord

    #expect(trailing == 0)
    #expect(keyCodes(word) == [3, 4])
}

@Test func lastWordTrimsTrailingSpaceAndReportsIt() {
    let buffer = KeystrokeBuffer(keystrokes: [
        Keystroke(keyCode: PhysicalKeyCode(rawValue: 1)),
        Keystroke(keyCode: PhysicalKeyCode(rawValue: 2)),
        Keystroke(keyCode: spaceKey),
        Keystroke(keyCode: PhysicalKeyCode(rawValue: 3)),
        Keystroke(keyCode: spaceKey),
    ])

    let (word, trailing) = buffer.lastWord

    #expect(trailing == 1)
    #expect(keyCodes(word) == [3])
}

@Test func lastWordIgnoresOnlySpaces() {
    let buffer = KeystrokeBuffer(keystrokes: [
        Keystroke(keyCode: spaceKey),
        Keystroke(keyCode: spaceKey),
    ])

    let (word, trailing) = buffer.lastWord

    #expect(trailing == 2)
    #expect(word.isEmpty)
}

private let epoch = ContinuousClock().now

private func stroke(_ code: UInt16, at offset: Duration) -> Keystroke {
    Keystroke(
        keyCode: PhysicalKeyCode(rawValue: code),
        timestamp: epoch.advanced(by: offset)
    )
}

@Test func lastWordDropsThePhraseBeforeAPause() {
    let buffer = KeystrokeBuffer(keystrokes: [
        stroke(1, at: .seconds(0)),
        stroke(2, at: .milliseconds(80)),
        stroke(3, at: .seconds(3)),
        stroke(4, at: .seconds(3.1)),
    ])

    let (word, trailing) = buffer.lastWord

    #expect(trailing == 0)
    #expect(keyCodes(word) == [3, 4])
}

@Test func lastWordKeepsAWordTypedWithAShortHesitation() {
    let buffer = KeystrokeBuffer(keystrokes: [
        stroke(1, at: .seconds(0)),
        stroke(2, at: .seconds(1)),
        stroke(3, at: .milliseconds(1900)),
    ])

    let (word, trailing) = buffer.lastWord

    #expect(trailing == 0)
    #expect(keyCodes(word) == [1, 2, 3])
}

@Test func pauseThenNewWordWithoutASpaceDoesNotIncludeThePreviousPhrase() {
    let buffer = KeystrokeBuffer(keystrokes: [
        stroke(1, at: .seconds(0)),
        stroke(2, at: .milliseconds(50)),
        stroke(4, at: .seconds(3)),
        stroke(5, at: .seconds(3.1)),
    ])

    let (word, trailing) = buffer.lastWord

    #expect(trailing == 0)
    #expect(keyCodes(word) == [4, 5])
}

@Test func spaceAfterAPauseDoesNotReviveThePreviousWord() {
    let buffer = KeystrokeBuffer(keystrokes: [
        stroke(1, at: .seconds(0)),
        stroke(2, at: .milliseconds(40)),
        stroke(49, at: .seconds(4)),
    ])

    let (word, trailing) = buffer.lastWord

    #expect(word.isEmpty)
    #expect(trailing == 1)
}

@Test func recordAfterAPauseStartsANewPhrase() {
    var buffer = KeystrokeBuffer()

    buffer.record(stroke(1, at: .seconds(0)))
    buffer.record(stroke(2, at: .milliseconds(50)))
    buffer.record(stroke(3, at: .seconds(3)))

    #expect(keyCodes(buffer.keystrokes) == [3])
}

@Test func backspaceAfterAPauseDoesNotDeleteThePreviousPhrase() {
    var buffer = KeystrokeBuffer()

    buffer.record(stroke(1, at: .seconds(0)))
    buffer.record(stroke(2, at: .milliseconds(40)))
    buffer.record(Keystroke(
        keyCode: PhysicalKeyCode(rawValue: 51),
        timestamp: epoch.advanced(by: .seconds(3))
    ))

    #expect(buffer.isEmpty)
}
