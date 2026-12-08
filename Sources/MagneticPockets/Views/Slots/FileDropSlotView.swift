import SwiftUI
import UniformTypeIdentifiers

/// File drop-zone slot: a shelf that accumulates dragged files (deduplicated,
/// paths only — files are never copied into the app), shows icon/name/size
/// per file, and supports dragging each file back out into other apps with
/// its real name preserved.
struct FileDropSlotView: View {
    let slot: PocketSlot
    let profileID: UUID
    let store: ProfileStore

    @State private var isTargeted = false

    /// New shelves use `filePaths`; legacy slots are migrated on load.
    private var storedPaths: [String] {
        if let paths = slot.filePaths, !paths.isEmpty {
            return paths
        }
        if let legacy = slot.filePath {
            return [legacy]
        }
        return []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if storedPaths.isEmpty {
                dropTarget
            } else {
                ForEach(Array(storedPaths.prefix(4).enumerated()), id: \.offset) { _, path in
                    fileRow(for: URL(fileURLWithPath: path))
                }
                if storedPaths.count > 4 {
                    Text("+ \(storedPaths.count - 4) more")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                        .padding(.leading, 2)
                }
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            handleDrop(providers)
        }
    }

    // MARK: - Rows

    private var dropTarget: some View {
        HStack(spacing: 10) {
            Image(systemName: "folder.badge.plus")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(isTargeted ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(slot.title.isEmpty ? "Drop zone" : slot.title)
                    .font(.system(size: 12, weight: .medium))
                Text(isTargeted ? "Release to stash the files" : "Drop files here")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(
                    Color.primary.opacity(isTargeted ? 0.55 : 0.25),
                    style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                )
        )
        .help("Drop files here — they pile up like a shelf")
    }

    private func fileRow(for url: URL) -> some View {
        let exists = FileManager.default.fileExists(atPath: url.path)
        return HStack(spacing: 8) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: 20, height: 20)

            VStack(alignment: .leading, spacing: 1) {
                Text(url.lastPathComponent)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(exists ? sizeDescription(for: url) : "File missing")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            // AppKit drag handle: SwiftUI's onDrag/NSItemProvider machinery
            // crash-force-bridges nil URLs mid-drag (crash reports), so the
            // drag session starts from a plain NSDraggingSession instead.
            ZStack {
                Image(systemName: "arrow.up.forward.square")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                FileDragHandle(fileURL: url)
                    .frame(width: 28, height: 28)
            }
            .frame(width: 28, height: 28)
            .help("Drag out to copy")
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if exists {
                NSWorkspace.shared.open(url)
            }
        }
        .contextMenu {
            Button("Reveal in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
            Button("Remove from pocket", role: .destructive) {
                remove(path: url.path)
            }
        }
        .help("Drag out to copy — click to open, right-click for more")
    }

    // MARK: - Drop handling

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        let candidates = providers.filter {
            $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
        }
        guard !candidates.isEmpty else { return false }

        // Each provider completes independently; the store-level append is
        // deduplicated and race-free.
        let store = store
        let profileID = profileID
        let slotID = slot.id
        for provider in candidates {
            provider.loadObject(ofClass: NSURL.self) { object, _ in
                guard let url = object as? URL, url.isFileURL else { return }
                Task { @MainActor in
                    store.appendFilePaths([url.path], toSlotID: slotID, inProfileWithID: profileID)
                }
            }
        }
        return true
    }

    private func remove(path: String) {
        var updated = slot
        let paths = storedPaths.filter { $0 != path }
        updated.filePaths = paths.isEmpty ? nil : paths
        updated.filePath = nil
        store.updateSlot(updated, inProfileWithID: profileID)
    }

    private func sizeDescription(for url: URL) -> String {
        guard
            let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
            let bytes = values.fileSize
        else { return "File" }
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}
