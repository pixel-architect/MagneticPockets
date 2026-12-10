import SwiftUI

/// Inline "+ Add Slot" flow: a 2-column module catalog. Tapping a module
/// adds it as a card immediately with a sensible default title — no naming
/// step. Only content-dependent modules (snippet, link) show a compact
/// content field; everything else is one click and done.
struct AddSlotView: View {
    let profileID: UUID
    let store: ProfileStore
    let instance: PocketInstance
    let settings: SettingsStore
    let onClose: () -> Void

    /// Tools disabled in Settings → Features are hidden here.
    private var availableTypes: [SlotType] {
        SlotType.allCases.filter {
            !settings.settings.disabledTools.contains($0.rawValue)
        }
    }

    private enum Step: Equatable {
        case chooseType
        case form
    }

    /// Modules that still need a little input before they're useful as a
    /// card. Every other module is added with a single click.
    private func needsContentForm(_ type: SlotType) -> Bool {
        type == .snippet || type == .urlStash
    }

    @State private var step: Step = .chooseType
    @State private var selectedType: SlotType = .snippet
    @State private var content = ""
    @State private var hoveredType: SlotType?
    @FocusState private var contentFocused: Bool

    private let gridColumns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                if step == .form {
                    Button {
                        instance.setTextEditingActive(false)
                        withAnimation(.easeInOut(duration: 0.15)) {
                            step = .chooseType
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(.primary.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                    .help("Back to modules")
                }

                Text(step == .chooseType ? "MODULES" : "NEW \(selectedType.displayName.uppercased())")
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(0.5)
                    .foregroundStyle(.secondary)

                Spacer(minLength: 0)

                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(.primary.opacity(0.06)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Close")
            }

            if step == .chooseType {
                typeGrid
            } else {
                form
            }

            Spacer(minLength: 0)
        }
        .onChange(of: instance.isExpanded) { _, expanded in
            guard !expanded else { return }
            // Retract while the flow is up: never leave a hidden text field
            // holding key focus (the same retract invariant as Quick Note
            // and Whisper). The form state itself is preserved so the draft
            // is still there when the drawer comes back.
            contentFocused = false
            instance.setTextEditingActive(false)
        }
        .onDisappear {
            // Safety net: never leave key focus claimed when the flow goes
            // away (drawer collapse, profile switch). The flag is only ever
            // set while the content form is up, so this is usually a no-op.
            instance.setTextEditingActive(false)
        }
    }

    // MARK: - Module grid

    private var typeGrid: some View {
        LazyVGrid(columns: gridColumns, spacing: 8) {
            ForEach(availableTypes, id: \.self) { type in
                let hovered = hoveredType == type
                Button {
                    handleModuleTap(type)
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: type.symbolName)
                                .font(.system(size: 12, weight: .semibold))
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(Color.primary.opacity(0.92))
                                .frame(width: 24, height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.primary.opacity(0.11))
                                )

                            Spacer(minLength: 0)

                            if let perm = type.permissionBadge {
                                Text(perm)
                                    .font(.system(size: 7.5, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(.primary.opacity(0.06)))
                            }
                        }

                        Text(type.displayName)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Color.primary.opacity(0.94))
                            .lineLimit(1)

                        Text(type.summary)
                            .font(.system(size: 9.5))
                            .foregroundStyle(Color.primary.opacity(0.65))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 82, alignment: .topLeading)
                    .padding(9)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(hovered ? 0.10 : 0.06))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                Color.primary.opacity(hovered ? 0.28 : 0.10),
                                lineWidth: 1
                            )
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .onHover { isHover in
                    hoveredType = isHover ? type : (hoveredType == type ? nil : hoveredType)
                }
            }
        }
    }

    // MARK: - Tap handling

    private func handleModuleTap(_ type: SlotType) {
        if needsContentForm(type) {
            selectedType = type
            content = ""
            // The form is the only part of this flow with a text editor, so
            // key focus is claimed exactly here — never for the module grid,
            // where clicks must not move keyboard focus into the pocket.
            instance.setTextEditingActive(true)
            withAnimation(.easeInOut(duration: 0.15)) {
                step = .form
            }
            Task {
                try? await Task.sleep(for: .milliseconds(60))
                contentFocused = true
            }
        } else {
            // One click → the card exists and is ready to use. No naming step.
            instantAdd(type)
        }
    }

    /// Creates the slot immediately with a default title.
    private func instantAdd(_ type: SlotType) {
        let slot = PocketSlot(
            type: type,
            title: defaultTitle(for: type),
            content: ""
        )
        store.addSlot(slot, toProfileWithID: profileID)
        close()
    }

    private func defaultTitle(for type: SlotType) -> String {
        switch type {
        case .snippet: "Snippet"
        case .urlStash: "Link"
        case .quickNote: "Note"
        case .fileDrop: "Drop zone"
        case .colorSwatch: "Color"
        case .smartXRay: "X-Ray"
        case .fileBurner: "File Burner"
        case .crossAppBridge: "Bridge"
        case .whisperDrop: "Whisper"
        case .screenLoupe: "Loupe"
        }
    }

    // MARK: - Content form (snippet & link only)

    private var form: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: selectedType.symbolName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.92))
                    .frame(width: 26, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.primary.opacity(0.11))
                    )
                Text(selectedType.summary)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            switch selectedType {
            case .snippet:
                TextEditor(text: $content)
                    .font(.system(size: 11))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(.primary.opacity(0.05))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(.primary.opacity(0.08), lineWidth: 1)
                    )
                    .frame(height: 80)
                    .focused($contentFocused)
            case .urlStash:
                TextField("https://example.com", text: $content)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5))
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(.primary.opacity(0.05))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(.primary.opacity(0.08), lineWidth: 1)
                    )
                    .focused($contentFocused)
            default:
                // Not reachable (one-click modules skip the form), kept for
                // exhaustiveness.
                Text(selectedType.summary)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            HStack {
                Button("Cancel", action: close)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Spacer(minLength: 0)
                Button("Add Card", action: save)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(!canSave)
            }
            .padding(.top, 2)
        }
    }

    // MARK: - Save

    private var canSave: Bool {
        switch selectedType {
        case .urlStash:
            normalizedURL != nil
        case .snippet:
            !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        default:
            true
        }
    }

    private var normalizedURL: URL? {
        var raw = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        if !raw.contains("://") {
            raw = "https://\(raw)"
        }
        guard let url = URL(string: raw), url.host != nil else { return nil }
        return url
    }

    private func save() {
        var finalTitle = defaultTitle(for: selectedType)
        var finalContent = content

        switch selectedType {
        case .urlStash:
            guard let url = normalizedURL else { return }
            finalContent = url.absoluteString
            finalTitle = url.host ?? finalTitle
        case .snippet:
            // Title comes from the first line; no naming prompt.
            let firstLine = finalContent
                .split(whereSeparator: \.isNewline)
                .first?
                .trimmingCharacters(in: .whitespaces) ?? ""
            if !firstLine.isEmpty {
                finalTitle = String(firstLine.prefix(30))
            }
        default:
            break
        }

        let slot = PocketSlot(type: selectedType, title: finalTitle, content: finalContent)
        store.addSlot(slot, toProfileWithID: profileID)
        close()
    }

    private func close() {
        instance.setTextEditingActive(false)
        onClose()
    }
}
