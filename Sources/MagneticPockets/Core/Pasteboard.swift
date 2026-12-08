import AppKit

/// Copy helper shared by every slot module. Logs the key-window state under
/// MP_DEBUG so the zero-focus-theft invariant stays verifiable.
@MainActor
enum Pasteboard {
    static func copy(_ string: String, label: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(string, forType: .string)

        if getenv("MP_DEBUG") != nil {
            let keyWindow = NSApp.keyWindow.map { "key window: \($0.title)" } ?? "app has no key window"
            fputs("MP_DEBUG copied \"\(label)\" — \(keyWindow)\n", stderr)
        }
    }
}
