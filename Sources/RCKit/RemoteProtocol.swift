import Foundation

/// Raw stick positions as the remote reports them (roughly 364...1684, centre 1024).
public struct RawSticks: Equatable, Sendable {
    public var rightHorizontal: UInt16
    public var rightVertical: UInt16
    public var leftVertical: UInt16
    public var leftHorizontal: UInt16
    public var cameraDial: UInt16

    public init(rightHorizontal: UInt16, rightVertical: UInt16, leftVertical: UInt16,
                leftHorizontal: UInt16, cameraDial: UInt16) {
        self.rightHorizontal = rightHorizontal
        self.rightVertical = rightVertical
        self.leftVertical = leftVertical
        self.leftHorizontal = leftHorizontal
        self.cameraDial = cameraDial
    }

    public static let centered = RawSticks(rightHorizontal: 1024, rightVertical: 1024,
                                           leftVertical: 1024, leftHorizontal: 1024, cameraDial: 1024)
}

/// Stick positions normalised to -1...1 (up and right are positive).
public struct Sticks: Equatable, Sendable {
    public var rightX: Double
    public var rightY: Double
    public var leftX: Double
    public var leftY: Double
    public var dial: Double

    public init(rightX: Double = 0, rightY: Double = 0, leftX: Double = 0, leftY: Double = 0, dial: Double = 0) {
        self.rightX = rightX
        self.rightY = rightY
        self.leftX = leftX
        self.leftY = leftY
        self.dial = dial
    }

    public static let centered = Sticks()

    /// With the default "Mode 2" layout: left stick = throttle/yaw, right stick = pitch/roll.
    public var throttle: Double { leftY }
    public var yaw: Double { leftX }
    public var pitch: Double { rightY }
    public var roll: Double { rightX }
}

/// What we know about the RC-N1 family's simulator/channel stream.
///
/// The request below is the one the DJI Fly app sends to read the remote's channel values; it has been
/// used by the community (mDjiController and its forks) with the RC-N1. Other models are untested:
/// see docs/COMPATIBILITY.md.
public enum RemoteProtocol {
    /// "Give me the channel values": sender 0x0A (app) -> receiver 0x06 (remote), set 0x06, id 0x01.
    public static let channelRequest = DUML.Frame(sender: 0x0A, receiver: 0x06, sequence: 0x34EB,
                                                  commandType: 0x40, commandSet: 0x06, commandID: 0x01)

    /// The encoded request, ready to write to the serial port.
    public static let channelRequestBytes: [UInt8] = channelRequest.encoded()

    /// "Enter simulator mode": set 0x06, id 0x24, payload 01. Sent once after connecting. Without it,
    /// some remotes (the RC-N1 sold with the Mini 3 among them) keep reporting centred sticks or update
    /// very slowly. The remote acknowledges with id 0x24, payload 00, then also streams id 0x26 frames.
    public static let simulatorModeRequest = DUML.Frame(sender: 0x0A, receiver: 0x06, sequence: 0x34EB,
                                                        commandType: 0x40, commandSet: 0x06, commandID: 0x24,
                                                        payload: [0x01])

    public static let simulatorModeRequestBytes: [UInt8] = simulatorModeRequest.encoded()

    /// Lowest, centre and highest raw values the sticks report.
    public static let rawMinimum = 364.0
    public static let rawCenter = 1024.0
    public static let rawMaximum = 1684.0

    /// Extracts the stick positions from a channel-values reply, or nil for any other frame.
    ///
    /// Offsets are counted from the start of the frame (0x55): five little-endian UInt16 values at
    /// 13, 16, 19, 22 and 25, one spacer byte between each.
    public static func rawSticks(from frame: DUML.Frame) -> RawSticks? {
        guard frame.commandSet == 0x06, frame.commandID == 0x01 else { return nil }
        let bytes = frame.encoded()
        guard bytes.count >= 27 else { return nil }
        func value(_ offset: Int) -> UInt16 { UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8) }
        return RawSticks(rightHorizontal: value(13), rightVertical: value(16), leftVertical: value(19),
                         leftHorizontal: value(22), cameraDial: value(25))
    }

    /// Maps a raw value to -1...1 around the centre, clamping out-of-range readings.
    public static func normalize(_ raw: UInt16) -> Double {
        let value = Double(raw)
        let result = value >= rawCenter
            ? (value - rawCenter) / (rawMaximum - rawCenter)
            : (value - rawCenter) / (rawCenter - rawMinimum)
        return min(max(result, -1), 1)
    }

    public static func sticks(from raw: RawSticks) -> Sticks {
        Sticks(rightX: normalize(raw.rightHorizontal), rightY: normalize(raw.rightVertical),
               leftX: normalize(raw.leftHorizontal), leftY: normalize(raw.leftVertical),
               dial: normalize(raw.cameraDial))
    }
}
