import AppKit
import Carbon

final class Hotkey {
    var onFire: () -> Void
    private var hotKeyRef: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private static let signature: OSType = 0x41534944 // 'ASID'

    init(onFire: @escaping () -> Void = {}) {
        self.onFire = onFire
        installHandler()
    }

    @discardableResult
    func update(from config: Config) -> Bool {
        clear()
        guard let hotkey = config.hotkey, let parsed = Self.parse(hotkey) else {
            return config.hotkey == nil
        }

        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            parsed.keyCode,
            parsed.modifiers,
            EventHotKeyID(signature: Self.signature, id: 1),
            GetEventDispatcherTarget(),
            0,
            &ref
        )
        guard status == noErr else {
            return false
        }
        hotKeyRef = ref
        return true
    }

    func clear() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
    }

    static func parse(_ hotkey: String) -> (keyCode: UInt32, modifiers: UInt32)? {
        var modifiers: UInt32 = 0
        var token = hotkey

        func take(_ symbol: String, _ flag: Int) {
            if token.contains(symbol) {
                modifiers |= UInt32(flag)
                token = token.replacingOccurrences(of: symbol, with: "")
            }
        }

        take("⌘", cmdKey)
        take("⇧", shiftKey)
        take("⌥", optionKey)
        take("⌃", controlKey)

        token = token.trimmingCharacters(in: .whitespaces)
        guard modifiers != 0, let keyCode = keyCode(for: token) else {
            return nil
        }
        return (keyCode, modifiers)
    }

    static func display(from event: NSEvent) -> String? {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard !flags.isEmpty else {
            return nil
        }

        var text = ""
        if flags.contains(.command) { text += "⌘" }
        if flags.contains(.shift) { text += "⇧" }
        if flags.contains(.option) { text += "⌥" }
        if flags.contains(.control) { text += "⌃" }

        let code = Int(event.keyCode)
        if code == kVK_Space {
            return text + "Space"
        }
        if code >= kVK_ANSI_A && code <= kVK_ANSI_Z {
            let scalar = UnicodeScalar(65 + (code - kVK_ANSI_A))!
            return text + String(Character(scalar))
        }
        return nil
    }
}

private extension Hotkey {
    func installHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let userData = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetEventDispatcherTarget(),
            { (_, event, userData) -> OSStatus in
                guard let userData else {
                    return noErr
                }
                let hotkey = Unmanaged<Hotkey>.fromOpaque(userData).takeUnretainedValue()
                var hotKeyID = EventHotKeyID()
                GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                if hotKeyID.signature == Hotkey.signature {
                    DispatchQueue.main.async {
                        hotkey.onFire()
                    }
                }
                return noErr
            },
            1,
            &eventType,
            userData,
            &handler
        )
    }

    static func keyCode(for token: String) -> UInt32? {
        if token.lowercased() == "space" {
            return UInt32(kVK_Space)
        }
        guard token.count == 1, let char = token.uppercased().utf8.first else {
            return nil
        }
        if (65...90).contains(char) {
            return UInt32(kVK_ANSI_A + Int(char - 65))
        }
        return nil
    }
}
