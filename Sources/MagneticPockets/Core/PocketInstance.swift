import AppKit
import Observation
import QuartzCore

enum PocketEdge: String, CaseIterable {
    case left
    case right
}

/// One pocket panel on one screen edge: geometry, hover/retract behavior,
/// and the non-activating panel itself. The coordinator (`PocketController`)
/// feeds it mouse positions, screen changes, and commands.
@MainActor
@Observable
final class PocketInstance {
    let edge: PocketEdge

    private(set) var isExpanded = false
    private(set) var isPinned = false
    /// True when the current pin was added automatically by the Screen Loupe
    /// (so stopping the loupe can release exactly that pin).
    private(set) var isLoupePinned = false

    /// True only while a text editor (Quick Note / Add Slot) is in use.
    /// the single exception to the zero-focus-theft invariant (PRD §7).
    private(set) var wantsKeyFocus = false

    /// Drawer width bounds (PRD §4.1): configurable 300-460pt.
    private enum SizeBounds {
        static let minWidth: CGFloat = 300
        static let maxWidth: CGFloat = 460
        static let minHeight: CGFloat = 380
        /// Default height when settings carry none; clamped to screens at use.
        static let screenMargin: CGFloat = 32
    }

    private let store: ProfileStore
    private let context: AppContextManager
    private let settings: SettingsStore

    private(set) var panel: MagneticPanel?
    /// Hair-thin drag sensor along the same edge; opens the pocket when a
    /// drag from any app crosses the bezel (DragEdgeWindow).
    private var dragStrip: DragEdgeWindow?
    private var screen: NSScreen?
    private var hoverWorkItem: DispatchWorkItem?
    private var retractWorkItem: DispatchWorkItem?
    private var autoPeekWorkItem: DispatchWorkItem?

    /// Live size while the user drags the resize handles (not yet persisted).
    /// Exposed (observable) so the SwiftUI content frame follows the window.
    private(set) var liveSize: NSSize?

    init(
        edge: PocketEdge,
        screen: NSScreen,
        store: ProfileStore,
        context: AppContextManager,
        settings: SettingsStore
    ) {
        self.edge = edge
        self.screen = screen
        self.store = store
        self.context = context
        self.settings = settings
    }

    // MARK: - Lifecycle

    func start() {
        guard panel == nil, let screen else { return }
        let panel = MagneticPanel(
            contentRect: expandedFrame(on: screen),
            needsKeyFocus: { [weak self] in self?.wantsKeyFocus ?? false }
        ) {
            PocketView(instance: self, store: self.store, context: self.context, settings: self.settings)
        }
        // Transparent when collapsed; SwiftUI renders the compact bezel pill
        // and morphs it open in-place like Dynamic Island.
        panel.ignoresMouseEvents = true
        self.panel = panel
        // The glass tab is always visible, without ever activating the app.
        panel.orderFrontRegardless()
        log("\(edge.rawValue) resting at \(NSStringFromRect(panel.frame))")

        // Drags from other apps only need to graze the edge: a hair-thin
        // sensor window doorbells the pocket open (never activating it).
        let strip = DragEdgeWindow(edge: edge, screen: screen) { [weak self] in
            guard let self, self.panel != nil, !self.isExpanded else { return false }
            self.setExpanded(true, animated: true)
            self.log("drag at the edge opened the pocket")
            return true
        }
        dragStrip = strip
        strip.orderFrontRegardless()

#if DEBUG
        runDebugCycleIfRequested()
#endif
    }

    func stop() {
        cancelTimers()
        autoPeekWorkItem?.cancel()
        autoPeekWorkItem = nil
        isLoupePinned = false
        dragStrip?.orderOut(nil)
        dragStrip = nil
        panel?.orderOut(nil)
        panel = nil
    }

    // MARK: - Commands

    func togglePinned() {
        // A manual toggle takes ownership of the pin, so the loupe's
        // automatic release never overrides a user choice.
        isLoupePinned = false
        isPinned.toggle()
        if settings.settings.hapticsEnabled {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        log("pin \(isPinned ? "on" : "off")")
        if !isPinned {
            evaluateRetract(at: NSEvent.mouseLocation)
        }
    }

    // MARK: - Loupe auto-pin

    /// The Screen Loupe needs the drawer visible while the cursor roams the
    /// screen, so it pins the drawer automatically while it runs. A pin the
    /// user set manually is left untouched.
    func pinForLoupe() {
        guard !isPinned else { return }
        isPinned = true
        isLoupePinned = true
        cancelRetractTimer()
        log("auto-pinned for loupe")
    }

    /// Releases the loupe's automatic pin. A manual pin is never removed.
    func unpinForLoupe() {
        guard isLoupePinned else { return }
        isLoupePinned = false
        isPinned = false
        log("auto-unpinned after loupe")
        evaluateRetract(at: NSEvent.mouseLocation)
    }

    /// Called by text editors when they begin/end. Grants key status to the
    /// panel for exactly that window (PRD §7 allows it only here).
    func setTextEditingActive(_ active: Bool) {
        wantsKeyFocus = active
        if active {
            panel?.makeKey()
            log("text editing session started (panel key for input)")
        } else {
            // Return key status so the frontmost app's window regains
            // keyboard focus the moment the session ends (zero-focus-theft
            // invariant, claude.md §1). NSWindow has no public "resign key"
            // call, deactivating is the documented trigger for key
            // resignation, and for this never-active accessory app it is a
            // no-op unless one of our panels currently holds key status.
            // Skipped when our own Settings window is active so focus is
            // never yanked away from it.
            if let panel, panel.isKeyWindow, !NSApp.isActive {
                NSApp.deactivate()
                log("text editing session ended (key returned to the active app)")
            } else {
                log("text editing session ended")
            }
        }
    }

    /// Memory Trigger: slide out briefly (non-activating) when a profile's
    /// app becomes active, then retract unless the user pins or reaches it.
    func autoPeek(duration: TimeInterval? = nil) {
        guard !isExpanded, !isPinned, panel != nil else { return }
        let effectiveDuration = duration ?? settings.settings.autoPeekDuration
        log("auto-peek (memory trigger)")
        setExpanded(true, animated: true)

        autoPeekWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.endAutoPeek() }
        }
        autoPeekWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + effectiveDuration, execute: item)
    }

    private func endAutoPeek() {
        autoPeekWorkItem = nil
        guard isExpanded, !isPinned, let panel else { return }
        // Only stay open when the pointer is literally inside the drawer
        // (the user is interacting); the padded hover zone must not keep a
        // timed peek open.
        if panel.frame.contains(NSEvent.mouseLocation) {
            log("auto-peek ended (pointer inside, leaving open)")
            return
        }
        log("auto-peek ended → retracting")
        setExpanded(false, animated: true)
    }

    func setExpanded(_ expanded: Bool, animated: Bool) {
        guard let panel, let screen = screen else { return }
        guard expanded != isExpanded else { return }

        cancelTimers()
        autoPeekWorkItem?.cancel()
        autoPeekWorkItem = nil

        // Keep the panel at expandedFrame so SwiftUI can drive the full
        // Dynamic Island pill-to-drawer spring morph without AppKit frame clipping.
        let target = expandedFrame(on: screen)
        if panel.frame != target {
            panel.setFrame(target, display: true)
        }
        panel.ignoresMouseEvents = !expanded

        // The drag sensor only matters while collapsed: expanded, the panel
        // itself covers the edge and the cards own any drag session.
        if expanded {
            dragStrip?.orderOut(nil)
        } else {
            dragStrip?.orderFrontRegardless()
        }

        if animated && settings.settings.hapticsEnabled {
            NSHapticFeedbackManager.defaultPerformer.perform(
                expanded ? .alignment : .levelChange,
                performanceTime: .now
            )
        }

        isExpanded = expanded
        log(expanded ? "expanded → \(NSStringFromRect(target))" : "retracted → bezel pill")

        // Debug aid: `MP_CAPTURE_ON_EXPAND=/tmp/expanded.png` dumps the panel
        // right after it slides open, for visual verification.
#if DEBUG
        if expanded,
           let capturePath = ProcessInfo.processInfo.environment["MP_CAPTURE_ON_EXPAND"],
           !capturePath.isEmpty {
            Task {
                try? await Task.sleep(for: .seconds(0.35))
                DebugCapture.captureOwnWindows(to: capturePath)
            }
        }

        // Debug aid: `MP_CAPTURE_SERIES=/tmp/series` grabs a frame sequence
        // while the drawer opens (step and count come from
        // MP_CAPTURE_SERIES_STEP / MP_CAPTURE_SERIES_COUNT), so motion
        // presets can be compared frame by frame. Debug builds only.
        if expanded,
           let seriesBase = ProcessInfo.processInfo.environment["MP_CAPTURE_SERIES"],
           !seriesBase.isEmpty {
            let env = ProcessInfo.processInfo.environment
            let step = Double(env["MP_CAPTURE_SERIES_STEP"] ?? "") ?? 0.055
            let count = max(1, Int(env["MP_CAPTURE_SERIES_COUNT"] ?? "") ?? 12)
            Task {
                for frame in 0..<count {
                    DebugCapture.captureOwnWindows(
                        to: "\(seriesBase)-\(String(format: "%02d", frame))"
                    )
                    if frame < count - 1 {
                        try? await Task.sleep(for: .seconds(step))
                    }
                }
            }
        }
#endif
    }

    // MARK: - Screen / settings changes

    func screenDidChange(_ newScreen: NSScreen) {
        screen = newScreen
        guard let panel, let newScreen = screen else { return }
        cancelTimers()
        // A timed auto-peek scheduled for the OLD display must not fire and
        // retract the freshly re-anchored drawer.
        autoPeekWorkItem?.cancel()
        autoPeekWorkItem = nil
        // Re-anchor immediately (no animation): the old display may be gone.
        let target = expandedFrame(on: newScreen)
        panel.setFrame(target, display: true)
        dragStrip?.reposition(on: newScreen)
        log("screen changed → re-anchored to \(NSStringFromRect(target))")
    }

    /// Re-applies geometry that depends on settings (drawer size, peek
    /// visibility). Safe in both collapsed and expanded states.
    func settingsDidChange() {
        guard let panel, let screen else { return }
        liveSize = nil
        panel.setFrame(expandedFrame(on: screen), display: true)
    }

    // MARK: - Geometry

    /// Current drawer size: live-drag override, else the configured size
    /// clamped to the PRD bounds and the screen.
    var drawerSize: NSSize {
        if let liveSize { return liveSize }
        return clampedSize(width: settings.settings.drawerWidth, height: settings.settings.drawerHeight)
    }

    private func clampedSize(width: Double, height: Double) -> NSSize {
        let maxHeight = (screen?.visibleFrame.height ?? 700) - SizeBounds.screenMargin
        let clampedWidth = min(max(width, SizeBounds.minWidth), SizeBounds.maxWidth)
        let clampedHeight = max(SizeBounds.minHeight, min(height, maxHeight))
        return NSSize(width: clampedWidth, height: clampedHeight)
    }

    /// Live resize from the drag handles; frames update without animation so
    /// the drawer tracks the pointer 1:1. Handles are only mounted while the
    /// drawer is expanded, and a collapsed panel rests at `expandedFrame`
    /// anyway (the SwiftUI layer clips its content down to the bezel pill),
    /// so the drawer frame is the target in every reachable state.
    func resizeLive(to size: NSSize) {
        liveSize = clampedSize(width: size.width, height: size.height)
        guard let panel, let screen else { return }
        panel.setFrame(expandedFrame(on: screen), display: true)
    }

    /// Persists the size after the drag ends (single atomic write).
    func endResize() {
        guard let liveSize else { return }
        settings.update { settings in
            settings.drawerWidth = Double(liveSize.width)
            settings.drawerHeight = Double(liveSize.height)
        }
        self.liveSize = nil
        guard let panel, let screen else { return }
        panel.setFrame(expandedFrame(on: screen), display: true)
    }

    private func verticalOrigin(on screen: NSScreen) -> CGFloat {
        let visible = screen.visibleFrame
        let height = drawerSize.height
        switch settings.settings.verticalAlignment {
        case .top:
            return visible.maxY - height - 16
        case .center:
            return visible.midY - height / 2
        case .bottom:
            return visible.minY + 16
        }
    }

    private func expandedFrame(on screen: NSScreen) -> NSRect {
        let size = drawerSize
        let x: CGFloat = edge == .right
            ? screen.frame.maxX - size.width
            : screen.frame.minX
        return NSRect(x: x, y: verticalOrigin(on: screen), width: size.width, height: size.height)
    }

    // NOTE: there is deliberately no separate "peek frame", the collapsed
    // panel keeps the expanded frame and `PocketView` morphs/clips its
    // SwiftUI content down to the bezel pill, so both states share geometry.

    // MARK: - Mouse tracking

    func handleMouseMoved(to point: NSPoint) {
        if isExpanded {
            evaluateRetract(at: point)
        } else {
            evaluateHover(at: point)
        }
    }

    private func evaluateHover(at point: NSPoint) {
        // Do Not Disturb: the frontmost app asked for silence, so the pocket
        // never slides out on its own there. Menu and shortcut still work.
        if context.isFrontmostAppIgnored {
            cancelHoverTimer()
            return
        }
        if isInTriggerZone(point) {
            guard hoverWorkItem == nil else { return }
            let delay = settings.settings.hoverDelay
            let item = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated { self?.hoverDwellElapsed() }
            }
            hoverWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        } else {
            cancelHoverTimer()
        }
    }

    private func hoverDwellElapsed() {
        hoverWorkItem = nil
        guard !isExpanded, !context.isFrontmostAppIgnored else { return }
        // Re-verify: the pointer may have left the zone since the timer fired.
        if isInTriggerZone(NSEvent.mouseLocation) {
            setExpanded(true, animated: true)
        }
    }

    private func isInTriggerZone(_ point: NSPoint) -> Bool {
        guard let panel, let screen else { return false }
        // Match the centered collapsed bezel pill (+6pt forgiving pad).
        let midY = panel.frame.midY
        let pillHeight = CGFloat(settings.settings.peekPillHeight)
        let halfSpan = pillHeight / 2 + 6
        let triggerMargin = CGFloat(settings.settings.edgeTriggerMargin)
        let withinY = point.y >= midY - halfSpan && point.y <= midY + halfSpan
        switch edge {
        case .right:
            return withinY && point.x >= screen.frame.maxX - triggerMargin
        case .left:
            return withinY && point.x <= screen.frame.minX + triggerMargin
        }
    }

    private func evaluateRetract(at point: NSPoint) {
        guard isExpanded, !isPinned, let panel else {
            cancelRetractTimer()
            return
        }
        if retractZone(for: panel).contains(point) {
            cancelRetractTimer()
        } else {
            guard retractWorkItem == nil else { return }
            let delay = settings.settings.autoHideDelay
            let item = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated { self?.retractDwellElapsed() }
            }
            retractWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        }
    }

    private func retractDwellElapsed() {
        retractWorkItem = nil
        guard isExpanded, !isPinned, let panel else { return }
        if !retractZone(for: panel).contains(NSEvent.mouseLocation) {
            setExpanded(false, animated: true)
        }
    }

    private func retractZone(for panel: MagneticPanel) -> NSRect {
        let margin = CGFloat(settings.settings.retractMargin)
        return panel.frame.insetBy(dx: -margin, dy: -margin)
    }

    private func cancelTimers() {
        cancelHoverTimer()
        cancelRetractTimer()
    }

    private func cancelHoverTimer() {
        hoverWorkItem?.cancel()
        hoverWorkItem = nil
    }

    private func cancelRetractTimer() {
        retractWorkItem?.cancel()
        retractWorkItem = nil
    }

#if DEBUG
    // MARK: - Debug cycle

    /// `MP_DEBUG_CYCLE=1` runs a scripted expand → slot click → note-editing
    /// key probe → retract sequence on the right-edge pocket. Used to
    /// re-verify Phases 1-2 after every change. Keep the pointer away from
    /// the pocket; a live hover can make the synthetic clicks hit other
    /// controls.
    private func runDebugCycleIfRequested() {
        guard edge == .right, getenv("MP_DEBUG_CYCLE") != nil else { return }
        Task {
            let pasteboard = NSPasteboard.general
            let previousClipboard = pasteboard.string(forType: .string)

            try? await Task.sleep(for: .seconds(1.0))
            setExpanded(true, animated: true)
            isPinned = true
            log("debug cycle: held open (pinned)")

            // Debug aid: MP_DEBUG_CYCLE_HOLD extends the pinned window
            // (default 0.7s) so the capture-series hook can outlast it.
            let hold = ProcessInfo.processInfo.environment["MP_DEBUG_CYCLE_HOLD"].flatMap(Double.init) ?? 0.7
            try? await Task.sleep(for: .seconds(hold))
            if getenv("MP_DEBUG_CYCLE_IMAGES") != nil {
                DebugCapture.captureOwnWindows(to: NSTemporaryDirectory() + "mp_pre_click")
            }
            // Click the first card's content only when that is safe: a URL
            // card would launch a browser, a file card could copy a path,
            // etc. Only snippet/note cards are probed.
            let firstType = (context.activeProfile ?? store.globalProfile)?.slots.first?.type
            if firstType == .snippet || firstType == .quickNote {
                sendClick(at: NSPoint(x: 120, y: drawerSize.height - 121))
                try? await Task.sleep(for: .seconds(0.6))
            } else {
                log("debug cycle: first slot is \(firstType.map(String.init(describing:)) ?? "none"), skipping click probe")
            }

            isPinned = false
            log("debug cycle: released pin")
            setExpanded(false, animated: true)

            if let previousClipboard {
                pasteboard.clearContents()
                pasteboard.setString(previousClipboard, forType: .string)
                log("debug cycle: clipboard restored")
            }
        }
    }

    private func sendClick(at point: NSPoint) {
        guard
            let panel,
            let down = NSEvent.mouseEvent(
                with: .leftMouseDown,
                location: point,
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: panel.windowNumber,
                context: nil,
                eventNumber: 0,
                clickCount: 1,
                pressure: 1
            ),
            let up = NSEvent.mouseEvent(
                with: .leftMouseUp,
                location: point,
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime + 0.05,
                windowNumber: panel.windowNumber,
                context: nil,
                eventNumber: 1,
                clickCount: 1,
                pressure: 0
            )
        else { return }
        panel.sendEvent(down)
        panel.sendEvent(up)
        log("debug cycle: synthetic click at \(NSStringFromPoint(point))")
        if let responder = panel.firstResponder {
            log("debug cycle: first responder = \(type(of: responder))")
        }
    }

#endif

    // MARK: - Debug

    private func log(_ message: String) {
        if getenv("MP_DEBUG") != nil {
            fputs("MP_DEBUG pocket[\(edge.rawValue)] \(message)\n", stderr)
        }
    }
}
