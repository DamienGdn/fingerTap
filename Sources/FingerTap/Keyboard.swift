import AppKit
import Carbon
import FingerTapCore

enum Keyboard {
    /// Posts the shortcut as if typed. Needs the Accessibility permission.
    static func send(_ shortcut: KeyShortcut) {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: shortcut.keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: shortcut.keyCode, keyDown: false) else { return }
        var flags: CGEventFlags = []
        if shortcut.modifiers.contains(.control) { flags.insert(.maskControl) }
        if shortcut.modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if shortcut.modifiers.contains(.shift) { flags.insert(.maskShift) }
        if shortcut.modifiers.contains(.command) { flags.insert(.maskCommand) }
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    /// Physical key that types `character` with the current layout (W is not at the same place
    /// in QWERTY and AZERTY). Must run on the main thread.
    static func keyCode(typing character: Character) -> UInt16? {
        let target = String(character).lowercased()
        return (UInt16(0)..<128).first { label(of: $0)?.lowercased() == target }
    }

    /// What the key prints with the current layout and no modifier, dead keys included
    /// (^ on AZERTY), or nil when it prints nothing. Must run on the main thread.
    static func label(of keyCode: UInt16) -> String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        return data.withUnsafeBytes { buffer -> String? in
            guard let layout = buffer.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return nil }
            var deadKeys: UInt32 = 0
            var length = 0
            var characters = [UniChar](repeating: 0, count: 4)
            let status = UCKeyTranslate(layout, keyCode, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                        OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, characters.count,
                                        &length, &characters)
            guard status == noErr, length > 0 else { return nil }
            return String(utf16CodeUnits: characters, count: length)
        }
    }
}

extension KeyShortcut {
    /// The shortcut typed in a key-down event, or nil for a lone modifier.
    init?(event: NSEvent) {
        let flags = event.modifierFlags
        var modifiers: Modifiers = []
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.command) { modifiers.insert(.command) }
        let special: [UInt16: String] = [
            36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 117: "⌦", 123: "←", 124: "→", 125: "↓", 126: "↑",
            115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
        ]
        // A dead key (^ on AZERTY) has no characters in its event: ask the layout instead.
        let characters = event.charactersIgnoringModifiers.flatMap { $0.isEmpty ? nil : $0 }
        guard let label = special[event.keyCode] ?? (characters ?? Keyboard.label(of: event.keyCode))?.uppercased()
        else { return nil }
        self.init(keyCode: event.keyCode, modifiers: modifiers, key: label)
    }
}
