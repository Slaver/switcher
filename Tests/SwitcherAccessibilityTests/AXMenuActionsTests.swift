import Testing
@testable import SwitcherAccessibility

@Test func matchesPlainCommandCopyAndPaste() {
    #expect(AXMenuActions.matchesPlainCommandShortcut(
        targetChar: "C",
        cmdChar: "C",
        modifiers: 0,
        virtualKey: nil,
        glyph: nil
    ))
    #expect(AXMenuActions.matchesPlainCommandShortcut(
        targetChar: "V",
        cmdChar: "v",
        modifiers: nil,
        virtualKey: 0,
        glyph: 0
    ))
}

@Test func rejectsModifiedShortcutsSuchAsCopyStyleOrInspect() {
    // Shift (1 << 0): Cmd+Shift+C (Inspect Element / Show Colors)
    #expect(!AXMenuActions.matchesPlainCommandShortcut(
        targetChar: "C",
        cmdChar: "C",
        modifiers: 1 << 0,
        virtualKey: nil,
        glyph: nil
    ))
    // Option (1 << 1): Cmd+Option+C (Copy Style)
    #expect(!AXMenuActions.matchesPlainCommandShortcut(
        targetChar: "C",
        cmdChar: "C",
        modifiers: 1 << 1,
        virtualKey: nil,
        glyph: nil
    ))
    // Control (1 << 2): Cmd+Control+V
    #expect(!AXMenuActions.matchesPlainCommandShortcut(
        targetChar: "V",
        cmdChar: "V",
        modifiers: 1 << 2,
        virtualKey: nil,
        glyph: nil
    ))
    // NoCommand (1 << 3): bare "C" without Command
    #expect(!AXMenuActions.matchesPlainCommandShortcut(
        targetChar: "C",
        cmdChar: "C",
        modifiers: 1 << 3,
        virtualKey: nil,
        glyph: nil
    ))
}

@Test func rejectsMismatchedOrSpecialKeyMenuItems() {
    #expect(!AXMenuActions.matchesPlainCommandShortcut(
        targetChar: "C",
        cmdChar: nil,
        modifiers: 0,
        virtualKey: nil,
        glyph: nil
    ))
    #expect(!AXMenuActions.matchesPlainCommandShortcut(
        targetChar: "C",
        cmdChar: "",
        modifiers: 0,
        virtualKey: nil,
        glyph: nil
    ))
    #expect(!AXMenuActions.matchesPlainCommandShortcut(
        targetChar: "C",
        cmdChar: "X",
        modifiers: 0,
        virtualKey: nil,
        glyph: nil
    ))
    #expect(!AXMenuActions.matchesPlainCommandShortcut(
        targetChar: "C",
        cmdChar: "C",
        modifiers: 0,
        virtualKey: 36,
        glyph: nil
    ))
    #expect(!AXMenuActions.matchesPlainCommandShortcut(
        targetChar: "C",
        cmdChar: "C",
        modifiers: 0,
        virtualKey: nil,
        glyph: 11
    ))
}
