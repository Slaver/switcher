import Foundation
import Testing
@testable import SwitcherCore

@Test func settingsStorePersistsAndLoads() throws {
    let suite = "com.switcher.tests.settings"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defaults.removePersistentDomain(forName: suite)
    let store = SettingsStore(defaults: defaults, key: "test.settings")

    let settings = AppSettings(layoutOrder: ["en", "ru"], hotkeys: HotkeySettings())
    try store.save(settings)

    #expect(store.load() == settings)
}

@Test func settingsStoreRejectsConflictingSettingsWithoutPersisting() throws {
    let suite = "com.switcher.tests.settings.conflict"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defaults.removePersistentDomain(forName: suite)
    let store = SettingsStore(defaults: defaults, key: "test.settings")

    let hotkeys = HotkeySettings(
        cycleLayout: .modifierChord([.control, .shift]),
        convertText: .modifierChord([.control, .shift]),
        changeSelectionCase: .modifierChord([.shift, .function])
    )
    let settings = AppSettings(layoutOrder: ["a"], hotkeys: hotkeys)

    #expect(throws: AppSettings.ValidationError.duplicateHotkey) {
        try store.save(settings)
    }
    #expect(store.load() == AppSettings(), "a rejected configuration must not be persisted")
}
