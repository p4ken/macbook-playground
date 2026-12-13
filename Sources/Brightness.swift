import AppKit
import ApplicationServices
import Darwin
import os

enum Brightness {
    private typealias GetBrightness = @convention(c) (
        CGDirectDisplayID,
        UnsafeMutablePointer<Float>
    ) -> Int32
    private typealias SetBrightness = @convention(c) (
        CGDirectDisplayID,
        Float
    ) -> Int32

    private static let logger = Logger(subsystem: "local.dimfloor", category: "brightness")
    private static let frameworkPath =
        "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
    private static let framework: UnsafeMutableRawPointer? = {
        guard let handle = dlopen(frameworkPath, RTLD_NOW) else {
            logger.error("Could not load DisplayServices.framework")
            return nil
        }
        return handle
    }()

    private static let getBrightness: GetBrightness? = {
        guard let framework else { return nil }
        guard let symbol = dlsym(framework, "DisplayServicesGetBrightness") else {
            logger.error("DisplayServicesGetBrightness symbol is unavailable")
            return nil
        }
        return unsafeBitCast(symbol, to: GetBrightness.self)
    }()

    private static let setBrightnessFunction: SetBrightness? = {
        guard let framework else { return nil }
        guard let symbol = dlsym(framework, "DisplayServicesSetBrightness") else {
            logger.error("DisplayServicesSetBrightness symbol is unavailable")
            return nil
        }
        return unsafeBitCast(symbol, to: SetBrightness.self)
    }()

    static func builtinScreen() -> NSScreen? {
        NSScreen.screens.first { screen in
            guard let number = screen.deviceDescription[
                NSDeviceDescriptionKey("NSScreenNumber")
            ] as? NSNumber else {
                return false
            }
            return CGDisplayIsBuiltin(CGDirectDisplayID(number.uint32Value)) != 0
        }
    }

    static func current() -> Float? {
        guard let getBrightness else { return nil }
        guard let screen = builtinScreen(),
              let number = screen.deviceDescription[
                NSDeviceDescriptionKey("NSScreenNumber")
              ] as? NSNumber else {
            logger.error("Could not find the built-in display")
            return nil
        }

        var value: Float = 0
        let result = getBrightness(CGDirectDisplayID(number.uint32Value), &value)
        guard result == 0 else {
            logger.error("DisplayServicesGetBrightness failed: \(result)")
            return nil
        }
        return value
    }

    @discardableResult
    static func set(_ value: Float) -> Bool {
        guard let setBrightnessFunction else { return false }
        guard let screen = builtinScreen(),
              let number = screen.deviceDescription[
                NSDeviceDescriptionKey("NSScreenNumber")
              ] as? NSNumber else {
            logger.error("Could not find the built-in display")
            return false
        }

        let result = setBrightnessFunction(CGDirectDisplayID(number.uint32Value), value)
        guard result == 0 else {
            logger.error("DisplayServicesSetBrightness failed: \(result)")
            return false
        }
        return true
    }
}
