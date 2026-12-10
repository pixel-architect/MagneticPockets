import Foundation
import Observation
import os

/// Owns `AppSettings` and persists it atomically alongside the profiles.
@MainActor
@Observable
final class SettingsStore {
    private static let logger = Logger(subsystem: "com.magneticpockets.app", category: "SettingsStore")

    private(set) var settings: AppSettings = .init()
    private(set) var lastErrorDescription: String?

    private let fileURL: URL

    init(fileManager: FileManager = .default) {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let directory = base.appendingPathComponent("MagneticPockets", isDirectory: true)
        fileURL = directory.appendingPathComponent("settings.json")

        // A missing file is the normal first launch; an unreadable one is
        // logged (never swallowed) so defaults falling back is diagnosable —
        // mirroring ProfileStore's disk-error rule.
        guard fileManager.fileExists(atPath: fileURL.path) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            settings = try JSONDecoder().decode(AppSettings.self, from: data)
        } catch {
            Self.logger.error("settings.json unreadable, using defaults: \(error.localizedDescription, privacy: .public)")
            lastErrorDescription = "settings.json unreadable — defaults restored"
        }
    }

    /// `persist: false` defers the disk write (used while sliders / resize
    /// handles are dragged; call `save()` once the interaction ends).
    func update(persist: Bool = true, _ mutate: (inout AppSettings) -> Void) {
        mutate(&settings)
        if persist {
            save()
        }
    }

    func replaceAll(with newSettings: AppSettings) {
        settings = newSettings
        save()
    }

    func resetToDefaults() {
        settings = AppSettings()
        save()
    }

    func save() {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(settings)
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try data.write(to: fileURL, options: .atomic)
        } catch {
            Self.logger.error("Failed to save settings: \(error.localizedDescription, privacy: .public)")
            lastErrorDescription = "Failed to save settings"
        }
    }
}
