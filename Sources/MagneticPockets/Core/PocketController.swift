import AppKit
import Observation

/// Coordinates the pocket instances (one per configured edge), owns the
/// global/local mouse monitors and screen/wake observers, and hosts the
/// shared stores so the Settings UI can reach them.
@MainActor
@Observable
final class PocketController {
    static let shared = PocketController()

    private(set) var store: ProfileStore!
    private(set) var context: AppContextManager!
    private(set) var settings: SettingsStore!
    /// Temporary File Burner shelf manager (TTL copies + expiry sweep).
    private(set) var burner: FileBurnerManager!

    private(set) var instances: [PocketInstance] = []

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var didStart = false

    private init() {}

    var rightInstance: PocketInstance? {
        instances.first { $0.edge == .right }
    }

    // MARK: - Lifecycle

    func start(store: ProfileStore, context: AppContextManager, settings: SettingsStore) {
        guard !didStart else { return }
        didStart = true
        self.store = store
        self.context = context
        self.settings = settings
        self.burner = FileBurnerManager(store: store, settings: settings)
        burner.start()

        // Memory Trigger → auto-peek the pocket(s) briefly.
        context.onAutoPeekTrigger = { [weak self] _ in
            guard let self else { return }
            for instance in self.instances {
                instance.autoPeek()
            }
        }

        installMouseMonitors()
        installObservers()
        applyEdges()
        applyGlobalHotkey()
    }

    /// Removes monitors/observers and tears the panels down.
    func stop() {
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
        }
        globalMonitor = nil
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
        }
        localMonitor = nil
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        screenObserver = nil
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
        wakeObserver = nil
        context.onAutoPeekTrigger = nil
        GlobalHotkeyCenter.shared.stop()
        burner?.stop()
        burner = nil
        for instance in instances {
            instance.stop()
        }
        instances = []
    }

    // MARK: - Commands

    /// Menu action: collapse if any pocket is open, otherwise open them.
    func toggleExpanded() {
        let anyExpanded = instances.contains { $0.isExpanded }
        for instance in instances {
            instance.setExpanded(!anyExpanded, animated: true)
        }
    }

    /// Creates/destroys instances to match the configured edges (the app is
    /// free, every edge choice, including `both`, is available to all).
    func applyEdges() {
        let desired: [PocketEdge]
        switch settings.settings.edge {
        case .right: desired = [.right]
        case .left: desired = [.left]
        case .both: desired = [.left, .right]
        }

        for instance in instances where !desired.contains(instance.edge) {
            instance.stop()
        }
        instances.removeAll { !desired.contains($0.edge) }

        for edge in desired where !instances.contains(where: { $0.edge == edge }) {
            guard let screen = screen(for: edge) else { continue }
            let instance = PocketInstance(
                edge: edge,
                screen: screen,
                store: store,
                context: context,
                settings: settings
            )
            instance.start()
            instances.append(instance)
        }

        // Settings may have changed geometry (peek visibility, etc.).
        for instance in instances {
            instance.settingsDidChange()
        }
    }

    /// Re-applies geometry after settings that affect the drawer change
    /// (size sliders call this while dragging; single persistence on end).
    func refreshGeometry() {
        for instance in instances {
            instance.settingsDidChange()
        }
    }

    /// Registers (or removes) the pocket's global keyboard shortcut so it
    /// matches the settings. Called at start and whenever the shortcut or
    /// its toggle changes in Settings.
    func applyGlobalHotkey() {
        guard didStart else { return }
        GlobalHotkeyCenter.shared.onTrigger = { [weak self] in
            self?.toggleExpanded()
        }
        GlobalHotkeyCenter.shared.update(
            enabled: settings.settings.globalHotkeyEnabled,
            keyCode: settings.settings.globalHotkeyKeyCode,
            carbonModifiers: settings.settings.globalHotkeyModifiers
        )
    }

    private func screen(for edge: PocketEdge) -> NSScreen? {
        switch edge {
        case .right:
            NSScreen.screens.max(by: { $0.frame.maxX < $1.frame.maxX }) ?? NSScreen.main
        case .left:
            NSScreen.screens.min(by: { $0.frame.minX < $1.frame.minX }) ?? NSScreen.main
        }
    }

    // MARK: - Mouse tracking

    private func installMouseMonitors() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]

        // The SDK callbacks are non-isolated; referencing the singleton
        // statically avoids capturing a non-Sendable controller under Swift 6.
        // AppKit delivers event-monitor callbacks on the main thread, so
        // `assumeIsolated` is sound.
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { _ in
            MainActor.assumeIsolated {
                PocketController.shared.routeMouse(NSEvent.mouseLocation)
            }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { event in
            MainActor.assumeIsolated {
                PocketController.shared.routeMouse(NSEvent.mouseLocation)
            }
            return event
        }
    }

    private func routeMouse(_ point: NSPoint) {
        for instance in instances {
            instance.handleMouseMoved(to: point)
        }
    }

    // MARK: - Screen & wake observers

    private func installObservers() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                PocketController.shared.reanchorAll()
            }
        }

        // Sleep/wake: re-verify frames so the peek tab never strands.
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                PocketController.shared.reanchorAll()
            }
        }
    }

    private func reanchorAll() {
        for instance in instances {
            guard let screen = screen(for: instance.edge) else { continue }
            instance.screenDidChange(screen)
        }
    }
}
