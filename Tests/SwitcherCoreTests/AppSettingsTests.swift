import Foundation
import Testing
@testable import SwitcherCore

@Test func appSettingsRoundTripThroughCodable() throws {
    let settings = AppSettings(
        layoutOrder: ["com.apple.keylayout.US", "com.apple.keylayout.Russian"],
        hotkeys: HotkeySettings()
    )
    let data = try JSONEncoder().encode(settings)
    let decoded = try JSONDecoder().decode(AppSettings.self, from: data)

    #expect(decoded == settings)
}

@Test func defaultSettingsAreValid() throws {
    try AppSettings(layoutOrder: ["a", "b", "c"]).validate()
}

@Test func duplicateHotkeysAreRejected() {
    let hotkeys = HotkeySettings(
        cycleLayout: .modifierChord([.control, .shift]),
        convertText: .modifierChord([.control, .shift]), // clashes with cycleLayout
        changeSelectionCase: .modifierChord([.shift, .function])
    )
    let settings = AppSettings(layoutOrder: ["a", "b"], hotkeys: hotkeys)

    #expect(throws: AppSettings.ValidationError.duplicateHotkey) {
        try settings.validate()
    }
}

@Test func duplicateLayoutIDsAreRejected() {
    let settings = AppSettings(layoutOrder: ["a", "a"])

    #expect(throws: AppSettings.ValidationError.duplicateLayoutID) {
        try settings.validate()
    }
}
