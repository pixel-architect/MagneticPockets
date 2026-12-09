# Permissions

Every macOS permission MagneticPockets asks for is **optional**. Most modules (Snippet, File Drop Zone, Read Later URL, Quick Note, Smart X-Ray, File Burner, Cross-App Bridge, Hex Color) work without granting any system permissions.

| Permission | Used by | Why it's needed | If you deny it |
| --- | --- | --- | --- |
| **Microphone** | Whisper Drop | Captures your voice for local voice-to-text notes | Whisper Drop cannot record audio; all other 9 modules work normally |
| **Speech Recognition** | Whisper Drop | Turns recorded speech into clean text | Whisper Drop cannot transcribe; all other 9 modules work normally |
| **Screen Recording** | Screen Loupe | Reads pixels under your cursor for the magnifier and live X/Y + hex readout | Screen Loupe cannot magnify screen content; all other 9 modules work normally |

## Managing permissions

- Open **Menu bar → Settings… → Features** to see live permission status and jump straight to the matching **System Settings → Privacy & Security** pane.
- **Note on Screen Recording:** macOS typically requires you to **quit and reopen MagneticPockets** after toggling Screen Recording on for the first time.
