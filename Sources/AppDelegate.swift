import AppKit
import os

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let logger = Logger(subsystem: "local.dimfloor", category: "app")
    private let defaults = UserDefaults.standard
    private var statusItem: NSStatusItem?
    private var brightnessWatcher: BrightnessWatcher?
    private var luxMenuItem: NSMenuItem?
    private var brightnessMenuItem: NSMenuItem?
    private var enabledMenuItem: NSMenuItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: [
            "enabled": true,
            "threshold": 10.0
        ])

        let overlay = OverlayController(alpha: 0.4)
        setupStatusItem()

        let watcher = BrightnessWatcher(
            overlay: overlay,
            isEnabled: { [weak self] in self?.defaults.bool(forKey: "enabled") ?? false },
            threshold: { [weak self] in self?.defaults.double(forKey: "threshold") ?? 10.0 }
        )
        brightnessWatcher = watcher
        watcher.start()
    }

    func menuWillOpen(_ menu: NSMenu) {
        updateMenuReadings()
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
        updateMenuReadings()
    }

    private func updateMenuReadings() {
        if let lux = AmbientLight.currentLux() {
            luxMenuItem?.title = String(format: "照度: %.2f lux", lux)
        } else {
            luxMenuItem?.title = "照度: 取得できません"
        }

        if let brightness = Brightness.current() {
            brightnessMenuItem?.title = String(format: "輝度: %.4f", brightness * 16)
        } else {
            brightnessMenuItem?.title = "輝度: 取得できません"
        }
    }

    private func updateEnabledMenuItem() {
        enabledMenuItem?.state = defaults.bool(forKey: "enabled") ? .on : .off
    }

    @objc private func toggleEnabled(_ sender: NSMenuItem) {
        let enabled = !defaults.bool(forKey: "enabled")
        defaults.set(enabled, forKey: "enabled")
        sender.state = enabled ? .on : .off
        if !enabled {
            brightnessWatcher?.reset()
        }
    }

    @objc private func hideOverlay() {
        brightnessWatcher?.reset()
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
