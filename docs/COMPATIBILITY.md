# Compatibility

## Remotes

| Remote | Model code | Status | Notes |
|---|---|---|---|
| DJI RC-N1 | RC231 | ✅ Works on macOS | Tested with the Mini 3 remote: USB ID 2CA3:1020, product "C5", ports "V1 ACM Data" (used) and "Log ACM Data". All four stick axes and the camera dial read 364–1684 at ~120 Hz after the simulator-mode command. |
| DJI RC-N2 | RC151 | ❓ Untested | |
| DJI RC-N3 | | ❓ Untested | |
| DJI RC / RC 2 / RC Pro | | ❓ Untested | Screen remotes may expose a different USB interface. |

### Reporting a remote

1. Connect it by the bottom USB-C port and switch it on.
2. Run `rcsim list` and `rcsim monitor`, then move each stick to its limits.
3. Open an issue with the remote model, its firmware version, the output of both commands, and which sticks move which bars.

If `monitor` never connects, run `rcsim list` with the remote plugged in and unplugged, and include both outputs.

## Simulators

The virtual device is a generic HID joystick, so any simulator that accepts an FPV radio over USB should work. Please report what you tried.

| Simulator | macOS | Status |
|---|---|---|
| Uncrashed | Steam | ✅ Detected, sticks move in game (RC-N1, macOS, dev-signed build) |
| Liftoff | Steam | ❓ |
| VelociDrone | Native | ❓ |
| DRL Simulator | Steam | ❓ |
| FPV SkyDive | Steam | ❓ |
