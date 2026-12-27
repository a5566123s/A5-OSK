import Foundation
import IOKit

struct HardwareKeyboard: Equatable {
    let id: String
    let name: String

    // Read device metadata only. Never open an HID device or subscribe to key reports.
    static func devices() -> [Self]? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHIDDevice"), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var results: [String: Self] = [:]
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            func value(_ name: String) -> Any? {
                IORegistryEntryCreateCFProperty(service, name as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
            }
            let pairs = value("DeviceUsagePairs") as? [[String: Int]] ?? []
            guard (value("PrimaryUsagePage") as? Int == 1 && value("PrimaryUsage") as? Int == 6)
                    || pairs.contains(where: { $0["DeviceUsagePage"] == 1 && $0["DeviceUsage"] == 6 }) else { continue }
            let transport = value("Transport") as? String ?? "HID"
            let name = value("Product") as? String ?? "键盘"
            guard !transport.localizedCaseInsensitiveContains("virtual"),
                  !name.localizedCaseInsensitiveContains("virtual"),
                  value("VirtualHIDDevice") as? Bool != true else { continue }
            let vendor = value("VendorID") as? Int ?? 0
            let product = value("ProductID") as? Int ?? 0
            let id = "\(transport):\(vendor):\(product):\(name)"
            results[id] = Self(id: id, name: "\(name) · \(transport)")
        }
        guard IOIteratorIsValid(iterator) != 0 else { return nil }
        return results.values.sorted { $0.id < $1.id }
    }
}
