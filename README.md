# RCSimBridge

**Fly FPV and drone simulators on your Mac with the DJI remote you already own.**

RCSimBridge is a tiny menu bar app that turns a **DJI RC-N1** remote (the one that ships with the Mini 2, Mini 3, Mini 3 Pro, Air 2/2S and Mavic 3) into a USB joystick that macOS games recognise, so you can practise in **Uncrashed, Liftoff, VelociDrone, DRL Simulator, FPV SkyDive, TRYP FPV** and others without buying a separate radio.

[Leer en español](README.es.md)

- **No drivers, no Python, no SIP changes.** Plug in the remote, open the app, fly.
- **Looks like a real FPV radio.** It shows up as a standard 8-axis HID joystick, like a RadioMaster or TBS radio in USB joystick mode, so every simulator that supports radios supports it.
- **Low latency.** It asks for a new sample as soon as the last one arrives and never queues stale input.
- **Native and open source.** Swift, CoreHID, MIT license.

> **Status: early.** The protocol and the app work. The public signed download is waiting on Apple's approval of the virtual-HID entitlement (see [Why a signed build is needed](#why-a-signed-build-is-needed)). Until then you can check your remote with the `rcsim monitor` command.

## Quick start

1. There is no ready-made download yet. Build the app with `scripts/build-app.sh`, sign it as described in [docs/SIGNING.md](docs/SIGNING.md) (without the entitlement there is no joystick), and drag `dist/RCSimBridge.app` to **Applications**.
2. Connect the remote to your Mac with a **data** USB-C cable using the port on the **bottom** of the remote (between the stick holders), not the one on top that goes to the phone.
3. Switch the remote on. You don't need to turn on the drone.
4. Open RCSimBridge. The menu bar icon fills in when the remote is connected, and the sticks move in the preview.
5. In the simulator, choose **RCSimBridge Joystick** as the controller and run its calibration.

### Axis layout

| Joystick axis | Remote (Mode 2) |
|---|---|
| X | Roll (right stick ↔) |
| Y | Pitch (right stick ↕) |
| Z | Throttle (left stick ↕) |
| Rx | Yaw (left stick ↔) |
| Ry | Camera dial |
| Button 1 / 2 | Camera dial turned fully left / right |

This is the AETR order that EdgeTX radios use, so most simulators pick it up automatically. Any axis can be inverted from the menu.

> **About throttle:** the DJI throttle stick springs back to the centre, while FPV radios stay where you leave them. In acro/FPV simulators, centre stick equals half throttle. Simulators with a "self-centering throttle" or "drone/DJI mode" handle this best.

## Command-line tool

The app bundle includes `rcsim`:

```bash
/Applications/RCSimBridge.app/Contents/MacOS/rcsim list      # find the remote's serial port
/Applications/RCSimBridge.app/Contents/MacOS/rcsim monitor   # live stick values, no permissions needed
/Applications/RCSimBridge.app/Contents/MacOS/rcsim run --invert throttle
```

`monitor` is the fastest way to check that your remote and cable work.

## Troubleshooting

| Symptom | Fix |
|---|---|
| "Looking for a DJI remote…" never changes | Use the **bottom** USB-C port and a data cable (many cables only charge). Make sure the remote is switched on. `rcsim list` should show a line marked `*`. |
| Port opens but "the remote did not answer" | Quit DJI Assistant 2 and any other app using the port, then unplug and replug the remote. |
| "macOS refused to create the virtual joystick" | You are running a self-built, unsigned copy. Use the release build, or see [docs/SIGNING.md](docs/SIGNING.md). |
| The simulator doesn't list the joystick | Restart the simulator after the app shows "joystick live". Some games only scan controllers at launch. |
| An axis moves the wrong way | Invert it in the menu, or in the simulator's calibration. |

## Compatibility

| Remote | Status |
|---|---|
| DJI RC-N1 (RC231) | ✅ Sticks and dial read on macOS (Mini 3 remote) |
| DJI RC-N2 / RC-N3 | ❓ Untested, please report |
| DJI RC, RC 2, RC Pro (screen remotes) | ❓ Untested, please report |

Full list and how to report: [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md). Running `rcsim monitor` and opening an issue with the output is the most useful contribution you can make.

macOS 15 Sequoia or newer, Apple silicon or Intel.

## Why a signed build is needed

macOS only lets an app create a virtual HID device (a joystick, a keyboard) if Apple has granted it the `com.apple.developer.hid.virtual.device` entitlement. That rule protects you: virtual keyboards can type for you. The official release is signed and notarized with that entitlement. A copy you build yourself can read the remote (`monitor`) but can't publish the joystick unless you sign it with your own approved entitlement ([docs/SIGNING.md](docs/SIGNING.md)).

## How it works

The bottom USB-C port of the remote is a USB CDC serial port that speaks DJI's DUML protocol, so macOS needs no driver. RCSimBridge sends the same "read channel values" request the DJI Fly app uses, decodes each reply (CRC-checked and resynchronised after any noise), and feeds the stick positions to a CoreHID virtual joystick that declares itself as a USB device.

```
DJI RC-N1 ──USB serial (DUML)──▶ RCKit ──▶ JoystickMapping ──▶ CoreHID virtual joystick ──▶ simulator
```

| Module | What it does |
|---|---|
| `RCKit` | Device discovery (IOKit), serial I/O, DUML framing and CRCs, stick parsing |
| `VirtualJoystick` | HID descriptor, report encoding, CoreHID device |
| `rcsim` | Command-line tool |
| `RCSimBridgeApp` | SwiftUI menu bar app |

Build and test:

```bash
swift build
swift test
scripts/build-app.sh   # dist/RCSimBridge.app (ad-hoc signed)
```

## Credits

The channel-request packet and reply layout were worked out by the community: [Matsemann/mDjiController](https://github.com/Matsemann/mDjiController) and [pverhaert/DJI_RCN1_for_drone_simulators](https://github.com/pverhaert/DJI_RCN1_for_drone_simulators). RCSimBridge reimplements the protocol natively for macOS.

Not affiliated with or endorsed by DJI. DJI, RC-N1 and DJI Fly are trademarks of SZ DJI Technology Co., Ltd.

## License

MIT
