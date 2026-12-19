import RCKit
import Testing
@testable import VirtualJoystick

@Suite struct JoystickReportTests {
    @Test func reportMatchesDescriptorLength() {
        #expect(JoystickReport.neutral.bytes.count == JoystickDescriptor.reportLength)
        #expect(JoystickDescriptor.reportLength == 17)
    }

    @Test func descriptorCollectionsAreBalanced() {
        let bytes = JoystickDescriptor.bytes
        var opens = 0
        var closes = 0
        var index = 0
        // Walk short items: low 2 bits of the prefix give the data size (3 means 4 bytes).
        while index < bytes.count {
            let prefix = bytes[index]
            let size = [0, 1, 2, 4][Int(prefix & 0x03)]
            if prefix & 0xFC == 0xA0 { opens += 1 }
            if prefix == 0xC0 { closes += 1 }
            index += 1 + size
        }
        #expect(index == bytes.count)
        #expect(opens == 2)
        #expect(opens == closes)
    }

    @Test func axisValuesCoverTheRange() {
        #expect(JoystickReport.axisValue(-1) == 0)
        #expect(JoystickReport.axisValue(1) == 2047)
        #expect(JoystickReport.axisValue(0) == 1024)
        #expect(JoystickReport.axisValue(.nan) == 1024)
        #expect(JoystickReport.axisValue(3) == 2047)
    }

    @Test func axesAreLittleEndian() {
        var report = JoystickReport.neutral
        report.axes[0] = 0x0123
        #expect(Array(report.bytes.prefix(2)) == [0x23, 0x01])
    }

    @Test func mappingUsesAETROrder() {
        let sticks = Sticks(rightX: 1, rightY: -1, leftX: 0.5, leftY: 1, dial: 0)
        let report = JoystickMapping().report(for: sticks)
        #expect(report.axes[0] == 2047) // roll
        #expect(report.axes[1] == 0)    // pitch
        #expect(report.axes[2] == 2047) // throttle
        #expect(report.axes[3] == 1535) // yaw
        #expect(report.buttons == 0)
    }

    @Test func dialPressesButtons() {
        let mapping = JoystickMapping()
        #expect(mapping.report(for: Sticks(dial: -0.9)).buttons == 0b01)
        #expect(mapping.report(for: Sticks(dial: 0.9)).buttons == 0b10)
        #expect(mapping.report(for: Sticks(dial: 0.2)).buttons == 0)
    }

    @Test func inversionFlipsOnlyThatAxis() {
        var mapping = JoystickMapping()
        mapping.invertThrottle = true
        let report = mapping.report(for: Sticks(rightX: 1, leftY: 1))
        #expect(report.axes[2] == 0)
        #expect(report.axes[0] == 2047)
    }
}
