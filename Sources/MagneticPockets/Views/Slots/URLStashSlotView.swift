import AppKit
import SwiftUI

/// Read-later URL stash slot: accepts dragged/pasted URLs, resolves the page
/// title and favicon asynchronously (graceful fallback to host + link icon),
/// opens the URL on click, and offers copy/delete on right-click.
struct URLStashSlotView: View {
    let slot: PocketSlot
    let profileID: UUID
    let store: ProfileStore

    @State private var isDropTargeted = false

    private var url: URL? {
        URL(string: slot.content)
    }

    private var host: String {
        url?.host ?? slot.content
    }

    private var metadata: URLMetadata.Info? {
        URLMetadata.shared.info(for: slot.content)
    }

    private var displayTitle: String {
        if let fetched = metadata?.title, !fetched.isEmpty {
            return fetched
        }
        return slot.title.isEmpty ? host : slot.title
    }

    var body: some View {
        Button {
            if let url {
                NSWorkspace.shared.open(url)
            }
        } label: {
            HStack(spacing: 10) {
                faviconView
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(.quaternary)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(displayTitle)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(slot.content)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Open \(host)")
        .contextMenu {
            Button("Copy URL") {
                Pasteboard.copy(slot.content, label: slot.title)
            }
            Button("Delete", role: .destructive) {
                store.deleteSlot(id: slot.id, fromProfileWithID: profileID)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Color.primary.opacity(isDropTargeted ? 0.45 : 0), lineWidth: 1)
        )
        // Only public.url here: accepting .plainText made SwiftUI probe the
        // text representations of *any* in-flight drag (including our own
        // file drags), and providers that can't answer crash SwiftUI's
        // nil force-bridge. Browser drags always provide public.url.
        .onDrop(of: [.url], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers)
        }
        .onAppear {
            URLMetadata.shared.prefetch(slot.content)
        }
    }

    /// Accepts URLs dragged from browsers onto the slot.
    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }

        provider.loadObject(ofClass: NSURL.self) { object, _ in
            guard let url = object as? URL, url.scheme?.hasPrefix("http") == true else { return }
            Task { @MainActor in
                replace(with: url)
            }
        }
        return true
    }

    private func replace(with url: URL) {
        var updated = slot
        updated.content = url.absoluteString
        updated.title = url.host ?? slot.title
        store.updateSlot(updated, inProfileWithID: profileID)
        URLMetadata.shared.prefetch(updated.content)
    }

    @ViewBuilder
    private var faviconView: some View {
        if let favicon = metadata?.favicon {
            Image(nsImage: favicon)
                .resizable()
                .interpolation(.high)
                .frame(width: 16, height: 16)
        } else {
            Image(systemName: "link")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.tint)
        }
    }
}
