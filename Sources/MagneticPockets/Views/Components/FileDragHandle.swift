import AppKit
import SwiftUI

/// AppKit-backed drag-out handle for files leaving the pocket.
///
/// Why not SwiftUI `.onDrag`? SwiftUI's drag machinery wraps the item in an
/// `NSItemProvider` and, while the drag passes over targets, asks it for
/// in-place file representations of many types. Providers that cannot answer
/// yield a nil URL, and SwiftUI force-bridges that nil into a SIGTRAP crash
/// mid-drag (reproduced in multiple crash reports). Starting the drag with a
/// raw `NSDraggingSession` keeps SwiftUI/NSItemProvider out of our drag
/// entirely: the pasteboard item carries `public.file-url` (Finder keeps the
/// real name), plus `public.url` and a text fallback so the pocket's own
/// drop targets never receive a nil answer.
struct FileDragHandle: NSViewRepresentable {
    let fileURL: URL
    /// Called after a drag that was accepted by a receiver (used for
    /// burn-after-drag).
    var onDragAccepted: (() -> Void)? = nil
    /// Optional plain-text payload. When set, the drag pasteboard's text
    /// representation carries this (e.g. a Whisper transcript) instead of the
    /// file name, so text receivers paste the full note.
    var fallbackText: String? = nil

    func makeNSView(context: Context) -> FileDragSourceView {
        FileDragSourceView(
            fileURL: fileURL,
            onDragAccepted: onDragAccepted,
            fallbackText: fallbackText
        )
    }

    func updateNSView(_ nsView: FileDragSourceView, context: Context) {
        nsView.fileURL = fileURL
        nsView.onDragAccepted = onDragAccepted
        nsView.fallbackText = fallbackText
    }
}

final class FileDragSourceView: NSView, NSDraggingSource {
    var fileURL: URL
    var onDragAccepted: (() -> Void)?
    var fallbackText: String?

    private var mouseDownPoint: NSPoint?

    init(fileURL: URL, onDragAccepted: (() -> Void)?, fallbackText: String? = nil) {
        self.fileURL = fileURL
        self.onDragAccepted = onDragAccepted
        self.fallbackText = fallbackText
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // First-mouse so a click in the non-activating panel still starts a drag.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    // Never claim first responder: the handle only needs mouse events
    // (dragging), and accepting focus made SwiftUI's focus system pick it as
    // the window's first responder.
    override var acceptsFirstResponder: Bool {
        false
    }

    override func mouseDown(with event: NSEvent) {
        if getenv("MP_DEBUG") != nil {
            let windowFrame = convert(bounds, to: nil)
            fputs("MP_DEBUG drag handle mouseDown; window-space frame=\(NSStringFromRect(windowFrame))\n", stderr)
        }
        mouseDownPoint = convert(event.locationInWindow, from: nil)
    }

    override func mouseUp(with event: NSEvent) {
        mouseDownPoint = nil
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = mouseDownPoint else { return }
        let current = convert(event.locationInWindow, from: nil)
        guard hypot(current.x - start.x, current.y - start.y) > 4 else { return }
        mouseDownPoint = nil
        beginDragSession(with: event)
    }

    private func beginDragSession(with event: NSEvent) {
        guard self.window != nil else { return }

        let item = NSPasteboardItem()
        item.setString(fileURL.absoluteString, forType: .fileURL)
        item.setString(fileURL.absoluteString, forType: .URL)
        item.setString(fallbackText ?? fileURL.lastPathComponent, forType: .string)

        let draggingItem = NSDraggingItem(pasteboardWriter: item)
        let icon = NSWorkspace.shared.icon(forFile: fileURL.path)
        icon.size = NSSize(width: 32, height: 32)
        let location = convert(event.locationInWindow, from: nil)
        draggingItem.setDraggingFrame(
            NSRect(x: location.x - 16, y: location.y - 16, width: 32, height: 32),
            contents: icon
        )

        // The operation mask comes from the NSDraggingSource delegate below.
        _ = beginDraggingSession(with: [draggingItem], event: event, source: self)
    }

    // MARK: - NSDraggingSource

    func draggingSession(
        _ session: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        .copy
    }

    func draggingSession(
        _ session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        if operation != [] {
            onDragAccepted?()
        }
    }
}
