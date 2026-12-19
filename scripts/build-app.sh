#!/bin/bash
# Builds RCSimBridge.app, signs it and (optionally) notarizes it and wraps it in a DMG.
#
#   scripts/build-app.sh                       # unsigned .app: UI and stick monitor work, no joystick
#   SIGN_IDENTITY="Developer ID Application: Name (TEAMID)" \
#   PROFILE=path/to/RCSimBridge.provisionprofile \
#   scripts/build-app.sh                       # signed .app with the virtual joystick
#   ... NOTARY_PROFILE=rcsim scripts/build-app.sh   # + notarize and staple, DMG in dist/
#
# NOTARY_PROFILE is a keychain profile made once with `xcrun notarytool store-credentials`.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

VERSION="${VERSION:-0.1.0}"
BUILD="${BUILD:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"
BUNDLE_ID="${BUNDLE_ID:-io.github.rcsimbridge}"
DIST="$ROOT/dist"
APP="$DIST/RCSimBridge.app"

echo "==> building release (universal)"
swift build -c release --arch arm64 --arch x86_64 --product RCSimBridge
swift build -c release --arch arm64 --arch x86_64 --product rcsim
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"

echo "==> assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/RCSimBridge" "$APP/Contents/MacOS/RCSimBridge"
# The command-line tool rides along inside the bundle so it shares the app's signature and entitlement.
cp "$BIN/rcsim" "$APP/Contents/MacOS/rcsim"
sed -e "s/\$(BUNDLE_ID)/$BUNDLE_ID/" -e "s/\$(VERSION)/$VERSION/" -e "s/\$(BUILD)/$BUILD/" \
    Resources/Info.plist > "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist" >/dev/null

if [ -z "${SIGN_IDENTITY:-}" ]; then
    echo "==> ad-hoc signing (no SIGN_IDENTITY): the virtual joystick will NOT be allowed"
    codesign --force --sign - "$APP/Contents/MacOS/rcsim"
    codesign --force --sign - "$APP"
    echo "OK: $APP"
    exit 0
fi

[ -f "${PROFILE:-}" ] || { echo "PROFILE must point to the provisioning profile that grants the HID entitlement" >&2; exit 1; }
cp "$PROFILE" "$APP/Contents/embedded.provisionprofile"

echo "==> signing with $SIGN_IDENTITY"
ENT="$DIST/entitlements.plist"
TEAM="$(security cms -D -i "$PROFILE" | plutil -extract TeamIdentifier.0 raw -)"
# Restricted entitlements must match the profile, which also carries the application identifier.
/usr/libexec/PlistBuddy -c "Clear dict" "$ENT" >/dev/null 2>&1 || true
cp Resources/RCSimBridge.entitlements "$ENT"
/usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string $TEAM.$BUNDLE_ID" "$ENT"
/usr/libexec/PlistBuddy -c "Add :com.apple.developer.team-identifier string $TEAM" "$ENT"
# A bare helper tool has no profile of its own, so macOS kills it if it claims the
# restricted entitlement. Only the app publishes the joystick; rcsim keeps list/monitor.
codesign --force --timestamp --options runtime --sign "$SIGN_IDENTITY" "$APP/Contents/MacOS/rcsim"
codesign --force --timestamp --options runtime --entitlements "$ENT" --sign "$SIGN_IDENTITY" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

if [ -n "${NOTARY_PROFILE:-}" ]; then
    echo "==> notarizing"
    DMG="$DIST/RCSimBridge-$VERSION.dmg"
    rm -f "$DMG"
    hdiutil create -volname RCSimBridge -srcfolder "$APP" -ov -format UDZO "$DMG" >/dev/null
    codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"
    xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG"
    shasum -a 256 "$DMG" | tee "$DMG.sha256"
fi
echo "OK: $APP"
