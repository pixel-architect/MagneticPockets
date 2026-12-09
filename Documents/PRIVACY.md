# Privacy

MagneticPockets is **local-first**. It has no user accounts, no analytics, no crash-reporting SDKs, and no telemetry.

## What stays on your Mac

- **Profiles & settings:** Stored as plain JSON in `~/Library/Application Support/MagneticPockets/profiles.json` and `settings.json`.
- **Transient module files:** Stored in `~/Library/Caches/MagneticPockets/` (Smart X-Ray output, File Burner temporary copies, drag-text temp files).
- **File Burner:** Copies files into its cache on a timer (`15m`, `1h`, `4h`, or `24h`) and deletes those copies automatically when expired, dragged (if burn-after-drag is enabled), or when you click **Burn Now**. Your original files are never modified or deleted.
- **Smart X-Ray:** Image compression/conversion, PDF text extraction, and text cleanup run 100% locally on your Mac. Image compression strips EXIF/location metadata.
- **Whisper Drop:** Uses Apple's on-device/system Speech Recognition (`NSSpeechRecognitionUsageDescription`). Audio is not uploaded to any third-party server by MagneticPockets.

## What touches the network

MagneticPockets only makes outbound network requests in two places:

1. **Read Later URL:** When you add a link, it fetches that webpage to read its `<title>` and favicon.
2. **Automatic Update Checks (Sparkle):** If enabled in **Settings → General**, Sparkle checks the configured appcast feed for new versions. You can turn this off anytime.

## Backups & removal

- **Export:** Use **Settings → Profiles → Export JSON…** to back up your settings and profiles to a single file.
- **Delete everything:** Quit MagneticPockets and remove:
  - `~/Library/Application Support/MagneticPockets/`
  - `~/Library/Caches/MagneticPockets/`
