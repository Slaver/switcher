import Testing
@testable import SwitcherCore

@Test func resolvesCharactersForShiftState() {
    let key = PhysicalKeyCode(rawValue: 42)
    let layout = KeyLayout(entries: [key: .init(unshifted: "a", shifted: "A")])

    #expect(layout.character(for: key, shifted: false) == "a")
    #expect(layout.character(for: key, shifted: true) == "A")
    #expect(layout.character(for: PhysicalKeyCode(rawValue: 99), shifted: false) == nil)
}

@Test func reverseLookupPrefersUnshiftedMatch() {
    let lower = PhysicalKeyCode(rawValue: 1)
    let shiftedOnly = PhysicalKeyCode(rawValue: 2)
    let layout = KeyLayout(entries: [
        lower: .init(unshifted: "a", shifted: "A"),
        shiftedOnly: .init(unshifted: nil, shifted: "a"),
    ])

    let match = layout.keyCode(for: "a")

    #expect(match?.keyCode == lower)
    #expect(match?.shifted == false)
}

@Test func reverseLookupFindsShiftedMatchWhenNoUnshifted() {
    let key = PhysicalKeyCode(rawValue: 7)
    let layout = KeyLayout(entries: [key: .init(unshifted: "b", shifted: "B")])

    let match = layout.keyCode(for: "B")

    #expect(match?.keyCode == key)
    #expect(match?.shifted == true)
}
