import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let profileStore: ProfileStore
    private let settingsStore: SettingsStore
    private let contextManager: AppContextManager
#if DEBUG
    /// Retains the debug Settings window (MP_OPEN_SETTINGS verification aid).
    private var debugSettingsWindow: NSWindow?
#endif

    override init() {
        let store = ProfileStore()
        let settings = SettingsStore()
        profileStore = store
        settingsStore = settings
        contextManager = AppContextManager(store: store, settings: settings)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Info.plist's LSUIElement already keeps us out of the Dock; restate
        // the policy in code so the raw binary behaves the same unbundled.
        NSApp.setActivationPolicy(.accessory)

        PocketController.shared.start(
            store: profileStore,
            context: contextManager,
            settings: settingsStore
        )

#if DEBUG
        installDebugCaptureHooks()

        // Debug aid: `MP_OPEN_SETTINGS=1` opens a window hosting the Settings
        // view at launch (used with MP_SETTINGS_TAB / MP_SELF_CAPTURE for
        // visual verification; the app's real Settings scene is menu-driven).
        if ProcessInfo.processInfo.environment["MP_OPEN_SETTINGS"] != nil {
            Task {
                try? await Task.sleep(for: .seconds(0.4))
                NSApp.activate(ignoringOtherApps: true)
                let window = NSWindow(
                    contentRect: NSRect(x: 0, y: 0, width: 500, height: 430),
                    styleMask: [.titled, .closable],
                    backing: .buffered,
                    defer: false
                )
                window.title = "MagneticPockets Settings"
                window.contentView = NSHostingView(
                    rootView: SettingsView(controller: PocketController.shared)
                )
                window.center()
                window.makeKeyAndOrderFront(nil)
                self.debugSettingsWindow = window
            }
        }
#endif
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Tear the event monitors and observers down cleanly.
        PocketController.shared.stop()
        contextManager.stop()
    }

#if DEBUG
    // MARK: - Debug capture hooks

    /// `MP_SELF_CAPTURE=/tmp/pocket.png` dumps the panel to a PNG once it's
    /// on screen; `MP_MENUBAR_CAPTURE=/tmp/strip.png` dumps the menu-bar
    /// strip (see DebugCapture.swift). `MP_CAPTURE_DELAY` shifts when the
    /// captures happen (default 0.8s).
    private func installDebugCaptureHooks() {
        let captureDelay = Double(ProcessInfo.processInfo.environment["MP_CAPTURE_DELAY"] ?? "") ?? 0.8
        if let capturePath = ProcessInfo.processInfo.environment["MP_SELF_CAPTURE"],
           !capturePath.isEmpty {
            Task {
                try? await Task.sleep(for: .seconds(captureDelay))
                DebugCapture.captureOwnWindows(to: capturePath)
            }
        }
        if let stripPath = ProcessInfo.processInfo.environment["MP_MENUBAR_CAPTURE"],
           !stripPath.isEmpty {
            Task {
                try? await Task.sleep(for: .seconds(captureDelay))
                DebugCapture.captureMenuBarStrip(to: stripPath)
            }
        }
    }
#endif
}
