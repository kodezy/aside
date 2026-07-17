import AppKit

@MainActor
final class StatusMenu: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let hotkey: Hotkey
    private var config: Config
    private var status: String?

    init(hotkey: Hotkey) {
        self.hotkey = hotkey
        self.config = ConfigStore.load()
        super.init()
        if let button = item.button {
            let image = NSImage(
                systemSymbolName: "rectangle.split.2x1",
                accessibilityDescription: "Aside"
            )
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageOnly
        }
        applyHotkey()
        rebuild()
    }

    func reload() {
        config = ConfigStore.load()
        applyHotkey()
        rebuild()
    }

    @objc func toggle() {
        config = ConfigStore.load()
        status = Tile.toggle(config)
        rebuild()
    }

    @objc func setPlace(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let place = Place(rawValue: raw) else {
            return
        }
        mutate { $0.place = place }
    }

    @objc func setWidth(_ sender: NSMenuItem) {
        guard let ratio = sender.representedObject as? Double else {
            return
        }
        mutate { $0.widthRatio = ratio }
    }

    @objc func chooseApp() {
        afterMenu {
            guard let path = Prompt.app() else {
                return
            }
            self.mutate { $0.targetApp = path }
        }
    }

    @objc func setHotkey() {
        hotkey.clear()
        let current = config.hotkey
        afterMenu {
            Prompt.hotkey(current: current) { [weak self] value in
                Task { @MainActor in
                    guard let self else {
                        return
                    }
                    if let value {
                        self.mutate { $0.hotkey = value }
                    } else {
                        self.reload()
                    }
                }
            }
        }
    }

    @objc func openSettings() {
        let url = ConfigStore.path
        if !FileManager.default.fileExists(atPath: url.path) {
            try? ConfigStore.save(config)
        }
        NSWorkspace.shared.open(url)
    }

    @objc func openAccessibility() {
        Tile.requestTrust()
    }

    @objc func quit() {
        NSApp.terminate(nil)
    }
}

private extension StatusMenu {
    func afterMenu(_ work: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            Task { @MainActor in
                work()
            }
        }
    }

    func mutate(_ change: (inout Config) -> Void) {
        change(&config)
        try? ConfigStore.save(config)
        status = nil
        applyHotkey()
        rebuild()
    }

    func applyHotkey() {
        if !hotkey.update(from: config) {
            status = "Invalid hotkey."
        }
    }

    func rebuild() {
        let menu = NSMenu()

        if !Tile.isTrusted() {
            addDisabled(menu, "Enable Accessibility, then Quit Aside")
            addItem(menu, "Open Accessibility", #selector(openAccessibility))
            menu.addItem(.separator())
        } else if let status {
            addDisabled(menu, status)
            menu.addItem(.separator())
        }

        if config.targetApp != nil {
            addItem(menu, "Toggle", #selector(toggle))
            menu.addItem(.separator())
        }

        let appTitle = config.appName.map { "App (\($0))" } ?? "App"
        addItem(menu, "\(appTitle)…", #selector(chooseApp))
        menu.addItem(placeMenu())
        menu.addItem(widthMenu())
        menu.addItem(.separator())

        let hotkeyTitle = config.hotkey.map { "Hotkey (\($0))…" } ?? "Hotkey…"
        addItem(menu, hotkeyTitle, #selector(setHotkey), symbol: "keyboard")
        addItem(menu, "Settings…", #selector(openSettings), symbol: "gearshape")
        menu.addItem(.separator())
        addItem(menu, "Quit", #selector(quit), key: "q")

        item.menu = menu
    }

    func placeMenu() -> NSMenuItem {
        let child = NSMenu()
        for place in [Place.left, .right] {
            addPlace(child, place)
        }
        child.addItem(.separator())
        for place in [Place.topLeft, .topRight, .bottomLeft, .bottomRight] {
            addPlace(child, place)
        }

        let parent = NSMenuItem(title: "Place (\(config.place.label))", action: nil, keyEquivalent: "")
        parent.submenu = child
        return parent
    }

    func addPlace(_ menu: NSMenu, _ place: Place) {
        let entry = NSMenuItem(title: place.label, action: #selector(setPlace(_:)), keyEquivalent: "")
        entry.representedObject = place.rawValue
        entry.state = config.place == place ? .on : .off
        entry.target = self
        menu.addItem(entry)
    }

    func widthMenu() -> NSMenuItem {
        let widths: [(String, Double)] = [
            ("1/5", 0.20),
            ("1/4", 0.25),
            ("1/3", 0.33),
            ("2/5", 0.40),
            ("1/2", 0.50),
        ]
        let current = widths.first { abs(config.widthRatio - $0.1) < 0.011 }?.0 ?? "…"
        return submenu(
            "Width (\(current))",
            items: widths.map { ($0.0, $0.1, abs(config.widthRatio - $0.1) < 0.011) },
            action: #selector(setWidth(_:))
        )
    }

    func addItem(
        _ menu: NSMenu,
        _ title: String,
        _ action: Selector,
        key: String = "",
        symbol: String? = nil
    ) {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: key)
        entry.target = self
        if let symbol {
            let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            image?.isTemplate = true
            entry.image = image
        }
        menu.addItem(entry)
    }

    func addDisabled(_ menu: NSMenu, _ title: String) {
        let entry = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        entry.isEnabled = false
        menu.addItem(entry)
    }

    func submenu(_ title: String, items: [(String, Any, Bool)], action: Selector) -> NSMenuItem {
        let child = NSMenu()
        for (label, value, on) in items {
            let entry = NSMenuItem(title: label, action: action, keyEquivalent: "")
            entry.representedObject = value
            entry.state = on ? .on : .off
            entry.target = self
            child.addItem(entry)
        }
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        parent.submenu = child
        return parent
    }
}
