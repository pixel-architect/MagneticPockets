import SwiftUI

/// Quick Note slot: an inline scratchpad persisted automatically on edit.
/// This is the ONE place the pocket may take key focus (PRD §7) — the
/// controller is told when an editing session begins and ends.
struct QuickNoteSlotView: View {
    let slot: PocketSlot
    let profileID: UUID
    let store: ProfileStore
    let instance: PocketInstance

    @State private var editing = false
    @State private var draft = ""
    @State private var saveTask: Task<Void, Never>?
    @FocusState private var editorFocused: Bool

    var body: some View {
        if editing {
            VStack(alignment: .leading, spacing: 6) {
                Text(slot.title)
                    .font(.system(size: 11, weight: .medium))

                TextEditor(text: $draft)
                    .font(.system(size: 11))
                    .scrollContentBackground(.hidden)
                    .padding(4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(.primary.opacity(0.05))
                    )
                    .frame(height: 72)
                    .focused($editorFocused)
                    .onChange(of: draft) { _, newValue in
                        scheduleSave(newValue)
                    }
                    .onChange(of: editorFocused) { _, isFocused in
                        // Clicking anywhere else commits and closes the
                        // editor (standard macOS behavior) — otherwise the
                        // focused text field would keep swallowing clicks.
                        if !isFocused && editing {
                            finishEditing()
                        }
                    }

                HStack {
                    Text("Saves automatically")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                    Spacer(minLength: 0)
                    Button("Done") {
                        finishEditing()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tint)
                }
            }
            .onChange(of: instance.isExpanded) { _, expanded in
                // Retracting mid-edit commits and closes the editor (matches
                // Whisper's stop-on-collapse) so an invisible editor never
                // keeps swallowing keystrokes while the drawer looks closed.
                if !expanded {
                    finishEditing()
                }
            }
        } else {
            Button(action: beginEditing) {
                HStack(spacing: 10) {
                    Image(systemName: "note.text")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.tint)
                        .frame(width: 28, height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(.quaternary)
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(slot.title)
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(preview)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)

                    Image(systemName: "pencil")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Edit note")
        }
    }

    private var preview: String {
        let flattened = slot.content
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return flattened.isEmpty ? "Empty note" : flattened
    }

    private func beginEditing() {
        draft = slot.content
        editing = true
        instance.setTextEditingActive(true)
        Task {
            try? await Task.sleep(for: .milliseconds(60))
            editorFocused = true
        }
    }

    private func scheduleSave(_ newValue: String) {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .seconds(0.6))
            guard !Task.isCancelled else { return }
            var updated = slot
            updated.content = newValue
            store.updateSlot(updated, inProfileWithID: profileID)
        }
    }

    private func finishEditing() {
        saveTask?.cancel()
        var updated = slot
        updated.content = draft
        store.updateSlot(updated, inProfileWithID: profileID)
        editorFocused = false
        instance.setTextEditingActive(false)
        editing = false
    }
}
