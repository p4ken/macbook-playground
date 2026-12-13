import Foundation
import os

final class BrightnessWatcher {
    private static let logger = Logger(subsystem: "local.dimfloor", category: "brightness-watcher")
    private static let overlayBrightness: Float = 0.25 / 16.0

    private let overlay: OverlayController
    private let isEnabled: () -> Bool
    private let threshold: () -> Double
    private var timer: Timer?
    private var previousBrightness: Float?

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
    }

    func start() {
        guard timer == nil else { return }
        previousBrightness = Brightness.current()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.pollBrightness()
        }
    }

    private func pollBrightness() {
        guard let brightness = Brightness.current() else {
            previousBrightness = nil
            return
        }

        let previous = previousBrightness
        let brightnessChanged = previous.map { $0 != brightness } ?? false
        let reachedZero = previous.map { $0 > 0 && brightness == 0 } ?? false

        guard isEnabled() else {
            overlay.hide()
            previousBrightness = brightness
            return
        }

        let needsLux = reachedZero
            || (overlay.isShown && (brightnessChanged || brightness > Self.overlayBrightness))
        let lux = needsLux ? AmbientLight.currentLux() : nil
        let isDark = lux.map { $0 <= threshold() } ?? false

        if reachedZero && isDark {
            if Brightness.set(Self.overlayBrightness) {
                overlay.show()
                previousBrightness = Self.overlayBrightness
                Self.logger.info("Restored minimum brightness and showed the overlay")
                return
            }
            Self.logger.error("Could not prevent the built-in display from turning off")
            previousBrightness = brightness
            return
        }

        if overlay.isShown {
            if brightnessChanged && !isDark {
                overlay.hide()
                previousBrightness = brightness
                return
            }

            if brightness > Self.overlayBrightness {
                if isDark {
                    if !Brightness.set(Self.overlayBrightness) {
                        Self.logger.error("Could not restore minimum display brightness")
                    }
                    overlay.hide()
                } else {
                    overlay.hide()
                }
            }

            previousBrightness = brightness
            return
        }

        previousBrightness = brightness
    }
}
