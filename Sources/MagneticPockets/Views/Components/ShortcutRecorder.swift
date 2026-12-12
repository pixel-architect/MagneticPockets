import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Records the pocket's global shortcut inside Settings: click Record,
/// press a key with Command, Option, or Control held, done. Esc cancels.
/// Plain typing without those modifiers is ignored so the recorder never
/// swallows an ordinary key press as a shortcut.
struct ShortcutRecorder: View {
    /// Current shortcut (Carbon key code + modifier mask) to display.
    let keyCode: Int
    let modifiers: Int
    /// Called with the freshly recorded Carbon key code and modifier mask.
    let onRecorded: (Int, Int) -> Void

    @State private var recording = false
    @State private var monitor: Any?
    @State private var keySink: KeySink?

    /// Routes NSEvent monitor callbacks back onto the main actor without
    /// capturing the view or the NSEvent (Swift 6 Sendable: the sink only
    /// ever sees plain numbers).
    private final class KeySink: @unchecked Sendable {
        var onKeyDown: (@MainActor (Int, Int) -> Bool)?
    }

    var body: some View {
        HStack(spacing: 8) {
            if recording {
                Label("Press keys, Esc cancels", systemImage: "keyboard")
                    .font(.callout)
                    .foregroundStyle(.orange)
                Button("Cancel") { endRecording() }
                    .controlSize(.small)
            } else {
                Text(GlobalHotkeyCenter.shortcutLabel(keyCode: keyCode, carbonModifiers: modifiers))
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(.quaternary, lineWidth: 1)
                    )
                Button("Record…") { beginRecording() }
                    .controlSize(.small)
            }
        }
        .onDisappear { endRecording() }
    }

    private func beginRecording() {
        guard !recording else { return }
        recording = true
        let sink = KeySink()
        sink.onKeyDown = { code, flags in handleKeyEvent(code: code, flags: flags) }
        keySink = sink
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
            // Extract Sendable values first: the NSEvent itself must not
            // cross into the assumed-isolated closure.
            let code = Int(event.keyCode)
            let flags = Int(event.modifierFlags.rawValue)
            var consume = false
            MainActor.assumeIsolated {
                consume = sink.onKeyDown?(code, flags) ?? false
            }
            return consume ? nil : event
        }
    }

    /// Returns true (consume the key) whenever recording is active.
    private func handleKeyEvent(code: Int, flags: Int) -> Bool {
        if code == Int(kVK_Escape) {
            endRecording()
            return true
        }
        let carbonModifiers = GlobalHotkeyCenter.carbonModifiers(from: NSEvent.ModifierFlags(rawValue: UInt(flags)))
        guard carbonModifiers & (Int(cmdKey) | Int(optionKey) | Int(controlKey)) != 0 else {
            return true
        }
        guard GlobalHotkeyCenter.keyCharacter(for: code) != nil else {
            return true
        }
        endRecording()
        onRecorded(code, carbonModifiers)
        return true
    }

    private func endRecording() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        keySink = nil
        recording = false
    }
}
