import AppKit
import os
import SwitcherAccessibility
import SwitcherCore
import SwitcherEventTap
import SwitcherInputSources

/// A snapshot of the live permission and tap state, shown in the Diagnostics
/// menu so a silent failure is never invisible.
public struct CommandDiagnostics: Sendable {
    public let inputMonitoringGranted: Bool
    public let accessibilityGranted: Bool
    public let eventTapActive: Bool
    public let layoutCount: Int
    public let layoutNames: [String]
}

/// The single command layer shared by menu actions and hotkeys. All business
/// logic lives here; the menu and the event tap only forward to it.
@MainActor
public final class CommandCenter {
    private static let log = Logger(subsystem: "com.switcher.menuapp", category: "commands")

    private let settingsStore: SettingsStore
    private let inputSources = InputSourceController()
    private let textReplacement = TextReplacementService(
        editor: AXTextEditor(),
        isSecureInputActive: { SecureInput.isActive }
    )

    private var buffer = KeystrokeBuffer()
    private var recognizer = HotkeyRecognizer()
    private var eventTap: EventTap?
    private var tapRetryTimer: Timer?

    /// When non-nil, events are forwarded here (hotkey recording in Settings)
    /// instead of being treated as hotkeys or buffer input.
    private var recordingHandler: (@MainActor (KeyEvent) -> Void)?

    public init(settingsStore: SettingsStore) {
        self.settingsStore = settingsStore
    }

    // MARK: - Lifecycle

    public func start() {
        recognizer = HotkeyRecognizer(settings: settingsStore.load().hotkeys)

        NotificationCenter.default.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.resetBuffer(after: .applicationChanged)
            }
        }

        // Retry the tap whenever we come to the foreground: granting Input
        // Monitoring in System Settings deactivates us, then the user returns.
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshEventTap()
            }
        }

        refreshEventTap()

        // Safety net: if the permission is granted later without a foreground
        // transition, poll cheaply until the tap exists.
        let timer = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshEventTap()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        tapRetryTimer = timer
    }

    public func reloadSettings() {
        recognizer = HotkeyRecognizer(settings: settingsStore.load().hotkeys)
    }

    /// Routes subsequent key events to `handler` (used by the Settings hotkey
    /// recorder). Pass `nil` to resume normal hotkey handling.
    public func setRecordingHandler(_ handler: (@MainActor (KeyEvent) -> Void)?) {
        recordingHandler = handler
    }

    public var diagnostics: CommandDiagnostics {
        CommandDiagnostics(
            inputMonitoringGranted: InputMonitoring.isGranted,
            accessibilityGranted: AccessibilityPermission.isTrusted,
            eventTapActive: eventTap?.isActive ?? false,
            layoutCount: inputSources.sources.count,
            layoutNames: inputSources.sources.map(\.localizedName)
        )
    }

    /// Creates the event tap once Input Monitoring is granted. The tap fails to
    /// build (returns `nil`) until then, so this is also called periodically and
    /// on foregrounding until it succeeds.
    private func refreshEventTap() {
        guard eventTap == nil else { return }
        guard InputMonitoring.isGranted else { return }
        eventTap = EventTap { [weak self] event in
            Task { @MainActor in
                self?.handle(event)
            }
        }
        if eventTap == nil {
            Self.log.error("Event tap creation failed despite Input Monitoring")
        } else {
            Self.log.info("Event tap installed")
        }
    }

    // MARK: - Event handling

    private func handle(_ event: KeyEvent) {
        if let recordingHandler {
            recordingHandler(event)
            return
        }

        guard !SecureInput.isActive else {
            resetBuffer(after: .secureInput)
            return
        }

        switch event.kind {
        case .keyDown:
            if PhysicalKeyCode.returnKeyCodes.contains(event.keyCode) {
                resetBuffer(after: .carriageReturn)
            } else if !PhysicalKeyCode.modifierKeyCodes.contains(event.keyCode) {
                buffer.record(Keystroke(keyCode: event.keyCode, modifiers: event.modifiers))
            }
        default:
            break
        }

        if let command = recognizer.process(event) {
            run(command)
        }
    }

    private func run(_ command: HotkeyCommand) {
        switch command {
        case .cycleLayout: cycleLayout()
        case .convertText: convertJustTypedText()
        case .changeSelectionCase: changeSelectionCase()
        }
    }

    private func resetBuffer(after boundary: KeystrokeBoundary) {
        buffer.reset(after: boundary)
    }

    // MARK: - Commands (menu items and hotkeys both reach these)

    public func cycleLayout() {
        guard inputSources.sources.count >= 2 else {
            fail("Cycle layout needs at least two enabled layouts (have \(inputSources.sources.count))")
            return
        }
        guard let current = inputSources.current else {
            fail("Cycle layout: current input source is not an enabled keyboard layout")
            return
        }
        guard let next = inputSources.next(after: current) else {
            fail("Cycle layout: no next layout")
            return
        }
        do {
            _ = try inputSources.select(next)
            Self.log.info("Layout \(current.id, privacy: .public) -> \(next.id, privacy: .public)")
        } catch {
            fail("Cycle layout: \(String(describing: error))")
        }
    }

    public func convertSelectedText() {
        guard !SecureInput.isActive else {
            fail("Convert selection: secure input active")
            return
        }
        guard let (source, target) = sourceAndTargetLayouts() else {
            fail("Convert selection: no source/target layout available")
            return
        }
        let converter = LayoutTextConverter(source: source, target: target)
        replaceSelectedText { converter.convert(text: $0) }
    }

    public func changeSelectionCase() {
        guard !SecureInput.isActive else {
            fail("Change selection case: secure input active")
            return
        }
        let transformer = LetterCaseTransformer()
        replaceSelectedText { transformer.transform($0, using: .toggled) }
    }

    /// Tries direct Accessibility replacement first, then falls back to a
    /// copy/transform/paste round-trip for apps that don't expose AX selection.
    ///
    /// The work is delayed briefly so a menu-triggered command runs after the
    /// status-menu closes and the previously-focused app regains focus.
    private func replaceSelectedText(_ transform: @escaping @Sendable (String) -> String) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))

            do {
                _ = try textReplacement.replaceSelectedText { transform($0) }
            } catch TextReplacementError.secureInputActive {
                fail("Secure input active")
            } catch {
                Self.log.info("AX selection replace failed (\(String(describing: error), privacy: .public)); falling back to clipboard")
                SyntheticTextInserter.replaceSelectedText(using: transform) { [weak self] success in
                    guard let self else { return }
                    if success {
                        Self.log.info("Clipboard selection replacement succeeded")
                    } else {
                        self.fail("Selection replacement failed")
                    }
                }
            }
        }
    }

    public func convertJustTypedText() {
        guard !SecureInput.isActive else {
            fail("Convert text: secure input active")
            return
        }
        guard let (source, target) = sourceAndTargetLayouts() else {
            fail("Convert text: no source/target layout available")
            return
        }
        let converter = LayoutTextConverter(source: source, target: target)

        // Convert only the last word; earlier words and any separator before it
        // stay untouched. A space typed right after the word is deleted together
        // with it and re-inserted after the replacement, preserving the caret.
        let (keys, trailingSeparatorCount) = buffer.lastWord
        let wordCount = keys.count
        buffer = KeystrokeBuffer()

        guard wordCount > 0 else {
            Self.log.debug("Convert text: no recently typed text")
            return
        }

        let convertedWord = converter.convert(keystrokes: keys)
        guard !convertedWord.isEmpty else {
            fail("Convert text: produced empty replacement for \(wordCount) keystrokes")
            return
        }

        let replacement = convertedWord + String(repeating: " ", count: trailingSeparatorCount)
        let deleteCount = wordCount + trailingSeparatorCount

        // Synthetic Backspace + paste: robust across editors that don't expose
        // an AX selection range (Chromium, web views, etc.).
        guard SyntheticTextInserter.replaceJustTyped(with: replacement, deleteCharacterCount: deleteCount) else {
            fail("Convert text: synthetic replacement failed")
            return
        }
        Self.log.info("Converted \(wordCount) keystrokes -> \(replacement, privacy: .public)")
    }

    // MARK: - Helpers

    private func fail(_ message: String) {
        Self.log.error("\(message, privacy: .public)")
        NSSound.beep()
    }

    private func sourceAndTargetLayouts() -> (source: KeyLayout, target: KeyLayout)? {
        guard let current = inputSources.current,
              let next = inputSources.next(after: current),
              let source = keyLayout(for: current),
              let target = keyLayout(for: next) else {
            return nil
        }
        return (source, target)
    }

    private func keyLayout(for source: InputSource) -> KeyLayout? {
        (try? inputSources.translator(for: source))?.makeKeyLayout()
    }
}
