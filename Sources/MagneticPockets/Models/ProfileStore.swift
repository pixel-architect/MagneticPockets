import Foundation
import Observation
import os

/// Owns all pocket profiles and persists them to
/// `~/Library/Application Support/MagneticPockets/profiles.json`
/// with atomic writes. Disk errors are logged, never swallowed.
@MainActor
@Observable
final class ProfileStore {
    private static let logger = Logger(subsystem: "com.magneticpockets.app", category: "ProfileStore")

    private(set) var profiles: [PocketProfile] = []
    private(set) var lastErrorDescription: String?

    private let fileURL: URL

    var globalProfile: PocketProfile? {
        profiles.first { $0.bundleID == nil }
    }

    init(fileManager: FileManager = .default) {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let directory = base.appendingPathComponent("MagneticPockets", isDirectory: true)
        fileURL = directory.appendingPathComponent("profiles.json")
        load(fileManager: fileManager)
    }

    func profile(matchingBundleID bundleID: String) -> PocketProfile? {
        profiles.first { $0.bundleID == bundleID }
    }

    /// Pre-multi-file drop zones stored a single `filePath`; fold it into
    /// `filePaths` so existing shelves keep their file.
    private func migrateLegacyFileDropPaths() {
        var changed = false
        for profileIndex in profiles.indices {
            for slotIndex in profiles[profileIndex].slots.indices
            where profiles[profileIndex].slots[slotIndex].type == .fileDrop {
                if profiles[profileIndex].slots[slotIndex].filePaths == nil,
                   let legacy = profiles[profileIndex].slots[slotIndex].filePath {
                    profiles[profileIndex].slots[slotIndex].filePaths = [legacy]
                    profiles[profileIndex].slots[slotIndex].filePath = nil
                    changed = true
                }
            }
        }
        if changed {
            save()
        }
    }

    // MARK: - Profile mutations

    func addProfile(_ profile: PocketProfile) {
        guard !profiles.contains(where: { $0.bundleID == profile.bundleID && profile.bundleID != nil }) else {
            return
        }
        profiles.append(profile)
        save()
    }

    func deleteProfile(id: UUID) {
        guard id != globalProfile?.id else { return }
        profiles.removeAll { $0.id == id }
        save()
    }

    var directoryURL: URL {
        fileURL.deletingLastPathComponent()
    }

    func updateProfile(_ profile: PocketProfile) {
        guard let index = profiles.firstIndex(where: { $0.id == profile.id }) else { return }
        profiles[index] = profile
        save()
    }

    func renameProfile(id: UUID, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = profiles.firstIndex(where: { $0.id == id })
        else { return }
        profiles[index].name = trimmed
        save()
    }

    func duplicateProfile(id: UUID) {
        guard let source = profiles.first(where: { $0.id == id }) else { return }
        let clonedSlots = source.slots.map { slot in
            var copy = slot
            copy.id = UUID()
            // Do not clone transient burner file references across profiles.
            if copy.type == .fileBurner {
                copy.burnerItems = nil
                copy.content = ""
            }
            return copy
        }
        let copy = PocketProfile(
            name: "\(source.name) Copy",
            bundleID: nil,
            iconName: source.iconName,
            appPath: source.appPath,
            autoPeek: false,
            slots: clonedSlots
        )
        profiles.append(copy)
        save()
    }

    func replaceAll(with newProfiles: [PocketProfile]) {
        guard !newProfiles.isEmpty else { return }
        profiles = newProfiles
        // An import (or a hand-edited file) may contain no bundleID-nil
        // profile at all — without a Global fallback the pocket renders a
        // dead-end (no slots, no Add Slot), so the invariant is restored
        // before the state is saved.
        ensureGlobalFallback()
        migrateLegacyFileDropPaths()
        save()
    }

    func resetToDefaults() {
        profiles = Self.seedProfiles()
        save()
    }

    // MARK: - Slot mutations

    func addSlot(_ slot: PocketSlot, toProfileWithID profileID: UUID) {
        guard let index = profiles.firstIndex(where: { $0.id == profileID }) else { return }
        profiles[index].slots.append(slot)
        save()
    }

    /// `persist: false` defers the disk write — used by the Quick Note
    /// editor's debounce so typing doesn't hammer the disk.
    func updateSlot(_ slot: PocketSlot, inProfileWithID profileID: UUID, persist: Bool = true) {
        guard
            let profileIndex = profiles.firstIndex(where: { $0.id == profileID }),
            let slotIndex = profiles[profileIndex].slots.firstIndex(where: { $0.id == slot.id })
        else { return }
        profiles[profileIndex].slots[slotIndex] = slot
        if persist {
            save()
        }
    }

    func deleteSlot(id slotID: UUID, fromProfileWithID profileID: UUID) {
        guard let index = profiles.firstIndex(where: { $0.id == profileID }) else { return }
        profiles[index].slots.removeAll { $0.id == slotID }
        save()
    }

    /// Appends dropped file paths to a FileDrop slot, deduplicated. Runs
    /// against the store's current state (not a view snapshot) so multiple
    /// drop completions arriving in any order can't overwrite each other.
    func appendFilePaths(_ paths: [String], toSlotID slotID: UUID, inProfileWithID profileID: UUID) {
        guard
            let profileIndex = profiles.firstIndex(where: { $0.id == profileID }),
            let slotIndex = profiles[profileIndex].slots.firstIndex(where: { $0.id == slotID })
        else { return }

        var slot = profiles[profileIndex].slots[slotIndex]
        var existing = slot.filePaths ?? slot.filePath.map { [$0] } ?? []
        for path in paths where !existing.contains(path) {
            existing.append(path)
        }
        guard !existing.isEmpty else { return }

        slot.filePaths = existing
        slot.filePath = nil
        if slot.title.isEmpty || slot.title == "Drop zone" {
            slot.title = URL(fileURLWithPath: existing[0]).lastPathComponent
        }
        profiles[profileIndex].slots[slotIndex] = slot
        save()
    }

    /// Appends one item to a Cross-App Bridge slot. Runs against the
    /// store's current state (not a view snapshot) so several async drop
    /// completions arriving in any order can't overwrite each other —
    /// the same guarantee `appendFilePaths` gives the FileDrop shelf.
    func appendBridgeItem(_ item: BridgeItem, toSlotID slotID: UUID, inProfileWithID profileID: UUID) {
        applyBridgeMutation(slotID: slotID, profileID: profileID) { items in
            items.append(item)
        }
    }

    /// Reorders one bridge item by the given offset, against the store's
    /// current list (a view snapshot could clobber a concurrent drop).
    func moveBridgeItem(id itemID: UUID, by offset: Int, inSlotID slotID: UUID, inProfileWithID profileID: UUID) {
        applyBridgeMutation(slotID: slotID, profileID: profileID) { items in
            guard let index = items.firstIndex(where: { $0.id == itemID }) else { return }
            let target = index + offset
            guard items.indices.contains(target) else { return }
            items.swapAt(index, target)
        }
    }

    /// Removes one bridge item by ID, against the store's current list.
    func removeBridgeItem(id itemID: UUID, fromSlotID slotID: UUID, inProfileWithID profileID: UUID) {
        applyBridgeMutation(slotID: slotID, profileID: profileID) { items in
            items.removeAll { $0.id == itemID }
        }
    }

    /// Clears every bridge item from a slot, against the store's current list.
    func clearBridgeItems(inSlotID slotID: UUID, inProfileWithID profileID: UUID) {
        applyBridgeMutation(slotID: slotID, profileID: profileID) { items in
            items.removeAll()
        }
    }

    /// Single merge point for bridge-list changes: re-reads the slot from
    /// the store, applies the mutation, refreshes the count label, saves.
    private func applyBridgeMutation(
        slotID: UUID,
        profileID: UUID,
        _ mutate: (inout [BridgeItem]) -> Void
    ) {
        guard
            let profileIndex = profiles.firstIndex(where: { $0.id == profileID }),
            let slotIndex = profiles[profileIndex].slots.firstIndex(where: { $0.id == slotID })
        else { return }

        var slot = profiles[profileIndex].slots[slotIndex]
        var items = slot.bridgeItems ?? []
        mutate(&items)
        slot.bridgeItems = items.isEmpty ? nil : items
        slot.content = items.isEmpty ? "" : "\(items.count) item\(items.count == 1 ? "" : "s")"
        profiles[profileIndex].slots[slotIndex] = slot
        save()
    }

    func moveSlot(id slotID: UUID, by offset: Int, inProfileWithID profileID: UUID) {
        guard
            let profileIndex = profiles.firstIndex(where: { $0.id == profileID }),
            let slotIndex = profiles[profileIndex].slots.firstIndex(where: { $0.id == slotID })
        else { return }
        let target = slotIndex + offset
        guard profiles[profileIndex].slots.indices.contains(target) else { return }
        profiles[profileIndex].slots.swapAt(slotIndex, target)
        save()
    }

    // MARK: - Persistence

    private func load(fileManager: FileManager) {
        do {
            try fileManager.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
        } catch {
            Self.logger.error("Could not create Application Support folder: \(error.localizedDescription, privacy: .public)")
            lastErrorDescription = "Could not create support folder"
        }

        if let data = try? Data(contentsOf: fileURL) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            do {
                profiles = try decoder.decode([PocketProfile].self, from: data)
                ensureGlobalFallback()
                migrateLegacyFileDropPaths()
                Self.logger.info("Loaded \(self.profiles.count) profiles from disk")
                return
            } catch {
                // Keep the unreadable file aside before reseeding so the
                // user's data is never silently destroyed by a decode error
                // (the reseed below overwrites profiles.json on its next save).
                quarantineUnreadableFile()
                Self.logger.error("profiles.json unreadable, reseeding defaults: \(error.localizedDescription, privacy: .public)")
                lastErrorDescription = "profiles.json unreadable — a copy was preserved next to it, defaults reseeded"
            }
        }

        profiles = Self.seedProfiles()
        save()
    }

    /// Store invariant: a Global fallback profile (bundleID == nil) always
    /// exists and is the FIRST bundleID-nil profile, so `globalProfile` and
    /// the pocket's active profile can never dangle. Without it the drawer
    /// is an unusable dead-end — no slots to show, no Add Slot button.
    private func ensureGlobalFallback() {
        guard globalProfile == nil else { return }
        Self.logger.notice("Loaded data has no Global fallback — seeding one")
        if let seeded = Self.seedProfiles().first {
            profiles.insert(seeded, at: 0)
        }
        save()
    }

    /// Copies a profiles.json that failed to decode to
    /// `profiles.json.corrupt-<timestamp>` next to itself (recovery aid).
    private func quarantineUnreadableFile() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        let stamp = ISO8601DateFormatter()
            .string(from: Date())
            .replacingOccurrences(of: ":", with: "-")
        let quarantineURL = fileURL.deletingLastPathComponent()
            .appendingPathComponent("profiles.json.corrupt-\(stamp)")
        do {
            try FileManager.default.copyItem(at: fileURL, to: quarantineURL)
            Self.logger.notice("Preserved unreadable profiles.json as \(quarantineURL.lastPathComponent, privacy: .public)")
        } catch {
            Self.logger.error("Could not preserve the unreadable profiles.json: \(error.localizedDescription, privacy: .public)")
        }
    }

    func save() {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(profiles)
            try data.write(to: fileURL, options: .atomic)
            Self.logger.info("Saved profiles atomically")
        } catch {
            Self.logger.error("Failed to save profiles: \(error.localizedDescription, privacy: .public)")
            lastErrorDescription = "Failed to save profiles"
        }
    }

    // MARK: - Seed data

    private static func seedProfiles() -> [PocketProfile] {
        [
            PocketProfile(name: "Global", bundleID: nil, iconName: "globe", slots: [
                PocketSlot(
                    type: .snippet,
                    title: "Welcome",
                    content: "MagneticPockets is yours — use + Add Slot to add tools, then delete this card."
                ),
            ]),
        ]
    }
}
