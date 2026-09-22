import Testing
@testable import SwitcherCore

/// English and Russian ЙЦУКЕН layouts sharing the same physical key codes,
/// mirroring real hardware where `p`/`з`, `i`/`ш`, `z`/`я`, and `a`/`ф`
/// occupy the same keys.
private enum Fixture {
    static let keyA = PhysicalKeyCode(rawValue: 0x00)
    static let keyZ = PhysicalKeyCode(rawValue: 0x1E)
    static let keyI = PhysicalKeyCode(rawValue: 0x22)
    static let keyP = PhysicalKeyCode(rawValue: 0x28)

    static let english = KeyLayout(entries: [
        keyA: .init(unshifted: "a", shifted: "A"),
        keyZ: .init(unshifted: "z", shifted: "Z"),
        keyI: .init(unshifted: "i", shifted: "I"),
        keyP: .init(unshifted: "p", shifted: "P"),
    ])

    static let russian = KeyLayout(entries: [
        keyA: .init(unshifted: "ф", shifted: "Ф"),
        keyZ: .init(unshifted: "я", shifted: "Я"),
        keyI: .init(unshifted: "ш", shifted: "Ш"),
        keyP: .init(unshifted: "з", shifted: "З"),
    ])
}

@Test func convertsRussianTextToEnglishPreservingCase() {
    let converter = LayoutTextConverter(source: Fixture.russian, target: Fixture.english)

    #expect(converter.convert(text: "зшяяф") == "pizza")
    #expect(converter.convert(text: "ЗШЯЯФ") == "PIZZA")
}

@Test func convertsEnglishTextToRussian() {
    let converter = LayoutTextConverter(source: Fixture.english, target: Fixture.russian)

    #expect(converter.convert(text: "pizza") == "зшяяф")
}

@Test func passesThroughCharactersUnknownToSource() {
    let converter = LayoutTextConverter(source: Fixture.russian, target: Fixture.english)

    #expect(converter.convert(text: "зшяяф!") == "pizza!")
}

@Test func convertsBufferedKeystrokesToTargetLayout() {
    let converter = LayoutTextConverter(source: Fixture.russian, target: Fixture.english)
    let keystrokes = [
        Keystroke(keyCode: Fixture.keyP),
        Keystroke(keyCode: Fixture.keyI),
        Keystroke(keyCode: Fixture.keyZ),
        Keystroke(keyCode: Fixture.keyZ),
        Keystroke(keyCode: Fixture.keyA),
    ]

    #expect(converter.convert(keystrokes: keystrokes) == "pizza")
}

@Test func bufferedKeystrokeConversionPreservesShift() {
    let converter = LayoutTextConverter(source: Fixture.russian, target: Fixture.english)
    let keystrokes = [
        Keystroke(keyCode: Fixture.keyP, modifiers: .shift),
        Keystroke(keyCode: Fixture.keyI),
    ]

    #expect(converter.convert(keystrokes: keystrokes) == "Pi")
}

@Test func bufferedKeystrokeFallsBackToSourceWhenTargetHasNoMapping() {
    let shared = PhysicalKeyCode(rawValue: 10)
    let sourceOnly = PhysicalKeyCode(rawValue: 11)
    let source = KeyLayout(entries: [
        shared: .init(unshifted: "a", shifted: "A"),
        sourceOnly: .init(unshifted: "!", shifted: "!"),
    ])
    let target = KeyLayout(entries: [
        shared: .init(unshifted: "б", shifted: "Б"),
    ])
    let converter = LayoutTextConverter(source: source, target: target)
    let keystrokes = [
        Keystroke(keyCode: shared),
        Keystroke(keyCode: sourceOnly),
    ]

    #expect(converter.convert(keystrokes: keystrokes) == "б!")
}

@Test func selectionUsesTheCurrentLayoutWhenItRewritesTheText() {
    let choice = SelectionLayoutConversion.best(
        for: "pizza",
        layouts: [Fixture.english, Fixture.russian],
        preferredSourceIndex: 0
    )

    #expect(choice?.text == "зшяяф")
    #expect(choice?.sourceIndex == 0)
    #expect(choice?.targetIndex == 1)
}

@Test func selectionUsesTheOtherLayoutWhenTheCurrentOneDoesNotMatch() {
    let choice = SelectionLayoutConversion.best(
        for: "зшяяф!",
        layouts: [Fixture.english, Fixture.russian],
        preferredSourceIndex: 0
    )

    #expect(choice?.text == "pizza!")
    #expect(choice?.sourceIndex == 1)
    #expect(choice?.targetIndex == 0)
}

@Test func selectionConversionReturnsNilWhenNoLayoutMatches() {
    let choice = SelectionLayoutConversion.best(
        for: "123!",
        layouts: [Fixture.english, Fixture.russian],
        preferredSourceIndex: 0
    )

    #expect(choice == nil)
}
