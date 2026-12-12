import AppKit
import Observation
import os

/// Tracks the frontmost application and resolves which pocket profile is
/// active. Event-driven only: one NSWorkspace activation observer, no polling.
///
/// Automatic per-app switching requires Pro and the `autoSwitchEnabled`
/// setting; otherwise (or when no profile matches) the Global profile wins.
/// Manual selection always wins until the next app activation.
@MainActor
@Observable
final class AppContextManager {
    /// Why the current profile is active, drives the header Trigger Badge.
    enum TriggerSource: Equatable {
        case globalFallback
        case appTriggered(String)
        case manual(String)
    }

    private(set) var activeProfileID: UUID?
    private(set) var activeAppName: String?
    /// Bundle ID of the frontmost app, kept current via activation events.
    /// Drives the Do Not Disturb list: while the frontmost app is on it, the
    /// pocket never slides out on its own (menu and shortcut still work).
    private(set) var frontmostBundleID: String?
    private(set) var triggerSource: TriggerSource = .globalFallback

    /// Memory Trigger: fired when an app activates a non-Global profile that
    /// has auto-peek enabled (requires automatic switching).
    var onAutoPeekTrigger: ((PocketProfile) -> Void)?

    private let store: ProfileStore
    private let settings: SettingsStore
    private let workspaceCenter = NSWorkspace.shared.notificationCenter
    private let logger = Logger(subsystem: "com.magneticpockets.app", category: "AppContext")

    /// Resolved live from the store so slot edits reflect immediately.
    /// An ID that no longer resolves (bulk import / reset recreated the
    /// profiles with fresh IDs) falls back to the Global profile instead of
    /// dangling as nil.
    var activeProfile: PocketProfile? {
        guard let activeProfileID,
              let match = store.profiles.first(where: { $0.id == activeProfileID }) else {
            return store.globalProfile
        }
        return match
    }

    init(store: ProfileStore, settings: SettingsStore) {
        self.store = store
        self.settings = settings
        activeProfileID = store.globalProfile?.id

        workspaceCenter.addObserver(
            self,
            selector: #selector(applicationDidActivate(_:)),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
    }

    /// Removes the activation observer. Called on app termination.
    func stop() {
        workspaceCenter.removeObserver(
            self,
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
    }

    /// Trigger Badge text shown in the pocket header.
    var triggerLabel: String {
        switch triggerSource {
        case .globalFallback: "Global fallback"
        case .appTriggered(let name): "Triggered by: \(name)"
        case .manual(let name): "Manual · \(name)"
        }
    }

    /// Manual override from the in-pocket profile switcher (all tiers).
    func selectProfile(_ profile: PocketProfile) {
        activeProfileID = profile.id
        triggerSource = .manual(profile.name)
        logger.debug("Manual profile override set")
    }

    /// Re-resolves the active profile after a bulk store change (JSON
    /// import, reset to defaults) that may have replaced every profile ID.
    /// Keeps the header badge and active slot list coherent instead of
    /// dangling on a stale ID until the next app activation.
    func resync() {
        if let activeProfileID,
           store.profiles.contains(where: { $0.id == activeProfileID }) {
            return
        }
        activeProfileID = store.globalProfile?.id
        triggerSource = .globalFallback
    }

    /// True while the frontmost app is on the Do Not Disturb list. The
    /// pocket's hover trigger and timed peeks stay silent there; the menu
    /// and the global shortcut always work.
    var isFrontmostAppIgnored: Bool {
        guard let frontmostBundleID else { return false }
        return settings.settings.pocketIgnoredApps.contains(frontmostBundleID)
    }

    // MARK: - Activation handling

    @objc private func applicationDidActivate(_ notification: Notification) {
        guard
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
            app.bundleIdentifier != Bundle.main.bundleIdentifier
        else { return }

        activeAppName = app.localizedName
        frontmostBundleID = app.bundleIdentifier
        resolveProfile(for: app)
    }

    private func resolveProfile(for app: NSRunningApplication) {
        if settings.settings.autoSwitchEnabled,
           let bundleID = app.bundleIdentifier,
           let match = store.profile(matchingBundleID: bundleID) {
            activeProfileID = match.id
            triggerSource = .appTriggered(app.localizedName ?? match.name)
            // A Do Not Disturb app never gets a timed peek either.
            if match.autoPeek, !settings.settings.pocketIgnoredApps.contains(bundleID) {
                logger.debug("Memory Trigger auto-peek for active app")
                onAutoPeekTrigger?(match)
            }
        } else {
            activeProfileID = store.globalProfile?.id
            triggerSource = .globalFallback
        }
    }
}
