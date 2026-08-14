import Carbon
import Foundation
import SwitcherCore

/// Translates physical key codes to Unicode using a keyboard layout's `uchr`
/// data through `UCKeyTranslate`, and builds the domain `KeyLayout` that the
/// pure conversion layer consumes.
///
/// The `uchr` bytes are copied here so the translator keeps an independent
/// lifetime and never depends on the borrowed `kTISPropertyUnicodeKeyLayoutData`
/// pointer staying valid.
///
/// Like the Carbon APIs it wraps (`UCKeyTranslate`, `LMGetKbdType`), a translator
/// is not thread-safe; use it from a single thread or a serial queue.
public struct KeyboardLayoutTranslator {
    private let uchrData: Data
    private let keyboardType: UInt32
    private let sourceID: String

    init(uchrData: Data, keyboardType: UInt8, sourceID: String) {
        self.uchrData = uchrData
        self.keyboardType = UInt32(keyboardType)
        self.sourceID = sourceID
    }

    /// Translates one physical key into the characters it produces, preserving
    /// modifier and dead-key state. Returns an empty string when the key
    /// produces no characters (for example a dead key that only changes state).
    public func translate(
        keyCode: PhysicalKeyCode,
        modifiers: KeyboardModifiers,
        capsLock: Bool = false,
        deadKeyState: inout UInt32
    ) -> String {
        translate(
            keyCode: keyCode,
            modifierState: Self.ucModifierState(modifiers, capsLock: capsLock),
            keyAction: UInt16(kUCKeyActionDown),
            options: 0,
            deadKeyState: &deadKeyState
        )
    }

    /// Builds the simplified unshifted/shifted map used by `LayoutTextConverter`.
    /// Iterates the ADB key-code range and uses the display action with dead-key
    /// handling disabled so each key yields its base character.
    public func makeKeyLayout() -> KeyLayout {
        var entries: [PhysicalKeyCode: KeyLayout.KeyEntry] = [:]
        entries.reserveCapacity(128)

        for rawCode: UInt16 in 0..<128 {
            let keyCode = PhysicalKeyCode(rawValue: rawCode)
            var unshiftedDead: UInt32 = 0
            var shiftedDead: UInt32 = 0

            let unshifted = translate(
                keyCode: keyCode,
                modifierState: Self.ucModifierState([], capsLock: false),
                keyAction: UInt16(kUCKeyActionDisplay),
                options: UInt32(kUCKeyTranslateNoDeadKeysMask),
                deadKeyState: &unshiftedDead
            ).first

            let shifted = translate(
                keyCode: keyCode,
                modifierState: Self.ucModifierState(.shift, capsLock: false),
                keyAction: UInt16(kUCKeyActionDisplay),
                options: UInt32(kUCKeyTranslateNoDeadKeysMask),
                deadKeyState: &shiftedDead
            ).first

            if unshifted != nil || shifted != nil {
                entries[keyCode] = KeyLayout.KeyEntry(unshifted: unshifted, shifted: shifted)
            }
        }

        return KeyLayout(entries: entries)
    }

    /// Maps the domain modifier set onto the bit layout `UCKeyTranslate` expects
    /// (`(EventRecord.modifiers >> 8) & 0xFF`): command=bit 0, shift=bit 1,
    /// caps lock=bit 2, option=bit 3, control=bit 4.
    static func ucModifierState(_ modifiers: KeyboardModifiers, capsLock: Bool) -> UInt32 {
        var state: UInt32 = 0
        if modifiers.contains(.command) { state |= 1 << 0 }
        if modifiers.contains(.shift) { state |= 1 << 1 }
        if capsLock { state |= 1 << 2 }
        if modifiers.contains(.option) { state |= 1 << 3 }
        if modifiers.contains(.control) { state |= 1 << 4 }
        return state
    }

    private func translate(
        keyCode: PhysicalKeyCode,
        modifierState: UInt32,
        keyAction: UInt16,
        options: UInt32,
        deadKeyState: inout UInt32
    ) -> String {
        uchrData.withUnsafeBytes { rawBuffer in
            guard let base = rawBuffer.baseAddress else { return "" }
            let layout = base.assumingMemoryBound(to: UCKeyboardLayout.self)

            var unicode = [UniChar](repeating: 0, count: 16)
            var actualLength: Int = 0

            let status = UCKeyTranslate(
                layout,
                keyCode.rawValue,
                keyAction,
                modifierState,
                keyboardType,
                options,
                &deadKeyState,
                unicode.count,
                &actualLength,
                &unicode
            )

            guard status == noErr else { return "" }
            let units = Array(unicode.prefix(Int(actualLength)))
            return String(decoding: units, as: UTF16.self)
        }
    }
}
