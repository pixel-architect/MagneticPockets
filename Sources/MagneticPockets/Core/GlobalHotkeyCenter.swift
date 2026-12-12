import AppKit
import Carbon.HIToolbox
import os

/// The pocket's system-wide keyboard shortcut.
///
/// Carbon hotkeys are the only public API that grabs a shortcut from ANY
/// app without asking for Accessibility permission. The system delivers them
/// on the main thread, so the handler hops onto the main actor there (the
/// same assumeIsolated pattern the mouse monitors use).
@MainActor
final class GlobalHotkeyCenter {
    static let shared = GlobalHotkeyCenter()

    /// Four-byte signature ("MPCK") that tags our hotkey events.
    private static let signature: OSType = 0x4D50_434B
    private static let hotkeyEventID: UInt32 = 1

    private static let logger = Logger(subsystem: "com.magneticpockets.app", category: "GlobalHotkey")

    /// Fires when the registered shortcut is pressed, whatever app is
    /// frontmost. Set by `PocketController`.
    var onTrigger: (() -> Void)?

    private var eventHandler: EventHandlerRef?
    private var hotKey: EventHotKeyRef?
    private(set) var isRegistered = false

    private init() {}

    // MARK: - Registration

    /// Swaps the registered shortcut to match the settings. Safe to call
    /// repeatedly: the previous registration is always removed first.
    func update(enabled: Bool, keyCode: Int, carbonModifiers: Int) {
        unregister()
        guard enabled, keyCode > 0, carbonModifiers != 0 else { return }
        installEventHandlerIfNeeded()

        let hotKeyID = EventHotKeyID(signature: Self.signature, id: Self.hotkeyEventID)
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(keyCode),
            UInt32(carbonModifiers),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &reference
        )
        guard status == noErr, let reference else {
            Self.logger.error(
                "Could not register the pocket shortcut (code \(keyCode, privacy: .public), status \(Int(status), privacy: .public))"
            )
            return
        }
        hotKey = reference
        isRegistered = true
        Self.logger.debug("Pocket shortcut registered")
    }

    /// Removes the shortcut and the Carbon handler (app termination).
    func stop() {
        unregister()
        if let eventHandler {
            RemoveEventHandler(eventHandler)
        }
        eventHandler = nil
        onTrigger = nil
    }

    private func unregister() {
        if let hotKey {
            UnregisterEventHotKey(hotKey)
        }
        hotKey = nil
        isRegistered = false
    }

    private func installEventHandlerIfNeeded() {
        guard eventHandler == nil else { return }
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        var handler: EventHandlerRef?
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            Self.hotkeyHandler,
            1,
            &spec,
            nil,
            &handler
        )
        if status == noErr {
            eventHandler = handler
        } else {
            Self.logger.error("Could not install the hotkey handler (status \(Int(status), privacy: .public))")
        }
    }

    private func fire() {
        onTrigger?()
    }

    // MARK: - The C handler

    /// Carbon delivers this on the main thread. It verifies the event is OUR
    /// hotkey, then routes to `onTrigger` on the main actor.
    private static let hotkeyHandler: @convention(c) (EventHandlerCallRef?, EventRef?, UnsafeMutableRawPointer?) -> OSStatus = { _, event, _ in
        guard let event, GetEventKind(event) == UInt32(kEventHotKeyPressed) else { return noErr }

        var hotKeyID = EventHotKeyID()
        var actualSize = 0
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            &actualSize,
            &hotKeyID
        )
        guard status == noErr, hotKeyID.signature == signature else { return noErr }

        MainActor.assumeIsolated {
            GlobalHotkeyCenter.shared.fire()
        }
        return noErr
    }

    // MARK: - Label helpers (shared with the menu and the recorder)

    /// Printable label, e.g. "⌘⌥P", for a stored shortcut.
    static func shortcutLabel(keyCode: Int, carbonModifiers: Int) -> String {
        var label = ""
        if carbonModifiers & Int(controlKey) != 0 { label += "⌃" }
        if carbonModifiers & Int(optionKey) != 0 { label += "⌥" }
        if carbonModifiers & Int(shiftKey) != 0 { label += "⇧" }
        if carbonModifiers & Int(cmdKey) != 0 { label += "⌘" }
        if let character = keyCharacter(for: keyCode) {
            label += String(character)
        } else {
            label += "Key \(keyCode)"
        }
        return label
    }

    /// NSEvent modifier flags for a stored Carbon modifier mask (menu items).
    static func eventModifiers(fromCarbon value: Int) -> NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if value & Int(cmdKey) != 0 { flags.insert(.command) }
        if value & Int(optionKey) != 0 { flags.insert(.option) }
        if value & Int(controlKey) != 0 { flags.insert(.control) }
        if value & Int(shiftKey) != 0 { flags.insert(.shift) }
        return flags
    }

    /// Carbon modifier mask for NSEvent flags (the recorder's output).
    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> Int {
        var value = 0
        if flags.contains(.command) { value += Int(cmdKey) }
        if flags.contains(.option) { value += Int(optionKey) }
        if flags.contains(.control) { value += Int(controlKey) }
        if flags.contains(.shift) { value += Int(shiftKey) }
        return value
    }

    /// Character for an ANSI virtual key code (upper-case), nil for keys the
    /// label table does not cover (F-keys, Return, Delete, Space). Virtual
    /// key codes are hardware-stable and match both Carbon and
    /// `NSEvent.keyCode`.
    static func keyCharacter(for keyCode: Int) -> Character? {
        let table: [Int: String] = [
            0x00: "A", 0x01: "S", 0x02: "D", 0x03: "F", 0x04: "H", 0x05: "G",
            0x06: "Z", 0x07: "X", 0x08: "C", 0x09: "V", 0x0B: "B", 0x0C: "Q",
            0x0D: "W", 0x0E: "E", 0x0F: "R", 0x10: "Y", 0x11: "T", 0x12: "1",
            0x13: "2", 0x14: "3", 0x15: "4", 0x16: "6", 0x17: "5", 0x18: "=",
            0x19: "9", 0x1A: "7", 0x1B: "-", 0x1C: "8", 0x1D: "0", 0x1E: "]",
            0x1F: "O", 0x20: "U", 0x21: "[", 0x22: "I", 0x23: "P", 0x25: "L",
            0x26: "J", 0x27: "'", 0x28: "K", 0x29: ";", 0x2A: "\\", 0x2B: ",",
            0x2C: "/", 0x2D: "N", 0x2E: "M", 0x2F: ".", 0x32: "`",
            0x7B: "←", 0x7C: "→", 0x7D: "↓", 0x7E: "↑",
        ]
        guard let name = table[keyCode], let character = name.first else { return nil }
        return character
    }
}
