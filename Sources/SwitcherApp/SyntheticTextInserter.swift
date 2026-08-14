import AppKit
import CoreGraphics
import SwitcherAccessibility
import SwitcherEventTap

/// Replaces text by synthesizing keyboard events (Backspace, copy, paste). This
/// is the robust path for "convert just typed" and the fallback for "convert
/// selection": it does not depend on the focused app exposing AX selection
/// attributes, which many editors and web views do not.
///
/// The clipboard is preserved before the operation and restored afterwards, and
/// every synthesized event is tagged with `SyntheticEventTag` so the app's own
/// event tap ignores it (no recursion, nothing re-buffered).
@MainActor
enum SyntheticTextInserter {
    private static let backspaceKeyCode: CGKeyCode = 51 // Delete/Backspace
    private static let vKeyCode: CGKeyCode = 9          // "V" for Cmd+V paste
    private static let cKeyCode: CGKeyCode = 8          // "C" for Cmd+C copy

    /// Guards against overlapping restores when a command fires again before a
    /// previous restore lands: only the most recent operation restores.
    private static var restoreGeneration = 0

    /// Deletes `deleteCharacterCount` characters to the left of the caret and
    /// inserts `replacement` in their place.
    static func replaceJustTyped(with replacement: String, deleteCharacterCount: Int) -> Bool {
        guard deleteCharacterCount > 0, !replacement.isEmpty else { return false }
        let snapshot = PasteboardSnapshot()

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(replacement, forType: .string)

        for _ in 0..<deleteCharacterCount {
            postKey(backspaceKeyCode, keyDown: true)
            postKey(backspaceKeyCode, keyDown: false)
        }
        postKey(vKeyCode, keyDown: true, flags: .maskCommand)
        postKey(vKeyCode, keyDown: false, flags: .maskCommand)

        restoreGeneration += 1
        let generation = restoreGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(250)) {
            guard generation == restoreGeneration else { return }
            snapshot.restore()
        }
        return true
    }

    /// Copies the current selection, transforms it, and pastes the result back.
    /// Reports success asynchronously through `completion`.
    static func replaceSelectedText(
        using transform: @escaping @Sendable (String) -> String,
        completion: @escaping @MainActor (Bool) -> Void
    ) {
        let snapshot = PasteboardSnapshot()

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        postKey(cKeyCode, keyDown: true, flags: .maskCommand)
        postKey(cKeyCode, keyDown: false, flags: .maskCommand)

        restoreGeneration += 1
        let generation = restoreGeneration

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            guard generation == restoreGeneration else { return }

            guard let selected = NSPasteboard.general.string(forType: .string), !selected.isEmpty else {
                snapshot.restore()
                completion(false)
                return
            }
            let replacement = transform(selected)
            guard !replacement.isEmpty else {
                snapshot.restore()
                completion(false)
                return
            }

            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(replacement, forType: .string)
            postKey(vKeyCode, keyDown: true, flags: .maskCommand)
            postKey(vKeyCode, keyDown: false, flags: .maskCommand)

            try? await Task.sleep(for: .milliseconds(250))
            guard generation == restoreGeneration else { return }
            snapshot.restore()
            completion(true)
        }
    }

    private static func postKey(_ keyCode: CGKeyCode, keyDown: Bool, flags: CGEventFlags = []) {
        guard let event = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: keyDown) else {
            return
        }
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: SyntheticEventTag.value)
        event.post(tap: .cghidEventTap)
    }
}
