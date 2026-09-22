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

/// Which pair of layouts rewrites a selected string. Selection has no keystroke
/// history, so the characters may belong to the current layout or to another one.
public struct SelectionLayoutConversion: Equatable, Sendable {
    public let text: String
    public let sourceIndex: Int
    public let targetIndex: Int

    /// The pair that changes the most characters.
    ///
    /// When `preferredSourceIndex` can itself rewrite the text, that direction
    /// wins: it is the current layout cycling forward, which is what a repeat
    /// hotkey press should do. Otherwise the text was typed in a different
    /// layout, and the pair that actually changes it is used. Returns nil when
    /// every layout leaves the text untouched.
    public static func best(
        for text: String,
        layouts: [KeyLayout],
        preferredSourceIndex: Int? = nil
    ) -> SelectionLayoutConversion? {
        guard layouts.count >= 2, !text.isEmpty else { return nil }

        if let preferredSourceIndex,
           layouts.indices.contains(preferredSourceIndex) {
            let preferredTarget = (preferredSourceIndex + 1) % layouts.count
            if let converted = changed(text, from: layouts[preferredSourceIndex], to: layouts[preferredTarget]) {
                return SelectionLayoutConversion(
                    text: converted,
                    sourceIndex: preferredSourceIndex,
                    targetIndex: preferredTarget
                )
            }
        }

        var best: (conversion: SelectionLayoutConversion, changed: Int)?
        for source in layouts.indices {
            for target in layouts.indices where source != target {
                guard let converted = changed(text, from: layouts[source], to: layouts[target]) else { continue }
                let changedCount = zip(text, converted).reduce(into: 0) { count, pair in
                    if pair.0 != pair.1 { count += 1 }
                }
                let candidate = SelectionLayoutConversion(
                    text: converted,
                    sourceIndex: source,
                    targetIndex: target
                )
                if let current = best {
                    if changedCount > current.changed {
                        best = (candidate, changedCount)
                    }
                } else {
                    best = (candidate, changedCount)
                }
            }
        }
        return best?.conversion
    }

    private static func changed(_ text: String, from source: KeyLayout, to target: KeyLayout) -> String? {
        let converted = LayoutTextConverter(source: source, target: target).convert(text: text)
        return converted == text ? nil : converted
    }
}
