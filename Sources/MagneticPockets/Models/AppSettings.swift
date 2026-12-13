import Foundation

/// Which screen edges host a pocket.
enum PocketEdgeSetting: String, Codable, CaseIterable, Identifiable {
    case right
    case left
    case both

    var id: String { rawValue }

    var label: String {
        switch self {
        case .right: "Right edge"
        case .left: "Left edge"
        case .both: "Both edges"
        }
    }
}

/// Accent presets (retained in JSON for backward compatibility).
enum AccentTheme: String, Codable, CaseIterable, Identifiable {
    case blue
    case purple
    case pink
    case orange
    case green

    var id: String { rawValue }

    var label: String {
        rawValue.capitalized
    }
}

/// Vertical anchor along the screen edge.
enum PocketVerticalAlignment: String, Codable, CaseIterable, Identifiable {
    case top
    case center
    case bottom

    var id: String { rawValue }

    var label: String {
        switch self {
        case .top: "Top"
        case .center: "Center"
        case .bottom: "Bottom"
        }
    }
}

/// Color scheme for the pocket drawer.
enum PocketThemeMode: String, Codable, CaseIterable, Identifiable {
    case darkHUD
    case system
    case lightHUD

    var id: String { rawValue }

    var label: String {
        switch self {
        case .darkHUD: "Dark HUD"
        case .system: "System"
        case .lightHUD: "Light"
        }
    }
}

/// Drawer open/close motion feel.
enum PocketAnimationStyle: String, Codable, CaseIterable, Identifiable {
    case fluid
    case spring
    case snappy
    case reduced

    var id: String { rawValue }

    var label: String {
        switch self {
        case .fluid: "Fluid"
        case .spring: "Dynamic Spring"
        case .snappy: "Snappy"
        case .reduced: "Reduced Motion"
        }
    }
}

/// User preferences, persisted as `settings.json` next to the profiles.
struct AppSettings: Codable, Equatable {
    var edge: PocketEdgeSetting = .right
    /// Vertical alignment along the screen bezel.
    var verticalAlignment: PocketVerticalAlignment = .center
    /// Hover dwell before the pocket slides out (100-500ms).
    var hoverDelay: TimeInterval = 0.18
    /// Delay before an unpinned pocket retracts (150-1000ms).
    var autoHideDelay: TimeInterval = 0.30
    /// Edge hover trigger strip width in points (2-10pt).
    var edgeTriggerMargin: Double = 3
    /// Forgiving pointer margin outside the open drawer before retracting (12-48pt).
    var retractMargin: Double = 24
    /// Memory Trigger auto-peek duration in seconds (2-8s).
    var autoPeekDuration: TimeInterval = 4
    /// Trackpad haptic feedback on expand, collapse, and pin.
    var hapticsEnabled: Bool = true
    /// Open/close motion style.
    var animationStyle: PocketAnimationStyle = .fluid

    /// 0 = thinnest glass, 1 = most opaque material.
    var glassLevel: Double = 0.35
    var accent: AccentTheme = .blue
    var themeMode: PocketThemeMode = .darkHUD
    /// Hides the collapsed bezel pill when false (hover still opens the pocket).
    var peekTabVisible: Bool = true
    var peekPillWidth: Double = 8
    var peekPillHeight: Double = 112
    var peekActivityIndicator: Bool = true
    var showModuleBadges: Bool = true

    /// Switch profiles automatically per foreground app.
    var autoSwitchEnabled: Bool = false
    /// Global shortcut that toggles the pocket in any app (Carbon key code,
    /// default Command+Option+P = 0x23 with cmdKey|optionKey).
    var globalHotkeyEnabled: Bool = true
    var globalHotkeyKeyCode: Int = 0x23
    var globalHotkeyModifiers: Int = 0x900
    /// Bundle IDs of apps where the pocket never slides out on its own
    /// (the menu and the shortcut always work).
    var pocketIgnoredApps: [String] = []
    /// Expanded drawer width in points (clamped to 300-460 at use sites).
    var drawerWidth: Double = 340
    /// Expanded drawer height in points (min 380, clamped to screen at use time).
    var drawerHeight: Double = 520

    /// Burner time-to-live in minutes (15 / 60 / 240 / 1440).
    var burnerTTLMinutes: Double = 60
    /// Remove a burner copy shortly after it is dragged out.
    var burnAfterDrag: Bool = false
    /// Tool/slot types hidden from the Add Slot grid (raw values).
    var disabledTools: [String] = []

    /// Per-module defaults.
    var defaultXRayImageFormat: String = "jpeg"
    var defaultXRayJPEGQuality: Double = 0.72
    var defaultWhisperPreset: String = "paragraph"
    var defaultBridgeFormat: String = "bullets"
    var defaultLoupeZoom: Double = 4

    init() {}

    // Explicit keys + tolerant decoding so older settings files load cleanly.
    private enum CodingKeys: String, CodingKey {
        case edge
        case verticalAlignment
        case hoverDelay
        case autoHideDelay
        case edgeTriggerMargin
        case retractMargin
        case autoPeekDuration
        case hapticsEnabled
        case animationStyle
        case glassLevel
        case accent
        case themeMode
        case peekTabVisible
        case peekPillWidth
        case peekPillHeight
        case peekActivityIndicator
        case showModuleBadges
        case autoSwitchEnabled
        case globalHotkeyEnabled
        case globalHotkeyKeyCode
        case globalHotkeyModifiers
        case pocketIgnoredApps
        case drawerWidth
        case drawerHeight
        case burnerTTLMinutes
        case burnAfterDrag
        case disabledTools
        case defaultXRayImageFormat
        case defaultXRayJPEGQuality
        case defaultWhisperPreset
        case defaultBridgeFormat
        case defaultLoupeZoom
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        edge = try container.decodeIfPresent(PocketEdgeSetting.self, forKey: .edge) ?? .right
        verticalAlignment = try container.decodeIfPresent(PocketVerticalAlignment.self, forKey: .verticalAlignment) ?? .center
        hoverDelay = try container.decodeIfPresent(TimeInterval.self, forKey: .hoverDelay) ?? 0.18
        autoHideDelay = try container.decodeIfPresent(TimeInterval.self, forKey: .autoHideDelay) ?? 0.30
        edgeTriggerMargin = try container.decodeIfPresent(Double.self, forKey: .edgeTriggerMargin) ?? 3
        retractMargin = try container.decodeIfPresent(Double.self, forKey: .retractMargin) ?? 24
        autoPeekDuration = try container.decodeIfPresent(TimeInterval.self, forKey: .autoPeekDuration) ?? 4
        hapticsEnabled = try container.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true
        animationStyle = try container.decodeIfPresent(PocketAnimationStyle.self, forKey: .animationStyle) ?? .fluid
        glassLevel = try container.decodeIfPresent(Double.self, forKey: .glassLevel) ?? 0.35
        accent = try container.decodeIfPresent(AccentTheme.self, forKey: .accent) ?? .blue
        themeMode = try container.decodeIfPresent(PocketThemeMode.self, forKey: .themeMode) ?? .darkHUD
        peekTabVisible = try container.decodeIfPresent(Bool.self, forKey: .peekTabVisible) ?? true
        peekPillWidth = try container.decodeIfPresent(Double.self, forKey: .peekPillWidth) ?? 8
        peekPillHeight = try container.decodeIfPresent(Double.self, forKey: .peekPillHeight) ?? 112
        peekActivityIndicator = try container.decodeIfPresent(Bool.self, forKey: .peekActivityIndicator) ?? true
        showModuleBadges = try container.decodeIfPresent(Bool.self, forKey: .showModuleBadges) ?? true
        autoSwitchEnabled = try container.decodeIfPresent(Bool.self, forKey: .autoSwitchEnabled) ?? false
        globalHotkeyEnabled = try container.decodeIfPresent(Bool.self, forKey: .globalHotkeyEnabled) ?? true
        globalHotkeyKeyCode = try container.decodeIfPresent(Int.self, forKey: .globalHotkeyKeyCode) ?? 0x23
        globalHotkeyModifiers = try container.decodeIfPresent(Int.self, forKey: .globalHotkeyModifiers) ?? 0x900
        pocketIgnoredApps = try container.decodeIfPresent([String].self, forKey: .pocketIgnoredApps) ?? []
        drawerWidth = try container.decodeIfPresent(Double.self, forKey: .drawerWidth) ?? 340
        drawerHeight = try container.decodeIfPresent(Double.self, forKey: .drawerHeight) ?? 520
        burnerTTLMinutes = try container.decodeIfPresent(Double.self, forKey: .burnerTTLMinutes) ?? 60
        burnAfterDrag = try container.decodeIfPresent(Bool.self, forKey: .burnAfterDrag) ?? false
        disabledTools = try container.decodeIfPresent([String].self, forKey: .disabledTools) ?? []
        defaultXRayImageFormat = try container.decodeIfPresent(String.self, forKey: .defaultXRayImageFormat) ?? "jpeg"
        defaultXRayJPEGQuality = try container.decodeIfPresent(Double.self, forKey: .defaultXRayJPEGQuality) ?? 0.72
        defaultWhisperPreset = try container.decodeIfPresent(String.self, forKey: .defaultWhisperPreset) ?? "paragraph"
        defaultBridgeFormat = try container.decodeIfPresent(String.self, forKey: .defaultBridgeFormat) ?? "bullets"
        defaultLoupeZoom = try container.decodeIfPresent(Double.self, forKey: .defaultLoupeZoom) ?? 4
    }
}
