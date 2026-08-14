@preconcurrency import ApplicationServices
import AppKit

/// Accessibility (AX) trust status. The event tap itself is listen-only and does
/// not require trust, but Phase 4 text replacement and the Phase 5 permission UI
/// do.
public enum AccessibilityPermission {
    public static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// Asks the system to prompt the user for Accessibility permission if it is
    /// not already granted. The prompt appears at most once per install; after
    /// that macOS stops re-prompting, so always offer `openSystemSettings()` too.
    public static func request() {
        let options: [CFString: Any] = [
            kAXTrustedCheckOptionPrompt.takeUnretainedValue(): kCFBooleanTrue as Any,
        ]
        _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    /// Opens the Accessibility pane in System Settings. This is navigation to a
    /// documented privacy pane, not automation of it.
    public static func openSystemSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
