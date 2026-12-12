import AppKit

/// A hair-thin transparent window along the pocket's screen edge that is
/// registered as a drag-and-drop destination (Yoink-style). When a drag from
/// ANY app crosses the outer pixels of the edge, the pocket slides open so
/// the user can drop straight onto a card.
///
/// The strip only ever doorbells: it reports "not here" once the pocket is
/// open, so the drag session re-probes the cards above it, and it never
/// accepts the actual drop. File and URL drags only; plain text drags do not
/// trigger it (only registered types get dragging callbacks).
///
/// Trade-off: a window that wants drag sessions must also accept clicks, so
/// the outermost 3pt of the edge become a click dead-zone. That sliver is
/// outside every standard click target (scrollbars sit further in; the menu
/// bar and Dock are excluded via visibleFrame), which is the same choice
/// Yoink's "close to the edge" mode makes.
@MainActor
final class DragEdgeWindow: NSWindow {
    private static let stripWidth: CGFloat = 3

    private let edge: PocketEdge
    private let edgeView: DragEdgeView

    init(edge: PocketEdge, screen: NSScreen, onDragEntered: @escaping () -> Bool) {
        self.edge = edge
        edgeView = DragEdgeView()
        edgeView.onDragEntered = onDragEntered
        super.init(
            contentRect: Self.frame(on: screen, edge: edge),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        title = "Magnetic Pocket Drag Strip"
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        alphaValue = 0.01
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovable = false
        contentView = edgeView
    }

    func reposition(on screen: NSScreen) {
        setFrame(Self.frame(on: screen, edge: edge), display: true)
    }

    /// The strip spans the visible edge (below the menu bar, above the
    /// Dock) so a drag toward the edge opens the pocket anywhere along it.
    private static func frame(on screen: NSScreen, edge: PocketEdge) -> NSRect {
        let visible = screen.visibleFrame
        let width = stripWidth
        let x: CGFloat
        switch edge {
        case .right: x = screen.frame.maxX - width
        case .left: x = screen.frame.minX
        }
        return NSRect(x: x, y: visible.minY, width: width, height: visible.height)
    }
}

/// The drag destination itself: opens the pocket on entry and then steps
/// aside so the pocket's cards own the session. (NSView already conforms
/// to NSDraggingDestination in the SDK; the callbacks below are overrides.)
final class DragEdgeView: NSView {
    /// Asked on every drag entry. Return true when the pocket just opened;
    /// returning false (pocket already open, or gone) reports "no drop here".
    var onDragEntered: (() -> Bool)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL, .URL])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let onDragEntered, onDragEntered() else { return [] }
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        // The pocket is open by now; its cards are the real destinations.
        []
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        // Never accept the drop on the strip itself. A drop released in the
        // outer sliver before a card was under the cursor simply snaps back.
        false
    }
}
