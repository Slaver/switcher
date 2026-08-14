public struct KeyboardModifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    public static let control = Self(rawValue: 1 << 0)
    public static let shift = Self(rawValue: 1 << 1)
    public static let option = Self(rawValue: 1 << 2)
    public static let command = Self(rawValue: 1 << 3)
    public static let function = Self(rawValue: 1 << 4)
}

public enum ModifierKey: String, Codable, Hashable, Sendable, CaseIterable {
    case control
    case shift
    case option
    case command
    case function
}

extension ModifierKey {
    /// The macOS keyboard symbol used to display the modifier in the UI.
    public var displaySymbol: String {
        switch self {
        case .control: "⌃"
        case .shift: "⇧"
        case .option: "⌥"
        case .command: "⌘"
        case .function: "fn"
        }
    }
}

extension KeyboardModifiers {
    /// The number of distinct modifiers in this set.
    public var count: Int { rawValue.nonzeroBitCount }

    public init(_ key: ModifierKey) {
        switch key {
        case .control: self = .control
        case .shift: self = .shift
        case .option: self = .option
        case .command: self = .command
        case .function: self = .function
        }
    }
}

public enum Hotkey: Codable, Equatable, Hashable, Sendable {
    /// Fires once when exactly this modifier combination becomes active.
    case modifierChord(KeyboardModifiers)

    /// Fires after repeated press/release cycles within the configured interval.
    case modifierSequence(key: ModifierKey, count: Int, maximumInterval: Duration)

    /// A short, user-facing representation, e.g. "⌃⇧" or "⇧⇧".
    public var displayString: String {
        switch self {
        case .modifierChord(let modifiers):
            return modifiers.displayString
        case .modifierSequence(let key, let count, _):
            return String(repeating: key.displaySymbol, count: max(1, count))
        }
    }
}

extension KeyboardModifiers {
    /// Display symbols in the conventional macOS order: ⌃⌥⇧⌘.
    public var displayString: String {
        let order: [ModifierKey] = [.control, .option, .shift, .command, .function]
        return order
            .filter { contains(KeyboardModifiers($0)) }
            .map(\.displaySymbol)
            .joined()
    }
}

public struct HotkeySettings: Codable, Equatable, Sendable {
    public var cycleLayout: Hotkey
    public var convertText: Hotkey
    public var changeSelectionCase: Hotkey

    public init(
        cycleLayout: Hotkey = .modifierChord([.control, .shift]),
        convertText: Hotkey = .modifierSequence(
            key: .shift,
            count: 2,
            maximumInterval: .milliseconds(350)
        ),
        changeSelectionCase: Hotkey = .modifierChord([.shift, .function])
    ) {
        self.cycleLayout = cycleLayout
        self.convertText = convertText
        self.changeSelectionCase = changeSelectionCase
    }
}
