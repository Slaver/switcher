# Switcher MVP for macOS Tahoe

## Product boundary

A menu-bar macOS utility that replaces the requested subset of Caramba/Punto
Switcher and Teximo: ordered input-source cycling, configurable global hotkeys,
conversion of selected or just-typed text, and selected-text case conversion.

The first release targets macOS Tahoe (26), is written in Swift, and uses only
Apple frameworks. Supporting arbitrary input methods and secure text fields is
explicitly outside the MVP because those fields may suppress events or deny
Accessibility access.

## Phase 0 — documented API boundary

Allowed APIs and patterns:

- Observe/filter keyboard events with `CGEvent.tapCreate(...)`; attach the
  returned port using `CFMachPortCreateRunLoopSource`. An active tap requires
  Accessibility permission and can be disabled by the system after timeout.
- Check/request trust with `AXIsProcessTrustedWithOptions` and work with the
  focused element through `AXUIElementCreateSystemWide`,
  `AXUIElementCopyAttributeValue`, and `AXUIElementSetAttributeValue`.
- Read and replace selections using the documented accessibility attributes
  `kAXFocusedUIElementAttribute`, `kAXSelectedTextAttribute`,
  `kAXSelectedTextRangeAttribute`, and `kAXValueAttribute`, after checking that
  attributes are supported/settable.
- Enumerate and select keyboard input sources using Text Input Source Services:
  `TISCreateInputSourceList`, `TISCopyCurrentKeyboardInputSource`, and
  `TISSelectInputSource`. Obtain layout data from
  `kTISPropertyUnicodeKeyLayoutData`; translate key codes with `UCKeyTranslate`.
- Create the menu-bar presence with `NSStatusBar.system.statusItem(withLength:)`,
  `NSStatusItem.button`, and `NSStatusItem.menu`.

Documentation references:

- Apple Developer Documentation: `CGEvent.tapCreate`, `AXUIElement.h`,
  `NSStatusItem`.
- macOS 26 SDK headers: `ApplicationServices/AXUIElement.h`,
  `HIToolbox/TextInputSources.h`, `HIToolbox/UnicodeUtilities.h`.

Anti-pattern guards:

- Do not use private APIs or automate System Settings.
- Do not assume every focused control exposes or permits setting selected text.
- Do not perform allocations, Accessibility messaging, or layout conversion in
  the event-tap callback; enqueue minimal event data and return promptly.
- Do not identify input sources only by localized names; persist stable source IDs.

Verification:

- Confirm every API exists in the selected macOS SDK before implementation.
- Exercise permission-denied, unsupported-control, and tap-timeout paths.

## Phase 1 — pure Swift domain core (started)

Implement an ordered `LayoutCycle`, hotkey value types, buffered keystroke model,
conversion commands, and locale-aware case transformation. The domain layer must
not import AppKit, Carbon, or ApplicationServices.

Current copy-ready patterns: `Sources/SwitcherCore/LayoutCycle.swift`,
`Sources/SwitcherCore/Hotkey.swift`, and
`Sources/SwitcherCore/LetterCaseTransformer.swift`.

Verification:

- `swift test` passes for zero, two, and three layouts, wraparound, unknown active
  layout, Latin/Cyrillic case, punctuation, and Unicode edge cases.
- Grep confirms no UI/system-framework imports in `SwitcherCore`.

Anti-pattern guards:

- Do not encode an implicit “previous layout” toggle; always compute the next
  element in user order.
- Do not hard-code English/Russian character maps in the domain layer.

## Phase 2 — input sources and physical-key translation

Create a system adapter that copies enabled keyboard-layout sources, keeps the
user's explicit order, selects the next source, and translates physical key codes
with each source's `UCKeyboardLayout`. Conversion must preserve modifiers and
dead-key state where the documented API supports it.

Documentation references: copy signatures and constants directly from
`TextInputSources.h` and `UnicodeUtilities.h` in the macOS 26 SDK.

Verification:

- Integration tests cover ABC, Russian, and Polish layouts when installed.
- Manual test confirms `A -> B -> C -> A`, never `A -> B -> A`.
- Unsupported IME sources produce a visible, non-destructive error.

Anti-pattern guards:

- Do not force-cast `kTISPropertyUnicodeKeyLayoutData`.
- Do not claim generic IME transliteration through `UCKeyTranslate`.

## Phase 3 — event tap, hotkeys, and recent-input buffer

Install a minimal event tap for key-down, key-up, and flags-changed events.
Recognize configurable chords including modifier-only sequences (`Shift` twice),
tag synthetic events to avoid recursion, and buffer recent physical keystrokes
with application/focus boundaries.

Verification:

- Unit tests cover default `Control+Shift`, double-Shift timing, `Shift+Fn`, key
  repeat, cancellation, synthetic events, and three-layout cycling.
- Manual tests cover tap disable/re-enable and Accessibility permission denial.

Anti-pattern guards:

- Do not block the callback or swallow unrelated events.
- Do not keep text across app, focus, click, Return, or secure-input boundaries.

## Phase 4 — selected and just-typed text replacement

First attempt direct Accessibility replacement for selected text. For recent text,
use the buffered physical keys to produce text for the next layout, select/delete
only the tracked range, and insert the replacement. Preserve the clipboard if a
paste fallback is needed and restore it only when safe.

Verification:

- Manual compatibility matrix: TextEdit, Safari, Notes, Xcode, Terminal, and a
  Chromium editor.
- Test `зшяяф -> pizza`, capitalization, punctuation, emoji adjacency, undo, and
  selection replacement.
- Failure never deletes text unless a replacement path is already available.

Anti-pattern guards:

- Do not guess word boundaries from a global keyboard shortcut alone.
- Do not read or modify password/secure text fields.
- Do not overwrite the user's clipboard without preserving all pasteboard items.

## Phase 5 — menu bar app and settings

Add an agent-style AppKit/SwiftUI application with no Dock icon, status item,
commands for selection conversion/case, permission status, quit, and Settings.
Settings store layout order and editable hotkeys, validate conflicts, and expose
launch-at-login using the current documented Service Management API.

Documentation references: copy the status-item pattern from Apple `NSStatusItem`
documentation; verify the Service Management signature against the installed SDK
before adding it.

Verification:

- Relaunch preserves settings and ordering.
- Menu commands and hotkeys invoke the same command layer.
- VoiceOver labels, keyboard navigation, and Tahoe light/dark appearances work.

Anti-pattern guards:

- Do not duplicate business logic in menu actions.
- Do not use deprecated login-item helpers.

## Phase 6 — packaging and final verification

Create the signed `.app`, entitlements, icon, privacy explanation/onboarding, and
release build. Verify API usage against the final SDK and run unit, integration,
and manual compatibility tests on macOS Tahoe.

Final checklist:

- All tests pass in Debug and Release.
- Fresh-user permission and upgrade flows work.
- Hotkeys never leak into the target app when recognized.
- Secure input fails closed.
- No private/deprecated APIs or undocumented parameters are present.
- A notarized build launches after download and restart.
