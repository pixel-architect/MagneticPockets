import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Temporary File Burner card (PRD §5.6): a self-deleting scratch shelf.
/// Dropped files are COPIED into the app cache; burning removes only those
/// copies — the user's originals are never touched.
struct FileBurnerView: View {
    let slot: PocketSlot
    let profileID: UUID
    let store: ProfileStore
    let burner: FileBurnerManager

    @State private var isTargeted = false
    @State private var confirmingBurnID: UUID?
    @State private var rejectHint: String?

    private var items: [BurnerItem] {
        slot.burnerItems ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Reading `burner.tick` keeps countdown labels fresh each minute.
            let _ = burner.tick

            HStack {
                Text(slot.title.isEmpty ? "File Burner" : slot.title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text("\(items.count) file\(items.count == 1 ? "" : "s")")
                    .font(.system(size: 9, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            if items.isEmpty {
                dropZone(prominent: true)
            } else {
                ForEach(items) { item in
                    itemRow(item)
                }
                dropZone(prominent: false)
            }

            if let rejectHint {
                Text(rejectHint)
                    .font(.system(size: 9))
                    .foregroundStyle(Color.primary.opacity(0.75))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("Copies self-delete after \(Int(burner.effectiveTTL / 60)) min. Your original files are never touched.")
                .font(.system(size: 8.5))
                .foregroundStyle(.tertiary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            handleDrop(providers)
        }
    }

    // MARK: - Rows

    private func itemRow(_ item: BurnerItem) -> some View {
        let fileURL = URL(fileURLWithPath: item.filePath)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: item.filePath))
                    .resizable()
                    .frame(width: 22, height: 22)

                VStack(alignment: .leading, spacing: 1) {
                    Text(item.fileName)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(sizeString(fileURL)) · \(countdown(for: item))")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Spacer(minLength: 0)

                Image(systemName: "hand.draw")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }

            if confirmingBurnID == item.id {
                HStack(spacing: 8) {
                    Text("Burn this copy now?")
                        .font(.system(size: 10))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("Keep") {
                        confirmingBurnID = nil
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Button("Burn") {
                        confirmingBurnID = nil
                        burner.burn(itemID: item.id, slotID: slot.id, profileID: profileID)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.secondary)
                    .controlSize(.small)
                }
            } else {
                HStack(spacing: 6) {
                    Button {
                        confirmingBurnID = item.id
                    } label: {
                        Label("Burn Now", systemImage: "flame")
                            .font(.system(size: 9, weight: .medium))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .background(Capsule().fill(.orange.opacity(0.10)))
                    .help("Delete this shelf copy immediately")
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.primary.opacity(0.04))
        )
        .contentShape(Rectangle())
        .overlay(alignment: .trailing) {
            // AppKit drag handle (SwiftUI onDrag crashes on nil provider
            // answers mid-drag). Fires only when a receiver accepts the drag,
            // which is exactly when burn-after-drag should apply.
            FileDragHandle(fileURL: fileURL) {
                PocketController.shared.burner?.handleDragOut(
                    itemID: item.id,
                    slotID: slot.id,
                    profileID: profileID
                )
            }
            .frame(width: 34, height: 34)
        }
        .help("Drag out to use — the shelf copy burns automatically when its timer ends")
    }

    private func dropZone(prominent: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "flame")
                .font(.system(size: prominent ? 14 : 11, weight: .medium))
                .foregroundStyle(isTargeted ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                .frame(width: prominent ? 28 : 20, height: prominent ? 28 : 20)

            VStack(alignment: .leading, spacing: 1) {
                Text(isTargeted ? "Release to stash (auto-deleting copy)" : (prominent ? "Drop files to burn later" : "Drop more files"))
                    .font(.system(size: prominent ? 11 : 9.5, weight: .medium))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if prominent {
                    Text("Screenshots, single-use files — they clean themselves up")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    (isTargeted ? Color.orange : Color.secondary).opacity(0.3),
                    style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                )
        )
    }

    // MARK: - Actions

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        let candidates = providers.filter {
            $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
        }
        guard !candidates.isEmpty else { return false }

        let burner = burner
        let slotID = slot.id
        let profileID = profileID
        // Cleared once per drop; completions only ever SET it, so a failure
        // notice can't be erased by a sibling file that copied fine.
        rejectHint = nil

        for provider in candidates {
            provider.loadObject(ofClass: NSURL.self) { object, _ in
                guard let url = object as? URL, url.isFileURL else { return }
                Task { @MainActor in
                    let outcome = burner.importFiles([url], intoSlot: slotID, inProfileWithID: profileID)
                    if outcome.rejected > 0 {
                        rejectHint = "Couldn't copy that file."
                    }
                }
            }
        }
        return true
    }

    private func countdown(for item: BurnerItem) -> String {
        let remaining = item.expiresAt.timeIntervalSinceNow
        if remaining <= 0 {
            return "burning…"
        }
        let minutes = Int(ceil(remaining / 60))
        if minutes >= 60 {
            let hours = minutes / 60
            return "burns in \(hours)h \(minutes % 60)m"
        }
        return "burns in \(minutes)m"
    }

    private func sizeString(_ url: URL) -> String {
        guard
            let bytes = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
        else { return "File" }
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}
