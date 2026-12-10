import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// JSON backup container for Export / Import (PRD §3).
private struct MagneticPocketsBackup: Codable {
    var version: Int = 1
    var exportedAt: Date = .now
    var settings: AppSettings
    var profiles: [PocketProfile]
}

/// Profiles & Data tab: manage app profiles (add, rename, duplicate, delete,
/// auto-switch/auto-peek) and export/import/reset JSON data.
struct ProfilesSettingsView: View {
    let controller: PocketController

    @State private var pendingDelete: PocketProfile?
    @State private var renamingID: UUID?
    @State private var renameDraft = ""
    @State private var confirmingReset = false
    @State private var statusMessage: String?

    private var profiles: [PocketProfile] {
        controller.store.profiles
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(
                "Switch profiles automatically per app",
                isOn: Binding(
                    get: { controller.settings.settings.autoSwitchEnabled },
                    set: { value in controller.settings.update { $0.autoSwitchEnabled = value } }
                )
            )

            List {
                ForEach(profiles) { profile in
                    profileRow(profile)
                        .padding(.vertical, 2)
                }
            }
            .listStyle(.inset)

            HStack(spacing: 8) {
                Button("Add App Profile…") {
                    addAppProfile()
                }
                Spacer(minLength: 0)
                Text("Picks a Bundle ID and icon from /Applications")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            // Backup, Import/Export & Reset bar
            HStack(spacing: 8) {
                Button("Export JSON…") {
                    exportBackup()
                }
                Button("Import JSON…") {
                    importBackup()
                }
                Button("Open Data Folder") {
                    NSWorkspace.shared.open(controller.store.directoryURL)
                }
                Spacer(minLength: 0)
                Button("Reset Defaults…", role: .destructive) {
                    confirmingReset = true
                }
            }
            .controlSize(.small)

            if let statusMessage {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .confirmationDialog(
            "Delete profile?",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            presenting: pendingDelete
        ) { profile in
            Button("Delete \(profile.name)", role: .destructive) {
                controller.store.deleteProfile(id: profile.id)
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: { profile in
            Text("Its slots are removed. This cannot be undone.")
        }
        .confirmationDialog(
            "Reset all settings and profiles?",
            isPresented: $confirmingReset
        ) {
            Button("Reset to Defaults", role: .destructive) {
                controller.settings.resetToDefaults()
                controller.store.resetToDefaults()
                controller.context.resync()
                controller.applyEdges()
                statusMessage = "Settings and profiles reset to defaults."
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This restores default profiles and preferences. Existing custom slots will be replaced.")
        }
    }

    // MARK: - Profile row

    @ViewBuilder
    private func profileRow(_ profile: PocketProfile) -> some View {
        HStack(spacing: 10) {
            icon(for: profile)
                .frame(width: 22, height: 22)

            if renamingID == profile.id {
                TextField("Profile name", text: $renameDraft)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        commitRename(profile)
                    }
                Button("Save") {
                    commitRename(profile)
                }
                .controlSize(.small)
                Button("Cancel") {
                    renamingID = nil
                }
                .controlSize(.small)
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text(profile.name)
                    Text(profileSubtitle(profile))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                if profile.bundleID != nil {
                    HStack(spacing: 4) {
                        Text("Auto-peek")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Toggle("Auto-peek", isOn: Binding(
                            get: { profile.autoPeek },
                            set: { value in
                                var updated = profile
                                updated.autoPeek = value
                                controller.store.updateProfile(updated)
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .help("Slide the pocket out briefly when this app activates")
                    }
                }

                Button {
                    renameDraft = profile.name
                    renamingID = profile.id
                } label: {
                    Image(systemName: "pencil")
                }
                .buttonStyle(.borderless)
                .help("Rename \(profile.name)")

                Button {
                    controller.store.duplicateProfile(id: profile.id)
                    statusMessage = "Duplicated \(profile.name)."
                } label: {
                    Image(systemName: "plus.square.on.square")
                }
                .buttonStyle(.borderless)
                .help("Duplicate \(profile.name)")

                // Any profile except THE Global fallback is deletable — a
                // duplicate of Global has no bundle ID, and it used to be
                // impossible to remove from this list.
                if profile.id != controller.store.globalProfile?.id {
                    Button {
                        pendingDelete = profile
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .help("Delete \(profile.name)")
                }
            }
        }
    }

    /// Row subtitle: bundle ID for app profiles; the Global fallback itself
    /// is labelled as such, while bundle-less duplicates read as custom
    /// (they never auto-trigger and are only reachable by manual switch).
    private func profileSubtitle(_ profile: PocketProfile) -> String {
        if let bundleID = profile.bundleID {
            return bundleID
        }
        return profile.id == controller.store.globalProfile?.id
            ? "Global fallback profile"
            : "Custom profile — manual selection only"
    }

    private func commitRename(_ profile: PocketProfile) {
        controller.store.renameProfile(id: profile.id, to: renameDraft)
        renamingID = nil
    }

    @ViewBuilder
    private func icon(for profile: PocketProfile) -> some View {
        if let path = profile.appPath, FileManager.default.fileExists(atPath: path) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                .resizable()
        } else {
            Image(systemName: profile.iconName)
                .font(.system(size: 14))
        }
    }

    // MARK: - App Profile Picker

    private func addAppProfile() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = "Add Profile"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let bundle = Bundle(url: url), let bundleID = bundle.bundleIdentifier else { return }

        let displayName = (bundle.localizedInfoDictionary?["CFBundleDisplayName"] as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? url.deletingPathExtension().lastPathComponent

        let profile = PocketProfile(
            name: displayName,
            bundleID: bundleID,
            iconName: "app",
            appPath: url.path,
            slots: []
        )
        // `addProfile` silently ignores an app that already has a profile —
        // surface that instead of the button appearing to do nothing.
        let alreadyAdded = controller.store.profiles.contains { $0.bundleID == bundleID }
        controller.store.addProfile(profile)
        statusMessage = alreadyAdded
            ? "A profile for \(displayName) already exists — nothing was added."
            : "Added profile for \(displayName)."
    }

    // MARK: - JSON Export / Import

    private func exportBackup() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "MagneticPockets-Backup.json"
        panel.prompt = "Export"

        guard panel.runModal() == .OK, let url = panel.url else { return }

        let backup = MagneticPocketsBackup(
            settings: controller.settings.settings,
            profiles: controller.store.profiles
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        do {
            let data = try encoder.encode(backup)
            try data.write(to: url, options: .atomic)
            statusMessage = "Exported \(backup.profiles.count) profiles and settings to \(url.lastPathComponent)."
        } catch {
            statusMessage = "Export failed: \(error.localizedDescription)"
        }
    }

    private func importBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = "Import"

        guard panel.runModal() == .OK, let url = panel.url else { return }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        do {
            let data = try Data(contentsOf: url)
            if let backup = try? decoder.decode(MagneticPocketsBackup.self, from: data) {
                // Validate BEFORE replacing anything: a profile-less backup
                // must not leave settings swapped while profiles stay put.
                guard !backup.profiles.isEmpty else {
                    statusMessage = "That backup contains no profiles — nothing was imported."
                    return
                }
                controller.settings.replaceAll(with: backup.settings)
                controller.store.replaceAll(with: backup.profiles)
                controller.context.resync()
                controller.applyEdges()
                statusMessage = "Imported \(backup.profiles.count) profiles and settings."
            } else {
                let profilesOnly = try decoder.decode([PocketProfile].self, from: data)
                guard !profilesOnly.isEmpty else {
                    statusMessage = "That file contains no profiles — nothing was imported."
                    return
                }
                controller.store.replaceAll(with: profilesOnly)
                controller.context.resync()
                controller.applyEdges()
                statusMessage = "Imported \(profilesOnly.count) profiles."
            }
        } catch {
            statusMessage = "Import failed: \(error.localizedDescription)"
        }
    }
}
