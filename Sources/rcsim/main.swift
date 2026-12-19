import Foundation
import RCKit
import Synchronization
import VirtualJoystick

let usage = """
rcsim — use a DJI RC-N1 remote as a simulator joystick on macOS

USAGE
  rcsim list                 List serial ports (DJI remotes are marked with *)
  rcsim monitor [--port P]   Show live stick values (no special permissions needed)
  rcsim run [--port P] [--invert throttle,yaw,pitch,roll]
                             Publish the virtual joystick (needs a signed build)

Plug the remote in with the USB-C port on its BOTTOM edge, then switch it on.
"""

let command = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "help"
let arguments = Array(CommandLine.arguments.dropFirst(2))

func option(_ name: String) -> String? {
    guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
    return arguments[index + 1]
}

func stderrLine(_ text: String) {
    FileHandle.standardError.write(Data((text + "\n").utf8))
}

func waitForever() -> Never {
    signal(SIGINT, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
    source.setEventHandler {
        print("\u{1B}[?25h")
        exit(0)
    }
    source.resume()
    dispatchMain()
}

func statusText(_ status: RemoteStatus) -> String {
    switch status {
    case .searching: "Looking for a DJI remote… (bottom USB-C port, remote switched on)"
    case let .connecting(port): "Opening \(port)…"
    case let .connected(port): "Connected on \(port)"
    case let .error(message): "Error: \(message)"
    }
}

enum Draw {
    static func bar(_ value: Double) -> String {
        let width = 21
        let position = Int(((value + 1) / 2 * Double(width - 1)).rounded())
        return String((0..<width).map { $0 == position ? "█" : ($0 == width / 2 ? "┼" : "─") })
    }
}

switch command {
case "list":
    let devices = DeviceFinder.serialDevices()
    if devices.isEmpty { print("No serial ports found.") }
    for device in devices { print("\(device.isDJI ? "*" : " ") \(device)") }

case "monitor":
    let status = Mutex<String>("")
    let reader = RemoteReader(port: option("--port"), onSticks: { sticks, raw in
        let lines = [
            "  Throttle (left ↕)  \(Draw.bar(sticks.throttle))  \(String(format: "%+.2f", sticks.throttle))  raw \(raw.leftVertical)",
            "  Yaw      (left ↔)  \(Draw.bar(sticks.yaw))  \(String(format: "%+.2f", sticks.yaw))  raw \(raw.leftHorizontal)",
            "  Pitch    (right ↕) \(Draw.bar(sticks.pitch))  \(String(format: "%+.2f", sticks.pitch))  raw \(raw.rightVertical)",
            "  Roll     (right ↔) \(Draw.bar(sticks.roll))  \(String(format: "%+.2f", sticks.roll))  raw \(raw.rightHorizontal)",
            "  Camera dial        \(Draw.bar(sticks.dial))  \(String(format: "%+.2f", sticks.dial))  raw \(raw.cameraDial)",
        ]
        print("\u{1B}[H\u{1B}[2K" + status.withLock { $0 } + "\n\n" + lines.map { "\u{1B}[2K" + $0 }.joined(separator: "\n"))
    }, onStatus: { newStatus in
        status.withLock { $0 = statusText(newStatus) }
        print("\u{1B}[H\u{1B}[2K" + statusText(newStatus))
    })
    print("\u{1B}[2J\u{1B}[?25l")
    reader.start()
    waitForever()

case "run":
    var mapping = JoystickMapping()
    for name in (option("--invert") ?? "").split(separator: ",") {
        switch name.trimmingCharacters(in: .whitespaces).lowercased() {
        case "throttle": mapping.invertThrottle = true
        case "yaw": mapping.invertYaw = true
        case "pitch": mapping.invertPitch = true
        case "roll": mapping.invertRoll = true
        default: stderrLine("Unknown axis to invert: \(name)"); exit(2)
        }
    }
    let finalMapping = mapping
    let joystick: VirtualJoystick
    do {
        joystick = try VirtualJoystick()
    } catch {
        stderrLine("\(error)")
        exit(1)
    }
    let reader = RemoteReader(port: option("--port"), onSticks: { sticks, _ in
        joystick.send(finalMapping.report(for: sticks))
    }, onStatus: { print(statusText($0)) })
    Task {
        await joystick.activate()
        print("Virtual joystick \"\(VirtualJoystick.productName)\" is live. Ctrl+C to stop.")
        reader.start()
    }
    waitForever()

default:
    print(usage)
}
