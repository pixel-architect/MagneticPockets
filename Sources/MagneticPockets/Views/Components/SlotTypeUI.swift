import SwiftUI

/// Shared UI metadata for each `SlotType` module so `SlotCard`, `AddSlotView`,
/// and `FeaturesSettingsView` stay consistent without duplicating labels/icons.
extension SlotType {
    var displayName: String {
        switch self {
        case .snippet: "Snippet"
        case .fileDrop: "File Drop Zone"
        case .colorSwatch: "Hex Color"
        case .urlStash: "Read Later URL"
        case .quickNote: "Quick Note"
        case .smartXRay: "Smart X-Ray"
        case .fileBurner: "File Burner"
        case .crossAppBridge: "Cross-App Bridge"
        case .whisperDrop: "Whisper Drop"
        case .screenLoupe: "Screen Loupe"
        }
    }

    var badgeLabel: String {
        switch self {
        case .snippet: "SNIPPET"
        case .fileDrop: "FILES"
        case .colorSwatch: "COLOR"
        case .urlStash: "URL"
        case .quickNote: "NOTE"
        case .smartXRay: "X-RAY"
        case .fileBurner: "BURNER"
        case .crossAppBridge: "BRIDGE"
        case .whisperDrop: "WHISPER"
        case .screenLoupe: "LOUPE"
        }
    }

    var symbolName: String {
        switch self {
        case .snippet: "doc.text"
        case .fileDrop: "folder"
        case .colorSwatch: "paintpalette"
        case .urlStash: "link"
        case .quickNote: "note.text"
        case .smartXRay: "wand.and.stars"
        case .fileBurner: "flame"
        case .crossAppBridge: "square.on.square"
        case .whisperDrop: "waveform"
        case .screenLoupe: "magnifyingglass"
        }
    }

    var moduleTint: Color {
        .primary
    }

    var summary: String {
        switch self {
        case .snippet: "One-click copyable text or code"
        case .fileDrop: "Multi-file shelf for quick drag-out"
        case .colorSwatch: "Sample screen pixels as hex"
        case .urlStash: "Save links with title & favicon"
        case .quickNote: "Scratchpad that stays in sync"
        case .smartXRay: "Compress images, PDFs & clean text"
        case .fileBurner: "Self-deleting temp file copies"
        case .crossAppBridge: "Batch items & send to any app"
        case .whisperDrop: "Voice-to-text quick dictation"
        case .screenLoupe: "Live pixel magnifier & ruler"
        }
    }

    var permissionBadge: String? {
        switch self {
        case .whisperDrop: "Mic + Speech"
        case .screenLoupe: "Screen Recording"
        default: nil
        }
    }
}
