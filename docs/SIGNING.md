# Signing and the virtual HID entitlement

macOS only creates a CoreHID virtual device for apps signed with the
`com.apple.developer.hid.virtual.device` entitlement. An ad-hoc or plain Developer ID build gets `nil`
from `HIDVirtualDevice(properties:)` and the app reports "macOS refused to create the virtual joystick".

Distribution needs Apple's approval (see below). For local testing, any paid team can enable the
**HID Virtual Device (development)** capability on its App ID with no review: register your Mac as a
device, make a *macOS App Development* profile for the App ID, and build with

```sh
SIGN_IDENTITY="Apple Development: you@example.com (XXXXXXXXXX)" \
PROFILE=path/to/Development.provisionprofile scripts/build-app.sh
```

That build runs only on the Macs in the profile. Only the app claims the entitlement: the bundled
`rcsim` tool has no profile of its own, so macOS would kill it, and it keeps `list` and `monitor`.
The device shows `Transport = Virtual` in `hidutil list` even though the app asks for USB.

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
