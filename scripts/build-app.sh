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
    # Prefer a stable local signing identity ("Switcher Dev" or "Apple
    # Development") so rebuilds keep the same Designated Requirement and macOS
    # does not reset TCC permissions; fall back to ad-hoc only when none exist.
    IDENTITIES="$(security find-identity -v -p codesigning 2>/dev/null || true)"
    if grep -qiF '"Switcher Dev"' <<< "$IDENTITIES"; then
        IDENTITY="Switcher Dev"
    elif APPLE_DEV="$(grep -m1 -oE '"Apple Development: [^"]+"' <<< "$IDENTITIES" | tr -d '"')" && [[ -n "$APPLE_DEV" ]]; then
        IDENTITY="$APPLE_DEV"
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

# Stage, sign, and verify outside the repo directory so iCloud Drive / Finder
# cannot inject com.apple.FinderInfo xattrs into the bundle mid-sign.
STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "$STAGE_DIR"' EXIT
STAGE_APP="$STAGE_DIR/Switcher.app"

echo "==> Assembling $APP"
mkdir -p "$STAGE_APP/Contents/MacOS" "$STAGE_APP/Contents/Resources"

cp "$EXECUTABLE" "$STAGE_APP/Contents/MacOS/SwitcherApp"
cp "$ROOT/Packaging/Info.plist" "$STAGE_APP/Contents/Info.plist"
cp "$ROOT/Packaging/AppIcon.icns" "$STAGE_APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$STAGE_APP/Contents/PkgInfo"

# Localizations (en relies on the in-source defaultValue, ru/be ship here).
if [[ -d "$ROOT/Packaging/Localizations" ]]; then
    cp -R "$ROOT/Packaging/Localizations/." "$STAGE_APP/Contents/Resources/"
fi

xattr -cr "$STAGE_APP"

echo "==> Signing (identity: $IDENTITY)"
codesign --force --options runtime \
    --sign "$IDENTITY" \
    --entitlements "$ROOT/Packaging/Switcher.entitlements" \
    "$STAGE_APP"

echo "==> Verifying signature"
codesign --verify --deep --strict --verbose=2 "$STAGE_APP"

mkdir -p "$APP"
rsync -a --delete "$STAGE_APP/" "$APP/"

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
