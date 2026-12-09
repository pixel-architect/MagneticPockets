# Troubleshooting

## macOS says MagneticPockets "cannot be opened" or is from an unidentified developer

Until official Developer ID notarization is configured on release builds, ad-hoc signed builds trigger Gatekeeper on first launch.

1. Open **Applications** in Finder.
2. **Right-click** (or Control-click) **MagneticPockets.app** and choose **Open**.
3. Click **Open** in the confirmation dialog.

You only need to do this once per build.

---

## Screen Loupe shows a blank/wallpaper-only image

macOS requires **Screen Recording** permission for Screen Loupe to read pixels from other windows.

1. Open **System Settings → Privacy & Security → Screen Recording** (or click the link in **MagneticPockets → Settings → Features**).
2. Enable **MagneticPockets**.
3. **Quit MagneticPockets** (`⌘Q`) and reopen it — macOS does not apply Screen Recording changes until the app restarts.

---

## Whisper Drop doesn't record or transcribe

1. Open **MagneticPockets → Settings → Features** and check that both **Microphone** and **Speech Recognition** are granted.
2. If either was denied earlier, enable them in **System Settings → Privacy & Security** and restart MagneticPockets.

---

## The pocket doesn't slide out when I hover the screen edge

- Check which edge is active in **Settings → General** (**Right**, **Left**, or **Both**) and its **vertical alignment** (Top / Center / Bottom).
- Try increasing the **Edge trigger strip** width (2–10 pt) or lowering the **Hover delay** (100–500 ms).
- Make sure the pointer is resting near the bezel pill rather than moving past it too quickly.

---

## I want to reset all settings and profiles

1. Open **Menu bar → Settings… → Profiles**.
2. Click **Reset Defaults…** to restore default profiles and settings.

Or to wipe all local data completely while the app is quit:

```sh
rm -rf ~/Library/Application\ Support/MagneticPockets
rm -rf ~/Library/Caches/MagneticPockets
```
