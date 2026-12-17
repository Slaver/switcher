import AppKit
import SwiftUI
import SwitcherAccessibility
import SwitcherCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem?
    private var commandCenter: CommandCenter?
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private let settingsStore = SettingsStore()
    private let onboardingDefaultsKey = "switcher.onboardingShown"

    func applicationDidFinishLaunching(_ notification: Notification) {
        let commandCenter = CommandCenter(settingsStore: settingsStore)
        self.commandCenter = commandCenter
        commandCenter.start()

        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let accessibilityLabel = String(localized: "status.tooltip", defaultValue: "Switcher")
        if let button = statusItem.button {
            // SF Symbols are vector, so the glyph stays crisp on Retina, and it
            // is a template image, so the system tints it for light/dark menu bar.
            button.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: accessibilityLabel)
            button.imagePosition = .imageOnly
            // Intentionally leave `button.toolTip` unset: AppKit's NSToolTipManager
            // can orphan NSStatusBarButton tooltips at the current cursor position
            // across all windows until the status item is clicked again.
        }
        statusItem.menu = buildMenu()
        self.statusItem = statusItem

        showOnboardingIfNeeded()
    }

    // MARK: - Menu

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()

        menu.addItem(item(String(localized: "menu.switchLayout", defaultValue: "Switch Layout"), action: #selector(cycleLayout)))
        menu.addItem(item(String(localized: "menu.convertSelected", defaultValue: "Convert Selected Text"), action: #selector(convertSelectedText)))
        menu.addItem(item(String(localized: "menu.changeCase", defaultValue: "Change Selection Case"), action: #selector(changeSelectionCase)))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "menu.settings", defaultValue: "Settings…"), action: #selector(openSettings), keyEquivalent: ","))
        menu.addItem(.separator())

        let quit = NSMenuItem(title: String(localized: "menu.quit", defaultValue: "Quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)

        return menu
    }

    private func item(_ title: String, action: Selector, keyEquivalent: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        item.target = self
        return item
    }

    // MARK: - Menu actions (thin forwards to the command layer)

    @objc private func cycleLayout() { commandCenter?.cycleLayout() }
    @objc private func convertSelectedText() { commandCenter?.convertSelectedText() }
    @objc private func changeSelectionCase() { commandCenter?.changeSelectionCase() }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let model = SettingsViewModel(
                settingsStore: settingsStore,
                commandCenter: commandCenter
            ) { [weak self] _ in
                self?.commandCenter?.reloadSettings()
            }
            let hosting = NSHostingController(rootView: SettingsView(model: model))
            let window = NSWindow(contentViewController: hosting)
            window.title = String(localized: "window.settingsTitle", defaultValue: "Switcher Settings")
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            settingsWindow = window
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        updateActivationPolicy()
    }

    // MARK: - Onboarding

    /// Shows the setup window on first run, and again on any later launch while
    /// a required permission is still missing (the user can dismiss with Done).
    private func showOnboardingIfNeeded() {
        let firstRun = !UserDefaults.standard.bool(forKey: onboardingDefaultsKey)
        if firstRun {
            UserDefaults.standard.set(true, forKey: onboardingDefaultsKey)
        }

        let permissionsMissing = !AccessibilityPermission.isTrusted || !InputMonitoring.isGranted
        guard firstRun || permissionsMissing else { return }

        let model = OnboardingViewModel()
        let hosting = NSHostingController(rootView: OnboardingView(model: model) { [weak self] in
            self?.onboardingWindow?.close()
        })
        let window = NSWindow(contentViewController: hosting)
        window.title = String(localized: "window.onboardingTitle", defaultValue: "Switcher Setup")
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        onboardingWindow = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        updateActivationPolicy()
    }

    // MARK: - Window management

    /// While a window is open, present the app as a regular app (Dock icon and
    /// Cmd-Tab presence) so its window can be found again after switching away.
    /// With no window open, revert to a pure menu-bar agent.
    ///
    /// `closing` is excluded: during `windowWillClose` that window is still
    /// visible, but it is about to go away. The policy must be updated then,
    /// while a window still exists. Calling `setActivationPolicy(.accessory)`
    /// on a later turn, after the last window has closed, terminates the app.
    private func updateActivationPolicy(closing: NSWindow? = nil) {
        let hasVisibleWindow = [settingsWindow, onboardingWindow].contains { window in
            guard let window, window !== closing else { return false }
            return window.isVisible
        }
        NSApp.setActivationPolicy(hasVisibleWindow ? .regular : .accessory)
    }

    func windowWillClose(_ notification: Notification) {
        updateActivationPolicy(closing: notification.object as? NSWindow)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
