import Foundation
import Sparkle

/// Thin wrapper around Sparkle's standard updater. The feed URL and EdDSA
/// public key live in Info.plist (`SUFeedURL` / `SUPublicEDKey`) — replace
/// the placeholders when the release feed and signing keys exist.
@MainActor
final class UpdateController {
    static let shared = UpdateController()

    /// True only when Info.plist carries a REAL feed URL and EdDSA key.
    /// Until the release feed exists (the bundled placeholders, or the raw
    /// SwiftPM binary with no Info.plist at all), every Sparkle check would
    /// fail — so the menu item and the Settings section hide instead of
    /// surfacing update errors to users.
    static var isAvailable: Bool {
        guard
            let info = Bundle.main.infoDictionary,
            let feed = (info["SUFeedURL"] as? String)?
                .trimmingCharacters(in: .whitespaces),
            let key = (info["SUPublicEDKey"] as? String)?
                .trimmingCharacters(in: .whitespaces),
            !feed.isEmpty,
            !feed.contains("example.com"),
            !key.isEmpty,
            key != "REPLACE_WITH_YOUR_EDDSA_PUBLIC_KEY"
        else { return false }
        return true
    }

    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )

    var automaticallyChecksForUpdates: Bool {
        get { updaterController.updater.automaticallyChecksForUpdates }
        set { updaterController.updater.automaticallyChecksForUpdates = newValue }
    }

    func checkForUpdates() {
        updaterController.checkForUpdates(nil)
    }
}
