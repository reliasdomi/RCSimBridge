# Signing and the virtual HID entitlement

macOS only creates a CoreHID virtual device for apps signed with the
`com.apple.developer.hid.virtual.device` entitlement. Apple grants it on request. There is no
development variant, so an ad-hoc or plain Developer ID build gets `nil` from `HIDVirtualDevice(properties:)`
and the app reports "macOS refused to create the virtual joystick".

Without the entitlement you can still build and run everything else: `swift test`, `rcsim list`,
`rcsim monitor`, and the menu bar app's stick preview.

## For maintainers: getting the entitlement

1. You need a paid Apple Developer Program membership.
2. Register an App ID with the bundle identifier (default `io.github.rcsimbridge`).
3. Request the HID virtual device entitlement through Apple's system extension / DriverKit entitlement
   request form: <https://developer.apple.com/system-extensions/>. Explain that the app exposes a game
   controller (joystick) for a USB remote, with no keyboard or pointer usages.
4. Once approved, the entitlement appears as an additional capability on the App ID. Create a
   **Developer ID** provisioning profile for that App ID and download it.

## Building a signed release

```bash
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
PROFILE=~/Downloads/RCSimBridge_Developer_ID.provisionprofile \
NOTARY_PROFILE=rcsim \
VERSION=0.1.0 \
scripts/build-app.sh
```

This embeds the profile, signs both binaries with the hardened runtime and the entitlement, notarizes
the DMG, staples it, and writes the SHA-256 next to it in `dist/`.

Create the notary profile once with:

```bash
xcrun notarytool store-credentials rcsim --apple-id you@example.com --team-id TEAMID
```

## USB IDs

The virtual device uses the open-source vendor ID 0x1209 (pid.codes) with its test product ID
0x0001. Register a dedicated product ID at <https://pid.codes> before the first public release and
update `VirtualJoystick.productID`.
