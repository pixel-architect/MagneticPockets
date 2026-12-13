# Changelog

All notable changes to MagneticPockets are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.0] - 2026-12-13

### Added
- **Fluid motion preset:** a new default animation style in Settings, General. The drawer opens on a slower, overshooting spring and its cards cascade in from the bezel edge one after another, Dynamic Island style, while the header and footer counter-slide. Dynamic Spring, Snappy, and Reduced Motion keep their exact previous behavior.
- **Fluid Settings window:** the five Settings tabs sit on a custom bar whose selection pill glides between tabs, with springy content crossfades and a small icon bounce on the newly selected tab. Reduce Motion keeps every transition instant.

### Changed
- The footer's "Copied" flash now springs in, and profile switcher rows cascade open, both instant with Reduce Motion.
- Removed the 1pt hairline outline around the drawer and the bezel pill; the glass edge reads cleaner against any wallpaper.

## [0.1.2] - 2026-12-12

### Added
- **Global keyboard shortcut** that opens or closes the pocket in any app (default Command+Option+P). Record your own shortcut, or turn it off, in Settings, General; the menu-bar shortcut mirrors it.
- **Drag to the edge opens the pocket:** dragging files or links from any app toward the pocket's screen edge slides it open automatically, ready for a drop onto a card.
- **Smart X-Ray reads text out of pictures:** on-device, offline OCR for images and screenshots, plus QR and barcode payloads. A new **Grab Text from Screen** button turns any selected screen area into editable text (uses Apple's built-in Vision engine; no new dependencies, nothing leaves the Mac).
- **Smart X-Ray batch compression:** dropping a pile of images now compresses them all at once, with per-file results, a total-savings line, per-file drag-out, and **Save All** (numbered files on name collisions).
- **Do Not Disturb app list** in Settings, General: the pocket never slides out on its own while those apps are frontmost. The menu and the keyboard shortcut always work, and Memory Trigger peeks skip those apps too.

### Changed
- Removed typographic em dashes from all app text, code comments, and documentation; plain punctuation everywhere.

## [0.1.1] - 2026-12-10

### Fixed
- **Whisper Drop:** a recording session can no longer start with no card attached. Sessions still awaiting microphone/speech permission are now cancelled when the card goes away or the drawer retracts, instead of leaving a live, invisible microphone with no Stop button.
- **Whisper Drop:** retrying after an audio-start failure no longer crashes. The input tap is always released on failure (the audio input node is process-wide, and a leaked tap used to make the next Record attempt raise an exception), and Macs with no input device get a clear error instead of a crash.
- **Keyboard focus:** a retracted drawer never keeps key focus. The Whisper transcript editor and the Add-Slot content form release it on retract, and every card releases it on dismissal, a hidden editor no longer swallows keystrokes meant for the frontmost app (Quick Note and the loupe/whisper cards also stop cleanly when the drawer closes).
- **Profiles:** importing a backup without a Global fallback profile can no longer produce a dead-end pocket (no slots, no Add Slot). The store now guarantees a Global fallback after any load or import; empty and profile-less imports are rejected with a clear message instead of half-applying (settings were previously swapped even when profiles weren't).
- **Smart X-Ray:** "Save As…" is atomic. The destination file is no longer deleted before the copy starts, so a failed save (disk full, permissions) leaves the user's existing file untouched.
- **Cross-App Bridge:** reordering, deleting, and clearing now run against the live store list, so a file landing in the batch mid-action can no longer be silently lost. Appending (multi-file drops) got the same guarantee.
- **Cross-App Bridge:** dropped-file batches could previously keep only the last file of a simultaneous multi-file drop, appends are merged in the store, race-free.
- **Screen Loupe & Whisper Drop:** each card's engine now receives its own event/recognition callbacks. Two pockets with live cards no longer fight over one shared global engine (which froze the first card's canvas or fed one pocket's dictation into the other).
- **Screen Loupe:** X/Y readouts are now relative to the display the cursor is on, matching what screenshot tools report on multi-display setups.
- **Pocket footer:** the generic Copy button is disabled for Bridge and Burner cards, whose `content` is only a placeholder count, it previously copied "3 items" instead of the real payload.
- **Profiles data safety:** an unreadable `profiles.json` is preserved as a `.corrupt-<timestamp>` copy before defaults are reseeded, and unreadable `settings.json` files are logged instead of being silently swallowed.
- **Settings:** sliders (hover delay, glass, drawer size, X-Ray quality, loupe zoom…) now save once when released instead of rewriting `settings.json` on every drag tick.
- **Profiles list:** a duplicate of the Global profile (no bundle ID) can now be deleted; adding an app that already has a profile says so instead of appearing to do nothing.
- **File Burner:** burn-after-drag now waits proportionally to file size (≈1s per MB, capped at 30s) instead of cutting off large Finder copies at a flat 1.2s.

### Changed
- **Updates:** Sparkle is configured with a real appcast feed and EdDSA key (`SUFeedURL` / `SUPublicEDKey` in Info.plist, `appcast.xml` at the repo root). Update surfaces now hide automatically if the feed or key is missing or still a placeholder, instead of showing failing update checks.
- **Theming:** hardcoded white-on-surface accents inside the pocket were replaced with adaptive `Color.primary` styling, so the Light HUD theme renders correctly.

## [0.1.0] - 2026-12-09

### Added
- **Non-activating bezel pocket** (`NSPanel` with `.nonactivatingPanel`) that slides out on edge hover without stealing keyboard focus from the active app.
- **Ten quick-action modules:**
  - **Snippet**, one-click copyable text/code cards.
  - **File Drop Zone**, multi-file shelf using `NSDraggingSession` with original filenames preserved.
  - **Hex Color**, screen color sampler and `#RRGGBB` swatch copier.
  - **Read Later URL**, link saver with async page title and favicon fetching.
  - **Quick Note**, autosaved scratchpad.
  - **Smart X-Ray**, local image compression/conversion (metadata stripped), PDF text/page extraction, text cleanup, and email/link/phone extraction.
  - **File Burner**, self-deleting scratch shelf with configurable TTL (15m / 1h / 4h / 24h), Burn Now, and burn-after-drag.
  - **Cross-App Bridge**, batch collector with reordering and Bullets, Numbered, Markdown, or Plain export (`Copy All` / `Send...`).
  - **Whisper Drop**, local voice-to-text transcription with continuous sessions and transcript appending.
  - **Screen Loupe**, live magnifier with X/Y coordinates, hex color readout, Pin-A/Pin-B pixel distance measurement, and auto-pinning.
- **Per-app Profiles**, automatic profile switching based on the frontmost app, plus JSON export/import backups.
- **Settings window** (`General`, `Profiles`, `Features`, `Appearance`, `Support`) with per-module toggles, adaptive Dark/System/Light HUD themes, Reduce Motion/Transparency, and VoiceOver support.
- **Sparkle 2.10** integration for automatic update checks.
- **Release & packaging scripts** (`Scripts/build-app.sh` and `Scripts/package-release.sh`).
