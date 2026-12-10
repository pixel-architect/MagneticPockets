import AppKit
import SwiftUI

/// Whisper Drop card (roadmap Phase 4, PRD §5.5): record a voice note,
/// watch the live transcript, edit it, then Copy / Drag Text / Save to Slot.
/// The app is free — unlimited clips and all style presets.
struct WhisperDropView: View {
    let slot: PocketSlot
    let profileID: UUID
    let store: ProfileStore
    let instance: PocketInstance

    @State private var engine = WhisperDropEngine()
    @State private var copiedFlash = false
    @State private var actionHint: String?
    @State private var dragFileURL: URL?
    @FocusState private var transcriptFocused: Bool

    private let openMicrophoneSettings = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
    )!
    private let openSpeechSettings = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition"
    )!

    var body: some View {
        @Bindable var engine = engine

        VStack(alignment: .leading, spacing: 8) {
            header

            switch engine.status {
            case .idle:
                idleControls
            case .requestingPermission:
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Requesting microphone permission…")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            case .permissionDenied(let message):
                permissionDenied(message)
            case .recording:
                TextEditor(text: $engine.transcript)
                    .font(.system(size: 11))
                    .scrollContentBackground(.hidden)
                    .padding(4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(.primary.opacity(0.05))
                    )
                    .frame(height: 112)
                    .focused($transcriptFocused)
                    .accessibilityLabel("Voice transcript")
                    .overlay(alignment: .topLeading) {
                        if engine.transcript.isEmpty {
                            Text("Listening…")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                                .padding(8)
                        }
                    }
                    .onChange(of: transcriptFocused) { _, focused in
                        instance.setTextEditingActive(focused)
                    }
                recordingBar
            case .finished:
                TextEditor(text: $engine.transcript)
                    .font(.system(size: 11))
                    .scrollContentBackground(.hidden)
                    .padding(4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(.primary.opacity(0.05))
                    )
                    .frame(height: 112)
                    .focused($transcriptFocused)
                    .accessibilityLabel("Voice transcript")
                    .onChange(of: transcriptFocused) { _, focused in
                        instance.setTextEditingActive(focused)
                    }
                presetsRow
                finishedBar
            case .failed(let message):
                VStack(alignment: .leading, spacing: 6) {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.primary.opacity(0.75))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        if !engine.transcript.isEmpty {
                            // Never lose dictated text to an error.
                            Button("Keep Transcript") { engine.dismissFailure() }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        Button("Discard") { engine.reset() }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 0)
                    }
                }
            }

            if let actionHint {
                Text(actionHint)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onChange(of: engine.status) { oldStatus, newStatus in
            // Style the transcript once, when a FRESH recording session
            // really ends. "Keep Transcript" (failed → finished) must not
            // re-shape already-formatted text, and a continued session
            // (Record Again) must not re-bullet the merged transcript.
            if newStatus == .finished {
                if oldStatus == .recording,
                   engine.lastSessionWasFresh,
                   let saved = PocketController.shared.settings?.settings.defaultWhisperPreset,
                   let preset = WhisperDropEngine.Preset(rawValue: saved) {
                    engine.applyPreset(preset)
                }
                refreshDragFile()
            }
        }
        .onChange(of: engine.transcript) { _, _ in
            // While recording, partial results rewrite the transcript several
            // times a second — the drag file is only needed once the user can
            // actually drag (finished), so write it then, not on every partial.
            if engine.status == .finished {
                refreshDragFile()
            }
        }
        .onChange(of: instance.isExpanded) { _, expanded in
            if !expanded {
                // Stops recording AND cancels a pending permission request so
                // no mic session outlives the visible card.
                engine.stop()
                // Invariant: a retracted drawer never holds key focus. If the
                // transcript editor had it, release it — a hidden editor
                // would otherwise keep swallowing keystrokes until the user
                // clicks some other app's window.
                transcriptFocused = false
                instance.setTextEditingActive(false)
            }
        }
        .onDisappear {
            engine.stop()
            // Never leave key focus claimed when the card goes away (profile
            // or mode switch recreates the scroll content). Guarded by our
            // own FocusState so a sibling card's editing session is never
            // interrupted.
            if transcriptFocused {
                transcriptFocused = false
                instance.setTextEditingActive(false)
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Text(slot.title.isEmpty ? "Whisper Drop" : slot.title)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "waveform")
                .font(.system(size: 11))
                .foregroundStyle(.tint)
        }
    }

    // MARK: - States

    private var idleControls: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Button {
                    actionHint = nil
                    engine.start()
                } label: {
                    Label("Record", systemImage: "mic.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.borderedProminent)
                .fixedSize(horizontal: true, vertical: false)

                Text("Unlimited voice notes")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        }
    }

    private var recordingBar: some View {
        HStack(spacing: 8) {
            Button {
                engine.stop()
            } label: {
                Label("Stop", systemImage: "stop.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)

            Text("Recording — tap Stop when done")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private var presetsRow: some View {
        HStack(spacing: 4) {
            ForEach(WhisperDropEngine.Preset.allCases) { preset in
                Button {
                    engine.applyPreset(preset)
                } label: {
                    HStack(spacing: 3) {
                        Text(preset.label)
                            .font(.system(size: 9, weight: .medium))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .background(Capsule().fill(.primary.opacity(0.06)))
            }
            Spacer(minLength: 0)
        }
    }

    private var finishedBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Button(copiedFlash ? "Copied" : "Copy") {
                    Pasteboard.copy(engine.transcript, label: "whisper transcript")
                    flashCopied()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .fixedSize(horizontal: true, vertical: false)

                if let dragFileURL {
                    Label("Drag Text", systemImage: "hand.draw")
                        .font(.system(size: 10, weight: .medium))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(.primary.opacity(0.08)))
                        .overlay {
                            FileDragHandle(fileURL: dragFileURL, fallbackText: engine.transcript)
                        }
                        .help("Drag the text into any app")
                }

                Spacer(minLength: 0)

                Button("Delete") {
                    engine.reset()
                    dragFileURL = nil
                    actionHint = nil
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .fixedSize(horizontal: true, vertical: false)
            }

            HStack(spacing: 6) {
                Button {
                    actionHint = nil
                    engine.continueRecording()
                } label: {
                    Label("Record Again", systemImage: "mic.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .fixedSize(horizontal: true, vertical: false)
                .help("Keep recording — the next speech is added to this transcript")

                Button("Save to Slot") {
                    saveToSlot()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .fixedSize(horizontal: true, vertical: false)

                Spacer(minLength: 0)
            }
        }
    }

    private func permissionDenied(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(message, systemImage: "lock.fill")
                .font(.system(size: 10))
                .foregroundStyle(.orange)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Button("Open Microphone Settings") {
                    NSWorkspace.shared.open(openMicrophoneSettings)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Button("Open Speech Settings") {
                    NSWorkspace.shared.open(openSpeechSettings)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Spacer(minLength: 0)
                Button("Retry") { engine.start() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
    }

    // MARK: - Actions

    private func flashCopied() {
        copiedFlash = true
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            copiedFlash = false
        }
    }

    private func saveToSlot() {
        guard !engine.transcript.isEmpty else { return }
        let snippet = PocketSlot(type: .snippet, title: "Voice note", content: engine.transcript)
        store.addSlot(snippet, toProfileWithID: profileID)
        actionHint = "Saved as a snippet slot."
    }

    /// Drag Text drags a temporary .txt so every receiver (and our own drop
    /// targets, which probe file URLs) gets a valid answer, while the
    /// pasteboard text payload carries the actual transcript.
    private func refreshDragFile() {
        guard !engine.transcript.isEmpty else {
            dragFileURL = nil
            return
        }
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = base.appendingPathComponent("MagneticPockets/DragText", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent("voice-note.txt")
            try engine.transcript.write(to: url, atomically: true, encoding: .utf8)
            dragFileURL = url
        } catch {
            dragFileURL = nil
        }
    }
}
