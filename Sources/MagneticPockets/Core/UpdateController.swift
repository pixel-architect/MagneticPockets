import Foundation
import Sparkle

/// Thin wrapper around Sparkle's standard updater. The feed URL and EdDSA
/// public key live in Info.plist (`SUFeedURL` / `SUPublicEDKey`) — replace
/// the placeholders when the release feed and signing keys exist.
@MainActor
final class UpdateController {
    static let shared = UpdateController()
    static let isAvailable = true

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
