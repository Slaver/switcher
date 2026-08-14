import Foundation
import Testing
@testable import SwitcherCore

@Test func requestedDefaultHotkeysAreEncodedExplicitly() {
    let settings = HotkeySettings()

    #expect(settings.cycleLayout == .modifierChord([.control, .shift]))
    #expect(settings.convertText == .modifierSequence(
        key: .shift,
        count: 2,
        maximumInterval: .milliseconds(350)
    ))
    #expect(settings.changeSelectionCase == .modifierChord([.shift, .function]))
}

@Test func hotkeySettingsRoundTripThroughCodable() throws {
    let settings = HotkeySettings()
    let data = try JSONEncoder().encode(settings)
    let decoded = try JSONDecoder().decode(HotkeySettings.self, from: data)

    #expect(decoded == settings)
}
