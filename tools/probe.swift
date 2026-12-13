import AppKit
import ApplicationServices
import CoreFoundation
import Darwin
import IOKit
import os

private let logger = Logger(subsystem: "local.dimfloor.probe", category: "probe")

private func readLux() -> Double? {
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
    guard result == KERN_SUCCESS else { return nil }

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

private typealias GetBrightness = @convention(c) (
    CGDirectDisplayID,
    UnsafeMutablePointer<Float>
) -> Int32

private let displayServicesHandle: UnsafeMutableRawPointer? = {
    guard let handle = dlopen(
        "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",
        RTLD_NOW
    ) else {
        logger.error("Could not load DisplayServices.framework")
        return nil
    }
    return handle
}()

private let getBrightness: GetBrightness? = {
    guard let displayServicesHandle else { return nil }
    guard let symbol = dlsym(displayServicesHandle, "DisplayServicesGetBrightness") else {
        logger.error("DisplayServicesGetBrightness symbol is unavailable")
        return nil
    }
    return unsafeBitCast(symbol, to: GetBrightness.self)
}()

private func readBrightness() -> Float? {
    guard let getBrightness else { return nil }
    guard let screen = NSScreen.screens.first(where: { screen in
        guard let number = screen.deviceDescription[
            NSDeviceDescriptionKey("NSScreenNumber")
        ] as? NSNumber else {
            return false
        }
        return CGDisplayIsBuiltin(CGDirectDisplayID(number.uint32Value)) != 0
    }), let number = screen.deviceDescription[
        NSDeviceDescriptionKey("NSScreenNumber")
    ] as? NSNumber else {
        return nil
    }

    var brightness: Float = 0
    guard getBrightness(CGDirectDisplayID(number.uint32Value), &brightness) == 0 else {
        return nil
    }
    return brightness
}

private func probeEventTap(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        return Unmanaged.passUnretained(event)
    }

    guard type.rawValue == 14,
          let systemEvent = NSEvent(cgEvent: event),
          systemEvent.subtype.rawValue == 8 else {
        return Unmanaged.passUnretained(event)
    }

    let data = systemEvent.data1
    let keyCode = (data & 0xFFFF0000) >> 16
    let flags = data & 0xFFFF
    let isDown = ((flags & 0xFF00) >> 8) == 0x0A
    let isRepeat = (flags & 0x1) != 0
    print("keyCode=\(keyCode) down=\(isDown) repeat=\(isRepeat)")
    return Unmanaged.passUnretained(event)
}

let accessibilityOptions = [
    kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true
] as CFDictionary
_ = AXIsProcessTrustedWithOptions(accessibilityOptions)

let tap = CGEvent.tapCreate(
    tap: .cgSessionEventTap,
    place: .headInsertEventTap,
    options: .listenOnly,
    eventsOfInterest: CGEventMask(1 << 14),
    callback: probeEventTap,
    userInfo: nil
)

if let tap,
   let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) {
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
} else {
    logger.error("Could not create event tap; grant Accessibility permission and retry")
}

let timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
    let lux = readLux().map { String(format: "%.2f", $0) } ?? "unavailable"
    let brightness = readBrightness().map { String(format: "%.4f", $0 * 16) } ?? "unavailable"
    print("lux=\(lux) brightness=\(brightness)")
}
_ = timer
CFRunLoopRun()
