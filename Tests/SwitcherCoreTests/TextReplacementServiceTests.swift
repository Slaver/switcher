import Testing
@testable import SwitcherCore

private final class FakeTextEditor: TextEditor, @unchecked Sendable {
    var selectedText: String?
    var selectionLocation: Int?
    var selectionLength: Int?

    var replaceResult = true
    var selectRangeResult = true
    private(set) var replacedWith: [String] = []
    private(set) var selectRangeCalls: [(location: Int, length: Int)] = []

    func selectRange(location: Int, length: Int) -> Bool {
        selectRangeCalls.append((location, length))
        return selectRangeResult
    }

    func replaceSelectedText(with text: String) -> Bool {
        replacedWith.append(text)
        if replaceResult {
            selectedText = text
        }
        return replaceResult
    }
}

@Test func replacesSelectionUsingTransform() throws {
    let editor = FakeTextEditor()
    editor.selectedText = "зшяф"
    let service = TextReplacementService(editor: editor)

    let result = try service.replaceSelectedText { $0.uppercased() }

    #expect(result == "ЗШЯФ")
    #expect(editor.selectedText == "ЗШЯФ")
    #expect(editor.replacedWith == ["ЗШЯФ"])
}

@Test func hasNonEmptySelectionRequiresReadableText() {
    let editor = FakeTextEditor()
    let service = TextReplacementService(editor: editor)

    #expect(service.hasNonEmptySelection == false)

    editor.selectedText = ""
    #expect(service.hasNonEmptySelection == false)

    editor.selectedText = "ghbdtn"
    #expect(service.hasNonEmptySelection)
}

@Test func secureInputHidesTheSelection() {
    let editor = FakeTextEditor()
    editor.selectedText = "secret"
    let service = TextReplacementService(editor: editor, isSecureInputActive: { true })

    #expect(service.hasNonEmptySelection == false)
}

@Test func throwsWhenNothingIsSelected() {
    let editor = FakeTextEditor() // selectedText == nil
    let service = TextReplacementService(editor: editor)

    #expect(throws: TextReplacementError.noSelection) {
        _ = try service.replaceSelectedText { $0 }
    }
}

@Test func failsClosedWhenSecureInputIsActive() {
    let editor = FakeTextEditor()
    editor.selectedText = "abc"
    let service = TextReplacementService(editor: editor, isSecureInputActive: { true })

    #expect(throws: TextReplacementError.secureInputActive) {
        _ = try service.replaceSelectedText { $0.uppercased() }
    }
    #expect(editor.selectedText == "abc")
}

@Test func refusesToDeleteWhenReplacementIsEmpty() {
    let editor = FakeTextEditor()
    editor.selectedText = "abc"
    let service = TextReplacementService(editor: editor)

    #expect(throws: TextReplacementError.cannotReplaceSelection) {
        _ = try service.replaceSelectedText { _ in "" }
    }
    #expect(editor.selectedText == "abc", "the original text must survive")
    #expect(editor.replacedWith.isEmpty)
}

@Test func refusesToDeleteWhenReplacementFails() {
    let editor = FakeTextEditor()
    editor.selectedText = "abc"
    editor.replaceResult = false
    let service = TextReplacementService(editor: editor)

    #expect(throws: TextReplacementError.cannotReplaceSelection) {
        _ = try service.replaceSelectedText { $0.uppercased() }
    }
    #expect(editor.selectedText == "abc")
}

@Test func replacesJustTypedRangeFromTrackedCount() throws {
    let editor = FakeTextEditor()
    editor.selectionLocation = 5 // caret sits right after the typed text
    let service = TextReplacementService(editor: editor)

    let result = try service.replaceJustTypedText(replacement: "pizza", typedCharacterCount: 3)

    #expect(result == "pizza")
    #expect(editor.selectRangeCalls.count == 1)
    #expect(editor.selectRangeCalls.first?.location == 2)
    #expect(editor.selectRangeCalls.first?.length == 3)
    #expect(editor.replacedWith == ["pizza"])
}

@Test func justTypedReplacementRejectsEmptyOrNonPositiveInput() {
    let editor = FakeTextEditor()
    editor.selectionLocation = 3
    let service = TextReplacementService(editor: editor)

    #expect(throws: TextReplacementError.cannotReplaceSelection) {
        _ = try service.replaceJustTypedText(replacement: "", typedCharacterCount: 3)
    }
    #expect(throws: TextReplacementError.cannotReplaceSelection) {
        _ = try service.replaceJustTypedText(replacement: "x", typedCharacterCount: 0)
    }
}

@Test func justTypedReplacementRequiresKnownLocation() {
    let editor = FakeTextEditor() // selectionLocation == nil
    let service = TextReplacementService(editor: editor)

    #expect(throws: TextReplacementError.unknownSelectionLocation) {
        _ = try service.replaceJustTypedText(replacement: "x", typedCharacterCount: 1)
    }
}

@Test func justTypedReplacementRefusesNegativeStart() {
    let editor = FakeTextEditor()
    editor.selectionLocation = 1
    let service = TextReplacementService(editor: editor)

    #expect(throws: TextReplacementError.cannotReplaceSelection) {
        _ = try service.replaceJustTypedText(replacement: "abc", typedCharacterCount: 3)
    }
}
