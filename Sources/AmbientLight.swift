import CoreFoundation
import Foundation
import IOKit
import os

enum AmbientLight {
    private static let logger = Logger(subsystem: "local.dimfloor", category: "ambient-light")

    static func currentLux() -> Double? {
        var iterator: io_iterator_t = 0
        let result = IOServiceGetMatchingServices(
            kIOMainPortDefault,
            IOServiceMatching("AppleSPUHIDInterface"),
            &iterator
        )
        defer {
            if iterator != 0 {
                IOObjectRelease(iterator)
            }
        }
        guard result == KERN_SUCCESS else {
            logger.error("Could not find AppleSPUHIDInterface services: \(result)")
            return nil
        }

        while true {
            let entry = IOIteratorNext(iterator)
            guard entry != 0 else { return nil }
            defer { IOObjectRelease(entry) }

            if let value = IORegistryEntrySearchCFProperty(
                entry,
                kIOServicePlane,
                "CurrentLux" as CFString,
                kCFAllocatorDefault,
                IOOptionBits(kIORegistryIterateRecursively)
            ) as? NSNumber {
                return value.doubleValue
            }
        }
    }
}
