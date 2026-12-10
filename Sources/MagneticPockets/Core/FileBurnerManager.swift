import AppKit
import Observation
import os

/// Owns the Temporary File Burner shelf (PRD §5.6).
///
/// SAFETY RULE (adopted decision): dropped files are *copied* into
/// `~/Library/Caches/MagneticPockets/Burner/` and burning removes only those
/// copies. The user's original files are never touched. Expired copies are
/// swept at launch, on access, and by a once-per-minute timer (TTL cleanup —
/// not cursor/app polling).
@MainActor
@Observable
final class FileBurnerManager {
    /// Bumped each minute so countdown labels re-render.
    private(set) var tick = 0

    private static let logger = Logger(subsystem: "com.magneticpockets.app", category: "FileBurner")

    private let store: ProfileStore
    private let settings: SettingsStore
    private var timer: DispatchSourceTimer?

    init(store: ProfileStore, settings: SettingsStore) {
        self.store = store
        self.settings = settings
    }

    // MARK: - Lifecycle

    func start() {
        clearTransientOutputs()
        pruneUnreferencedDirectories()
        sweepExpired()
        startTimerIfNeeded()
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }

    /// The minute ticker only runs while burner items exist, so an idle app
    /// never wakes for it.
    private func startTimerIfNeeded() {
        guard timer == nil, totalItemCount > 0 else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 60, repeating: 60)
        timer.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.tick &+= 1
                self.sweepExpired()
                self.stopTimerIfIdle()
            }
        }
        timer.resume()
        self.timer = timer
    }

    private func stopTimerIfIdle() {
        guard totalItemCount == 0 else { return }
        timer?.cancel()
        timer = nil
    }

    /// Clears session-transient outputs (X-Ray transforms and Whisper's
    /// temporary drag-text file).
    private func clearTransientOutputs() {
        SmartXRayEngine.clearOutputs()
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.removeItem(
            at: base.appendingPathComponent("MagneticPockets/DragText", isDirectory: true)
        )
    }

    // MARK: - TTL

    var totalItemCount: Int {
        store.profiles.reduce(0) { profileTotal, profile in
            profileTotal + profile.slots.reduce(0) { slotTotal, slot in
                slotTotal + (slot.burnerItems?.count ?? 0)
            }
        }
    }

    /// The app is free; use the configured TTL for every item.
    var effectiveTTL: TimeInterval {
        max(15, settings.settings.burnerTTLMinutes) * 60
    }

    // MARK: - Import

    struct ImportOutcome {
        var added: Int
        var rejected: Int
    }

    @discardableResult
    func importFiles(_ urls: [URL], intoSlot slotID: UUID, inProfileWithID profileID: UUID) -> ImportOutcome {
        guard
            let profile = store.profiles.first(where: { $0.id == profileID }),
            let slot = profile.slots.first(where: { $0.id == slotID })
        else { return ImportOutcome(added: 0, rejected: urls.count) }

        var items = slot.burnerItems ?? []
        var added = 0
        var rejected = 0

        for url in urls where url.isFileURL {
            guard let copyPath = copyIntoCache(url) else {
                rejected += 1
                continue
            }
            items.append(BurnerItem(
                fileName: url.lastPathComponent,
                filePath: copyPath,
                expiresAt: Date().addingTimeInterval(effectiveTTL),
                burnAfterDrag: settings.settings.burnAfterDrag
            ))
            added += 1
        }

        if added > 0 {
            var updated = slot
            updated.burnerItems = items
            updated.content = "\(items.count) file\(items.count == 1 ? "" : "s")"
            store.updateSlot(updated, inProfileWithID: profileID)
            startTimerIfNeeded()
        }
        return ImportOutcome(added: added, rejected: rejected)
    }

    // MARK: - Burning

    var cacheSizeBytes: Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: burnerRoot,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    func burnAll() {
        for profile in store.profiles {
            for slot in profile.slots where slot.type == .fileBurner {
                guard let items = slot.burnerItems, !items.isEmpty else { continue }
                for item in items {
                    deleteCopy(for: item)
                }
                var updated = slot
                updated.burnerItems = nil
                updated.content = ""
                store.updateSlot(updated, inProfileWithID: profile.id, persist: false)
            }
        }
        store.save()
        Self.logger.info("Burned all shelf copies")
    }

    func burn(itemID: UUID, slotID: UUID, profileID: UUID) {
        guard
            let profile = store.profiles.first(where: { $0.id == profileID }),
            let slot = profile.slots.first(where: { $0.id == slotID }),
            let items = slot.burnerItems,
            let item = items.first(where: { $0.id == itemID })
        else { return }

        deleteCopy(for: item)
        let remaining = items.filter { $0.id != itemID }
        var updated = slot
        updated.burnerItems = remaining.isEmpty ? nil : remaining
        updated.content = remaining.isEmpty ? "" : "\(remaining.count) file\(remaining.count == 1 ? "" : "s")"
        store.updateSlot(updated, inProfileWithID: profileID)
        Self.logger.info("Burned shelf copy")
    }

    /// Called when a burner copy is dragged out (from the drag provider's
    /// load callback). Deletes shortly after so receivers can finish reading.
    func handleDragOut(itemID: UUID, slotID: UUID, profileID: UUID) {
        guard
            let profile = store.profiles.first(where: { $0.id == profileID }),
            let slot = profile.slots.first(where: { $0.id == slotID }),
            let item = slot.burnerItems?.first(where: { $0.id == itemID }),
            item.burnAfterDrag
        else { return }

        Task {
            try? await Task.sleep(for: .seconds(burnAfterDragDelay(for: item)))
            burn(itemID: itemID, slotID: slotID, profileID: profileID)
        }
    }

    /// Receivers may still be reading the copy when the drag completes. Give
    /// large files proportionally more headroom (≈1s per MB, bounded) instead
    /// of cutting a long Finder copy off at the flat 1.2s.
    private func burnAfterDragDelay(for item: BurnerItem) -> TimeInterval {
        let bytes =
            (try? FileManager.default.attributesOfItem(atPath: item.filePath)[.size] as? Int64)
            ?? 0
        return min(30, max(1.2, Double(bytes) / 1_000_000))
    }

    // MARK: - Expiry sweep

    func sweepExpired() {
        let now = Date()
        var changed = false

        for profile in store.profiles {
            for slot in profile.slots {
                guard let items = slot.burnerItems, !items.isEmpty else { continue }
                let expired = items.filter { $0.expiresAt <= now }
                guard !expired.isEmpty else { continue }

                for item in expired {
                    deleteCopy(for: item)
                }
                let remaining = items.filter { $0.expiresAt > now }
                var updated = slot
                updated.burnerItems = remaining.isEmpty ? nil : remaining
                updated.content = remaining.isEmpty ? "" : "\(remaining.count) file\(remaining.count == 1 ? "" : "s")"
                store.updateSlot(updated, inProfileWithID: profile.id, persist: false)
                changed = true
            }
        }

        if changed {
            store.save()
            Self.logger.info("Swept expired copies")
        }
        stopTimerIfIdle()
    }

    // MARK: - Cache directory

    private var burnerRoot: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("MagneticPockets/Burner", isDirectory: true)
    }

    private func copyIntoCache(_ url: URL) -> String? {
        let itemDirectory = burnerRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: itemDirectory, withIntermediateDirectories: true)
            let destination = itemDirectory.appendingPathComponent(url.lastPathComponent)
            try FileManager.default.copyItem(at: url, to: destination)
            return destination.path
        } catch {
            Self.logger.error("Burner copy failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Deletes only files inside our burner cache. A safety check guarantees
    /// the manager can never remove a user original.
    private func deleteCopy(for item: BurnerItem) {
        let fileURL = URL(fileURLWithPath: item.filePath).standardizedFileURL
        let root = burnerRoot.standardizedFileURL.path
        guard fileURL.path.hasPrefix(root + "/") else {
            Self.logger.error("Refusing to delete outside burner cache")
            return
        }
        let itemDirectory = fileURL.deletingLastPathComponent()
        try? FileManager.default.removeItem(at: itemDirectory)
    }

    /// Removes cache folders left behind by crashed sessions (unreferenced by
    /// any burner item).
    private func pruneUnreferencedDirectories() {
        var referenced = Set<String>()
        for profile in store.profiles {
            for slot in profile.slots {
                for item in slot.burnerItems ?? [] {
                    let directory = URL(fileURLWithPath: item.filePath)
                        .deletingLastPathComponent()
                        .standardizedFileURL
                        .path
                    referenced.insert(directory)
                }
            }
        }
        try? FileManager.default.createDirectory(at: burnerRoot, withIntermediateDirectories: true)
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: burnerRoot, includingPropertiesForKeys: nil
        ) else { return }
        for url in contents where !referenced.contains(url.standardizedFileURL.path) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
