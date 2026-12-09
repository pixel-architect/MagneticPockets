# CLAUDE.md — Magnetic Pockets

Engineering rules for **Magnetic Pockets**, a free macOS menu-bar utility.
Read `PRD.md` (product brief + 2026-12-09 amendments) and `PLAN.md` (status,
history, open items) before planning or changing code.

## 1. Tech Stack & Environment

- **Platform:** macOS 14+; Swift 6 toolchain; SwiftPM package (`Package.swift`).
  There is no `.xcodeproj` — `xcodebuild` works against the package scheme.
- **UI & Frameworks:** SwiftUI for all drawers/settings; AppKit for system
  integration (`NSPanel`, `NSEvent`, `NSWorkspace`, `NSPasteboard`,
  `NSItemProvider`, `NSDraggingSession`); PDFKit / ImageIO / CoreGraphics /
  AVFoundation / Speech for the tool engines.
- **Dependencies:** **Sparkle** is the only third-party package (auto-updates).
  Do not add others without explicit approval.

## 2. Product Rules

- **The app is completely free.** No license keys, no Pro gating, no upgrade
  prompts — never reintroduce gating. The only paid surface is the optional
  **Buy Me a Coffee** link (Settings → Support and the menu-bar menu; handle
  `iamrakesh1m`).
- **Ten modules:** Snippet, File Drop Zone, Hex Color, Read Later URL, Quick
  Note, Smart X-Ray, File Burner, Cross-App Bridge, Whisper Drop, Screen
  Loupe.

## 3. UI / UX Standards

- **Drawer:** resizable (width 300–460pt; height 380pt+, clamped to
  `visibleFrame.height − 32`); 18pt rounded inner corners with a flat bezel
  edge; configurable bezel pill (default 8pt visible); pinned header and
  footer; content inside a vertical `ScrollView` (12pt card spacing, 16pt
  outer padding).
- **Themes:** Dark HUD / System / Light. Inside cards use **adaptive colors**
  (`Color.primary` / `.secondary` / semantic styles) — never hardcoded white
  on surfaces. Verify both themes with captures after UI changes.
- **Module catalog:** 2-column grid; tapping a module adds a ready-to-use
  card immediately with a default title (no naming prompt). Only Snippet and
  Link open a content-only form.
- **Actions:** every action is a visible labelled button (OK / Save / Delete /
  Copy / Burn). Destructive actions need a lightweight confirmation. No
  hover-only micro-icons for primary actions.
- **Accessibility:** honor Reduce Motion (instant morphs) and Reduce
  Transparency (solid scrim instead of glass); add VoiceOver labels for
  custom canvases and controls.

## 4. Hard Architecture Invariants

1. **Zero focus theft.** `MagneticPanel` uses `[.borderless,
   .nonactivatingPanel]`, `hidesOnDeactivate = false`,
   `becomesKeyOnlyIfNeeded = true`, `canBecomeMain = false`, and overrides
   `canBecomeKey`. Only explicit text editors (Quick Note, Whisper
   transcript, add-slot form) may take key focus. Never call
   `NSApp.activate(ignoringOtherApps:)` for drawer actions — Settings only.
2. **Event-driven only.** No polling timers for cursor position or active
   apps: use `NSEvent` monitors and `NSWorkspace` notifications, removed in
   `stop()` / on terminate. One-shot dispatch timers for hover dwell, retract
   delay, auto-peek, and TTL sweeps are allowed.
3. **Multi-monitor outermost edges.** Anchor right/left pockets to
   `NSScreen.screens` `maxX` / `minX`; re-anchor on screen-parameter changes
   and wake.
4. **File drag-out uses AppKit `NSDraggingSession`** through
   `Views/Components/FileDragHandle.swift` — never SwiftUI `.onDrag` for
   files (SwiftUI's item-provider machinery force-bridges nil URLs into a
   mid-drag crash). The pasteboard carries `public.file-url` + `public.url` +
   a text fallback.
5. **Debug tooling ships only in Debug builds.** The scripted cycle, capture
   hooks, and Settings harness must stay inside `#if DEBUG`; release builds
   contain none of them.
6. **Menu bar agent.** `LSUIElement = YES` in `Resources/Info.plist`; App
   Sandbox disabled.

## 5. Concurrency & Persistence

- Use `@Observable` only — no `ObservableObject` / `@Published` / Combine.
- `@MainActor` on controllers, stores, engines, and managers; dispatch
  monitor/notification callbacks safely (`MainActor.assumeIsolated` for
  main-thread AppKit callbacks; `Task { @MainActor in … }` otherwise).
- Persist atomically to `~/Library/Application Support/MagneticPockets/`
  (`profiles.json`, `settings.json`); transient outputs go to
  `~/Library/Caches/MagneticPockets/`. Log disk errors via `os.Logger`
  (`com.magneticpockets.app`).

## 6. Workflow

1. **One batch at a time.** Plan file-by-file, implement, verify, report,
   then continue.
2. **Verify every build:**
   `xcodebuild -scheme MagneticPockets -configuration Debug -destination 'platform=macOS' build`
   → fix all errors and warnings.
3. **Bundles:** `Scripts/build-app.sh` (release, shipping) and
   `Scripts/build-app.sh debug` (instrumented). Run debug bundles with
   `MP_DEBUG=1 MP_DEBUG_CYCLE=1 ./build/MagneticPockets.app/Contents/MacOS/MagneticPockets`
   for the scripted focus/peek check.
4. **Preserve working behavior** after every change: zero focus theft,
   hover/peek/slide/pin, one-tap add, and visible action buttons.
5. **Keep docs current** (README, PLAN) and commit with the
   `Co-Authored-By: Claude Code <noreply@anthropic.com>` trailer.
