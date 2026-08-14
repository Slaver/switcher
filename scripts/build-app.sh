#!/usr/bin/env bash
# Assembles a distributable, signed Switcher.app from the SwiftPM release build.
#
# Usage:
#   scripts/build-app.sh                 # ad-hoc signed, hardened runtime
#   SWITCHER_IDENTITY="Developer ID ..." scripts/build-app.sh
#   scripts/build-app.sh --notarize      # also submit + staple (needs creds)
#
# Environment:
#   SWITCHER_IDENTITY          codesign identity (default: ad-hoc "-")
#   SWITCHER_NOTARY_PROFILE    keychain profile for `notarytool submit`
#   SWITCHER_TEAM_ID           Apple Team ID for notarization

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"
APP="$DIST/Switcher.app"
IDENTITY="${SWITCHER_IDENTITY:-}"
if [[ -z "$IDENTITY" ]]; then
    # Prefer the local self-signed "Switcher Dev" identity so rebuilds keep a
    # stable signature (and therefore stable TCC permissions); fall back to
    # ad-hoc when it isn't present on this machine.
    if security find-identity -v -p codesigning 2>/dev/null | grep -qiF '"Switcher Dev"'; then
        IDENTITY="Switcher Dev"
    else
        IDENTITY="-"
    fi
fi
NOTARIZE="${1:-}"

echo "==> Building release"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)"
EXECUTABLE="$BIN_PATH/SwitcherApp"
if [[ ! -x "$EXECUTABLE" ]]; then
    echo "error: built executable not found at $EXECUTABLE" >&2
    exit 1
fi

echo "==> Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$EXECUTABLE" "$APP/Contents/MacOS/SwitcherApp"
cp "$ROOT/Packaging/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Packaging/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# Localizations (en relies on the in-source defaultValue, ru/be ship here).
if [[ -d "$ROOT/Packaging/Localizations" ]]; then
    cp -R "$ROOT/Packaging/Localizations/." "$APP/Contents/Resources/"
fi

echo "==> Signing (identity: $IDENTITY)"
codesign --force --options runtime \
    --sign "$IDENTITY" \
    --entitlements "$ROOT/Packaging/Switcher.entitlements" \
    "$APP"

echo "==> Verifying signature"
codesign --verify --deep --strict --verbose=2 "$APP"

if [[ "$NOTARIZE" == "--notarize" ]]; then
    if [[ -z "${SWITCHER_NOTARY_PROFILE:-}" ]]; then
        echo "error: --notarize requires SWITCHER_NOTARY_PROFILE" >&2
        exit 1
    fi
    echo "==> Creating notarization zip"
    ditto -c -k --keepParent "$APP" "$DIST/Switcher.zip"
    echo "==> Submitting to notary service"
    xcrun notarytool submit "$DIST/Switcher.zip" \
        --keychain-profile "$SWITCHER_NOTARY_PROFILE" \
        --wait
    echo "==> Stapling ticket"
    xcrun stapler staple "$APP"
fi

echo "==> Done: $APP"
