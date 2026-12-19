import Foundation
import RCKit

/// The virtual device presents itself like an FPV radio in "USB joystick" mode (EdgeTX/OpenTX
/// "Classic" mode): a plain HID joystick with 8 axes and 8 buttons. Every FPV and drone simulator
/// already supports radios like that, so no simulator needs special support for DJI remotes.
public enum JoystickDescriptor {
    public static let axisCount = 8
    public static let buttonCount = 8
    public static let axisMaximum: UInt16 = 2047
    public static let axisCenter: UInt16 = 1024

    /// HID report descriptor: Generic Desktop / Joystick, X Y Z Rx Ry Rz Slider Dial as 16-bit
    /// 0...2047, then 8 one-bit buttons. No report ID: one 17-byte input report.
    public static let bytes: [UInt8] = [
        0x05, 0x01,       // Usage Page (Generic Desktop)
        0x09, 0x04,       // Usage (Joystick)
        0xA1, 0x01,       // Collection (Application)
        0xA1, 0x00,       //   Collection (Physical)
        0x09, 0x30,       //     Usage (X)       roll
        0x09, 0x31,       //     Usage (Y)       pitch
        0x09, 0x32,       //     Usage (Z)       throttle
        0x09, 0x33,       //     Usage (Rx)      yaw
        0x09, 0x34,       //     Usage (Ry)      camera dial
        0x09, 0x35,       //     Usage (Rz)
        0x09, 0x36,       //     Usage (Slider)
        0x09, 0x37,       //     Usage (Dial)
        0x15, 0x00,       //     Logical Minimum (0)
        0x26, 0xFF, 0x07, //     Logical Maximum (2047)
        0x75, 0x10,       //     Report Size (16)
        0x95, 0x08,       //     Report Count (8)
        0x81, 0x02,       //     Input (Data, Variable, Absolute)
        0xC0,             //   End Collection
        0x05, 0x09,       //   Usage Page (Button)
        0x19, 0x01,       //   Usage Minimum (1)
        0x29, 0x08,       //   Usage Maximum (8)
        0x15, 0x00,       //   Logical Minimum (0)
        0x25, 0x01,       //   Logical Maximum (1)
        0x75, 0x01,       //   Report Size (1)
        0x95, 0x08,       //   Report Count (8)
        0x81, 0x02,       //   Input (Data, Variable, Absolute)
        0xC0,             // End Collection
    ]

    public static let reportLength = axisCount * 2 + 1
}

/// One input report for the virtual joystick.
public struct JoystickReport: Equatable, Sendable {
    /// Axis values, 0...2047, centre 1024, in descriptor order (X Y Z Rx Ry Rz Slider Dial).
    public var axes: [UInt16]
    /// Bit 0 = button 1.
    public var buttons: UInt8

    public init(axes: [UInt16] = Array(repeating: JoystickDescriptor.axisCenter, count: JoystickDescriptor.axisCount),
                buttons: UInt8 = 0) {
        precondition(axes.count == JoystickDescriptor.axisCount)
        self.axes = axes
        self.buttons = buttons
    }

    public static let neutral = JoystickReport()

    public var bytes: [UInt8] {
        var data: [UInt8] = []
        data.reserveCapacity(JoystickDescriptor.reportLength)
        for axis in axes {
            let value = min(axis, JoystickDescriptor.axisMaximum)
            data.append(UInt8(value & 0xFF))
            data.append(UInt8(value >> 8))
        }
        data.append(buttons)
        return data
    }

    /// -1...1 to 0...2047.
    public static func axisValue(_ normalized: Double) -> UInt16 {
        let clamped = normalized.isFinite ? min(max(normalized, -1), 1) : 0
        return UInt16(((clamped + 1) / 2 * Double(JoystickDescriptor.axisMaximum)).rounded())
    }
}

/// How the remote's sticks land on the joystick's axes and buttons.
public struct JoystickMapping: Equatable, Sendable, Codable {
    public var invertThrottle = false
    public var invertYaw = false
    public var invertPitch = false
    public var invertRoll = false
    /// How far the camera dial must turn (0...1) to press button 1 (left) or button 2 (right).
    public var dialButtonThreshold = 0.6

    public init() {}

    public func report(for sticks: Sticks) -> JoystickReport {
        func axis(_ value: Double, inverted: Bool) -> UInt16 { JoystickReport.axisValue(inverted ? -value : value) }
        var axes = Array(repeating: JoystickDescriptor.axisCenter, count: JoystickDescriptor.axisCount)
        // AETR order, the default channel order of EdgeTX/Betaflight radios.
        axes[0] = axis(sticks.roll, inverted: invertRoll)
        axes[1] = axis(sticks.pitch, inverted: invertPitch)
        axes[2] = axis(sticks.throttle, inverted: invertThrottle)
        axes[3] = axis(sticks.yaw, inverted: invertYaw)
        axes[4] = axis(sticks.dial, inverted: false)
        var buttons: UInt8 = 0
        if sticks.dial <= -dialButtonThreshold { buttons |= 0b01 }
        if sticks.dial >= dialButtonThreshold { buttons |= 0b10 }
        return JoystickReport(axes: axes, buttons: buttons)
    }
}
