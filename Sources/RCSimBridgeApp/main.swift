import AppKit
import Observation
import RCKit
import SwiftUI
import VirtualJoystick

@main
struct RCSimBridgeApp: App {
    @State private var bridge = Bridge()

    var body: some Scene {
        MenuBarExtra {
            BridgeView(bridge: bridge)
        } label: {
            Image(systemName: bridge.isConnected ? "gamecontroller.fill" : "gamecontroller")
        }
        .menuBarExtraStyle(.window)
    }
}

/// Owns the reader and the virtual joystick and publishes their state to the UI.
@MainActor @Observable
final class Bridge {
    var status: RemoteStatus = .searching
    var sticks = Sticks.centered
    var joystickError: String?
    var mapping: JoystickMapping {
        didSet {
            mappingBox.withLock { $0 = mapping }
            if let data = try? JSONEncoder().encode(mapping) { UserDefaults.standard.set(data, forKey: "mapping") }
        }
    }

    var isConnected: Bool {
        if case .connected = status { return true }
        return false
    }

    private let mappingBox: LockedValue<JoystickMapping>
    private var reader: RemoteReader?
    private var joystick: VirtualJoystick?
    private var lastUIUpdate = Date.distantPast

    init() {
        let saved = UserDefaults.standard.data(forKey: "mapping")
            .flatMap { try? JSONDecoder().decode(JoystickMapping.self, from: $0) } ?? JoystickMapping()
        mapping = saved
        mappingBox = LockedValue(saved)
        start()
    }

    private func start() {
        do {
            joystick = try VirtualJoystick()
        } catch {
            joystickError = "\(error)"
            FileHandle.standardError.write(Data("RCSimBridge: joystick unavailable: \(error)\n".utf8))
        }
        let joystick = joystick
        let mappingBox = mappingBox
        let reader = RemoteReader(onSticks: { [weak self] sticks, _ in
            // Hot path: straight to the virtual device, off the main thread.
            joystick?.send(mappingBox.withLock { $0 }.report(for: sticks))
            Task { @MainActor in self?.showSticks(sticks) }
        }, onStatus: { [weak self] status in
            Task { @MainActor in self?.status = status }
        })
        self.reader = reader
        Task {
            await joystick?.activate()
            if joystick != nil { FileHandle.standardError.write(Data("RCSimBridge: virtual joystick active\n".utf8)) }
            reader.start()
        }
    }

    /// The UI only needs ~30 fps.
    private func showSticks(_ sticks: Sticks) {
        let now = Date()
        guard now.timeIntervalSince(lastUIUpdate) > 1.0 / 30 || sticks == .centered else { return }
        lastUIUpdate = now
        self.sticks = sticks
    }
}

struct BridgeView: View {
    @Bindable var bridge: Bridge

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("RCSimBridge").font(.headline)
            statusRow
            if let error = bridge.joystickError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 24) {
                StickView(x: bridge.sticks.yaw, y: bridge.sticks.throttle, title: "Throttle / Yaw")
                StickView(x: bridge.sticks.roll, y: bridge.sticks.pitch, title: "Pitch / Roll")
            }
            .frame(maxWidth: .infinity)
            Divider()
            Text("Invert axes").font(.subheadline)
            HStack {
                Toggle("Throttle", isOn: $bridge.mapping.invertThrottle)
                Toggle("Yaw", isOn: $bridge.mapping.invertYaw)
                Toggle("Pitch", isOn: $bridge.mapping.invertPitch)
                Toggle("Roll", isOn: $bridge.mapping.invertRoll)
            }
            .toggleStyle(.checkbox)
            Divider()
            HStack {
                Link("Help", destination: URL(string: "https://github.com/reliasdomi/RCSimBridge#readme")!)
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
        }
        .padding(16)
        .frame(width: 340)
    }

    private var statusRow: some View {
        let (text, color): (String, Color) = switch bridge.status {
        case .searching: ("Connect the remote (bottom USB-C port) and switch it on", .secondary)
        case let .connecting(port): ("Opening \(port)…", .secondary)
        case .connected: ("Remote connected — joystick live", .green)
        case let .error(message): (message, .red)
        }
        return HStack(alignment: .top) {
            Circle().fill(color).frame(width: 8, height: 8).padding(.top, 4)
            Text(text).font(.caption).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct StickView: View {
    var x: Double
    var y: Double
    var title: String

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 10).strokeBorder(.secondary.opacity(0.5))
                Path { path in
                    path.move(to: CGPoint(x: 50, y: 0)); path.addLine(to: CGPoint(x: 50, y: 100))
                    path.move(to: CGPoint(x: 0, y: 50)); path.addLine(to: CGPoint(x: 100, y: 50))
                }
                .stroke(.secondary.opacity(0.25))
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 14, height: 14)
                    .position(x: 50 + x * 43, y: 50 - y * 43)
            }
            .frame(width: 100, height: 100)
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
    }
}

/// A value shared between the reader thread and the main actor.
final class LockedValue<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func withLock<R>(_ body: (inout Value) -> R) -> R { lock.withLock { body(&value) } }
}
