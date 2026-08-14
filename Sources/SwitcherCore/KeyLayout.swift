/// Maps physical key codes to the characters a keyboard layout produces, both
/// unshifted and shifted. Phase 2 populates this from
/// `kTISPropertyUnicodeKeyLayoutData`; the domain layer only consumes it.
///
/// Dead keys and option-modified characters are intentionally out of scope here;
/// they are handled by the system adapter in Phase 2.
public struct KeyLayout: Equatable, Sendable {
    /// The characters a single physical key produces in one shift state.
    public struct KeyEntry: Equatable, Sendable {
        public let unshifted: Character?
        public let shifted: Character?

        public init(unshifted: Character?, shifted: Character?) {
            self.unshifted = unshifted
            self.shifted = shifted
        }
    }

    private let entries: [PhysicalKeyCode: KeyEntry]

    public init(entries: [PhysicalKeyCode: KeyEntry]) {
        self.entries = entries
    }

    public var isEmpty: Bool { entries.isEmpty }

    public func entry(for keyCode: PhysicalKeyCode) -> KeyEntry? {
        entries[keyCode]
    }

    public func character(for keyCode: PhysicalKeyCode, shifted: Bool) -> Character? {
        guard let entry = entries[keyCode] else { return nil }
        return shifted ? entry.shifted : entry.unshifted
    }

    /// Reverse lookup: the physical key and shift state that produce `character`.
    /// Prefers an unshifted match so lowercase letters resolve deterministically.
    public func keyCode(for character: Character) -> (keyCode: PhysicalKeyCode, shifted: Bool)? {
        for (keyCode, entry) in entries where entry.unshifted == character {
            return (keyCode, false)
        }
        for (keyCode, entry) in entries where entry.shifted == character {
            return (keyCode, true)
        }
        return nil
    }
}
