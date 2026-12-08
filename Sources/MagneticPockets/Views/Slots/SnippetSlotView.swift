import SwiftUI

/// Snippet / command slot: single click copies the body to the pasteboard
/// and flashes an inline "Copied" badge for 1.2s.
struct SnippetSlotView: View {
    let slot: PocketSlot

    @State private var showCopied = false
    @State private var badgeTask: Task<Void, Never>?

    var body: some View {
        Button(action: copy) {
            HStack(spacing: 10) {
                Image(systemName: "doc.text")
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

                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.primary.opacity(0.9))
                    .opacity(showCopied ? 1 : 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Copy \(slot.title)")
    }

    private var preview: String {
        slot.content
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func copy() {
        Pasteboard.copy(slot.content, label: slot.title)
        showCopied = true
        badgeTask?.cancel()
        badgeTask = Task {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled {
                showCopied = false
            }
        }
    }
}
