import AppKit

@main
enum AppEntry {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)

        let hotkey = Hotkey()
        let status = StatusMenu(hotkey: hotkey)
        hotkey.onFire = {
            Task { @MainActor in
                status.toggle()
            }
        }

        app.run()
    }
}
