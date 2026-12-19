import Foundation

/// DJI's DUML wire format, as spoken by the RC-N1 family over its USB "VCOM For Protocol" port.
///
/// Layout of one frame:
///
///     0      0x55 (start of frame)
///     1..2   little-endian UInt16: low 10 bits = total frame length, high 6 bits = protocol version
///     3      CRC-8 of bytes 0...2
///     4      sender
///     5      receiver
///     6..7   sequence number (little-endian)
///     8      command type / flags
///     9      command set
///     10     command id
///     11..   payload
///     last 2 CRC-16 of every byte before it (little-endian)
public enum DUML {
    public static let startByte: UInt8 = 0x55
    public static let headerLength = 11
    public static let minimumFrameLength = headerLength + 2

    // MARK: CRC

    /// CRC-8, reflected polynomial 0x8C, initial value 0x77.
    public static func crc8(_ bytes: some Sequence<UInt8>) -> UInt8 {
        var crc: UInt8 = 0x77
        for byte in bytes { crc = crc8Table[Int(crc ^ byte)] }
        return crc
    }

    /// CRC-16, reflected polynomial 0x8408, initial value 0x3692.
    public static func crc16(_ bytes: some Sequence<UInt8>) -> UInt16 {
        var crc: UInt16 = 0x3692
        for byte in bytes { crc = (crc >> 8) ^ crc16Table[Int((crc ^ UInt16(byte)) & 0xFF)] }
        return crc
    }

    private static let crc8Table: [UInt8] = (0..<256).map { index in
        var value = UInt8(index)
        for _ in 0..<8 { value = (value & 1) != 0 ? (value >> 1) ^ 0x8C : value >> 1 }
        return value
    }

    private static let crc16Table: [UInt16] = (0..<256).map { index in
        var value = UInt16(index)
        for _ in 0..<8 { value = (value & 1) != 0 ? (value >> 1) ^ 0x8408 : value >> 1 }
        return value
    }

    // MARK: Frames

    public struct Frame: Equatable, Sendable {
        public var sender: UInt8
        public var receiver: UInt8
        public var sequence: UInt16
        public var commandType: UInt8
        public var commandSet: UInt8
        public var commandID: UInt8
        public var payload: [UInt8]
        public var version: UInt8

        public init(sender: UInt8, receiver: UInt8, sequence: UInt16, commandType: UInt8,
                    commandSet: UInt8, commandID: UInt8, payload: [UInt8] = [], version: UInt8 = 1) {
            self.sender = sender
            self.receiver = receiver
            self.sequence = sequence
            self.commandType = commandType
            self.commandSet = commandSet
            self.commandID = commandID
            self.payload = payload
            self.version = version
        }

        /// The complete frame on the wire, CRCs included.
        public func encoded() -> [UInt8] {
            let length = DUML.minimumFrameLength + payload.count
            precondition(length < 1024, "DUML frames are limited to 10-bit lengths")
            let lengthField = UInt16(length) | (UInt16(version & 0x3F) << 10)
            var bytes: [UInt8] = [DUML.startByte, UInt8(lengthField & 0xFF), UInt8(lengthField >> 8)]
            bytes.append(DUML.crc8(bytes))
            bytes += [sender, receiver, UInt8(sequence & 0xFF), UInt8(sequence >> 8),
                      commandType, commandSet, commandID]
            bytes += payload
            let crc = DUML.crc16(bytes)
            bytes += [UInt8(crc & 0xFF), UInt8(crc >> 8)]
            return bytes
        }

        /// Parses exactly one complete frame. Returns nil when the bytes are not a valid frame.
        public init?(bytes: [UInt8]) {
            guard bytes.count >= DUML.minimumFrameLength, bytes[0] == DUML.startByte else { return nil }
            let lengthField = UInt16(bytes[1]) | (UInt16(bytes[2]) << 8)
            let length = Int(lengthField & 0x03FF)
            guard length == bytes.count, DUML.crc8(bytes[0..<3]) == bytes[3] else { return nil }
            let crc = UInt16(bytes[length - 2]) | (UInt16(bytes[length - 1]) << 8)
            guard DUML.crc16(bytes[0..<(length - 2)]) == crc else { return nil }
            self.init(sender: bytes[4], receiver: bytes[5],
                      sequence: UInt16(bytes[6]) | (UInt16(bytes[7]) << 8),
                      commandType: bytes[8], commandSet: bytes[9], commandID: bytes[10],
                      payload: Array(bytes[DUML.headerLength..<(length - 2)]),
                      version: UInt8(lengthField >> 10))
        }
    }

    /// Reassembles frames from an arbitrary byte stream, resynchronising after garbage or CRC errors.
    public struct StreamDecoder: Sendable {
        private var buffer: [UInt8] = []
        public private(set) var droppedBytes = 0

        public init() {}

        public mutating func append(_ bytes: some Sequence<UInt8>) -> [Frame] {
            buffer.append(contentsOf: bytes)
            var frames: [Frame] = []
            while true {
                guard let start = buffer.firstIndex(of: DUML.startByte) else {
                    droppedBytes += buffer.count
                    buffer.removeAll(keepingCapacity: true)
                    break
                }
                if start > 0 {
                    droppedBytes += start
                    buffer.removeFirst(start)
                }
                guard buffer.count >= 4 else { break }
                // Header CRC first: it tells us cheaply whether this 0x55 really starts a frame.
                guard DUML.crc8(buffer[0..<3]) == buffer[3] else {
                    droppedBytes += 1
                    buffer.removeFirst()
                    continue
                }
                let length = Int((UInt16(buffer[1]) | (UInt16(buffer[2]) << 8)) & 0x03FF)
                guard length >= DUML.minimumFrameLength else {
                    droppedBytes += 1
                    buffer.removeFirst()
                    continue
                }
                guard buffer.count >= length else { break }
                if let frame = Frame(bytes: Array(buffer[0..<length])) {
                    frames.append(frame)
                    buffer.removeFirst(length)
                } else {
                    droppedBytes += 1
                    buffer.removeFirst()
                }
            }
            return frames
        }
    }
}
