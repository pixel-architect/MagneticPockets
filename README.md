<h1 align="center">MagneticPockets</h1>

<p align="center">
  Frosted "pockets" that cling to your Mac's screen edges, slide out on hover,<br>
  and hold ten quick-action tools without ever stealing focus from your work.
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#what-it-does">Features</a> ·
  <a href="#settings">Settings</a> ·
  <a href="#private-by-default">Privacy</a> ·
  <a href="CHANGELOG.md">Changelog</a> ·
  <a href="Documents/TROUBLESHOOTING.md">Troubleshooting</a> ·
  <a href="SUPPORT.md">Support</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/version-0.1.2-4c8dff" alt="Version 0.1.2">
  <a href="#what-you-need"><img src="https://img.shields.io/badge/macOS-14%2B%20Sonoma-black" alt="macOS 14 Sonoma or newer"></a>
  <img src="https://img.shields.io/badge/Swift-6.0-orange" alt="Swift 6.0">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT License"></a>
</p>

<p align="center">
  <a href="https://buymeacoffee.com/iamrakesh1m">
    <img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" width="217" height="60" alt="Buy Me a Coffee">
  </a>
</p>

<p align="center">
  <a href="Documents/assets/readme/pocket-hud.png"><img src="Documents/assets/readme/pocket-hud.png" width="280" alt="The pocket drawer open on the right screen edge, holding snippet, note, and color cards"></a>
  <a href="Documents/assets/readme/settings-profiles.png"><img src="Documents/assets/readme/settings-profiles.png" width="280" alt="Settings Profiles tab with Global and per-app profiles"></a>
  <a href="Documents/assets/readme/settings-appearance.png"><img src="Documents/assets/readme/settings-appearance.png" width="280" alt="Settings Appearance tab with theme, glass thickness, and bezel pill controls"></a>
</p>

<p align="center"><sub>The pocket drawer, automatic per-app profiles, and appearance settings.</sub></p>

**MagneticPockets is completely free and open source.** No license key, no Pro tier, no account, and no telemetry. A single menu bar icon and edge bezel pill put snippets, a file shelf, a self-deleting file burner, color picking, voice-to-text, a screen loupe, and more one hover away, while keeping your cursor and keyboard focus in the app you're using.

---

## What it does

Adding a module takes **one click**: the module grid adds a ready-to-use card with a sensible default title, no naming prompts required.

| Module | What it does |
| --- | --- |
| **Snippet** | One-click copyable text or code with a "Copied" flash |
| **File Drop Zone** | Multi-file shelf; drag files in, drag them back out with original filenames preserved |
| **Hex Color** | Sample screen colors into `#RRGGBB` swatches; click to copy |
| **Read Later URL** | Save links with an automatic title and favicon |
| **Quick Note** | Autosaved scratchpad (the one place the pocket takes keyboard focus when you type) |
| **Smart X-Ray** | Compress/convert images (metadata stripped, whole batches at once), read text out of images and screenshots with **Grab Text from Screen** (QR codes too), extract PDF text/pages, clean messy text, or pull out emails, links, and phone numbers |
| **File Burner** | Self-deleting scratch shelf: copies live on a TTL countdown, **Burn Now**, or burn-after-drag, originals are never touched |
| **Cross-App Bridge** | Collect items into a batch, reorder, and format as Bullets, Numbered, Markdown, or Plain text, then **Copy All** or **Send** to a running app |
| **Whisper Drop** | Voice to clean text locally; supports continuous sessions across pauses and appending to the same transcript |
| **Screen Loupe** | Live magnifier with X/Y coordinates, hex color, and Pin-A/Pin-B pixel measuring (auto-pins the drawer while running) |

### Zero focus theft

Click snippets, copy colors, or drag files out while typing in Xcode, Notes, or a browser, your text caret keeps blinking in the app behind it. Only **Quick Note** and the add-slot form claim keyboard focus when you actively click to type.

### The pocket comes to you

- **Keyboard shortcut:** toggle the pocket from any app with a global shortcut (default `⌘⌥P`, record your own in Settings, General).
- **Drag to the edge:** dragging files or links toward the pocket's screen edge slides it open automatically, so you can drop straight onto a card.
- **Do Not Disturb:** add apps in Settings, General and the pocket stays quiet while they are frontmost. The shortcut and the menu always work.

---

## Install

1. Download the latest `.dmg` from the [Releases page](https://github.com/pixel-architect/MagneticPockets/releases) (or [build it yourself](#build-it-yourself)).
2. Open the `.dmg` and drag **MagneticPockets** into **Applications**.
3. Launch MagneticPockets from **Applications**, a small magnet icon appears in your menu bar and a subtle pill rests on your screen edge.

> **First launch on unsigned / ad-hoc builds:** Until Developer ID notarization is configured, macOS Gatekeeper may warn on first open. Right-click **MagneticPockets.app** in Applications, choose **Open**, and confirm **Open** once.

### Uninstall

1. Click the magnet icon in the menu bar and choose **Quit MagneticPockets** (`⌘Q`).
2. Move **MagneticPockets.app** from **Applications** to the Trash.
3. *(Optional)* Remove saved profiles, settings, and caches:
   ```sh
   rm -rf ~/Library/Application\ Support/MagneticPockets
   rm -rf ~/Library/Caches/MagneticPockets
   ```

---

## Settings

Open **Menu bar → Settings…** (`⌘,`). Five tabs let you tailor everything:

- **General**, Launch at login, automatic update checks, pocket edge (Right / Left / Both) and vertical alignment, hover & auto-hide delays, trigger strip width, animation style (Fluid / Dynamic Spring / Snappy / Reduced Motion), trackpad haptics, and drawer dimensions.
- **Profiles**, Automatic per-app profile switching (pick any app from `/Applications`), per-profile auto-peek, **Export JSON… / Import JSON…** backups, **Open Data Folder**, and **Reset Defaults…**.
- **Features**, Toggle individual modules on or off (disabled modules disappear from the Add grid), set defaults for Smart X-Ray, Whisper Drop, Cross-App Bridge, and Screen Loupe, tune File Burner lifetimes (15m / 1h / 4h / 24h), and view permission status.
- **Appearance**, Switch between Dark HUD, System, or Light pocket themes, adjust glass thickness, and customize the collapsed bezel pill.
- **Support**, Quick link to support development via Buy Me a Coffee.

---

## Private by default

MagneticPockets is **local-first**, with no accounts, analytics, or tracking.

- **Your data stays on your Mac:** Profiles and settings live in `~/Library/Application Support/MagneticPockets/` as plain JSON, and transient files (X-Ray exports, File Burner copies) live in `~/Library/Caches/MagneticPockets/`.
- **Minimal network activity:** The app only touches the network when you save a **Read Later URL** (to fetch the page title and favicon) or check for updates via Sparkle.
- **Optional permissions:** Whisper Drop requests **Microphone** + **Speech Recognition**; Screen Loupe requests **Screen Recording**. Every other module works without granting any permissions.

See [Privacy](Documents/PRIVACY.md) and [Permissions](Documents/PERMISSIONS.md) for the full breakdown.

---

## What you need

- **macOS 14 Sonoma** or newer
- For building from source: **Xcode** or **Xcode Command Line Tools** (Swift 6.0)

---

## Build it yourself

```sh
git clone https://github.com/pixel-architect/MagneticPockets.git
cd MagneticPockets
Scripts/build-app.sh              # release build -> build/MagneticPockets.app (ad-hoc signed)
open build/MagneticPockets.app
```

To package a `.dmg` release:

```sh
Scripts/package-release.sh        # .dmg build (ad-hoc by default; set CODESIGN_IDENTITY + NOTARY_PROFILE for notarization)
```

To build with Xcode or verify the Swift package:

```sh
xcodebuild -scheme MagneticPockets -configuration Debug -destination 'platform=macOS' build
```

For debug logging, focus-safety self-checks (`MP_DEBUG_CYCLE=1`), and internal project layout, see [CONTRIBUTING.md](CONTRIBUTING.md) and [`Documents/`](Documents/).

---

## When something misbehaves

See [Troubleshooting](Documents/TROUBLESHOOTING.md) for common fixes (Gatekeeper prompts, Screen Recording requiring a restart, edge-hover tuning, or resetting settings), or [Support](SUPPORT.md) for help.

---

## Documentation

- [Privacy](Documents/PRIVACY.md), what stays local and what touches the network
- [Permissions](Documents/PERMISSIONS.md), macOS Microphone, Speech, and Screen Recording in plain words
- [Troubleshooting](Documents/TROUBLESHOOTING.md), common fixes
- [Changelog](CHANGELOG.md), release notes and history
- [Contributing](CONTRIBUTING.md), build instructions, debug aids, and conventions
- [Support](SUPPORT.md), where to get help
- [Security](SECURITY.md), how to report a vulnerability
- [Product & Engineering Docs](Documents/), `PRD.md`, `PLAN.md`, and `CLAUDE.md`

---

## Community

MagneticPockets is free and open source. Bug reports, feature ideas, and pull requests are welcome, see [CONTRIBUTING.md](CONTRIBUTING.md) to get started.

If MagneticPockets saves you time and you'd like to support development, you can [buy me a coffee](https://buymeacoffee.com/iamrakesh1m). Contributions are completely optional; everyone gets the exact same app.

---

## License

Licensed under the [MIT License](LICENSE), copyright 2026 Rakesh Shende.
