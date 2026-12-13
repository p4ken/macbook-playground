import AppKit
import CoreGraphics

final class OverlayController {
    private let window: NSWindow?
    private var alpha: CGFloat
    private var generation = 0
    private(set) var isShown = false
    private var screenParametersObserver: NSObjectProtocol?

    init(alpha: CGFloat) {
        self.alpha = alpha
        if let screen = Brightness.builtinScreen() {
            let overlayWindow = NSWindow(
                contentRect: screen.frame,
                styleMask: .borderless,
                backing: .buffered,
                defer: false
            )
            overlayWindow.backgroundColor = .black.withAlphaComponent(alpha)
            overlayWindow.isOpaque = false
            overlayWindow.hasShadow = false
            overlayWindow.ignoresMouseEvents = true
            overlayWindow.isReleasedWhenClosed = false
            overlayWindow.sharingType = .none
            overlayWindow.level = NSWindow.Level(
                rawValue: Int(CGWindowLevelForKey(.screenSaverWindow))
            )
            overlayWindow.collectionBehavior = [
                .canJoinAllSpaces,
                .stationary,
                .fullScreenAuxiliary,
                .ignoresCycle
            ]
            window = overlayWindow
        } else {
            window = nil
        }

        screenParametersObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.updateFrame()
        }
    }

    deinit {
        if let screenParametersObserver {
            NotificationCenter.default.removeObserver(screenParametersObserver)
        }
    }

    func show() {
        guard let window, let screen = Brightness.builtinScreen() else { return }
        generation += 1
        window.setFrame(screen.frame, display: true)
        window.backgroundColor = .black.withAlphaComponent(alpha)
        if isShown {
            return
        }

        isShown = true
        window.alphaValue = 0
        window.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            window.animator().alphaValue = 1
        }
    }

    func hide() {
        guard isShown, let window else { return }
        isShown = false
        generation += 1
        let hideGeneration = generation

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.15
            window.animator().alphaValue = 0
        }, completionHandler: { [weak self, weak window] in
            guard let self, self.generation == hideGeneration else { return }
            window?.orderOut(nil)
        })
    }

    func setAlpha(_ alpha: CGFloat) {
        self.alpha = alpha
        window?.backgroundColor = .black.withAlphaComponent(alpha)
    }

    private func updateFrame() {
        guard let screen = Brightness.builtinScreen() else { return }
        window?.setFrame(screen.frame, display: true)
    }
}
