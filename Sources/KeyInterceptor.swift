import AppKit
import ApplicationServices
import CoreFoundation
import os

private func dimFloorEventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }

    let interceptor = Unmanaged<KeyInterceptor>.fromOpaque(userInfo).takeUnretainedValue()
    return interceptor.handle(proxy: proxy, type: type, event: event)
}

final class KeyInterceptor {
    private static let logger = Logger(subsystem: "local.dimfloor", category: "key-interceptor")

    private let shouldSwallowKeyDown: (Int, Bool) -> Bool
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var retryTimer: Timer?
    private var suppressedKeyCodes = Set<Int>()
    private var wakeObserver: NSObjectProtocol?

    init(shouldSwallowKeyDown: @escaping (Int, Bool) -> Bool) {
        self.shouldSwallowKeyDown = shouldSwallowKeyDown
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.reenableTap()
            self?.attemptStart()
        }
    }

    deinit {
        retryTimer?.invalidate()
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
    }

    func start() {
        attemptStart()
        guard tap == nil, retryTimer == nil else { return }
        retryTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            self?.attemptStart()
        }
    }

    fileprivate func handle(
        proxy: CGEventTapProxy,
        type: CGEventType,
        event: CGEvent
    ) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            reenableTap()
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

        if isDown {
            let wasSuppressed = suppressedKeyCodes.contains(keyCode)
            let shouldSuppress = shouldSwallowKeyDown(keyCode, isRepeat)
            if wasSuppressed || shouldSuppress {
                suppressedKeyCodes.insert(keyCode)
                return nil
            }
            return Unmanaged.passUnretained(event)
        }

        if suppressedKeyCodes.remove(keyCode) != nil {
            return nil
        }
        return Unmanaged.passUnretained(event)
    }

    private func attemptStart() {
        guard tap == nil else { return }

        let options = [
            kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true
        ] as CFDictionary
        guard AXIsProcessTrustedWithOptions(options) else {
            Self.logger.info("Waiting for Accessibility permission")
            return
        }

        guard let newTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(1 << 14),
            callback: dimFloorEventTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            Self.logger.error("Could not create the system-defined key event tap")
            return
        }

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, newTap, 0) else {
            Self.logger.error("Could not create the event tap run loop source")
            return
        }

        tap = newTap
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: newTap, enable: true)
        retryTimer?.invalidate()
        retryTimer = nil
        Self.logger.info("System-defined key event tap is active")
    }

    private func reenableTap() {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: true)
    }
}
