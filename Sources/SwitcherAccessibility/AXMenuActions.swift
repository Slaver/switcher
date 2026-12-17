import AppKit
import ApplicationServices

/// Performs standard Edit menu actions (`Copy`, `Paste`) on the frontmost
/// application through its Accessibility menu bar.
///
/// Unlike synthetic `Cmd+C` / `Cmd+V` key events, pressing a menu item via AX
/// is independent of the active keyboard layout (works on Cyrillic layouts such
/// as Russian/Belarusian) and immune to held hotkey modifiers.
public enum AXMenuActions {
    public enum ActionResult: Equatable, Sendable {
        /// The matching menu item was found, enabled, and pressed successfully.
        case performed
        /// A matching menu item was found, but it is disabled (for example
        /// Paste on a read-only web selection).
        case disabled
        /// No matching menu item was found or `AXPress` failed.
        case unavailable
    }

    /// Triggers the frontmost application's plain `⌘C` (Copy) menu item.
    @discardableResult
    public static func performCopy() -> ActionResult {
        performMenuCommand(cmdChar: "C")
    }

    /// Triggers the frontmost application's plain `⌘V` (Paste) menu item.
    @discardableResult
    public static func performPaste() -> ActionResult {
        performMenuCommand(cmdChar: "V")
    }

    /// Pure matching rule for a menu item's AX shortcut attributes, exposed for
    /// unit testing without a live Accessibility server.
    public static func matchesPlainCommandShortcut(
        targetChar: String,
        cmdChar: String?,
        modifiers: UInt32?,
        virtualKey: UInt32?,
        glyph: UInt32?
    ) -> Bool {
        guard let cmdChar, !cmdChar.isEmpty, cmdChar.uppercased() == targetChar.uppercased() else {
            return false
        }
        // kAXMenuItemModifierNone (0) means Command only — no Shift, Option,
        // Control, and not kAXMenuItemModifierNoCommand (1 << 3).
        guard (modifiers ?? 0) == 0 else { return false }
        guard (virtualKey ?? 0) == 0 else { return false }
        guard (glyph ?? 0) == 0 else { return false }
        return true
    }

    // MARK: - Accessibility lookup

    private static func performMenuCommand(cmdChar: String) -> ActionResult {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else {
            return .unavailable
        }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)

        guard let menuBar = elementValue(of: kAXMenuBarAttribute, in: app) else {
            return .unavailable
        }
        let menuBarItems = elementsValue(of: kAXChildrenAttribute, in: menuBar)
        guard menuBarItems.count > 1 else { return .unavailable }

        var sawDisabledMatch = false

        // Skip index 0 (Apple menu). Copy/Paste live as direct items inside a
        // top-level menu (Edit), so we intentionally avoid recursing into deep
        // submenus like Bookmarks or History.
        for menuBarItem in menuBarItems.dropFirst() {
            for menu in elementsValue(of: kAXChildrenAttribute, in: menuBarItem) {
                for item in elementsValue(of: kAXChildrenAttribute, in: menu) {
                    guard matchesPlainCommandShortcut(
                        targetChar: cmdChar,
                        cmdChar: stringValue(of: kAXMenuItemCmdCharAttribute, in: item),
                        modifiers: uint32Value(of: kAXMenuItemCmdModifiersAttribute, in: item),
                        virtualKey: uint32Value(of: kAXMenuItemCmdVirtualKeyAttribute, in: item),
                        glyph: uint32Value(of: kAXMenuItemCmdGlyphAttribute, in: item)
                    ) else {
                        continue
                    }

                    if boolValue(of: kAXEnabledAttribute, in: item) == false {
                        sawDisabledMatch = true
                        continue
                    }

                    if AXUIElementPerformAction(item, kAXPressAction as CFString) == .success {
                        return .performed
                    }
                    return .unavailable
                }
            }
        }

        return sawDisabledMatch ? .disabled : .unavailable
    }

    private static func elementValue(of attribute: String, in element: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value,
              CFGetTypeID(value) == AXUIElementGetTypeID() else {
            return nil
        }
        return (value as! AXUIElement)
    }

    private static func elementsValue(of attribute: String, in element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let array = value as? [Any] else {
            return []
        }
        let expectedTypeID = AXUIElementGetTypeID()
        return array.compactMap { item in
            let ref = item as CFTypeRef
            guard CFGetTypeID(ref) == expectedTypeID else { return nil }
            return (ref as! AXUIElement)
        }
    }

    private static func stringValue(of attribute: String, in element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value else {
            return nil
        }
        return value as? String
    }

    private static func uint32Value(of attribute: String, in element: AXUIElement) -> UInt32? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let number = value as? NSNumber else {
            return nil
        }
        return number.uint32Value
    }

    private static func boolValue(of attribute: String, in element: AXUIElement) -> Bool? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let number = value as? NSNumber else {
            return nil
        }
        return number.boolValue
    }
}
