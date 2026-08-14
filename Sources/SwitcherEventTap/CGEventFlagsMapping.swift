import CoreGraphics
import SwitcherCore

/// Maps Core Graphics modifier flags onto the domain modifier set.
func keyboardModifiers(from flags: CGEventFlags) -> KeyboardModifiers {
    var result: KeyboardModifiers = []
    if flags.contains(.maskControl) { result.insert(.control) }
    if flags.contains(.maskShift) { result.insert(.shift) }
    if flags.contains(.maskAlternate) { result.insert(.option) }
    if flags.contains(.maskCommand) { result.insert(.command) }
    if flags.contains(.maskSecondaryFn) { result.insert(.function) }
    return result
}

/// Tag applied to synthetic events the app injects (for example text
/// replacement), so the event tap can ignore them and avoid recursion.
public enum SyntheticEventTag {
    /// The sentinel written into `CGEventField.eventSourceUserData`.
    public static let value: Int64 = 0x5357_4954 // "SWIT"
}
