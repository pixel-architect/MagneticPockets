import SwiftUI

/// Standard slot card: content on top, then a dedicated footer with labelled,
/// always-visible action buttons (Copy / Up / Down / Delete). Delete swaps
/// the footer for an explicit "Cancel / Confirm Delete" row — per the PRD,
/// no destructive or primary action may live in a hover-only micro icon.
struct SlotCard<Content: View>: View {
    let slotType: SlotType
    let index: Int
    let count: Int
    /// Text this slot can copy; nil disables the Copy button.
    let copyText: String?
    /// Human-readable label for the copy debug log / feedback.
    let copyLabel: String
    let onMove: (Int) -> Void
    let onDelete: () -> Void
    var showModuleBadge: Bool = true
    var onCopied: (() -> Void)? = nil
    @ViewBuilder let content: Content

    @State private var confirmingDelete = false
    @State private var showCopied = false
    @State private var isHovered = false
    @State private var copiedTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 0) {
            if showModuleBadge {
                // Monochromatic module header strip: icon + module pill.
                HStack(spacing: 6) {
                    Image(systemName: slotType.symbolName)
                        .font(.system(size: 10.5, weight: .semibold))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Color.primary.opacity(0.92))
                        .frame(width: 19, height: 19)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.primary.opacity(0.10))
                        )

                    Text(slotType.badgeLabel)
                        .font(.system(size: 8.5, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(Color.primary.opacity(0.58))

                    Spacer(minLength: 0)

                    if showCopied {
                        Label("Copied", systemImage: "checkmark")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Color.primary.opacity(0.92))
                            .lineLimit(1)
                            .transition(.opacity)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 9)
                .padding(.bottom, 4)
            }

            content
                .padding(.horizontal, 12)
                .padding(.top, showModuleBadge ? 2 : 10)
                .padding(.bottom, 8)

            Divider()
                .opacity(0.45)
                .padding(.horizontal, 12)

            if confirmingDelete {
                HStack(spacing: 8) {
                    Text("Delete this slot?")
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("Cancel") {
                        confirmingDelete = false
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Button("Confirm Delete") {
                        confirmingDelete = false
                        onDelete()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.secondary)
                    .controlSize(.small)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
            } else {
                HStack(spacing: 6) {
                    actionButton("Copy", symbol: "doc.on.doc", enabled: copyText != nil) {
                        if let copyText {
                            Pasteboard.copy(copyText, label: copyLabel)
                            flashCopied()
                            onCopied?()
                        }
                    }
                    actionButton("Up", symbol: "chevron.up", enabled: index > 0) {
                        onMove(-1)
                    }
                    actionButton("Down", symbol: "chevron.down", enabled: index < count - 1) {
                        onMove(1)
                    }
                    Spacer(minLength: 0)
                    actionButton("Delete", symbol: "trash", destructive: true) {
                        confirmingDelete = true
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: LayoutTokens.cardCornerRadius, style: .continuous)
                .fill(Color.primary.opacity(isHovered ? 0.095 : 0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: LayoutTokens.cardCornerRadius, style: .continuous)
                .strokeBorder(
                    Color.primary.opacity(isHovered ? 0.26 : 0.10),
                    lineWidth: 1
                )
        )
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
    }

    private func actionButton(
        _ title: String,
        symbol: String,
        enabled: Bool = true,
        destructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 10, weight: .medium))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.primary.opacity(destructive ? 0.72 : 0.86))
        .background(Capsule().fill(Color.primary.opacity(0.08)))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.38)
    }

    private func flashCopied() {
        showCopied = true
        copiedTask?.cancel()
        copiedTask = Task {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled {
                showCopied = false
            }
        }
    }
}
