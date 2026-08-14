import AppKit
import CoreGraphics

/// Input Monitoring (listen-event) trust status. A passive `CGEventTap` needs
/// this permission before the system delivers keyboard events; macOS exposes it
/// through the `CGPreflightListenEventAccess` / `CGRequestListenEventAccess`
/// pair (macOS 10.15+), not through Accessibility trust.
public enum InputMonitoring {
    public static var isGranted: Bool {
        CGPreflightListenEventAccess()
    }

    /// Asks the system to prompt for Input Monitoring permission. The prompt is
    /// shown at most once per app install; subsequent calls return the current
    /// status without re-prompting, so the UI always offers a Settings path too.
    @discardableResult
    public static func request() -> Bool {
        CGRequestListenEventAccess()
    }

    /// Opens the Input Monitoring pane in System Settings. This is navigation to
    /// a documented privacy pane, not automation of it.
    public static func openSystemSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
