import AppKit
import SwiftUI

/// Live Screen Loupe & Ruler card (roadmap Phase 4, PRD §5.4).
/// Free: coordinates + hex color readout. Pro: live zoom canvas and
/// point-to-point measuring (dx / dy / diagonal).
struct ScreenLoupeView: View {
    let slot: PocketSlot
    let instance: PocketInstance

    @State private var engine = ScreenLoupeEngine()
    @State private var copiedFlash = false

    private let openScreenRecordingSettings = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
    )!

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(slot.title.isEmpty ? "Loupe & Ruler" : slot.title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }

            if let message = engine.statusMessage, !engine.isRunning {
                permissionState(message)
            } else if engine.isRunning {
                runningState
            } else {
                idleState
            }
        }
        .onAppear {
            if let savedZoom = PocketController.shared.settings?.settings.defaultLoupeZoom {
                engine.setZoom(CGFloat(savedZoom))
            }
        }
        .onChange(of: instance.isExpanded) { _, expanded in
            if !expanded {
                engine.stop()
            }
        }
        // Whenever the loupe stops for any reason (Stop button, capture
        // failure, drawer collapse), release the pin it added.
        .onChange(of: engine.isRunning) { _, running in
            if !running {
                instance.unpinForLoupe()
            }
        }
        .onDisappear {
            engine.stop()
            instance.unpinForLoupe()
        }
    }

    // MARK: - States

    private var idleState: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Button {
                    engine.start()
                    // Keep the drawer visible while the cursor roams.
                    if engine.isRunning {
                        instance.pinForLoupe()
                    }
                } label: {
                    Label("Start Loupe", systemImage: "play.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.borderedProminent)
                .fixedSize(horizontal: true, vertical: false)

                Text("Tracks the cursor live; requires Screen Recording permission")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        }
    }

    private func permissionState(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(message, systemImage: "lock.fill")
                .font(.system(size: 10))
                .foregroundStyle(Color.primary.opacity(0.75))
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Button("Open Screen Recording Settings") {
                    NSWorkspace.shared.open(openScreenRecordingSettings)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Button("Retry") {
                    engine.start()
                    if engine.isRunning {
                        instance.pinForLoupe()
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Spacer(minLength: 0)
            }
        }
    }

    private var runningState: some View {
        VStack(alignment: .leading, spacing: 8) {
            loupeCanvas

            // Readout
            HStack(spacing: 8) {
                Text("X: \(engine.displayX) · Y: \(engine.displayY)")
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                Text(engine.hexColor)
                    .font(.system(size: 10, weight: .medium))
                    .monospaced()
                swatch
                Spacer(minLength: 0)
            }

            HStack(spacing: 6) {
                Button(copiedFlash ? "Copied" : "Copy") {
                    copyReadout()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .fixedSize(horizontal: true, vertical: false)

                Button(engine.pointA == nil || engine.pointB != nil ? "Pin A" : "Pin B") {
                        engine.pin()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .fixedSize(horizontal: true, vertical: false)
                    .help("Pin the current cursor position; pin again to measure")

                    if engine.pointA != nil {
                        Button("Reset") { engine.reset() }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .fixedSize(horizontal: true, vertical: false)
                    }

                Spacer(minLength: 0)

                Button("Stop") { engine.stop() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .fixedSize(horizontal: true, vertical: false)
            }

                HStack(spacing: 6) {
                    Slider(
                        value: Binding(
                            get: { Double(engine.zoom) },
                            set: { engine.setZoom(CGFloat($0)) }
                        ),
                        in: 2...8,
                        step: 1
                    ) {
                        Text("Zoom")
                    }
                    .frame(width: 90)

                    Text("\(Int(engine.zoom))×")
                        .font(.system(size: 9, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)

                    Spacer(minLength: 4)

                    if let dx = engine.dxPoints, let dy = engine.dyPoints, let distance = engine.distancePoints {
                        Text("dx \(Int(dx)) · dy \(Int(dy)) · \(String(format: "%.1f", distance)) pt")
                            .font(.system(size: 9, weight: .medium))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    } else if engine.pointA != nil {
                        Text("A pinned — Pin B to measure")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
        }
    }

    // MARK: - Canvas

    @ViewBuilder
    private var loupeCanvas: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.black.opacity(0.25))

            if let image = engine.loupeImage {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.none)
                    .frame(
                        width: 48 * engine.zoom,
                        height: 48 * engine.zoom
                    )
                    .clipped()
            } else {
                Text("Waiting for the cursor…")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }

            // Crisp crosshair.
            Rectangle()
                .fill(.white.opacity(0.6))
                .frame(width: 1)
            Rectangle()
                .fill(.white.opacity(0.6))
                .frame(height: 1)
        }
        .frame(height: 140)
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Screen loupe")
        .accessibilityValue("X \(engine.displayX), Y \(engine.displayY), color \(engine.hexColor)")
    }

    @ViewBuilder
    private var swatch: some View {
        if let color = Color(hex: engine.hexColor) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(color)
                .frame(width: 14, height: 14)
                .overlay(
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .strokeBorder(.white.opacity(0.4), lineWidth: 1)
                )
        }
    }

    // MARK: - Actions

    private func copyReadout() {
        let payload = "#\(engine.hexColor.replacingOccurrences(of: "#", with: "")) · X \(engine.displayX), Y \(engine.displayY)"
        Pasteboard.copy(payload, label: "loupe readout")
        copiedFlash = true
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            copiedFlash = false
        }
    }
}
