# MagneticPockets

A native macOS menu-bar utility: frosted "pockets" that cling to the screen
bezels, slide out on edge hover, and hold ten quick-action modules — without
ever stealing keyboard focus from the app you're working in.

**MagneticPockets is completely free.** There is no license key and no Pro
tier; the only monetization is an optional **Buy Me a Coffee** tip link on
the Settings → Support tab (handle: `iamrakesh1m`).

Governing docs live in [`Documents/`](Documents/): `PRD.md` (product) and
`CLAUDE.md` (engineering rules). Status, history, and open items are in
[`Documents/PLAN.md`](Documents/PLAN.md).

> **Work in progress (2026-12-09):** the Pro/licensing layer is being fully
> removed. Core models and the Settings UI are updated, but a few module
> views still reference removed gating APIs, so the tree may not build until
> that cleanup finishes (exact remaining items are listed in `PLAN.md`).

## Build & run

```sh
Scripts/build-app.sh              # release build → build/MagneticPockets.app (ad-hoc signed)
open build/MagneticPockets.app

Scripts/package-release.sh        # .dmg build (ad-hoc by default); set
                                  # CODESIGN_IDENTITY + NOTARY_PROFILE for a
                                  # Developer ID signed + notarized release
```

Verify with Xcode (Swift packages need a destination):

```sh
xcodebuild -scheme MagneticPockets -configuration Debug -destination 'platform=macOS' build
```

Quit from the magnet menu (`Quit MagneticPockets`, ⌘Q) or
`pkill -x MagneticPockets`. The package opens directly in Xcode
(`open Package.swift`).

## The ten modules

| Module | What it does |
| --- | --- |
| **Snippet** | One-click copyable text or code with a "Copied" flash |
| **File Drop Zone** | Multi-file shelf; drag files in, drag them back out (real names preserved) |
| **Hex Color** | Sample screen colors into `#RRGGBB` swatches; click to copy |
| **Read Later URL** | Save links with an async title + favicon and graceful fallbacks |
| **Quick Note** | Autosaved scratchpad; the one place the pocket may take key focus |
| **Smart X-Ray** | Compress/convert images (metadata stripped), extract PDF text/pages, clean messy text, pull out emails/links/phones |
| **File Burner** | Self-deleting scratch shelf: copies live on a TTL countdown, **Burn Now**, burn-after-drag — originals never touched |
| **Cross-App Bridge** | Collect items into a batch, reorder, then Bullets/Numbered/Markdown/Plain → **Copy All** or **Send…** to a running app |
| **Whisper Drop** | Voice → clean text; **continuous sessions** across pauses, **Record Again** appends to the same transcript |
| **Screen Loupe** | Live magnifier with X/Y coordinates, hex color, and Pin-A/Pin-B measuring; **auto-pins the drawer while running** |

Adding a module is **one click**: the module grid adds a ready-to-use card
with a sensible default title — no naming prompt. Only Snippet and Read Later
URL ask for content (snippet title derives from the first line, link title
from its domain).

## Settings

Menu bar → **Settings…** (⌘,). Five tabs:

- **General** — launch at login (`SMAppService`); automatic update checks +
  **Check Now…**; pocket edge (Right / Left / Both) and vertical alignment
  (Top / Center / Bottom); hover delay 100–500 ms; auto-hide delay
  150–1000 ms; edge trigger strip 2–10 pt; retract margin 12–48 pt; Memory
  Trigger peek duration 2–8 s; animation style (Dynamic Spring / Snappy /
  Reduced Motion); trackpad haptic feedback; drawer width (300–460 pt) and
  height (380 pt+, capped to the screen).
- **Profiles** — automatic per-app profile switching; profile list with
  rename, duplicate, per-profile auto-peek and delete; **Add App Profile…**
  (picks Bundle ID + icon from `/Applications`); **Export JSON…** /
  **Import JSON…** backups (settings + profiles, versioned; profiles-only
  files also import); **Open Data Folder**; **Reset Defaults…** (restores
  default profiles and settings).
- **Features** — per-module on/off switches (disabled modules disappear
  from the Add Slot grid); module defaults (X-Ray format JPEG/PNG and JPEG
  quality, Whisper preset, Bridge format, Loupe default zoom); File Burner
  tuning (lifetime 15 m/1 h/4 h/24 h, burn-after-drag, live cache size +
  **Burn All Copies Now**); permission status for Microphone / Speech /
  Screen Recording with direct Settings links.
- **Appearance** — pocket theme (Dark HUD / System / Light); glass
  thickness; collapsed bezel pill (visibility, 6–12 pt width, 60–180 pt
  height, activity indicator); module header badges on slot cards.
- **Support** — the free-app card with the prominent yellow
  **Buy Me a Coffee** button.

## Data & backups

- Profiles: `~/Library/Application Support/MagneticPockets/profiles.json`
- Settings: `~/Library/Application Support/MagneticPockets/settings.json`
- Transient data: `~/Library/Caches/MagneticPockets/` (X-Ray output, burner
  copies, drag-text temp files)

All writes are atomic; disk errors are logged via `os.Logger`
(`com.magneticpockets.app`). Backups exported from the Profiles tab are a
single JSON file (`version: 1`) containing settings and all profiles.

## Updates

Sparkle 2.10 is embedded (framework copied into the bundle with the rpath
fixed by `Scripts/build-app.sh`). Automatic update checks can be toggled and
triggered from Settings → General. `SUFeedURL` / `SUPublicEDKey` in
`Resources/Info.plist` remain placeholders until the release feed and EdDSA
key exist.

## Verifying focus safety (the whole point)

1. Launch — the bezel pill rests on the configured edge, vertically aligned
   as configured.
2. Hover the edge — the pocket slides out; moving away retracts it unless
   pinned (or the Screen Loupe auto-pinned it).
3. Click slots while typing in another app — copies happen, the caret keeps
   blinking; the pocket never becomes key. Quick Note (and the add-slot
   form) is the single exception: only text editors may claim key focus.
4. Scripted self-check (use the **bundled** binary — the raw `.build` one
   can't resolve the embedded Sparkle framework):

   ```sh
   MP_DEBUG=1 MP_DEBUG_CYCLE=1 ./build/MagneticPockets.app/Contents/MacOS/MagneticPockets
   ```

   Expands the pocket (held open via pin), probes a safe first card, then
   retracts and restores the clipboard. Keep the pointer away — the cycle
   clicks by coordinate.

## Debug aids

> Debug aids compile only into **Debug builds** — create one with
> `Scripts/build-app.sh debug`. Release builds strip the cycle, capture
> hooks, and the Settings harness entirely.

- `MP_DEBUG=1` — stderr logs: anchors, expand/retract, auto-peek, auto-pin,
  pin, key-window events, drag-provider type serves.
- `MP_DEBUG_CYCLE=1` — the scripted focus/peek verification above.
- `MP_SELF_CAPTURE` / `MP_MENUBAR_CAPTURE` / `MP_CAPTURE_ON_EXPAND` /
  `MP_CAPTURE_DELAY` — PNG captures of own windows and the menu bar.
- `MP_OPEN_SETTINGS=1` + `MP_SETTINGS_TAB=general|profiles|features|appearance|support`
  — opens a Settings-host window on the chosen tab for captures.
- Debug runs must use the bundled executable (or export
  `DYLD_FRAMEWORK_PATH=.build/release`).

## Notes & known items

- **No `ObservableObject`/`@Published`/Combine**: all state is `@Observable`
  (`PocketController`, `PocketInstance`, `ProfileStore`, `SettingsStore`,
  `AppContextManager`, engines).
- **Zero focus theft:** `.nonactivatingPanel`, `becomesKeyOnlyIfNeeded`,
  `canBecomeKey` overridden, `canBecomeMain = false`; the hosting view asks
  the instance whether a text-editor session is active.
- **Drag-out uses AppKit `NSDraggingSession`** (`Views/Components/FileDragHandle.swift`),
  not SwiftUI `.onDrag`: SwiftUI's item-provider machinery force-bridges nil
  URLs mid-drag and crashes. Drags start from each file row's trailing
  handle; the pasteboard carries `public.file-url` (+ `public.url` and text).
- **The slot list is a `ScrollView`** so growing content (editors, forms)
  never pushes the pinned header/footer out of the drawer.
- **The "magnet" SF Symbol does not exist on this OS** — `MagnetIcon` draws
  a template mark (`MagnetMark.swift`).
- **Permissions:** Whisper needs Microphone + Speech; the Loupe needs Screen
  Recording (grant may require an app restart). Denials show guidance with
  deep links into the right Privacy panes.
- **Current refactor:** the legacy license seams (`LicenseManager`,
  `AppContextManager.isProActive/canAddSlot/freeSlotLimit`,
  `FileBurnerManager.isPro/freeItemLimit`, `WhisperDropEngine(isPro:)`) are
  removed; remaining stale references live in a few module views and the
  `AddSlotView` call site (see `PLAN.md`). Module defaults are exposed in
  Settings → Features; their consumption inside the module views is part of
  the same in-flight cleanup.
- **Release credentials:** notarization and the Sparkle feed/key remain
  external steps.

## Project layout

```
Sources/MagneticPockets/
├── App/        MagneticPocketsApp, AppDelegate
├── Core/       MagneticPanel, PocketController, PocketInstance,
│               AppContextManager, engines (X-Ray, Whisper, Loupe, Burner),
│               LegacyScreenCapture, UpdateController, DebugCapture, Pasteboard
├── Models/     PocketProfile (+SlotType, slots, BridgeItem, BurnerItem),
│               ProfileStore, AppSettings, SettingsStore
└── Views/      PocketView, AddSlotView, MagnetIcon/MagnetMark,
                Components/ (FileDragHandle, SlotTypeUI),
                Modules/ (X-Ray, Burner, Bridge, Whisper, Loupe),
                Slots/ (Snippet, FileDrop, QuickNote, URLStash, Color),
                Settings/ (General, Profiles, Features, Appearance, Support)
Resources/Info.plist, AppIcon.icns
Scripts/      build-app.sh, package-release.sh
```
