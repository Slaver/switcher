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
    private var lastFocus: AXFocusIdentity?
    private var recognizer = HotkeyRecognizer()
    private var eventTap: EventTap?
    private var tapRetryTimer: Timer?
    /// Retained for the lifetime of the command center; releasing it removes the monitor.
    private var mouseDownMonitor: Any?

    /// When non-nil, events are forwarded here (hotkey recording in Settings)
    /// instead of being treated as hotkeys or buffer input.
    private var recordingHandler: (@MainActor (KeyEvent) -> Void)?

    public init(settingsStore: SettingsStore) {
        self.settingsStore = settingsStore
    }

    // MARK: - Lifecycle

    public func start() {
        recognizer = HotkeyRecognizer(settings: settingsStore.load().hotkeys)

        // Posted on the workspace center, not NotificationCenter.default.
        // Observing the wrong center left the previous app's phrase in the buffer.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.resetBuffer(after: .applicationChanged)
            }
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.resetBuffer(after: .focusChanged)
            }
        }

        if mouseDownMonitor == nil {
            mouseDownMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.resetBuffer(after: .mouseClick)
                }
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
                let focus = AXFocusIdentity.current()
                if let focus, let lastFocus, focus.hasChanged(comparedTo: lastFocus) {
                    resetBuffer(after: .focusChanged)
                }
                buffer.record(Keystroke(
                    keyCode: event.keyCode,
                    modifiers: event.modifiers,
                    timestamp: event.timestamp
                ))
                lastFocus = buffer.isEmpty ? nil : (focus ?? lastFocus)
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
        case .convertText: convertTextFromHotkey()
        case .changeSelectionCase: changeSelectionCase(waitForFocus: false)
        }
    }

    /// The convert hotkey edits the selection when there is one, and the
    /// just-typed word otherwise.
    ///
    /// A mouse or arrow selection clears the keystroke buffer, and some editors
    /// hide the selection from Accessibility while still copying it. Case change
    /// always goes through that copy fallback; conversion has to as well, or
    /// Shift+Shift silently does nothing on a selection.
    private func convertTextFromHotkey() {
        guard !SecureInput.isActive else {
            fail("Convert text: secure input active")
            return
        }
        resetBufferIfFocusChanged()
        if textReplacement.hasNonEmptySelection || buffer.lastWord.keystrokes.isEmpty {
            convertSelectedText(waitForFocus: false, switchLayoutAfterward: true, onNoSelection: {})
        } else {
            convertJustTypedText()
        }
    }

    private func resetBufferIfFocusChanged() {
        guard let lastFocus, let current = AXFocusIdentity.current() else { return }
        if current.hasChanged(comparedTo: lastFocus) {
            resetBuffer(after: .focusChanged)
        }
    }

    private func resetBuffer(after boundary: KeystrokeBoundary) {
        buffer.reset(after: boundary)
        lastFocus = nil
        recognizer.cancelPendingSequence()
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
            resetBuffer(after: .layoutChanged)
            Self.log.info("Layout \(current.id, privacy: .public) -> \(next.id, privacy: .public)")
        } catch {
            fail("Cycle layout: \(String(describing: error))")
        }
    }

    public func convertSelectedText() {
        convertSelectedText(waitForFocus: true, switchLayoutAfterward: false, onNoSelection: nil)
    }

    /// - `waitForFocus`: menu commands wait until the status menu closes and the
    ///   previous app is focused again. Hotkeys run immediately.
    /// - `switchLayoutAfterward`: the convert hotkey selects the layout the text
    ///   was converted into, so a repeat press cycles the same selection.
    /// - `onNoSelection`: called when neither Accessibility nor the clipboard has
    ///   a selection. The hotkey passes an empty handler so a bare caret does not
    ///   beep; the menu leaves it nil and reports failure.
    private func convertSelectedText(
        waitForFocus: Bool,
        switchLayoutAfterward: Bool,
        onNoSelection: (@MainActor () -> Void)?
    ) {
        guard !SecureInput.isActive else {
            fail("Convert selection: secure input active")
            return
        }
        let pairs = enabledLayouts()
        guard pairs.count >= 2 else {
            fail("Convert selection: no source/target layout available")
            return
        }
        let layouts = pairs.map(\.layout)
        let preferredSourceIndex = inputSources.current.flatMap { current in
            pairs.firstIndex { $0.source.id == current.id }
        }
        let chosenTargetID = LayoutTargetBox()

        replaceSelectedText(
            waitForFocus: waitForFocus,
            transform: { text in
                guard let choice = SelectionLayoutConversion.best(
                    for: text,
                    layouts: layouts,
                    preferredSourceIndex: preferredSourceIndex
                ) else {
                    return text
                }
                chosenTargetID.value = pairs[choice.targetIndex].source.id
                return choice.text
            },
            onSuccess: { [weak self] in
                guard let self else { return }
                // The caret is no longer inside the tracked keystroke run.
                self.resetBuffer(after: .focusChanged)
                guard switchLayoutAfterward, let targetID = chosenTargetID.value,
                      let target = self.inputSources.sources.first(where: { $0.id == targetID }) else {
                    return
                }
                do {
                    _ = try self.inputSources.select(target)
                } catch {
                    self.fail("Convert selection: \(String(describing: error))")
                }
            },
            onNoSelection: onNoSelection
        )
    }

    private func enabledLayouts() -> [(source: InputSource, layout: KeyLayout)] {
        inputSources.sources.compactMap { source in
            guard let layout = keyLayout(for: source) else { return nil }
            return (source, layout)
        }
    }

    public func changeSelectionCase() {
        changeSelectionCase(waitForFocus: true)
    }

    private func changeSelectionCase(waitForFocus: Bool) {
        guard !SecureInput.isActive else {
            fail("Change selection case: secure input active")
            return
        }
        let transformer = LetterCaseTransformer()
        replaceSelectedText(waitForFocus: waitForFocus, transform: { transformer.transform($0, using: .toggled) })
    }

    /// Tries direct Accessibility replacement first, then falls back to a
    /// copy/transform/paste round-trip for apps that don't expose AX selection.
    ///
    /// Menu commands pass `waitForFocus` so the work runs after the status menu
    /// closes and the previously focused app regains focus. Hotkeys do not wait.
    private func replaceSelectedText(
        waitForFocus: Bool,
        transform: @escaping @Sendable (String) -> String,
        onSuccess: (@MainActor () -> Void)? = nil,
        onNoSelection: (@MainActor () -> Void)? = nil
    ) {
        let apply = {
            self.applySelectionReplacement(transform: transform, onSuccess: onSuccess, onNoSelection: onNoSelection)
        }
        if waitForFocus {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(250))
                apply()
            }
        } else {
            apply()
        }
    }

    private func applySelectionReplacement(
        transform: @escaping @Sendable (String) -> String,
        onSuccess: (@MainActor () -> Void)?,
        onNoSelection: (@MainActor () -> Void)?
    ) {
        do {
            _ = try textReplacement.replaceSelectedText { transform($0) }
            onSuccess?()
        } catch TextReplacementError.secureInputActive {
            fail("Secure input active")
        } catch TextReplacementError.noSelection {
            fallbackToClipboard(transform: transform, onSuccess: onSuccess, onFailure: onNoSelection)
        } catch {
            Self.log.info("AX selection replace failed (\(String(describing: error), privacy: .public)); falling back to clipboard")
            fallbackToClipboard(transform: transform, onSuccess: onSuccess, onFailure: nil)
        }
    }

    /// `onFailure` replaces the beep when the caller knows an empty selection is
    /// not an error (the convert hotkey probing an editor that hides AX text).
    private func fallbackToClipboard(
        transform: @escaping @Sendable (String) -> String,
        onSuccess: (@MainActor () -> Void)?,
        onFailure: (@MainActor () -> Void)?
    ) {
        SyntheticTextInserter.replaceSelectedText(using: transform) { [weak self] success in
            guard let self else { return }
            if success {
                Self.log.info("Clipboard selection replacement succeeded")
                onSuccess?()
            } else if let onFailure {
                onFailure()
            } else {
                self.fail("Selection replacement failed")
            }
        }
    }

    public func convertJustTypedText() {
        guard !SecureInput.isActive else {
            fail("Convert text: secure input active")
            return
        }
        resetBufferIfFocusChanged()
        guard let conversion = layoutConversion() else {
            fail("Convert text: no source/target layout available")
            return
        }

        // Convert only the last word of the phrase still being typed. A space
        // or a pause of a couple of seconds ends that phrase, so an earlier
        // field — including one in another app — is left untouched. A space
        // typed right after the word is deleted together with it and
        // re-inserted after the replacement, preserving the caret.
        //
        // The buffer is intentionally kept across conversions: it holds physical
        // key codes, so a repeat double-shift re-interprets the same word in the
        // next layout in the cycle (the layout was switched after the last run).
        let (keys, trailingSeparatorCount) = buffer.lastWord
        let wordCount = keys.count

        guard wordCount > 0 else {
            Self.log.debug("Convert text: no recently typed text")
            return
        }

        let convertedWord = conversion.converter.convert(keystrokes: keys)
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

        // Switch the input source to the converted layout so continued typing is
        // in the right language. A repeat double-shift then targets the next
        // layout in the cycle.
        do {
            _ = try inputSources.select(conversion.target)
        } catch {
            fail("Convert text: \(String(describing: error))")
            return
        }
        Self.log.info("Converted \(wordCount) keystrokes -> \(replacement, privacy: .public); layout \(conversion.source.id, privacy: .public) -> \(conversion.target.id, privacy: .public)")
    }

    // MARK: - Helpers

    private func fail(_ message: String) {
        Self.log.error("\(message, privacy: .public)")
        NSSound.beep()
    }

    /// The current source, the next layout in the cycle, and a converter between
    /// them. The target input source is retained so the caller can select it after
    /// a conversion (continued typing then uses the converted layout).
    private func layoutConversion() -> LayoutConversion? {
        guard let source = inputSources.current,
              let target = inputSources.next(after: source),
              let sourceLayout = keyLayout(for: source),
              let targetLayout = keyLayout(for: target) else {
            return nil
        }
        return LayoutConversion(
            source: source,
            target: target,
            converter: LayoutTextConverter(source: sourceLayout, target: targetLayout)
        )
    }

    private func keyLayout(for source: InputSource) -> KeyLayout? {
        (try? inputSources.translator(for: source))?.makeKeyLayout()
    }
}

/// A layout-cycle step: the layout to convert from, the layout to convert to
/// (and select afterwards), and the converter between them.
private struct LayoutConversion: Sendable {
    let source: InputSource
    let target: InputSource
    let converter: LayoutTextConverter
}

/// The layout a selection conversion picked, written from the transform and read
/// after the replacement succeeds. A class so the sendable transform can publish
/// the choice without capturing `CommandCenter`.
private final class LayoutTargetBox: @unchecked Sendable {
    var value: String?
}
