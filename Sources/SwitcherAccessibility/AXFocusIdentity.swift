import AppKit
import ApplicationServices

/// Snapshot of the currently focused application, window, and UI element.
///
/// Comparing two snapshots detects window switches within the same app
/// (`Cmd+~`, Mission Control, Stage Manager, spaces, modal sheets) and focus
/// moves between fields even when `NSWorkspace.didActivateApplicationNotification`
/// does not fire.
public struct AXFocusIdentity: @unchecked Sendable {
    public let pid: pid_t
    private let window: AXUIElement?
    private let element: AXUIElement?

    public static func current() -> AXFocusIdentity? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else {
            return nil
        }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.1)
        let window = elementValue(of: kAXFocusedWindowAttribute, in: app)

        let systemWide = AXUIElementCreateSystemWide()
        let element = elementValue(of: kAXFocusedUIElementAttribute, in: systemWide)

        return AXFocusIdentity(pid: pid, window: window, element: element)
    }

    /// Returns `true` when focus moved to a different process, window, or
    /// focused UI element. Transient `nil` reads on the same process are
    /// ignored so a briefly busy app does not drop the buffer mid-word.
    public func hasChanged(comparedTo previous: AXFocusIdentity) -> Bool {
        if pid != previous.pid { return true }
        if let prevWindow = previous.window, let currWindow = window, !CFEqual(prevWindow, currWindow) {
            return true
        }
        if let prevElement = previous.element, let currElement = element, !CFEqual(prevElement, currElement) {
            return true
        }
        return false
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
}
