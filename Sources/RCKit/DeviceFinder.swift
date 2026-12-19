import Foundation
import IOKit
import IOKit.serial

/// A serial port macOS exposes, with the USB identity of the device behind it.
public struct SerialDevice: Equatable, Sendable, CustomStringConvertible {
    public var path: String
    public var vendorID: Int?
    public var productID: Int?
    public var productName: String?
    public var interfaceName: String?

    public init(path: String, vendorID: Int? = nil, productID: Int? = nil,
                productName: String? = nil, interfaceName: String? = nil) {
        self.path = path
        self.vendorID = vendorID
        self.productID = productID
        self.productName = productName
        self.interfaceName = interfaceName
    }

    /// DJI's USB vendor ID (SZ DJI Technology).
    public static let djiVendorID = 0x2CA3

    public var isDJI: Bool {
        vendorID == Self.djiVendorID
            || (productName ?? "").localizedCaseInsensitiveContains("DJI")
            || (interfaceName ?? "").localizedCaseInsensitiveContains("VCOM")
    }

    public var description: String {
        var parts = [path]
        if let vendorID, let productID { parts.append(String(format: "%04X:%04X", vendorID, productID)) }
        if let productName { parts.append(productName) }
        if let interfaceName, interfaceName != productName { parts.append(interfaceName) }
        return parts.joined(separator: "  ")
    }
}

public enum DeviceFinder {
    /// Every callout serial device (/dev/cu.*) currently present.
    public static func serialDevices() -> [SerialDevice] {
        guard let matching = IOServiceMatching(kIOSerialBSDServiceValue) else { return [] }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }

        var devices: [SerialDevice] = []
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            guard let path = property(service, kIOCalloutDeviceKey, searchParents: false) as? String else { continue }
            devices.append(SerialDevice(
                path: path,
                vendorID: (property(service, "idVendor") as? NSNumber)?.intValue,
                productID: (property(service, "idProduct") as? NSNumber)?.intValue,
                productName: property(service, "USB Product Name") as? String
                    ?? property(service, "kUSBProductString") as? String,
                interfaceName: property(service, "USB Interface Name") as? String
                    ?? property(service, "kUSBString") as? String))
        }
        return devices.sorted { $0.path < $1.path }
    }

    /// Ports that look like they belong to a DJI remote, best guesses first.
    public static func candidateRemotePorts() -> [SerialDevice] {
        // A remote exposes two CDC ports ("V1 ACM Data" and "Log ACM Data"); the log one never answers.
        serialDevices().filter(\.isDJI).sorted { lhs, rhs in
            let lhsLog = (lhs.interfaceName ?? "").localizedCaseInsensitiveContains("log")
            let rhsLog = (rhs.interfaceName ?? "").localizedCaseInsensitiveContains("log")
            return lhsLog == rhsLog ? lhs.path < rhs.path : !lhsLog
        }
    }

    private static func property(_ service: io_object_t, _ key: String, searchParents: Bool = true) -> Any? {
        let options: IOOptionBits = searchParents
            ? IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents) : 0
        return IORegistryEntrySearchCFProperty(service, kIOServicePlane, key as CFString, kCFAllocatorDefault, options)
    }
}
