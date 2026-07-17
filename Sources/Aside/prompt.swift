import AppKit
import UniformTypeIdentifiers

enum Prompt {
    @MainActor
    private static var hotkeyPanel: HotkeyPanel?

    /// Returns the absolute path to the selected `.app`.
    @MainActor
    static func app() -> String? {
        let panel = NSOpenPanel()
        panel.message = "Select the app to tile"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]

        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        let result = panel.runModal()
        NSApp.setActivationPolicy(.accessory)

        guard result == .OK, let url = panel.url else {
            return nil
        }
        return url.standardizedFileURL.path
    }

    @MainActor
    static func hotkey(current: String?, onComplete: @escaping (String?) -> Void) {
        let panel = HotkeyPanel(current: current) { value in
            hotkeyPanel = nil
            onComplete(value)
        }
        hotkeyPanel = panel
        panel.show()
    }
}

@MainActor
private final class HotkeyPanel: NSObject, NSWindowDelegate {
    private let onComplete: (String?) -> Void
    private var window: NSWindow!
    private var label: NSTextField!
    private var hint: NSTextField!
    private var saveButton: NSButton!
    private var retryButton: NSButton!
    private var finished = false
    private var pending: String?

    init(current: String?, onComplete: @escaping (String?) -> Void) {
        self.onComplete = onComplete
        super.init()

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 160),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Hotkey"
        window.level = .floating
        window.center()
        window.delegate = self
        window.isReleasedWhenClosed = false

        let catcher = KeyCatcher { [weak self] event in
            self?.handle(event)
        }

        let label = NSTextField(labelWithString: current ?? "Press keys…")
        label.alignment = .center
        label.font = .systemFont(ofSize: 22, weight: .semibold)
        label.translatesAutoresizingMaskIntoConstraints = false

        let hint = NSTextField(labelWithString: "Example: ⌘⇧Space · Esc cancels")
        hint.alignment = .center
        hint.textColor = .secondaryLabelColor
        hint.font = .systemFont(ofSize: 12)
        hint.translatesAutoresizingMaskIntoConstraints = false

        let save = NSButton(title: "Save", target: self, action: #selector(confirmPending))
        save.keyEquivalent = "\r"
        save.isHidden = true
        save.translatesAutoresizingMaskIntoConstraints = false

        let retry = NSButton(title: "Retry", target: self, action: #selector(retryCapture))
        retry.isHidden = true
        retry.translatesAutoresizingMaskIntoConstraints = false

        let row = NSStackView(views: [retry, save])
        row.orientation = .horizontal
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false

        catcher.addSubview(label)
        catcher.addSubview(hint)
        catcher.addSubview(row)
        window.contentView = catcher

        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: catcher.centerXAnchor),
            label.topAnchor.constraint(equalTo: catcher.topAnchor, constant: 28),
            hint.centerXAnchor.constraint(equalTo: catcher.centerXAnchor),
            hint.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 8),
            row.centerXAnchor.constraint(equalTo: catcher.centerXAnchor),
            row.topAnchor.constraint(equalTo: hint.bottomAnchor, constant: 16),
        ])

        self.window = window
        self.label = label
        self.hint = hint
        self.saveButton = save
        self.retryButton = retry
    }

    func show() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(window.contentView)
    }

    func windowWillClose(_ notification: Notification) {
        finish(nil)
    }

    @objc private func confirmPending() {
        finish(pending)
    }

    @objc private func retryCapture() {
        pending = nil
        label.stringValue = "Press keys…"
        hint.stringValue = "Example: ⌘⇧Space · Esc cancels"
        saveButton.isHidden = true
        retryButton.isHidden = true
        window.makeFirstResponder(window.contentView)
    }

    private func handle(_ event: NSEvent) {
        if event.keyCode == 53 {
            finish(nil)
            return
        }
        if pending != nil {
            return
        }
        guard let value = Hotkey.display(from: event) else {
            label.stringValue = "Try again"
            hint.stringValue = "Need a modifier + letter or Space. Example: ⌘⇧Space"
            return
        }
        pending = value
        label.stringValue = value
        hint.stringValue = "Save this hotkey?"
        saveButton.isHidden = false
        retryButton.isHidden = false
    }

    private func finish(_ value: String?) {
        guard !finished else {
            return
        }
        finished = true
        window.delegate = nil
        window.close()
        NSApp.setActivationPolicy(.accessory)
        onComplete(value)
    }
}

private final class KeyCatcher: NSView {
    private let onKey: (NSEvent) -> Void

    init(onKey: @escaping (NSEvent) -> Void) {
        self.onKey = onKey
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        window?.makeFirstResponder(self)
    }

    override func keyDown(with event: NSEvent) {
        onKey(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        onKey(event)
        return true
    }
}
