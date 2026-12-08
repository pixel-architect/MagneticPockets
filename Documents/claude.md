# CLAUDE.md — Magnetic Pockets

This file defines the engineering rules, UI standards, and execution workflow for **Magnetic Pockets**. Always read `PRD.md` before planning or implementing any phase.

## 1. Tech Stack & Target Environment

* **Platform:** macOS 14.0+ (Sonoma and later).
* **Language:** Swift 5.9+ with strict concurrency hygiene.
* **UI & Frameworks:** SwiftUI for drawers and settings; AppKit (`NSPanel`, `NSEvent`, `NSWorkspace`, `NSColorSampler`, `NSPasteboard`, `NSItemProvider`) plus `PDFKit`, `ImageIO`, `CoreGraphics`, `AVFoundation`, and `Speech` where specified in `PRD.md`.
* **State Management:** Use Swift's `@Observable` macro (`Observation` framework) and `@Bindable`. Avoid `ObservableObject` / `@Published` unless required by an external API.
* **Dependencies:** Keep third-party dependencies minimal; avoid external packages until distribution/auto-update setup.

## 2. Drawer UI & Visibility Rules (Mandatory)

1. **No Cramped Drawers or Hidden Buttons:**
   * Default drawer size is `340pt` wide by `520pt` tall (clamped to `screen.visibleFrame.height - 32pt`).
   * Every card, form, or modal row must display clear, visible action buttons (`OK` / `Save`, `Delete`, `Copy`, etc.) without relying solely on tiny hover-only icons or overflowing outside the frame.
   * Use `.fixedSize(horizontal: false, vertical: true)` on text and buttons so multi-word labels wrap cleanly instead of truncating to `...` or disappearing.
2. **Scrollable Content + Pinned Controls:**
   * Put slot/tool lists inside a vertical `ScrollView` with `12pt` spacing and `16pt` padding.
   * Keep top header controls and bottom primary/batch action bars visible and reachable.

## 3. Hard Architecture Invariants

1. **Zero Focus Theft:**
   * `MagneticPanel` must use `styleMask: [.borderless, .nonactivatingPanel]`, `hidesOnDeactivate = false`, `becomesKeyOnlyIfNeeded = true`, and `override var canBecomeMain: Bool { false }`.
   * Do not call `NSApp.activate(ignoringOtherApps: true)` for normal drawer actions.
2. **Event-Driven Only:**
   * Do not use polling timers for cursor position or active app tracking. Use `NSEvent` monitors and `NSWorkspace.didActivateApplicationNotification`, removing all monitors/observers cleanly on teardown.
3. **Multi-Monitor Outermost Edge:**
   * Anchor pockets to the outermost display edge (`NSScreen.screens` `maxX` / `minX`), never shared inter-monitor borders, and re-anchor on `NSApplication.didChangeScreenParametersNotification`.
4. **Menu Bar Agent:**
   * Keep `LSUIElement = YES` in `Info.plist` and keep App Sandbox disabled for direct macOS utility distribution.

## 4. Concurrency & Persistence

* Annotate UI controllers, stores, and engines that touch UI/AppKit state with `@MainActor`, safely dispatching callbacks to `@MainActor`.
* Persist state via atomic writes (`.atomic`) to `~/Library/Application Support/MagneticPockets/` and log errors using `os.Logger`.
* Keep files modular—one primary type per file matching the structure in `PRD.md`.

## 5. Agent Execution Workflow

1. **Plan First:** Inspect existing files and outline a clear file-by-file plan before modifying code.
2. **One Phase at a Time:** Complete and verify the active phase before starting the next.
3. **Verify Every Build:** Run `xcodebuild -scheme MagneticPockets -configuration Debug build` after changes and fix all compiler or concurrency warnings.
4. **Protect Existing Behavior:** Ensure non-activating clicks, edge hover/pin behavior, and visible `OK` / `Delete` / action buttons remain working after every change.