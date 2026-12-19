import Foundation

/// Connection state of the remote, for UIs and logs.
public enum RemoteStatus: Equatable, Sendable {
    case searching
    case connecting(port: String)
    case connected(port: String)
    case error(String)
}

/// Finds the remote, polls it for channel values and reports normalised stick positions.
///
/// The remote answers one channel-values request with one reply, so the loop sends a new request as
/// soon as a reply arrives (about 100-200 updates per second) and re-sends after a short timeout.
/// It reconnects on its own when the cable is pulled or the remote is switched off.
public final class RemoteReader: @unchecked Sendable {
    public typealias SticksHandler = @Sendable (Sticks, RawSticks) -> Void
    public typealias StatusHandler = @Sendable (RemoteStatus) -> Void

    private let explicitPort: String?
    private let onSticks: SticksHandler
    private let onStatus: StatusHandler
    private let stopFlag = AtomicFlag()
    private var thread: Thread?

    /// - Parameter port: a /dev/cu.* path; nil means "find the DJI remote automatically".
    public init(port: String? = nil, onSticks: @escaping SticksHandler, onStatus: @escaping StatusHandler = { _ in }) {
        self.explicitPort = port
        self.onSticks = onSticks
        self.onStatus = onStatus
    }

    public func start() {
        guard thread == nil else { return }
        stopFlag.set(false)
        let thread = Thread { [weak self] in self?.run() }
        thread.name = "RemoteReader"
        thread.qualityOfService = .userInteractive
        self.thread = thread
        thread.start()
    }

    public func stop() {
        stopFlag.set(true)
        thread = nil
    }

    // MARK: Loop

    private func run() {
        var lastStatus: RemoteStatus?
        func report(_ status: RemoteStatus) {
            guard status != lastStatus else { return }
            lastStatus = status
            onStatus(status)
        }

        while !stopFlag.value {
            let ports = explicitPort.map { [$0] } ?? DeviceFinder.candidateRemotePorts().map(\.path)
            guard !ports.isEmpty else {
                report(.searching)
                sleep(seconds: 1)
                continue
            }
            for path in ports where !stopFlag.value {
                report(.connecting(port: path))
                do {
                    try stream(from: path) { report(.connected(port: path)) }
                } catch {
                    report(.error("\(path): \(error)"))
                }
            }
            onSticks(.centered, .centered)
            sleep(seconds: 1)
        }
    }

    /// Streams until the port fails, stays silent for too long, or `stop()` is called.
    private func stream(from path: String, onFirstReply: () -> Void) throws {
        let port = SerialPort(path: path)
        try port.open()
        defer { port.close() }

        try port.write(RemoteProtocol.simulatorModeRequestBytes)

        var decoder = DUML.StreamDecoder()
        var lastRequest = Date.distantPast
        var lastReply = Date()
        var connected = false

        while !stopFlag.value {
            let now = Date()
            if now.timeIntervalSince(lastRequest) > 0.05 {
                try port.write(RemoteProtocol.channelRequestBytes)
                lastRequest = now
            }
            let bytes = try port.read(timeout: 0.02)
            for frame in decoder.append(bytes) {
                guard let raw = RemoteProtocol.rawSticks(from: frame) else { continue }
                if !connected {
                    connected = true
                    onFirstReply()
                }
                lastReply = Date()
                onSticks(RemoteProtocol.sticks(from: raw), raw)
                // Ask for the next sample right away instead of waiting for the timer.
                try port.write(RemoteProtocol.channelRequestBytes)
                lastRequest = lastReply
            }
            if Date().timeIntervalSince(lastReply) > (connected ? 1.5 : 2.5) {
                throw RemoteReaderError.noReply
            }
        }
    }

    private func sleep(seconds: Double) {
        let deadline = Date().addingTimeInterval(seconds)
        while !stopFlag.value, Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
    }
}

public enum RemoteReaderError: Error, CustomStringConvertible {
    case noReply
    public var description: String {
        "The port opened but the remote did not answer. Use the USB-C port on the bottom of the remote, "
            + "a data cable, switch the remote on, and quit DJI Assistant 2 if it is open."
    }
}

/// A tiny lock-protected boolean shared between the reader thread and its owner.
final class AtomicFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = false
    var value: Bool { lock.withLock { stored } }
    func set(_ newValue: Bool) { lock.withLock { stored = newValue } }
}
