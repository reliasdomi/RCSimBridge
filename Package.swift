// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RCSimBridge",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "RCKit", targets: ["RCKit"]),
        .library(name: "VirtualJoystick", targets: ["VirtualJoystick"]),
        .executable(name: "rcsim", targets: ["rcsim"]),
        .executable(name: "RCSimBridge", targets: ["RCSimBridgeApp"]),
    ],
    targets: [
        // Talks to the DJI remote over USB: device discovery, serial I/O, DUML framing, stick parsing.
        .target(name: "RCKit"),
        // Publishes a USB-style HID joystick on macOS through CoreHID.
        .target(name: "VirtualJoystick", dependencies: ["RCKit"]),
        // Command-line tool: list ports, live stick monitor, run the bridge.
        .executableTarget(name: "rcsim", dependencies: ["RCKit", "VirtualJoystick"]),
        // Menu bar app (the thing most people install).
        .executableTarget(name: "RCSimBridgeApp", dependencies: ["RCKit", "VirtualJoystick"]),
        .testTarget(name: "RCKitTests", dependencies: ["RCKit"]),
        .testTarget(name: "VirtualJoystickTests", dependencies: ["VirtualJoystick", "RCKit"]),
    ]
)
