# Product Requirements Document (PRD): Magnetic Pockets

**Product Name:** Magnetic Pockets  
**Platform:** macOS 14.0+ (Sonoma and later)  
**Tech Stack:** Swift 5.9+, SwiftUI, AppKit (`NSPanel`, `NSEvent`, `NSWorkspace`, `NSColorSampler`, `NSItemProvider`), Observation (`@Observable`), PDFKit / ImageIO / CoreGraphics / Vision / Speech  
**Distribution:** Direct download (Signed & Notarized `.dmg`), Sparkle auto-updates  
**Monetization:** Freemium ($9.99 one-time Pro unlock via Lemon Squeezy / Paddle)

---

## Document status & amendments (2026-12-09)

The shipped app went beyond this brief. Where the sections below conflict,
**these amendments win**:

- **Monetization — 100% free.** No license keys, no Pro tier, no gating:
  §3's feature matrix and every Pro reference are superseded. The only paid
  surface is an optional **Buy Me a Coffee** tip link (Settings → Support and
  the menu-bar menu; handle `iamrakesh1m`).
- **Modules — ten, not six.** The six tools in §5 shipped alongside four
  original slot modules: Snippet, File Drop Zone, Hex Color, Read Later URL,
  and Quick Note. Scope notes from delivery: Cross-App Bridge is manual
  collection (no automatic highlight capture); Memory Trigger matches apps
  only (website/domain matching deferred); the Loupe measures between pinned
  points; X-Ray falls back to JPEG when WebP encoding is unavailable.
- **UI — evolved beyond §4.** The drawer is a resizable HUD (300–460pt wide,
  380pt+ tall, screen-clamped) with Dark HUD / System / Light themes,
  vertical alignment, a Dynamic-Island-style pill⇄drawer morph, a 2-column
  module catalog with **one-tap add**, pinned header/footer, adaptive action
  footers, configurable bezel pill, and accessibility support (Reduce
  Motion/Transparency, VoiceOver).
- **Data — two stores plus caches.** `profiles.json` and `settings.json` in
  Application Support (atomic writes), versioned JSON export/import and a
  reset action; transient outputs live under
  `~/Library/Caches/MagneticPockets/`.
- **Execution — historical.** Section 7's phased plan and all Free/Pro
  matrices are historical; delivery status, batch records, and remaining
  external steps live in `PLAN.md`.

## 1. Executive Summary

**Magnetic Pockets** is a native macOS screen-edge utility that turns the left and/or right screen bezels into spacious, elastic, context-aware drawers. Hovering the cursor against a screen edge pulls out a translucent glass "pocket" containing high-value micro-tools that transform files/text, surface contextual notes automatically, bridge data across apps, measure pixels, convert voice to clean text, and burn temporary scratch files—without stealing keyboard focus from the user's active workspace.

### Core Differentiator
Existing notch apps, static file shelves, and keyboard launchers either sit away from active workflows, passively hold items without transforming them, or require typing commands. Magnetic Pockets acts right at the screen bezel and **reads context + performs the next step automatically**:
1. **Smart X-Ray Drop Zone:** Transforms dropped files and messy text in-place (compresses images/WebP, extracts PDF text/pages, strips text formatting or extracts emails/links) and produces instant draggable/copyable output.
2. **Memory Trigger:** Auto-peeks or surfaces contextual notes, checklists, or snippets whenever specific macOS apps or browser domains become active.
3. **Cross-App Bridge:** Collects clips, text, or screenshots from a source app/workflow and hands them off in a structured batch or one-click sequence to a target app.
4. **Live Screen Loupe & Ruler:** Provides a live zoomed loupe and instant pixel/alignment measurement directly inside the drawer.
5. **Whisper Drop:** Turns short voice recordings into clean, punctuated notes or formatted replies ready to copy or drag into any app.
6. **Temporary File Burner:** A self-destructing scratch shelf for screenshots and single-use files that auto-deletes after a timer (e.g., 1 hour) or immediately after drag-out/use.

---

## 2. Target Audience & User Flows

| Persona | Active Apps | Primary Pocket Workflow |
|---|---|---|
| **Software Engineers** | VS Code, Cursor, Terminal, Xcode, Safari | Hover bezel to grab formatted snippets, extract text/emails from logs/docs, or use Memory Trigger for project/repo notes without losing editor focus. |
| **UI/UX Designers** | Figma, Photoshop, Sketch | Drag heavy PNGs into Smart X-Ray to compress/convert, measure pixel distances with Live Loupe & Ruler, or stash temporary exports in the File Burner. |
| **Knowledge Workers & Creators** | Safari, Chrome, Arc, Notion, Slack, Zoom | Use Memory Trigger for meeting/call talking points, batch items via Cross-App Bridge, or dictate clean text with Whisper Drop. |

---

## 3. Feature Matrix (Free vs. Pro)

| Capability | Free Tier | Pro Tier ($9.99 One-Time) |
|---|---|---|
| **Active Pockets** | 1 pocket (Left OR Right edge) | 2 pockets simultaneously (Left AND Right edges) |
| **Slots per Pocket** | Up to 3 active slots | Unlimited slots in a scrollable, spacious vertical layout |
| **Smart X-Ray Drop Zone** | Basic text formatting strip + image compression | Full suite: PDF text/page extraction, metadata stripping, email/URL/phone extraction, batch output |
| **Temporary File Burner** | Up to 3 items, auto-burn after 1 hour | Unlimited burner items, custom TTL timers (15m / 1h / 4h / 24h) + burn-on-drag option |
| **Whisper Drop** | Up to 3 voice notes/day or 20s clips | Unlimited voice-to-clean-text notes + style presets (Bullet Points, Email, Raw) |
| **Memory Trigger** | Manual profile selection | **Automatic per-app & domain triggers** with auto-peek option |
| **Cross-App Bridge** | Single-item copy/handoff | Multi-item batch collector + one-click formatted handoff to target app |
| **Live Screen Loupe & Ruler** | Basic color/pixel readout | Full live zoom loupe + horizontal/vertical pixel distance & alignment guides |
| **Drawer Sizing & UI** | Spacious resizable drawer + full-width clear action buttons | All UI/sizing improvements + custom accent tint, dwell delay, and JSON import/export |

---

## 4. Drawer UI & Ergonomics Overhaul (Fixing Compactness & Hidden Buttons)

Previous compact drawer layouts caused clipped labels, cramped cards, and hidden or unreachable action buttons (such as **Delete**, **OK / Save / Confirm**, and **Clear**). All UI views must follow strict layout and visibility rules:

### 4.1 Generous Dimensions & Resizability
* **Default Expanded Size:** Increase default drawer width from `240pt` to **`340pt`** (configurable between `300pt` and `460pt`) and height to **`520pt`** (minimum `380pt`, dynamically bounded by `screen.visibleFrame.height - 32pt` so it never clips off top or bottom edges).
* **Edge Resize Handle:** Provide a subtle drag handle along the inner/top/bottom edge of the expanded drawer so users can resize width/height smoothly.
* **Peek Tab:** Keep a clean, unmistakable `8pt` translucent bezel tab when collapsed so hovering is effortless and accidental misses are rare.

### 4.2 Scrollability & Action Button Visibility Rules
* **Always-Visible Primary/Destructive Actions:**
  * Every card or modal/popover form **must** have explicit, non-truncated buttons with clear labels and icons (e.g., `"OK"`, `"Save"`, `"Delete"`, `"Copy"`, `"Burn"`).
  * Never rely on hover-only micro-icons for **Delete** or **OK/Save** on touch/trackpad or compact states—show clear compact action buttons in a dedicated card footer or action bar, and ensure confirmation controls (`"Confirm Delete"` / `"Cancel"` or `"OK"`) fit cleanly within the card without clipping.
* **Scrollable Body + Pinned Header & Footer:**
  * Wrap the slot list inside a `ScrollView(.vertical, showsIndicators: true)` with generous vertical spacing (`12pt` between cards, `16pt` outer padding).
  * Keep the **Pocket Header** (active profile/trigger indicator, Pin button, "+ Add Slot" button) pinned at the top, and keep any **Batch / Bridge / Quick Action Bar** pinned at the bottom so **OK / Apply / Send** buttons are never pushed off-screen.
* **Text & Button Wrapping:**
  * Set `.lineLimit(2)` or `.lineLimit(nil)` where appropriate, `.fixedSize(horizontal: false, vertical: true)` on labels/buttons, and `.minimumScaleFactor(0.85)` only on secondary badges—never shrink primary action buttons (`OK`, `Save`, `Delete`) below readable size.

---

## 5. Detailed Functional Requirements (All 6 Core Features)

### 5.1 Feature 1: Smart X-Ray Drop Zone (Instant File & Text Transformers)
* **Goal:** Transform dropped files or dragged/pasted text immediately inside the pocket and expose the output for instant drag-out or one-click copy.
* **Supported Inputs:** File URLs (`.fileURL`) and plain/rich text (`.plainText`, `.rtf`, `.html`).
* **Transformation Modes:**
  1. **Image Optimizer (CoreGraphics / ImageIO):** Compresses large PNG/JPEG images or converts to lightweight JPEG/WebP/PNG in a temporary output folder (`~/Library/Caches/MagneticPockets/XRay/`), displaying original vs. new size (e.g., `4.2 MB -> 280 KB`) with **Drag Out** and **Save As...** buttons.
  2. **PDF Inspector & Extractor (PDFKit):** Extracts full text or Page 1 / selected page range into a copyable text preview and/or saves extracted text/pages as a new file.
  3. **Text X-Ray Cleaner:** Strips rich-text styling/newlines, OR extracts unique **emails**, **URLs**, and **phone numbers** from messy pasted/dropped text, with one-click **Copy All** and **OK / Apply** actions.
* **UI Requirements:** Shows input summary, selected transform mode picker, live status/result preview, and explicit **Copy**, **Drag Out**, and **Delete** buttons.

### 5.2 Feature 2: Memory Trigger (Auto-Popping Contextual Notes & Items Per App / Domain)
* **Goal:** Automatically surface relevant notes, checklists, or snippets when the user switches to a specific app or browser context.
* **How It Works:**
  * Observes `NSWorkspace.didActivateApplicationNotification` for app `bundleIdentifier` and `localizedName`.
  * Supports optional browser context matching (e.g., matching URL host/keyword when a browser is active, or per-app profile rules) and per-profile **Auto-Peek** toggle (e.g., briefly slides out for `4s` or switches active profile silently when opened).
  * Includes a clear **Trigger Badge** in the pocket header showing why this pocket is active (e.g., `"Triggered by: Figma"` or `"Global Fallback"`), plus a manual profile switcher and `"Pin"` lock.
* **UI Requirements:** Editable note/checklist items with clear **Add**, **OK / Done**, and **Delete** buttons so notes never get lost in a tiny box.

### 5.3 Feature 3: Cross-App Bridge (One-Click Batch Handoff Between Apps)
* **Goal:** Gather multiple text snippets, links, or dropped files/images across steps and hand them off cleanly to a chosen target app or destination in one click.
* **How It Works:**
  * User configures a **Source -> Target** bridge (e.g., collect items while browsing or reading docs, then **Send All to Target App** or copy formatted bundle to clipboard and activate/focus target app if requested).
  * Each collected item appears as a clean row with index, preview, **Move Up/Down**, **Copy**, and **Delete** buttons.
  * Bottom action bar provides **Format Picker** (Bulleted List, Numbered List, Markdown, Plain Join) and primary **"Send / Copy All"** + **"Clear"** buttons that are always visible.

### 5.4 Feature 4: Live Screen Loupe & Ruler (Instant Pixel & Alignment Readout)
* **Goal:** Give designers, developers, and detail-oriented users a live magnified view and pixel/coordinate measurement tool inside the drawer.
* **How It Works:**
  * Uses `CGWindowListCreateImage` / `ScreenCaptureKit` (with graceful permission/fallback handling on macOS 14+) or cursor-relative screen sampling to render a live zoomed loupe (`2x`–`8x` zoom) around the cursor position while hovering/inspecting.
  * Displays live screen coordinates `(X, Y)`, hex color under cursor, and a **Lock Anchor / Measure Distance** mode (`dx`, `dy`, and diagonal pixel distance between two pinned points or from a reference point).
* **UI Requirements:** Dedicated loupe canvas (`>= 140pt` tall inside the `340pt`-wide drawer) with crisp crosshair, **Lock Point (OK / Pin)** button, **Copy Hex / Coords** button, and **Reset** button.

### 5.5 Feature 5: Whisper Drop (Instant Voice-to-Clean-Text Scratchpad)
* **Goal:** Let users speak naturally into their mic and get clean, punctuated text ready to copy or drag into any window.
* **How It Works:**
  * Uses Apple's `AVAudioEngine` + `SFSpeechRecognizer` (with microphone and speech recognition permission prompts handled cleanly) to record speech while holding or toggling **Record / Stop**.
  * Applies automatic punctuation, capitalization, and optional cleanup formatting (e.g., *Clean Paragraph*, *Bullet Points*, *Quick Reply*).
  * Displays live transcript while recording, lets the user edit before finishing, and provides prominent **Copy**, **Drag Text**, **Save to Slot**, and **Delete** buttons.

### 5.6 Feature 6: Temporary File Burner (Self-Destructing Scratch Shelf)
* **Goal:** Act as a safe temporary holding shelf for screenshots, downloads, and single-use files that automatically clean themselves up.
* **How It Works:**
  * Accepts dropped files (`[.fileURL]`) and assigns an expiration countdown (default **60 minutes** in Free, configurable TTL in Pro).
  * Shows live remaining time badge (e.g., `"Burns in 42m"`), file thumbnail/icon, filename, and size.
  * Supports dragging the file out to another app, **Burn Now (Delete)** button with immediate removal, and optional **Auto-Burn After Drag** setting.
  * Background expiry check runs cleanly and deletes expired scratch copies/entries automatically.

---

## 6. Technical Architecture & Data Models

### 6.1 Proposed Directory Structure
```text
MagneticPockets/
├── App/
│   ├── MagneticPocketsApp.swift         # MenuBarExtra, Settings scene, AppDelegate
│   └── AppDelegate.swift                # Lifecycle, permissions, controller wiring
├── Core/
│   ├── MagneticPanel.swift              # Non-activating resizable NSPanel subclass
│   ├── PocketController.swift           # Edge monitoring, sizing, animations, screen anchoring
│   ├── AppContextManager.swift          # NSWorkspace observer & Memory Trigger resolver
│   ├── SmartXRayEngine.swift            # Image resize/compress, PDFKit extraction, text X-Ray
│   ├── WhisperDropEngine.swift          # AVAudioEngine + SFSpeechRecognizer controller
│   ├── ScreenLoupeEngine.swift          # Loupe capture & pixel distance measurement
│   ├── FileBurnerManager.swift          # Temporary shelf TTL & auto-burn cleanup
│   └── LicenseManager.swift             # Free vs. Pro ($9.99) gating & license validation
├── Models/
│   ├── PocketModels.swift               # Profiles, Slots, BridgeItems, BurnerItems, Triggers
│   └── ProfileStore.swift               # Atomic JSON persistence in Application Support
├── Views/
│   ├── PocketView.swift                 # Spacious drawer shell, pinned header/footer, scroll area
│   ├── SlotCardContainer.swift          # Standard card wrapper with visible OK/Delete/Copy controls
│   ├── Modules/
│   │   ├── SmartXRayView.swift
│   │   ├── MemoryTriggerView.swift
│   │   ├── CrossAppBridgeView.swift
│   │   ├── ScreenLoupeView.swift
│   │   ├── WhisperDropView.swift
│   │   └── FileBurnerView.swift
│   └── Settings/
│       └── SettingsView.swift           # General, Triggers/Profiles, Features, License tabs
└── Resources/
    └── Info.plist                       # LSUIElement = YES, Microphone & Speech usage descriptions
```

### 6.2 Core Data Schema (JSON-Persisted)
Store state atomically in `~/Library/Application Support/MagneticPockets/state.json`.

```swift
enum PocketToolType: String, Codable, CaseIterable, Identifiable {
    case smartXRay
    case memoryTrigger
    case crossAppBridge
    case screenLoupe
    case whisperDrop
    case fileBurner

    var id: String { rawValue }
}

struct BurnerItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var fileName: String
    var filePath: String
    var createdAt: Date = .now
    var expiresAt: Date
    var burnAfterDrag: Bool = false
}

struct BridgeItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var content: String
    var sourceAppName: String?
    var createdAt: Date = .now
}

struct MemoryTriggerRule: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var bundleID: String?
    var domainKeyword: String?
    var notes: String
    var autoPeek: Bool = false
}

struct PocketSlot: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var tool: PocketToolType
    var title: String
    var payloadText: String = ""
    var filePath: String?
    var createdAt: Date = .now
}

struct PocketProfile: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var bundleID: String?
    var iconName: String
    var slots: [PocketSlot]
}
```

---

## 7. Phased Execution Plan

* **Phase 1 & 2 (Baseline):** Menu bar agent (`LSUIElement`), non-activating `MagneticPanel`, edge-hover peek/slide/pin, multi-monitor outermost-edge anchoring.
* **Phase 3 (Drawer UI Overhaul & Spacious Layout):** Increase drawer dimensions (`340x520` default, resizable, screen-clamped), add scrollable body with pinned header/footer, and ensure every card/form has clear, non-clipped **OK / Save / Delete / Copy** buttons.
* **Phase 4 (Smart X-Ray & Temporary File Burner):** Implement `SmartXRayEngine` + `SmartXRayView` and `FileBurnerManager` + `FileBurnerView` with live expiry countdowns and drag-in/drag-out support.
* **Phase 5 (Memory Trigger & Cross-App Bridge):** Implement `AppContextManager` trigger matching, `MemoryTriggerView`, and `CrossAppBridgeView` batch collector/handoff.
* **Phase 6 (Whisper Drop & Live Screen Loupe/Ruler):** Implement `WhisperDropEngine` + `WhisperDropView` and `ScreenLoupeEngine` + `ScreenLoupeView`.
* **Phase 7 (Settings, Free/Pro Gating & Distribution):** Build native `Settings` window, enforce Free vs. $9.99 Pro limits cleanly, add license validation, and configure Sparkle auto-updates + notarized `.dmg` packaging.

---

## 8. Non-Functional Requirements & Edge Cases

* **Button & Label Visibility:** Zero clipped buttons or hidden **Delete / OK** actions at default `340x520` size.
* **Permission Handling:** Gracefully handle denied Microphone or Speech Recognition permissions with clear instructions and a button to open **System Settings -> Privacy & Security**.
* **Zero Focus Theft:** Clicking drawer controls, buttons, or slots must not steal focus from the active workspace app unless typing in an explicit text input/editor.
* **Clean Resource Teardown:** Stop audio engines, speech tasks, mouse monitors, and observers cleanly when closing views or terminating the app.