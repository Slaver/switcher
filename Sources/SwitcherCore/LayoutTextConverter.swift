/// Converts text between two keyboard layouts and turns buffered keystrokes into
/// text for a target layout. Pure domain logic; the layouts come from the Phase 2
/// system adapter.
public struct LayoutTextConverter: Equatable, Sendable {
    public let source: KeyLayout
    public let target: KeyLayout

    public init(source: KeyLayout, target: KeyLayout) {
        self.source = source
        self.target = target
    }

    /// Transliterates already-typed text from `source` to `target`, preserving
    /// shift/case. Characters with no mapping in `source` pass through unchanged.
    public func convert(text: String) -> String {
        String(text.map(convertCharacter))
    }

    /// Produces the text that the buffered physical keystrokes would have typed in
    /// the `target` layout. A key with no mapping in `target` falls back to its
    /// `source` character, preserving digits and layout-agnostic punctuation.
    public func convert(keystrokes: [Keystroke]) -> String {
        String(keystrokes.compactMap { keystroke in
            let shifted = keystroke.isShifted
            return target.character(for: keystroke.keyCode, shifted: shifted)
                ?? source.character(for: keystroke.keyCode, shifted: shifted)
        })
    }

    private func convertCharacter(_ character: Character) -> Character {
        guard let (keyCode, shifted) = source.keyCode(for: character) else {
            return character
        }
        return target.character(for: keyCode, shifted: shifted) ?? character
    }
}
