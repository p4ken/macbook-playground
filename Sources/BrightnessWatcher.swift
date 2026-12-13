import Foundation
import os

final class BrightnessWatcher {
    private static let logger = Logger(subsystem: "local.dimfloor", category: "brightness-watcher")

    private let overlay: OverlayController
    private let isEnabled: () -> Bool
    private let threshold: () -> Double
    private var timer: Timer?
    private var activity: NSObjectProtocol?
    private var machine = DimMachine()

    init(
        overlay: OverlayController,
        isEnabled: @escaping () -> Bool,
        threshold: @escaping () -> Double
    ) {
        self.overlay = overlay
        self.isEnabled = isEnabled
        self.threshold = threshold
    }

    deinit {
        timer?.invalidate()
        if let activity {
            ProcessInfo.processInfo.endActivity(activity)
        }
    }

    func start() {
        guard timer == nil else { return }
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiated,
            reason: "Monitor display brightness for DimFloor"
        )
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.pollBrightness()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func pollBrightness() {
        guard let brightness = Brightness.current() else {
            return
        }
        guard isEnabled() else {
            execute(machine.reset())
            return
        }

        let commands = machine.handle(
            gauge: Double(brightness) * 16,
            now: ProcessInfo.processInfo.systemUptime,
            isDark: {
                AmbientLight.currentLux().map { $0 <= self.threshold() } ?? false
            }
        )
        execute(commands)
    }

    func reset() {
        execute(machine.reset())
    }

    private func execute(_ commands: [DimCommand]) {
        for command in commands {
            switch command {
            case .setGauge(let gauge):
                guard Brightness.set(Float(gauge / 16)) else {
                    Self.logger.error("Could not set the built-in display brightness")
                    execute(machine.reset())
                    return
                }
            case .showOverlay(let alpha):
                overlay.setAlpha(CGFloat(alpha))
                overlay.show()
            case .hideOverlay:
                overlay.hide()
            }
        }
    }
}
