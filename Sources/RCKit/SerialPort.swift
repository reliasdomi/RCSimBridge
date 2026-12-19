import Darwin
import Foundation

public enum SerialPortError: Error, CustomStringConvertible {
    case open(path: String, errno: Int32)
    case configure(errno: Int32)
    case write(errno: Int32)
    case read(errno: Int32)
    case closed

    public var description: String {
        switch self {
        case let .open(path, code): "Could not open \(path): \(String(cString: strerror(code)))"
        case let .configure(code): "Could not configure the serial port: \(String(cString: strerror(code)))"
        case let .write(code): "Write failed: \(String(cString: strerror(code)))"
        case let .read(code): "Read failed: \(String(cString: strerror(code)))"
        case .closed: "The serial port is closed"
        }
    }
}

/// A minimal raw serial port over POSIX termios. The remote is a USB CDC-ACM device, so macOS needs
/// no extra driver and the baud rate is ignored by the hardware.
public final class SerialPort: @unchecked Sendable {
    public let path: String
    private var fd: Int32 = -1
    private let lock = NSLock()

    public init(path: String) {
        self.path = path
    }

    deinit { close() }

    public var isOpen: Bool { lock.withLock { fd >= 0 } }

    public func open() throws {
        // O_NONBLOCK so open() never waits for carrier detect; cleared right after.
        let descriptor = Darwin.open(path, O_RDWR | O_NOCTTY | O_NONBLOCK)
        guard descriptor >= 0 else { throw SerialPortError.open(path: path, errno: errno) }
        do {
            guard ioctl(descriptor, TIOCEXCL) != -1 else { throw SerialPortError.configure(errno: errno) }
            var options = termios()
            guard tcgetattr(descriptor, &options) == 0 else { throw SerialPortError.configure(errno: errno) }
            cfmakeraw(&options)
            options.c_cflag |= tcflag_t(CLOCAL | CREAD)
            cfsetspeed(&options, speed_t(B115200))
            // Non-canonical read: return whatever arrived, or after 50 ms with nothing.
            withUnsafeMutableBytes(of: &options.c_cc) { cc in
                cc[Int(VMIN)] = 0
                cc[Int(VTIME)] = 0
            }
            guard tcsetattr(descriptor, TCSANOW, &options) == 0 else { throw SerialPortError.configure(errno: errno) }
            tcflush(descriptor, TCIOFLUSH)
        } catch {
            Darwin.close(descriptor)
            throw error
        }
        lock.withLock { fd = descriptor }
    }

    public func close() {
        let descriptor = lock.withLock { () -> Int32 in
            let current = fd
            fd = -1
            return current
        }
        if descriptor >= 0 { Darwin.close(descriptor) }
    }

    public func write(_ bytes: [UInt8]) throws {
        let descriptor = lock.withLock { fd }
        guard descriptor >= 0 else { throw SerialPortError.closed }
        var offset = 0
        while offset < bytes.count {
            let written = bytes.withUnsafeBytes { buffer in
                Darwin.write(descriptor, buffer.baseAddress!.advanced(by: offset), bytes.count - offset)
            }
            if written > 0 {
                offset += written
            } else if written < 0, errno == EINTR || errno == EAGAIN {
                usleep(500)
            } else {
                throw SerialPortError.write(errno: errno)
            }
        }
    }

    /// Waits up to `timeout` for data and returns what is available (possibly empty).
    public func read(maxLength: Int = 512, timeout: TimeInterval) throws -> [UInt8] {
        let descriptor = lock.withLock { fd }
        guard descriptor >= 0 else { throw SerialPortError.closed }
        var poller = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
        let ready = poll(&poller, 1, Int32(max(0, timeout * 1000)))
        if ready < 0 {
            if errno == EINTR { return [] }
            throw SerialPortError.read(errno: errno)
        }
        if ready == 0 { return [] }
        if poller.revents & Int16(POLLHUP | POLLERR | POLLNVAL) != 0 { throw SerialPortError.read(errno: ENXIO) }
        var buffer = [UInt8](repeating: 0, count: maxLength)
        let count = buffer.withUnsafeMutableBytes { Darwin.read(descriptor, $0.baseAddress, maxLength) }
        if count < 0 {
            if errno == EAGAIN || errno == EINTR { return [] }
            throw SerialPortError.read(errno: errno)
        }
        if count == 0 { throw SerialPortError.read(errno: ENXIO) } // device unplugged
        return Array(buffer.prefix(count))
    }
}
