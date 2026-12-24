#if os(macOS)
import Foundation
import IOKit.hid
import Logging

/// Over Bluetooth a DualShock 4 starts in a short report mode with sticks, buttons and
/// triggers but no touchpad, and macOS does not always switch it out of that mode.
/// Reading a feature report makes the controller send full reports (with touch data),
/// which GameController then parses into `touchpadPrimary`. SDL and Steam do the same.
/// Lasts until the controller disconnects; the matching callback runs again on reconnect.
enum FullReportEnabler {
    private static let logger = Logger(label: "com.divanmode.controller")
    private static let sonyVendorID = 0x054C
    /// Product ID → feature report to read.
    private static let featureReports: [Int: CFIndex] = [
        0x05C4: 0x02,  // DualShock 4
        0x09CC: 0x02,  // DualShock 4 (second generation)
        0x0CE6: 0x05,  // DualSense
        0x0DF2: 0x05,  // DualSense Edge
    ]
    private static var manager: IOHIDManager?

    /// Idempotent; call on the main thread.
    static func start() {
        guard manager == nil else { return }
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: sonyVendorID] as CFDictionary)
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { _, _, _, device in
            FullReportEnabler.enable(device)
        }, nil)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        let result = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        if result != kIOReturnSuccess {
            logger.warning("Cannot open Sony controllers for full reports (\(result)); the touchpad may stay silent")
        }
        self.manager = manager
    }

    private static func enable(_ device: IOHIDDevice) {
        let productID = IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int ?? 0
        guard let reportID = featureReports[productID] else { return }
        var buffer = [UInt8](repeating: 0, count: 80)
        var length = CFIndex(buffer.count)
        let result = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, reportID, &buffer, &length)
        if result == kIOReturnSuccess {
            logger.info("Enabled full reports (touchpad) on Sony controller 0x\(String(productID, radix: 16))")
        } else {
            logger.warning("Full reports request failed on Sony controller 0x\(String(productID, radix: 16)): \(result)")
        }
    }
}
#endif
