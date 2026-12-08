import AppKit
import SwiftUI

/// A borderless, non-activating floating panel.
///
/// The "never steal focus" contract:
/// - `.nonactivatingPanel` keeps clicks from activating the app.
/// - `becomesKeyOnlyIfNeeded = true` means plain buttons never make the
///   panel key; the frontmost app keeps keyboard focus at all times.
/// - `canBecomeKey` is overridden because borderless windows refuse key
///   status by default; `becomesKeyOnlyIfNeeded` needs it to be able to
///   grant key status to text input, should that ever appear here.
@MainActor
final class MagneticPanel: NSPanel {
    init<Content: View>(
        contentRect: NSRect,
        needsKeyFocus: @escaping () -> Bool = { false },
        @ViewBuilder content: () -> Content
    ) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        title = "Magnetic Pocket"
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]

        isOpaque = false
        backgroundColor = .clear
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        isMovable = false

        let host = NonActivatingHostingView(rootView: content())
        host.needsKeyFocusProvider = needsKeyFocus
        // The hosting view follows the window when the drawer is resized.
        host.frame = NSRect(origin: .zero, size: contentRect.size)
        host.autoresizingMask = [.width, .height]
        contentView = host
    }

    /// Borderless windows refuse key status by default; allow it so that
    /// `becomesKeyOnlyIfNeeded` can grant key *when needed only*. (Without
    /// this override, `becomesKeyOnlyIfNeeded` is dead code — the panel
    /// could never become key, even for future text input.)
    override var canBecomeKey: Bool { true }

    /// The pocket is an accessory surface, never the app's main window.
    override var canBecomeMain: Bool { false }

    override func becomeKey() {
        super.becomeKey()
        if getenv("MP_DEBUG") != nil {
            fputs("MP_DEBUG panel became key — keyboard focus moved into the pocket\n", stderr)
        }
    }

    override func resignKey() {
        super.resignKey()
        if getenv("MP_DEBUG") != nil {
            fputs("MP_DEBUG panel resigned key\n", stderr)
        }
    }
}

/// Guarantees the pocket never claims key status from clicks:
/// `NSPanel.becomesKeyOnlyIfNeeded` consults the clicked view's
/// `needsPanelToBecomeKey`, and the hosting view reports it dynamically.
///
/// Per the PRD's hard invariant, the ONLY time the pocket may become key is
/// while a text editor (Quick Note, Add Slot form) is being used; the
/// controller flips `needsKeyFocusProvider` for exactly that window. All
/// other clicks never make the panel key.
final class NonActivatingHostingView<Content: View>: NSHostingView<Content> {
    var needsKeyFocusProvider: () -> Bool = { false }

    override var needsPanelToBecomeKey: Bool { needsKeyFocusProvider() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    required init(rootView: Content) {
        super.init(rootView: rootView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}
