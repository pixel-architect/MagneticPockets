import Foundation

/// Slot/tool modules. The original five stay; roadmap additions:
/// Smart X-Ray, Temporary File Burner, Cross-App Bridge.
enum SlotType: String, Codable, CaseIterable {
    case snippet
    case fileDrop
    case colorSwatch
    case urlStash
    case quickNote
    case smartXRay
    case fileBurner
    case crossAppBridge
    case whisperDrop
    case screenLoupe
}

/// One slot card inside a pocket profile.
struct PocketSlot: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var type: SlotType
    var title: String
    var content: String            // Snippet text, hex code, URL string, or note body
    /// Legacy single-file field; migrated to `filePaths` on load.
    var filePath: String? = nil
    /// FileDrop slots hold a shelf of files (paths only — files are never
    /// duplicated into the app).
    var filePaths: [String]? = nil
    /// Temporary File Burner shelf contents (burner slots only). Each entry
    /// points at the app's own copy in the caches directory.
    var burnerItems: [BurnerItem]? = nil
    /// Cross-App Bridge collected items (bridge slots only).
    var bridgeItems: [BridgeItem]? = nil
    var createdAt: Date = .now
}

/// A pocket profile. `bundleID == nil` marks the Global fallback profile.
struct PocketProfile: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String               // e.g., "Global", "VS Code", "Figma"
    var bundleID: String? = nil
    var iconName: String           // SF Symbol fallback
    /// Path of the app this profile targets (set by "Add App Profile");
    /// lets the UI show the real app icon instead of the SF symbol.
    var appPath: String? = nil
    /// Memory Trigger: briefly slide the pocket out when this profile's app
    /// becomes active (Pro; requires automatic per-app switching).
    var autoPeek: Bool = false
    var slots: [PocketSlot]

    init(
        id: UUID = UUID(),
        name: String,
        bundleID: String? = nil,
        iconName: String,
        appPath: String? = nil,
        autoPeek: Bool = false,
        slots: [PocketSlot] = []
    ) {
        self.id = id
        self.name = name
        self.bundleID = bundleID
        self.iconName = iconName
        self.appPath = appPath
        self.autoPeek = autoPeek
        self.slots = slots
    }

    // Tolerant decoding so older profiles.json files (without autoPeek)
    // still load.
    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case bundleID
        case iconName
        case appPath
        case autoPeek
        case slots
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Profile"
        bundleID = try container.decodeIfPresent(String.self, forKey: .bundleID)
        iconName = try container.decodeIfPresent(String.self, forKey: .iconName) ?? "globe"
        appPath = try container.decodeIfPresent(String.self, forKey: .appPath)
        autoPeek = try container.decodeIfPresent(Bool.self, forKey: .autoPeek) ?? false
        slots = try container.decodeIfPresent([PocketSlot].self, forKey: .slots) ?? []
    }
}
