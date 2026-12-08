import AppKit
import CoreGraphics

#if DEBUG

/// Debug aid: lets the app dump its own windows (the pocket panel and the
/// menu-bar status item) to PNGs. Own-process windows are exempt from the
/// Screen Recording TCC permission, so this works even when
/// `screencapture` from a terminal would be blocked.
/// Trigger: launch with `MP_SELF_CAPTURE=/path/base.png` — files are
/// written as `base-<n>-<w>x<h>.png`; `MP_MENUBAR_CAPTURE=/path/strip.png`
/// dumps the top menu-bar strip.
@MainActor
enum DebugCapture {
    private static func windowImage(
        _ rect: CGRect,
        options: CGWindowListOption,
        windowID: CGWindowID,
        imageOptions: CGWindowImageOption
    ) -> CGImage? {
        LegacyScreenCapture.image(
            rect,
            options: options,
            windowID: windowID,
            imageOptions: imageOptions
        )
    }

    static func captureOwnWindows(to path: String) {
        let pid = getpid()
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID)
            as? [[String: Any]] else {
            fputs("MP_DEBUG DebugCapture: window list unavailable\n", stderr)
            return
        }

        let base = (path as NSString).deletingPathExtension
        var written = 0
        for info in list where (info["kCGWindowOwnerPID"] as? pid_t) == pid {
            guard
                let windowID = info["kCGWindowNumber"] as? CGWindowID,
                let bounds = info["kCGWindowBounds"] as? [String: Any],
                let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                rect.width >= 8, rect.height >= 8
            else { continue }

            // `.optionIncludingWindow` makes the window ID authoritative and
            // CGRect.null means "the whole window" — captures only our
            // window, never the desktop around it.
            guard let image = windowImage(
                .null,
                options: .optionIncludingWindow,
                windowID: windowID,
                imageOptions: [.bestResolution, .boundsIgnoreFraming]
            ), let png = NSBitmapImageRep(cgImage: image)
                .representation(using: .png, properties: [:])
            else {
                fputs("MP_DEBUG DebugCapture: failed to encode window \(windowID)\n", stderr)
                continue
            }

            let out = "\(base)-\(written)-\(Int(rect.width))x\(Int(rect.height)).png"
            do {
                try png.write(to: URL(fileURLWithPath: out))
                fputs("MP_DEBUG captured window \(windowID) (\(Int(rect.width))x\(Int(rect.height))) → \(out)\n", stderr)
                written += 1
            } catch {
                fputs("MP_DEBUG DebugCapture: write failed — \(error)\n", stderr)
            }
        }
        fputs("MP_DEBUG DebugCapture: \(written) window(s) captured\n", stderr)
    }

    /// Captures just the top menu-bar strip (where the status item lives).
    /// The status item itself is hosted out-of-process, so capturing it as
    /// an own-window isn't possible.
    static func captureMenuBarStrip(to path: String) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let strip = CGRect(x: 0, y: 0, width: screen.frame.width, height: 44)
        guard let image = windowImage(
            strip,
            options: [.optionOnScreenOnly],
            windowID: kCGNullWindowID,
            imageOptions: [.bestResolution, .boundsIgnoreFraming]
        ), let png = NSBitmapImageRep(cgImage: image)
            .representation(using: .png, properties: [:])
        else {
            fputs("MP_DEBUG DebugCapture: menu-bar strip capture failed\n", stderr)
            return
        }
        do {
            try png.write(to: URL(fileURLWithPath: path))
            fputs("MP_DEBUG captured menu-bar strip → \(path)\n", stderr)
        } catch {
            fputs("MP_DEBUG DebugCapture: strip write failed — \(error)\n", stderr)
        }
    }
}
#endif
