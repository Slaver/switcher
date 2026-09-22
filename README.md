# Switcher

Switcher is a macOS menu-bar utility for ordered keyboard-layout cycling and
conversion of recently typed or selected text.

The implementation plan is in [`plans/01-macos-switcher-mvp.md`](plans/01-macos-switcher-mvp.md).
A detailed description (in Russian) is in [`docs/DESCRIPTION.md`](docs/DESCRIPTION.md).

## Development

Requirements: a full Xcode installation whose Swift toolchain matches its macOS
Tahoe SDK. Select it with `xcode-select` before building:

```sh
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
```

Run the test suite (Debug configuration):

```sh
swift test
```

Run the test suite in Release too, so both configurations stay green:

```sh
swift test -c release
```

## Packaging

`scripts/build-app.sh` builds a release `.app`, embeds `Info.plist` (menu-bar
agent via `LSUIElement`), the generated icon, and the (minimal, non-sandboxed)
entitlements, then signs with the hardened runtime and verifies the signature:

```sh
scripts/build-app.sh                                  # ad-hoc signature (local use)
SWITCHER_IDENTITY="Developer ID Application: You" \
  scripts/build-app.sh --notarize                     # Developer ID + notarization
```

Notarization also needs `SWITCHER_NOTARY_PROFILE` (a `notarytool` keychain
profile) and `SWITCHER_TEAM_ID`. Install the resulting `dist/Switcher.app` as
described below so launch-at-login and permissions bind to a stable path.

## Install a local build

Quit Switcher if it is already running (the keyboard icon in the menu bar),
then copy the app into `/Applications`:

```sh
cp -R dist/Switcher.app /Applications/
open /Applications/Switcher.app
```

On first launch, allow **Input Monitoring** and **Accessibility**. If macOS
refuses to open the app, right-click `Switcher.app` and choose **Open**.

Installing a downloaded release zip is covered in [`docs/INSTALL.md`](docs/INSTALL.md).

Regenerate the icon after changing `scripts/make-icon.swift`:

```sh
swift scripts/make-icon.swift Packaging/Switcher.iconset
iconutil -c icns Packaging/Switcher.iconset -o Packaging/AppIcon.icns
```

## Permissions

Switcher needs two user-granted permissions, both shown on first launch:

- **Input Monitoring** — the global hotkeys receive keyboard events
  (`CGPreflightListenEventAccess` / `CGRequestListenEventAccess`).
- **Accessibility** — selected/just-typed text can be replaced in the frontmost
  app (`AXIsProcessTrustedWithOptions`).
