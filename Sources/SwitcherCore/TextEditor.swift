/// Abstraction over the focused editable text surface, implemented by the
/// Accessibility adapter. The text-replacement logic depends on this protocol so
/// it can be exercised without a live focused application.
public protocol TextEditor: Sendable {
    /// Text currently selected, or `nil` when unreadable or nothing is focused.
    var selectedText: String? { get }

    /// Character offset of the caret / selection start, or `nil` if unavailable.
    var selectionLocation: Int? { get }

    /// Length of the current selection (0 when the caret is not selecting).
    var selectionLength: Int? { get }

    /// Selects the given character range.
    @discardableResult
    func selectRange(location: Int, length: Int) -> Bool

    /// Replaces the current selection with `text`. Must return `false` without
    /// side effects when replacement is not possible.
    @discardableResult
    func replaceSelectedText(with text: String) -> Bool
}
