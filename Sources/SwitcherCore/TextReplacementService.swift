public enum TextReplacementError: Error, Equatable, Sendable {
    case secureInputActive
    case noSelection
    case cannotReplaceSelection
    case unknownSelectionLocation
}

/// Orchestrates in-place text replacement behind the two user-facing commands:
/// converting the current selection and converting the just-typed text.
///
/// The service never deletes text unless a non-empty replacement has already
/// been produced and the editor confirms it can be applied, and it refuses to
/// touch text while secure input is active.
public struct TextReplacementService: Sendable {
    private let editor: any TextEditor
    private let isSecureInputActive: @Sendable () -> Bool

    public init(
        editor: any TextEditor,
        isSecureInputActive: @escaping @Sendable () -> Bool = { false }
    ) {
        self.editor = editor
        self.isSecureInputActive = isSecureInputActive
    }

    /// Whether the focused control has a selection the convert hotkey should
    /// retarget. Empty and unavailable selections fall through to just-typed text.
    /// Secure input is reported as no selection so a password is never read.
    public var hasNonEmptySelection: Bool {
        if isSecureInputActive() { return false }
        guard let selected = editor.selectedText else { return false }
        return !selected.isEmpty
    }

    /// Transforms and replaces the current selection in place.
    public func replaceSelectedText(with transform: (String) -> String) throws -> String {
        try ensureEditable()
        guard let selected = editor.selectedText, !selected.isEmpty else {
            throw TextReplacementError.noSelection
        }
        let replacement = transform(selected)
        guard !replacement.isEmpty else {
            throw TextReplacementError.cannotReplaceSelection
        }
        guard editor.replaceSelectedText(with: replacement) else {
            throw TextReplacementError.cannotReplaceSelection
        }
        return replacement
    }

    /// Replaces the just-typed range — derived from the buffered keystroke count,
    /// not from guessed word boundaries — with `replacement`.
    public func replaceJustTypedText(replacement: String, typedCharacterCount: Int) throws -> String {
        try ensureEditable()
        guard typedCharacterCount > 0, !replacement.isEmpty else {
            throw TextReplacementError.cannotReplaceSelection
        }
        guard let location = editor.selectionLocation else {
            throw TextReplacementError.unknownSelectionLocation
        }
        let start = location - typedCharacterCount
        guard start >= 0 else {
            throw TextReplacementError.cannotReplaceSelection
        }
        guard editor.selectRange(location: start, length: typedCharacterCount) else {
            throw TextReplacementError.cannotReplaceSelection
        }
        guard editor.replaceSelectedText(with: replacement) else {
            throw TextReplacementError.cannotReplaceSelection
        }
        return replacement
    }

    private func ensureEditable() throws {
        if isSecureInputActive() {
            throw TextReplacementError.secureInputActive
        }
    }
}
