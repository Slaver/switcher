/// The user-configurable application state: the ordered keyboard layouts (as
/// stable source IDs, never localized names) and the hotkeys.
public struct AppSettings: Codable, Equatable, Sendable {
    public var layoutOrder: [String]
    public var hotkeys: HotkeySettings

    public init(layoutOrder: [String] = [], hotkeys: HotkeySettings = HotkeySettings()) {
        self.layoutOrder = layoutOrder
        self.hotkeys = hotkeys
    }

    public enum ValidationError: Error, Equatable, Sendable {
        case duplicateHotkey
        case duplicateLayoutID
    }

    /// Rejects configurations that cannot be represented unambiguously: two
    /// commands must not share one hotkey, and a layout ID must appear once.
    public func validate() throws {
        let hotkeys = [hotkeys.cycleLayout, hotkeys.convertText, hotkeys.changeSelectionCase]
        if Set(hotkeys).count != hotkeys.count {
            throw ValidationError.duplicateHotkey
        }
        if Set(layoutOrder).count != layoutOrder.count {
            throw ValidationError.duplicateLayoutID
        }
    }
}
