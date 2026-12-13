import AppKit
import os

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let logger = Logger(subsystem: "local.dimfloor", category: "app")
    private let defaults = UserDefaults.standard
    private var statusItem: NSStatusItem?
    private var overlay: OverlayController?
    private var keyInterceptor: KeyInterceptor?
    private var luxMenuItem: NSMenuItem?
    private var brightnessMenuItem: NSMenuItem?
    private var enabledMenuItem: NSMenuItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: [
            "enabled": true,
            "threshold": 10.0,
            "alpha": 0.6
        ])

        overlay = OverlayController(alpha: CGFloat(defaults.double(forKey: "alpha")))
        setupStatusItem()

        let interceptor = KeyInterceptor { [weak self] keyCode, isRepeat in
            self?.handleKeyDown(keyCode: keyCode, isRepeat: isRepeat) ?? false
        }
        keyInterceptor = interceptor
        interceptor.start()
    }

    func menuWillOpen(_ menu: NSMenu) {
        updateMenuReadings()
    }

    private func handleKeyDown(keyCode: Int, isRepeat: Bool) -> Bool {
        guard defaults.bool(forKey: "enabled") else { return false }
        guard keyCode == 2 || keyCode == 3 else { return false }

        let lux = AmbientLight.currentLux()
        let brightness = Brightness.current()
        let threshold = defaults.double(forKey: "threshold")

        guard let lux, lux <= threshold else {
            overlay?.hide()
            return false
        }

        if keyCode == 3,
           let brightness,
           brightness > 0,
           brightness <= (1.0 / 16.0 + 0.01) {
            overlay?.show()
            Self.logger.info("Intercepted brightness-down key (repeat: \(isRepeat))")
            return true
        }

        if keyCode == 2, overlay?.isShown == true {
            overlay?.hide()
            Self.logger.info("Intercepted brightness-up key to dismiss overlay")
            return true
        }

        return false
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(
                systemSymbolName: "moon",
                accessibilityDescription: "DimFloor"
            )
            button.toolTip = "DimFloor"
        }

        let menu = NSMenu()
        menu.delegate = self

        let luxItem = NSMenuItem(title: "照度: --", action: nil, keyEquivalent: "")
        luxItem.isEnabled = false
        menu.addItem(luxItem)
        luxMenuItem = luxItem

        let brightnessItem = NSMenuItem(title: "輝度: --", action: nil, keyEquivalent: "")
        brightnessItem.isEnabled = false
        menu.addItem(brightnessItem)
        brightnessMenuItem = brightnessItem

        menu.addItem(.separator())
        let enabledItem = NSMenuItem(
            title: "有効",
            action: #selector(toggleEnabled(_:)),
            keyEquivalent: ""
        )
        enabledItem.target = self
        menu.addItem(enabledItem)
        enabledMenuItem = enabledItem

        let alphaMenu = NSMenu()
        for value in [0.4, 0.6, 0.8] {
            let alphaItem = NSMenuItem(
                title: String(format: "%.1f", value),
                action: #selector(setAlpha(_:)),
                keyEquivalent: ""
            )
            alphaItem.target = self
            alphaItem.tag = Int(value * 10)
            alphaMenu.addItem(alphaItem)
        }
        let alphaItem = NSMenuItem(title: "濃さ", action: nil, keyEquivalent: "")
        alphaItem.submenu = alphaMenu
        menu.addItem(alphaItem)

        menu.addItem(
            withTitle: "オーバーレイを今すぐ消す",
            action: #selector(hideOverlay),
            keyEquivalent: ""
        ).target = self
        menu.addItem(.separator())
        menu.addItem(
            withTitle: "アクセシビリティ設定を開く",
            action: #selector(openAccessibilitySettings),
            keyEquivalent: ""
        ).target = self
        menu.addItem(
            withTitle: "終了",
            action: #selector(quit),
            keyEquivalent: "q"
        ).target = self

        item.menu = menu
        statusItem = item
        updateEnabledMenuItem()
        updateAlphaMenuItems()
        updateMenuReadings()
    }

    private func updateMenuReadings() {
        if let lux = AmbientLight.currentLux() {
            luxMenuItem?.title = String(format: "照度: %.2f lux", lux)
        } else {
            luxMenuItem?.title = "照度: 取得できません"
        }

        if let brightness = Brightness.current() {
            brightnessMenuItem?.title = String(format: "輝度: %.4f", brightness)
        } else {
            brightnessMenuItem?.title = "輝度: 取得できません"
        }
    }

    private func updateEnabledMenuItem() {
        enabledMenuItem?.state = defaults.bool(forKey: "enabled") ? .on : .off
    }

    private func updateAlphaMenuItems() {
        guard let alphaMenu = statusItem?.menu?.items.first(where: { $0.title == "濃さ" })?.submenu else {
            return
        }
        let selected = Int(defaults.double(forKey: "alpha") * 10)
        for item in alphaMenu.items {
            item.state = item.tag == selected ? .on : .off
        }
    }

    @objc private func toggleEnabled(_ sender: NSMenuItem) {
        let enabled = !defaults.bool(forKey: "enabled")
        defaults.set(enabled, forKey: "enabled")
        sender.state = enabled ? .on : .off
        if !enabled {
            overlay?.hide()
        }
    }

    @objc private func setAlpha(_ sender: NSMenuItem) {
        let alpha = Double(sender.tag) / 10
        defaults.set(alpha, forKey: "alpha")
        overlay?.setAlpha(CGFloat(alpha))
        updateAlphaMenuItems()
    }

    @objc private func hideOverlay() {
        overlay?.hide()
    }

    @objc private func openAccessibilitySettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        ) else {
            Self.logger.error("Could not create Accessibility settings URL")
            return
        }
        NSWorkspace.shared.open(url)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
