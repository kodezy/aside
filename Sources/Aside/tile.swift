import AppKit
import ApplicationServices

enum Tile {
    private static var didPrompt = false

    static func isTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    static func requestTrust() {
        if !didPrompt {
            didPrompt = true
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
        }
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    static func toggle(_ config: Config) -> String? {
        guard isTrusted() else {
            requestTrust()
            return "Enable Accessibility, then Quit Aside."
        }

        guard let path = config.targetApp else {
            return "Pick an app first."
        }

        let url = URL(fileURLWithPath: path)
        guard let app = runningApp(at: url) ?? launch(url) else {
            return "App not found."
        }

        let isFront = NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier
        if !app.isHidden, isFront {
            app.hide()
            return nil
        }

        app.unhide()
        app.activate(options: [.activateIgnoringOtherApps])

        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        guard let window = frontWindow(axApp) ?? waitForWindow(axApp) else {
            return "No window open."
        }

        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        let screen = screenFor(window)
        setFrame(window, frame: tileFrame(on: screen, place: config.place, ratio: config.widthRatio))
        return nil
    }
}

private func runningApp(at url: URL) -> NSRunningApplication? {
    let path = url.standardizedFileURL.path
    return NSWorkspace.shared.runningApplications.first {
        $0.bundleURL?.standardizedFileURL.path == path
    }
}

private func launch(_ url: URL) -> NSRunningApplication? {
    guard FileManager.default.fileExists(atPath: url.path) else {
        return nil
    }
    NSWorkspace.shared.openApplication(at: url, configuration: .init()) { _, _ in }
    for _ in 0..<40 {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        if let app = runningApp(at: url) {
            return app
        }
    }
    return nil
}

private func frontWindow(_ axApp: AXUIElement) -> AXUIElement? {
    var value: AnyObject?
    if AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &value) == .success,
       let value {
        return (value as! AXUIElement)
    }

    var windowsValue: AnyObject?
    guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &windowsValue) == .success,
          let windows = windowsValue as? [AXUIElement],
          let first = windows.first
    else {
        return nil
    }
    return first
}

private func waitForWindow(_ axApp: AXUIElement) -> AXUIElement? {
    for _ in 0..<20 {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        if let window = frontWindow(axApp) {
            return window
        }
    }
    return nil
}

private func screenFor(_ window: AXUIElement) -> NSScreen {
    if let frame = getFrame(window),
       let screen = NSScreen.screens.first(where: { $0.frame.intersects(frame) }) {
        return screen
    }
    return NSScreen.main!
}

private func tileFrame(on screen: NSScreen, place: Place, ratio: Double) -> CGRect {
    let visible = screen.visibleFrame
    let width = (visible.width * ratio).rounded(.down)
    let full = place == .left || place == .right
    let height = full ? visible.height : (visible.height * 0.5).rounded(.down)

    let x: CGFloat
    switch place {
    case .left, .topLeft, .bottomLeft:
        x = visible.minX
    case .right, .topRight, .bottomRight:
        x = visible.maxX - width
    }

    let y: CGFloat
    switch place {
    case .left, .right, .bottomLeft, .bottomRight:
        y = visible.minY
    case .topLeft, .topRight:
        y = visible.maxY - height
    }

    return CGRect(x: x, y: y, width: width, height: height)
}

private func getFrame(_ window: AXUIElement) -> CGRect? {
    var positionValue: AnyObject?
    var sizeValue: AnyObject?
    guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &positionValue) == .success,
          AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeValue) == .success
    else {
        return nil
    }

    var position = CGPoint.zero
    var size = CGSize.zero
    AXValueGetValue(positionValue as! AXValue, .cgPoint, &position)
    AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)
    return cocoaFrame(CGRect(origin: position, size: size))
}

private func setFrame(_ window: AXUIElement, frame: CGRect) {
    var size = frame.size
    var position = axOrigin(for: frame)
    // Size before position so right-edge tiles don't clip past the screen.
    if let sz = AXValueCreate(.cgSize, &size) {
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sz)
    }
    if let pos = AXValueCreate(.cgPoint, &position) {
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, pos)
    }
    if let sz = AXValueCreate(.cgSize, &size) {
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sz)
    }
}

private func desktopMaxY() -> CGFloat {
    NSScreen.screens.map(\.frame.maxY).max() ?? 0
}

private func axOrigin(for cocoaFrame: CGRect) -> CGPoint {
    CGPoint(x: cocoaFrame.minX, y: desktopMaxY() - cocoaFrame.maxY)
}

private func cocoaFrame(_ axFrame: CGRect) -> CGRect {
    let y = desktopMaxY() - axFrame.minY - axFrame.height
    return CGRect(x: axFrame.minX, y: y, width: axFrame.width, height: axFrame.height)
}
