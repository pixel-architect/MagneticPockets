import AppKit
import Observation
import os

/// Live Screen Loupe & Ruler engine (roadmap Phase 4, PRD §5.4).
///
/// Samples a small region around the cursor on every mouse-move (event
/// driven — no polling timer), renders a magnified loupe image, reads the
/// pixel under the crosshair, and measures dx/dy/diagonal between two pinned
/// points. Requires Screen Recording permission; denied permission is
/// reported with guidance instead of failing silently.
@MainActor
@Observable
final class ScreenLoupeEngine {
    private(set) var isRunning = false
    private(set) var statusMessage: String?
    private(set) var cursorPoint = NSPoint.zero
    private(set) var loupeImage: NSImage?
    private(set) var hexColor = "#------"
    private(set) var zoom: CGFloat = 4
    private(set) var pointA: NSPoint?
    private(set) var pointB: NSPoint?

    private static let logger = Logger(subsystem: "com.magneticpockets.app", category: "ScreenLoupe")
    private static let captureSizePoints: CGFloat = 48

    private var globalMonitor: Any?
    private var localMonitor: Any?

    /// Weak, Sendable handoff for the event-monitor callbacks to reach the
    /// engine that installed them (its own mouse updates, not a shared
    /// process-global "active" engine — two loupe cards used to fight over
    /// one static, freezing the first card's canvas).
    private final class EngineBox: @unchecked Sendable {
        weak var engine: ScreenLoupeEngine?
    }

    init() {}

    // MARK: - Measurements

    var dxPoints: CGFloat? {
        guard let a = pointA, let b = pointB else { return nil }
        return abs(b.x - a.x)
    }

    var dyPoints: CGFloat? {
        guard let a = pointA, let b = pointB else { return nil }
        return abs(b.y - a.y)
    }

    var distancePoints: CGFloat? {
        guard let a = pointA, let b = pointB else { return nil }
        return hypot(b.x - a.x, b.y - a.y)
    }

    /// Top-left-origin coordinates relative to the display the cursor is on
    /// (what screenshot tools report and designers expect). Screen frames
    /// never overlap, so containment picks the right one; off-screen moments
    /// fall back to the primary display.
    var displayX: Int {
        Int((cursorPoint.x - (currentScreen?.frame.minX ?? 0)).rounded())
    }

    var displayY: Int {
        Int(((currentScreen?.frame.maxY ?? 0) - cursorPoint.y).rounded())
    }

    private var currentScreen: NSScreen? {
        NSScreen.screens.first { NSPointInRect(cursorPoint, $0.frame) }
            ?? primaryScreen
    }

    private var primaryScreen: NSScreen? {
        NSScreen.screens.first { $0.frame.origin == .zero } ?? NSScreen.screens.first
    }

    // MARK: - Lifecycle

    func start() {
        guard !isRunning else { return }
        statusMessage = nil

        if !CGPreflightScreenCaptureAccess() {
            // May show the one-time system prompt.
            _ = CGRequestScreenCaptureAccess()
        }
        guard CGPreflightScreenCaptureAccess() else {
            statusMessage = "Screen Recording permission is required. Enable it in System Settings → Privacy & Security → Screen Recording, then try again (a restart may be needed)."
            return
        }

        isRunning = true
        installMonitors()
        update(at: NSEvent.mouseLocation)
    }

    func stop() {
        isRunning = false
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
        }
        globalMonitor = nil
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
        }
        localMonitor = nil
    }

    func reset() {
        pointA = nil
        pointB = nil
    }

    /// Pin the current cursor position; a second pin forms the measurement.
    func pin() {
        guard isRunning else { return }
        if pointA == nil || pointB != nil {
            pointA = cursorPoint
            pointB = nil
        } else {
            pointB = cursorPoint
        }
    }

    func setZoom(_ value: CGFloat) {
        zoom = min(max(value, 2), 8)
    }

    // MARK: - Sampling

    private func installMonitors() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        let box = EngineBox()
        box.engine = self
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { _ in
            MainActor.assumeIsolated {
                box.engine?.update(at: NSEvent.mouseLocation)
            }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { event in
            MainActor.assumeIsolated {
                box.engine?.update(at: NSEvent.mouseLocation)
            }
            return event
        }
    }

    func update(at point: NSPoint) {
        guard isRunning else { return }
        cursorPoint = point
        captureLoupe(at: point)
    }

    private func captureLoupe(at point: NSPoint) {
        guard let screen = primaryScreen else { return }
        // CGWindowListCreateImage uses a top-left-origin global space.
        let cgCenter = CGPoint(x: point.x, y: screen.frame.maxY - point.y)
        let half = Self.captureSizePoints / 2
        let rect = CGRect(
            x: cgCenter.x - half,
            y: cgCenter.y - half,
            width: Self.captureSizePoints,
            height: Self.captureSizePoints
        )

        guard let cgImage = LegacyScreenCapture.image(rect) else {
            statusMessage = "Screen capture failed. Check Screen Recording permission and try again."
            stop()
            return
        }

        loupeImage = NSImage(
            cgImage: cgImage,
            size: NSSize(width: Self.captureSizePoints, height: Self.captureSizePoints)
        )
        if let hex = Self.centerPixelHex(of: cgImage) {
            hexColor = hex
        }
    }

    private static func centerPixelHex(of image: CGImage) -> String? {
        guard
            let context = CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return nil }
        context.interpolationQuality = .none
        context.draw(
            image,
            in: CGRect(
                x: -CGFloat(image.width) / 2,
                y: -CGFloat(image.height) / 2,
                width: CGFloat(image.width),
                height: CGFloat(image.height)
            )
        )
        guard let data = context.data else { return nil }
        let pixels = data.bindMemory(to: UInt8.self, capacity: 4)
        return String(format: "#%02X%02X%02X", pixels[0], pixels[1], pixels[2])
    }
}
