import AppKit
import SwiftUI

/// Hex color sampler slot. Clicking the swatch copies the hex code;
/// the eyedropper button re-samples with the system color picker.
struct ColorSlotView: View {
    let slot: PocketSlot
    let profileID: UUID
    let store: ProfileStore

    @State private var showCopied = false
    @State private var badgeTask: Task<Void, Never>?

    private let sampler = NSColorSampler()

    private var swatchColor: Color? {
        Color(hex: slot.content)
    }

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let swatchColor {
                    Circle()
                        .fill(swatchColor)
                        .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1))
                } else {
                    Image(systemName: "eyedropper")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.tint)
                        .frame(width: 28, height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(.quaternary)
                        )
                }
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(slot.title)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .monospaced()
            }

            Spacer(minLength: 0)

            Button(action: sampleColor) {
                Image(systemName: "eyedropper")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Sample a new color")

            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13))
                .foregroundStyle(Color.primary.opacity(0.9))
                .opacity(showCopied ? 1 : 0)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            copyHex()
        }
        .help("Copy \(slot.content)")
    }

    private var subtitle: String {
        slot.content.isEmpty ? "No color yet — tap the eyedropper" : slot.content
    }

    private func copyHex() {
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

    private func sampleColor() {
        sampler.show { color in
            MainActor.assumeIsolated {
                guard let color, let hex = Self.hexString(from: color) else { return }
                var updated = slot
                updated.content = hex
                if updated.title.isEmpty {
                    updated.title = "Color \(hex)"
                }
                store.updateSlot(updated, inProfileWithID: profileID)
            }
        }
    }

    private static func hexString(from color: NSColor) -> String? {
        guard let srgb = color.usingColorSpace(.sRGB) else { return nil }
        let red = Int((srgb.redComponent * 255).rounded())
        let green = Int((srgb.greenComponent * 255).rounded())
        let blue = Int((srgb.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", red, green, blue)
    }
}
