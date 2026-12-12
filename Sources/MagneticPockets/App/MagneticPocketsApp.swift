import AppKit
import SwiftUI

@main
struct MagneticPocketsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            PocketMenu()
        } label: {
            // "magnet" per the brief; MagnetIcon draws a template mark on
            // symbol catalogs that don't ship the glyph.
            MagnetIcon(size: 16)
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView(controller: PocketController.shared)
        }
    }
}

/// The menu that drops from the magnet icon.
/// Shortcuts fire while the menu is open (standard for menu-bar-only apps);
/// the Toggle Pocket shortcut mirrors the global one from Settings.
private struct PocketMenu: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Toggle Pocket") {
            PocketController.shared.toggleExpanded()
        }
        .keyboardShortcut(toggleKeyEquivalent, modifiers: toggleModifiers)

        Button("Settings…") {
            // Activation is allowed for the Settings window only
            // (claude.md invariant); the pocket drawer never activates.
            NSApp.activate(ignoringOtherApps: true)
            openSettings()
        }
        .keyboardShortcut(",", modifiers: .command)

        if UpdateController.isAvailable {
            Button("Check for Updates…") {
                UpdateController.shared.checkForUpdates()
            }
        }

        Button("Support MagneticPockets…") {
            NSWorkspace.shared.open(SupportSettingsView.coffeeURL)
        }

        Divider()

        Button("Quit MagneticPockets") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q", modifiers: .command)
    }

    /// Falls back to Command+Shift+P when the global shortcut is off or not
    /// yet registered, so the menu item always shows something sensible.
    private var toggleKeyEquivalent: KeyEquivalent {
        guard let stored = PocketController.shared.settings?.settings,
              stored.globalHotkeyEnabled,
              let character = GlobalHotkeyCenter.keyCharacter(for: stored.globalHotkeyKeyCode)
        else { return "p" }
        return KeyEquivalent(character)
    }

    private var toggleModifiers: EventModifiers {
        guard let stored = PocketController.shared.settings?.settings,
              stored.globalHotkeyEnabled
        else { return [.command, .shift] }
        let flags = GlobalHotkeyCenter.eventModifiers(fromCarbon: stored.globalHotkeyModifiers)
        var modifiers: EventModifiers = []
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        return modifiers
    }
}
