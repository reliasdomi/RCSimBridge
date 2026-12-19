import CoreHID
import Foundation

public enum VirtualJoystickError: Error, CustomStringConvertible {
    case notPermitted

    public var description: String {
        switch self {
        case .notPermitted:
            "macOS refused to create the virtual joystick. The app must be signed with the "
                + "com.apple.developer.hid.virtual.device entitlement: use the official release build "
                + "(see docs/SIGNING.md if you build it yourself)."
        }
    }
}

/// A HID joystick that games see as if it were plugged in over USB.
///
/// Reports are coalesced: only the newest one is kept while a previous one is still being delivered,
/// so a burst of stick updates can never queue up as input lag.
public final class VirtualJoystick: Sendable {
    /// pid.codes is the open-source USB vendor ID; 0x0001 is its test product ID.
    /// Replace with a product ID registered at https://pid.codes before a public release.
    public static let vendorID: UInt32 = 0x1209
    public static let productID: UInt32 = 0x0001
    public static let productName = "RCSimBridge Joystick"

    private let device: HIDVirtualDevice
    private let pending = PendingReport()

    public init() throws {
        let properties = HIDVirtualDevice.Properties(
            descriptor: Data(JoystickDescriptor.bytes),
            vendorID: Self.vendorID,
            productID: Self.productID,
            // Some games and SDL builds skip devices whose transport is "Virtual".
            transport: .usb,
            product: Self.productName,
            manufacturer: "RCSimBridge",
            serialNumber: "RCSIM-0001")
        guard let device = HIDVirtualDevice(properties: properties) else { throw VirtualJoystickError.notPermitted }
        self.device = device
    }

    public func activate() async {
        await device.activate(delegate: NoReports())
        await deliver(.neutral)
    }

    /// Queues a report; returns immediately.
    public func send(_ report: JoystickReport) {
        guard pending.store(report) else { return }
        Task { [self] in
            while let next = pending.take() {
                await deliver(next)
            }
        }
    }

    private func deliver(_ report: JoystickReport) async {
        try? await device.dispatchInputReport(data: Data(report.bytes), timestamp: SuspendingClock.now)
    }
}

/// Holds at most one undelivered report; `store` says whether a delivery task must be started.
private final class PendingReport: @unchecked Sendable {
    private let lock = NSLock()
    private var report: JoystickReport?
    private var delivering = false

    func store(_ new: JoystickReport) -> Bool {
        lock.withLock {
            report = new
            if delivering { return false }
            delivering = true
            return true
        }
    }

    func take() -> JoystickReport? {
        lock.withLock {
            guard let next = report else {
                delivering = false
                return nil
            }
            report = nil
            return next
        }
    }
}

/// The joystick has no output or feature reports; answer the host politely.
private struct NoReports: HIDVirtualDeviceDelegate {
    func hidVirtualDevice(_ device: HIDVirtualDevice, receivedSetReportRequestOfType type: HIDReportType,
                          id: HIDReportID?, data: Data) async throws {}

    func hidVirtualDevice(_ device: HIDVirtualDevice, receivedGetReportRequestOfType type: HIDReportType,
                          id: HIDReportID?, maxSize: Int) async throws -> Data {
        Data(JoystickReport.neutral.bytes.prefix(maxSize))
    }
}
