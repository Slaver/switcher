# Switcher

Switcher is a macOS menu-bar utility for ordered keyboard-layout cycling,
converting recently typed or selected text across layouts, and toggling letter
case.

- Detailed description (Russian): [`docs/DESCRIPTION.md`](docs/DESCRIPTION.md)
- Installing a downloaded release: [`docs/INSTALL.md`](docs/INSTALL.md)
- Release history: [`CHANGELOG.md`](CHANGELOG.md)
- Original MVP implementation plan: [`docs/plans/01-macos-switcher-mvp.md`](docs/plans/01-macos-switcher-mvp.md)

## Features

- **Ordered layout cycling** — cycles through all keyboard layouts enabled in
  System Settings in your configured order (`A → B → C → A`).
- **Convert just-typed text** — converts the last typed word into the next
  layout and switches the active layout so continued typing stays in the right
  language (repeat to cycle further). The buffer resets on spaces, pauses over
  2 seconds, Return, navigation keys, shortcut chords (`⌘`/`⌃`/`fn`), mouse
  clicks, window/field/Space/app switches, and manual layout switches.
- **Convert selected text** — converts the current selection into the best
  matching layout (even when typed in another layout) and switches to that
  layout.
- **Change selection case** — toggles letter case of the selected text across
  native fields and web page inputs (`<input>`, `<textarea>`,
  `contenteditable`), preserving the user's clipboard.
- **Customizable global hotkeys** — record modifier chords or double-tap
  sequences in **Settings**; double-taps require two quick taps (≤ 220 ms hold,
  ≤ 250 ms gap) so holding a modifier or starting shortcuts never misfires.
- **Secure Input safe** — fails closed without modifying text in password
  fields.
- **Localized UI** — English, Russian, and Belarusian; **Diagnostics** tab shows
  version, build date, permissions, event tap status, and enabled layouts.

## Default hotkeys

| Action | Default hotkey | Type |
| --- | --- | --- |
| Switch layout | `⌃⇧` (`Control + Shift`) | modifier chord |
| Convert text (selection or last word) | `⇧⇧` (double-tap `Shift`) | modifier sequence |
| Change selection case | `⇧fn` (`Shift + Fn`) | modifier chord |

## Development

Requirements: macOS 26 (Tahoe) and a full Xcode installation whose Swift
toolchain (`swift-tools-version: 6.2`) matches the macOS SDK. Select it with
`xcode-select` before building:

```sh
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
```

Run the test suite in both Debug and Release configurations:

```sh
swift test
swift test -c release
```

## Packaging

`scripts/build-app.sh` builds a release `.app`, stages and signs it in a clean
temporary directory (safe inside iCloud Drive), embeds `Packaging/Info.plist`
(`LSUIElement`), `Packaging/AppIcon.icns`, localizations (`ru`/`be`), and
`Packaging/Switcher.entitlements`, then signs with the hardened runtime and
verifies the signature:

```sh
./scripts/build-app.sh                                # auto-selects local signing identity
SWITCHER_IDENTITY="Developer ID Application: You" \
  ./scripts/build-app.sh --notarize                   # Developer ID + notarization
```

Signing identity resolution when `SWITCHER_IDENTITY` is unset:

1. `"Switcher Dev"` (if present in the login keychain)
2. The first `"Apple Development: ..."` identity in the keychain (keeps a stable
   Designated Requirement so macOS preserves permissions across rebuilds)
3. Ad-hoc signature (`-`) as a fallback

Notarization (`--notarize`) requires `SWITCHER_NOTARY_PROFILE` (a `notarytool`
keychain profile).

## Install a local build

Quit Switcher if it is already running (the keyboard icon in the menu bar),
replace `/Applications/Switcher.app`, and launch it:

```sh
pkill -x SwitcherApp || true
rm -rf /Applications/Switcher.app && cp -R dist/Switcher.app /Applications/
open /Applications/Switcher.app
```

On first launch, allow **Input Monitoring** and **Accessibility**. If macOS
refuses to open the app, right-click `Switcher.app` and choose **Open**. If you
switch signing identities (for example from ad-hoc to `Apple Development`) and
macOS stops recognizing previously granted permissions, reset them once and
re-enable:

```sh
tccutil reset Accessibility com.switcher.menuapp
tccutil reset ListenEvent com.switcher.menuapp
```

Installing a downloaded release zip is covered in [`docs/INSTALL.md`](docs/INSTALL.md).

Regenerate the app icon after changing `scripts/make-icon.swift`:

```sh
swift scripts/make-icon.swift Packaging/Switcher.iconset
iconutil -c icns Packaging/Switcher.iconset -o Packaging/AppIcon.icns
```

## Permissions

Switcher needs two user-granted permissions, both shown in onboarding and in
**Settings → Diagnostics**:

- **Input Monitoring** — receives global keyboard events for hotkeys and the
  recent-word buffer (`CGPreflightListenEventAccess` / `CGRequestListenEventAccess`).
- **Accessibility** — inspects focus and replaces selected text in native
  controls and web fields via Accessibility / Edit menu actions
  (`AXIsProcessTrustedWithOptions`).

## License

[MIT](LICENSE)
