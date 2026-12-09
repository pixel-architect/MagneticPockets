# Contributing to MagneticPockets

Thank you for your interest in contributing to MagneticPockets! Bug reports, feature ideas, documentation improvements, and pull requests are all welcome.

## Before you start

Please read the governing docs in [`Documents/`](Documents/):
- [`Documents/PRD.md`](Documents/PRD.md) — product design and module specifications
- [`Documents/CLAUDE.md`](Documents/CLAUDE.md) — engineering rules and architecture conventions
- [`Documents/PLAN.md`](Documents/PLAN.md) — roadmap, status, and open items

## Building locally

Requirements:
- macOS 14 Sonoma or newer
- Xcode 16+ or Swift 6.0 Command Line Tools

```sh
# Release bundle (ad-hoc signed)
Scripts/build-app.sh
open build/MagneticPockets.app

# Debug bundle (includes debug-only logging and verification tools)
Scripts/build-app.sh debug

# Verify with Xcode
xcodebuild -scheme MagneticPockets -configuration Debug -destination 'platform=macOS' build
```

You can also open `Package.swift` directly in Xcode (`open Package.swift`).

> **Note:** Debug runs must use the bundled executable (`build/MagneticPockets.app/Contents/MacOS/MagneticPockets`) or set `DYLD_FRAMEWORK_PATH=.build/release` so the embedded Sparkle framework resolves properly.

## Architecture conventions

- **State management:** Use `@Observable` (`PocketController`, `PocketInstance`, `ProfileStore`, `SettingsStore`, `AppContextManager`). Do not introduce `ObservableObject`, `@Published`, or Combine.
- **Zero focus theft:** The pocket panel uses `.nonactivatingPanel` and `becomesKeyOnlyIfNeeded`. Only active text-editing sessions (such as Quick Note or the add-slot form) may claim key focus.
- **File dragging:** Use AppKit `NSDraggingSession` (`Views/Components/FileDragHandle.swift`), not SwiftUI `.onDrag`.
- **Single third-party dependency:** Sparkle 2.x is the only external dependency. Prefer native Apple frameworks (AppKit, SwiftUI, CoreGraphics, PDFKit, Speech, AVFoundation) for everything else.

## Verifying focus safety & debug aids

Debug builds (`Scripts/build-app.sh debug`) compile in extra verification flags (stripped from Release builds):

- `MP_DEBUG=1` — logs anchors, expand/retract, auto-peek, auto-pin, pin, key-window events, and drag-provider types to stderr.
- `MP_DEBUG_CYCLE=1` — runs a scripted focus/peek verification cycle (keep the pointer away while running):
  ```sh
  MP_DEBUG=1 MP_DEBUG_CYCLE=1 ./build/MagneticPockets.app/Contents/MacOS/MagneticPockets
  ```
- `MP_SELF_CAPTURE` / `MP_MENUBAR_CAPTURE` / `MP_CAPTURE_ON_EXPAND` / `MP_CAPTURE_DELAY` — captures PNG screenshots of app windows and the menu bar.
- `MP_OPEN_SETTINGS=1` + `MP_SETTINGS_TAB=general|profiles|features|appearance|support` — opens Settings on a specific tab.

## Submitting a pull request

1. Fork the repository and create a branch from `main`.
2. Make your changes following the conventions in `Documents/CLAUDE.md`.
3. Verify `Scripts/build-app.sh` and `xcodebuild` succeed without warnings or errors.
4. Open a pull request with a clear description of what changed and why.
