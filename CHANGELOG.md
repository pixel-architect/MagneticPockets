# Changelog

All notable changes to MagneticPockets are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - 2026-12-09

### Added
- **Non-activating bezel pocket** (`NSPanel` with `.nonactivatingPanel`) that slides out on edge hover without stealing keyboard focus from the active app.
- **Ten quick-action modules:**
  - **Snippet** — one-click copyable text/code cards.
  - **File Drop Zone** — multi-file shelf using `NSDraggingSession` with original filenames preserved.
  - **Hex Color** — screen color sampler and `#RRGGBB` swatch copier.
  - **Read Later URL** — link saver with async page title and favicon fetching.
  - **Quick Note** — autosaved scratchpad.
  - **Smart X-Ray** — local image compression/conversion (metadata stripped), PDF text/page extraction, text cleanup, and email/link/phone extraction.
  - **File Burner** — self-deleting scratch shelf with configurable TTL (15m / 1h / 4h / 24h), Burn Now, and burn-after-drag.
  - **Cross-App Bridge** — batch collector with reordering and Bullets, Numbered, Markdown, or Plain export (`Copy All` / `Send...`).
  - **Whisper Drop** — local voice-to-text transcription with continuous sessions and transcript appending.
  - **Screen Loupe** — live magnifier with X/Y coordinates, hex color readout, Pin-A/Pin-B pixel distance measurement, and auto-pinning.
- **Per-app Profiles** — automatic profile switching based on the frontmost app, plus JSON export/import backups.
- **Settings window** (`General`, `Profiles`, `Features`, `Appearance`, `Support`) with per-module toggles, adaptive Dark/System/Light HUD themes, Reduce Motion/Transparency, and VoiceOver support.
- **Sparkle 2.10** integration for automatic update checks.
- **Release & packaging scripts** (`Scripts/build-app.sh` and `Scripts/package-release.sh`).
