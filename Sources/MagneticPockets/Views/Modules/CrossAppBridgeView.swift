import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Cross-App Bridge card (roadmap Phase 3, PRD §5.3): collect text snippets
/// and dropped files into a batch, reorder them, then copy a formatted
/// bundle — or, on an explicit click, hand it to a running app.
///
/// v1 scope (approved): manual collection only; no automatic highlight or
/// screenshot capture. "Send" copies the batch and brings the chosen target
/// app forward only when the user clicks it.
struct CrossAppBridgeView: View {
    let slot: PocketSlot
    let profileID: UUID
    let store: ProfileStore

    enum BridgeFormat: String, CaseIterable, Identifiable {
        case bullets
        case numbered
        case markdown
        case plain

        var id: String { rawValue }

        var label: String {
            switch self {
            case .bullets: "Bullets"
            case .numbered: "Numbered"
            case .markdown: "Markdown"
            case .plain: "Plain"
            }
        }

        func render(_ items: [BridgeItem]) -> String {
            let contents = items.map(\.content)
            switch self {
            case .bullets:
                return contents.map { "• \($0)" }.joined(separator: "\n")
            case .numbered:
                return contents.enumerated()
                    .map { "\($0.offset + 1). \($0.element)" }
                    .joined(separator: "\n")
            case .markdown:
                return contents.map { "- \($0)" }.joined(separator: "\n")
            case .plain:
                return contents.joined(separator: "\n")
            }
        }
    }

    /// Free keeps a single-item handoff; Pro collects a whole batch.

    @State private var format: BridgeFormat = .bullets
    @State private var isTargeted = false
    @State private var confirmingDeleteID: UUID?
    @State private var confirmingClear = false
    @State private var copiedFlash = false
    @State private var hint: String?

    private var items: [BridgeItem] {
        slot.bridgeItems ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header

            if items.isEmpty {
                emptyState
            } else {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    itemRow(item, index: index)
                }
            }

            if let hint {
                Text(hint)
                    .font(.system(size: 9))
                    .foregroundStyle(Color.primary.opacity(0.75))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            actionBar
        }
        .onAppear {
            if let saved = PocketController.shared.settings?.settings.defaultBridgeFormat,
               let parsed = BridgeFormat(rawValue: saved) {
                format = parsed
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            handleDrop(providers)
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Text(slot.title.isEmpty ? "Cross-App Bridge" : slot.title)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Text("\(items.count) item\(items.count == 1 ? "" : "s")")
                .font(.system(size: 9, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "square.on.square")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isTargeted ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(isTargeted ? "Release to add to the batch" : "Collect snippets or files here")
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Copy things as you work, then hand them off in one go")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        (isTargeted ? Color.accentColor : Color.secondary).opacity(0.35),
                        style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                    )
            )

            HStack(spacing: 6) {
                Button("Paste Item") {
                    pasteItem()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Text("Or drop files onto the card")
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    // MARK: - Item rows

    private func itemRow(_ item: BridgeItem, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 6) {
                Text("\(index + 1).")
                    .font(.system(size: 10, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Text(item.content.components(separatedBy: .newlines).joined(separator: " "))
                    .font(.system(size: 11))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }

            if confirmingDeleteID == item.id {
                HStack(spacing: 8) {
                    Text("Delete item?")
                        .font(.system(size: 9.5))
                    Spacer(minLength: 0)
                    Button("Cancel") { confirmingDeleteID = nil }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    Button("Delete") {
                        confirmingDeleteID = nil
                        delete(item)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .controlSize(.small)
                }
            } else {
                HStack(spacing: 5) {
                    miniButton("Copy") { copyItem(item) }
                    miniButton("Up") { move(item, by: -1) }
                    miniButton("Down") { move(item, by: 1) }
                    Spacer(minLength: 0)
                    miniButton("Delete", destructive: true) { confirmingDeleteID = item.id }
                }
            }
        }
        .padding(7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.primary.opacity(0.04))
        )
    }

    // MARK: - Action bar (pinned within the card)

    private var actionBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                ForEach(BridgeFormat.allCases) { option in
                    formatButton(option)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 6) {
                Button(copiedFlash ? "Copied" : "Copy All") {
                    copyAll()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(items.isEmpty)

                Menu("Send…") {
                    ForEach(runningApps, id: \.processIdentifier) { app in
                        Button(app.localizedName ?? "App") {
                            send(to: app)
                        }
                    }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(items.isEmpty)

                Spacer(minLength: 0)

                Button("Clear") {
                    withAnimation { confirmingClear = true }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(items.isEmpty)
            }

            if confirmingClear {
                HStack(spacing: 8) {
                    Text("Clear all items?")
                        .font(.system(size: 9.5))
                    Spacer(minLength: 0)
                    Button("Cancel") { confirmingClear = false }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    Button("Confirm Clear") {
                        confirmingClear = false
                        clearAll()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .controlSize(.small)
                }
            }

        }
        .padding(.top, 2)
    }

    private func formatButton(_ option: BridgeFormat) -> some View {
        Button {
            format = option
        } label: {
            Text(option.label)
                .font(.system(size: 9, weight: .medium))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(format == option ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
        .background(
            Capsule().fill(format == option
                ? AnyShapeStyle(Color.accentColor)
                : AnyShapeStyle(.primary.opacity(0.06)))
        )
    }

    private func miniButton(
        _ title: String,
        destructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 9, weight: .medium))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(destructive ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
        .background(Capsule().fill(.primary.opacity(0.05)))
    }

    // MARK: - Running apps for "Send…"

    private var runningApps: [NSRunningApplication] {
        NSWorkspace.shared.runningApplications
            .filter {
                $0.activationPolicy == .regular
                    && $0.bundleIdentifier != Bundle.main.bundleIdentifier
            }
            .sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
    }

    // MARK: - Actions

    private func pasteItem() {
        guard
            let text = NSPasteboard.general.string(forType: .string)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
            !text.isEmpty
        else {
            hint = "The clipboard has no text to collect."
            return
        }
        appendItem(content: text)
    }

    private func appendItem(content: String) {
        // Routed through the store (not a view snapshot) so multiple async
        // drop completions can't overwrite each other — dropping several
        // files at once used to keep only the last one.
        store.appendBridgeItem(
            BridgeItem(
                content: content,
                sourceAppName: NSWorkspace.shared.frontmostApplication?.localizedName
            ),
            toSlotID: slot.id,
            inProfileWithID: profileID
        )
        hint = nil
    }

    private func move(_ item: BridgeItem, by offset: Int) {
        // Routed through the store so the reordering runs against the live
        // list — a view snapshot could clobber a concurrent async drop.
        store.moveBridgeItem(id: item.id, by: offset, inSlotID: slot.id, inProfileWithID: profileID)
        hint = nil
        copiedFlash = false
    }

    private func delete(_ item: BridgeItem) {
        store.removeBridgeItem(id: item.id, fromSlotID: slot.id, inProfileWithID: profileID)
        hint = nil
        copiedFlash = false
    }

    private func clearAll() {
        store.clearBridgeItems(inSlotID: slot.id, inProfileWithID: profileID)
        hint = nil
        copiedFlash = false
    }

    private func copyItem(_ item: BridgeItem) {
        Pasteboard.copy(item.content, label: "bridge item")
        flashCopied()
    }

    private func copyAll() {
        guard !items.isEmpty else { return }
        Pasteboard.copy(format.render(items), label: "bridge batch")
        flashCopied()
    }

    private func send(to app: NSRunningApplication) {
        copyAll()
        // Explicit user action: bring the chosen target app forward so the
        // formatted bundle can be pasted immediately. `activate(from:options:)`
        // wants the *currently active* application as the request's source —
        // for this never-active accessory app that is the frontmost app,
        // not ourselves.
        if let source = NSWorkspace.shared.frontmostApplication {
            app.activate(from: source, options: [])
        } else {
            app.activate(options: [])
        }
        if getenv("MP_DEBUG") != nil {
            fputs("MP_DEBUG bridge sent batch to \(app.localizedName ?? "app")\n", stderr)
        }
    }

    private func flashCopied() {
        copiedFlash = true
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            copiedFlash = false
        }
    }

    // MARK: - Drop

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        let candidates = providers.filter {
            $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
        }
        guard !candidates.isEmpty else { return false }

        for provider in candidates {
            provider.loadObject(ofClass: NSURL.self) { object, _ in
                guard let url = object as? URL, url.isFileURL else { return }
                Task { @MainActor in
                    appendItem(content: url.path)
                }
            }
        }
        return true
    }
}
