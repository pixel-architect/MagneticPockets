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
/// Shortcuts fire while the menu is open (standard for menu-bar-only apps).
private struct PocketMenu: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Toggle Pocket") {
            PocketController.shared.toggleExpanded()
        }
        .keyboardShortcut("p", modifiers: [.command, .shift])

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
}
