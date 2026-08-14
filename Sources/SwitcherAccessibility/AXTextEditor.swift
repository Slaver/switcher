import ApplicationServices
import SwitcherCore

/// The Accessibility-backed `TextEditor`. Stateless: every access re-resolves the
/// focused element through the system-wide AX object and checks attribute
/// settability before writing, so unsupported controls fail without side effects.
public struct AXTextEditor: TextEditor {
    public init() {}

    private var focusedElement: AXUIElement? {
        let systemWide = AXUIElementCreateSystemWide()
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &value) == .success,
              let value else {
            return nil
        }
        guard CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    public var selectedText: String? {
        guard let element = focusedElement else { return nil }
        return stringValue(of: kAXSelectedTextAttribute, in: element)
    }

    public var selectionLocation: Int? { selectionRange?.location }
    public var selectionLength: Int? { selectionRange?.length }

    @discardableResult
    public func selectRange(location: Int, length: Int) -> Bool {
        guard let element = focusedElement else { return false }
        var range = CFRange(location: location, length: length)
        guard let axValue = AXValueCreate(.cfRange, &range) else { return false }
        return AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, axValue) == .success
    }

    @discardableResult
    public func replaceSelectedText(with text: String) -> Bool {
        guard let element = focusedElement else { return false }

        if isSettable(kAXSelectedTextAttribute, in: element) {
            return AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, text as CFString) == .success
        }
        if isSettable(kAXValueAttribute, in: element) {
            return AXUIElementSetAttributeValue(element, kAXValueAttribute as CFString, text as CFString) == .success
        }
        return false
    }

    // MARK: - Helpers

    private var selectionRange: CFRange? {
        guard let element = focusedElement else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &value) == .success,
              let value,
              CFGetTypeID(value) == AXValueGetTypeID() else {
            return nil
        }
        let axValue = value as! AXValue
        var range = CFRange(location: 0, length: 0)
        guard AXValueGetValue(axValue, .cfRange, &range) else { return nil }
        return range
    }

    private func stringValue(of attribute: String, in element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value else {
            return nil
        }
        return value as? String
    }

    private func isSettable(_ attribute: String, in element: AXUIElement) -> Bool {
        var settable: DarwinBoolean = false
        guard AXUIElementIsAttributeSettable(element, attribute as CFString, &settable) == .success else {
            return false
        }
        return settable.boolValue
    }
}
