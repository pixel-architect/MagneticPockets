import AVFoundation
import Foundation
import Observation
import Speech
import os

/// Whisper Drop engine: record voice notes and turn them into clean,
/// punctuated text.
///
/// Continuous sessions: Apple's recognizer ends a recognition task after a
/// pause, error, or segment limit. This engine keeps the microphone running
/// and transparently chains fresh recognition segments, committing each
/// segment's text before starting the next — so the transcript keeps
/// growing from where it left off until the user presses Stop. It never
/// resets mid-session.
@MainActor
@Observable
final class WhisperDropEngine {
    enum Status: Equatable {
        case idle
        case requestingPermission
        case permissionDenied(String)
        case recording
        case finished
        case failed(String)
    }

    enum Preset: String, CaseIterable, Identifiable {
        case paragraph
        case bullets
        case reply

        var id: String { rawValue }

        var label: String {
            switch self {
            case .paragraph: "Clean Paragraph"
            case .bullets: "Bullet Points"
            case .reply: "Quick Reply"
            }
        }
    }

    private static let logger = Logger(subsystem: "com.magneticpockets.app", category: "WhisperDrop")

    private(set) var status: Status = .idle
    /// Editable live transcript. Grows continuously while recording.
    var transcript = ""
    private(set) var recordingStartedAt: Date?
    /// True when the current/last session started fresh (`start()`), false
    /// when it continued an existing transcript (`continueRecording()`).
    /// Views use it to apply the default style preset exactly once, on a
    /// fresh session's first Stop.
    private(set) var lastSessionWasFresh = true

    private var audioEngine: AVAudioEngine?
    private var recognizer: SFSpeechRecognizer?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var requestBox: RequestBox?
    private var restartWorkItem: DispatchWorkItem?
    private var isStopping = false
    /// Session-generation token. The permission Task captures it; if the
    /// session is cancelled while awaiting permission (card destroyed,
    /// drawer retracted), the token no longer matches and the detached Task
    /// returns instead of starting the microphone with no UI attached.
    private var sessionToken = 0

    /// Full text from completed recognition segments.
    private var committedText = ""
    /// Live partial text of the current recognition segment.
    private var segmentPartial = ""
    private var consecutiveRestarts = 0

    /// Thread-safe holder so the audio tap (background thread) can append
    /// buffers to whichever recognition request is currently active.
    private final class RequestBox: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: SFSpeechAudioBufferRecognitionRequest?

        func set(_ request: SFSpeechAudioBufferRecognitionRequest?) {
            lock.lock()
            stored = request
            lock.unlock()
        }

        var request: SFSpeechAudioBufferRecognitionRequest? {
            lock.lock()
            defer { lock.unlock() }
            return stored
        }
    }

    /// Weak, Sendable handoff for the recognizer's callback (delivered off
    /// the main actor) to reach the engine that owns the task. The property
    /// is only ever read inside `Task { @MainActor in … }`. A process-global
    /// "active engine" static used to route callbacks instead — which fed
    /// one pocket's dictation into another engine when two cards were live.
    private final class EngineBox: @unchecked Sendable {
        weak var engine: WhisperDropEngine?
    }

    init() {}

    // MARK: - Limits

    var isRecording: Bool {
        status == .recording
    }

    // MARK: - Session control

    /// Starts a brand-new voice note (clears the transcript).
    func start() {
        startSession(fresh: true)
    }

    /// Resumes dictation after a Stop, ADDING the next speech to the existing
    /// transcript instead of replacing it.
    func continueRecording() {
        if transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            startSession(fresh: true)
        } else {
            startSession(fresh: false)
        }
    }

    private func startSession(fresh: Bool) {
        // `.requestingPermission` is guarded too: the async gap below means a
        // second trigger would otherwise race two permission Tasks into two
        // `beginRecording()` calls — and the second `installTap` on the
        // shared input node would crash (see beginRecording).
        guard status != .recording, status != .requestingPermission else { return }
        lastSessionWasFresh = fresh
        if fresh {
            transcript = ""
            committedText = ""
            segmentPartial = ""
        } else {
            // Seed from whatever is currently shown (the user may have edited
            // it) so the next speech appends cleanly.
            committedText = Self.cleanTranscript(transcript)
            segmentPartial = ""
            transcript = committedText
        }
        consecutiveRestarts = 0
        isStopping = false
        status = .requestingPermission
        sessionToken &+= 1
        let token = sessionToken

        Task {
            let speechStatus = await Self.requestSpeechAuthorization()
            guard token == sessionToken else { return }
            guard speechStatus == .authorized else {
                status = .permissionDenied(
                    "Speech recognition permission is required. Enable it in System Settings → Privacy & Security → Speech Recognition."
                )
                return
            }

            let micGranted = await Self.requestMicrophoneAccess()
            guard token == sessionToken else { return }
            guard micGranted else {
                status = .permissionDenied(
                    "Microphone permission is required. Enable it in System Settings → Privacy & Security → Microphone."
                )
                return
            }

            beginRecording()
        }
    }

    /// Cancels a session that is still awaiting permission (view teardown,
    /// drawer retract, reset). The in-flight permission Task becomes a no-op,
    /// so a detached card can never leave a pending Task to start the mic.
    func cancelPendingSession() {
        guard status == .requestingPermission else { return }
        sessionToken &+= 1
        status = transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? .idle
            : .finished
    }

    /// Dismisses an error without losing an existing transcript.
    func dismissFailure() {
        guard case .failed = status else { return }
        status = transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? .idle
            : .finished
    }

    private func beginRecording() {
        guard let recognizer = SFSpeechRecognizer(locale: Locale.current) ?? SFSpeechRecognizer(),
              recognizer.isAvailable else {
            status = .failed("Speech recognizer is unavailable right now.")
            return
        }
        self.recognizer = recognizer

        let engine = AVAudioEngine()
        let box = RequestBox()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        // Machines with no input device report a zero-channel / zero-rate
        // format; installing a tap with it raises an ObjC exception.
        guard format.sampleRate > 0, format.channelCount > 0 else {
            status = .failed("No audio input device is available.")
            return
        }
        do {
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                box.request?.append(buffer)
            }
            engine.prepare()
            try engine.start()
        } catch {
            // The input node is a process-wide singleton shared by every
            // AVAudioEngine: a tap left installed here would make the NEXT
            // Record attempt crash with "tap already installed".
            input.removeTap(onBus: 0)
            Self.logger.error("Audio engine start failed: \(error.localizedDescription, privacy: .public)")
            status = .failed("Couldn't start recording: \(error.localizedDescription)")
            return
        }

        audioEngine = engine
        requestBox = box
        recordingStartedAt = Date()
        status = .recording

        startSegment()

    }

    func stop() {
        guard status == .recording else {
            // A session still awaiting permissions is cancelled, not ignored —
            // otherwise a detached card would leave a pending Task that
            // starts the microphone with no visible Stop button.
            cancelPendingSession()
            return
        }
        isStopping = true
        restartWorkItem?.cancel()
        restartWorkItem = nil

        // Commit whatever the current segment heard before tearing down.
        commitSegment()

        requestBox?.request?.endAudio()
        requestBox?.set(nil)
        recognitionTask?.finish()
        recognitionTask = nil
        recognizer = nil

        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil

        recordingStartedAt = nil
        transcript = Self.cleanTranscript(transcript)
        status = .finished
        isStopping = false
    }

    /// Fully clears the card.
    func reset() {
        // `.requestingPermission` is included so Discard can never leave a
        // pending permission Task alive either.
        if status == .recording || status == .requestingPermission {
            stop()
        }
        status = .idle
        transcript = ""
        committedText = ""
        segmentPartial = ""
    }

    // MARK: - Continuous recognition segments

    private func startSegment() {
        guard status == .recording, !isStopping, let recognizer else { return }
        restartWorkItem?.cancel()
        restartWorkItem = nil

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        requestBox?.set(request)

        let box = EngineBox()
        box.engine = self
        recognitionTask = recognizer.recognitionTask(with: request) { result, error in
            let partial = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let failed = error != nil
            let message = error?.localizedDescription
            Task { @MainActor in
                box.engine?.handleSegmentUpdate(
                    partial: partial,
                    isFinal: isFinal,
                    failed: failed,
                    message: message
                )
            }
        }
    }

    /// Called for every recognition update. Text is COMMITTED when a segment
    /// ends (final result or error) and a new segment is chained — the
    /// transcript therefore accumulates continuously across pauses.
    private func handleSegmentUpdate(
        partial: String?,
        isFinal: Bool,
        failed: Bool,
        message: String?
    ) {
        guard status == .recording, !isStopping else { return }

        if let partial, !partial.isEmpty {
            segmentPartial = partial
            consecutiveRestarts = 0
        }
        updateTranscript()

        if failed {
            Self.logger.debug(
                "Recognition segment ended (\(message ?? "error")), chaining next segment"
            )
            commitSegment()
            if consecutiveRestarts >= 6 {
                // Persistent failure (mic unplugged, permission revoked, …):
                // stop churning and surface an error, keeping the transcript.
                failSession("Recording stopped after repeated recognition errors. Your transcript was kept.")
            } else {
                scheduleSegmentRestart(delay: nextRestartDelay())
            }
        } else if isFinal {
            // Reached the recognizer's segment limit — keep the session alive.
            commitSegment()
            scheduleSegmentRestart(delay: 0.15)
        }
    }

    private func nextRestartDelay() -> TimeInterval {
        consecutiveRestarts += 1
        // Gentle backoff for repeated errors (e.g. silence), capped so a
        // long pause doesn't add noticeable latency when speech resumes.
        return min(0.25 * Double(consecutiveRestarts), 1.5)
    }

    private func failSession(_ message: String) {
        restartWorkItem?.cancel()
        restartWorkItem = nil
        requestBox?.request?.endAudio()
        requestBox?.set(nil)
        recognitionTask?.finish()
        recognitionTask = nil
        recognizer = nil
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil
        recordingStartedAt = nil
        transcript = Self.cleanTranscript(transcript)
        status = .failed(message)
        isStopping = false
    }

    private func scheduleSegmentRestart(delay: TimeInterval) {
        guard status == .recording, !isStopping else { return }
        restartWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.startSegment() }
        }
        restartWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func commitSegment() {
        committedText = Self.join(committedText, segmentPartial)
        segmentPartial = ""
        updateTranscript()
    }

    private func updateTranscript() {
        transcript = Self.join(committedText, segmentPartial)
    }

    private static func join(_ left: String, _ right: String) -> String {
        let head = left.trimmingCharacters(in: .whitespacesAndNewlines)
        let tail = right.trimmingCharacters(in: .whitespacesAndNewlines)
        if head.isEmpty { return tail }
        if tail.isEmpty { return head }
        return head + " " + tail
    }

    // MARK: - Text shaping

    static func cleanTranscript(_ text: String) -> String {
        text
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .replacingOccurrences(of: "[ ]{2,}", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Applies a style preset in place.
    func applyPreset(_ preset: Preset) {
        let cleaned = Self.cleanTranscript(transcript)
        switch preset {
        case .paragraph, .reply:
            transcript = cleaned
        case .bullets:
            let sentences = cleaned
                .split(whereSeparator: { ".!?".contains($0) })
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            transcript = sentences.map { "• \($0)" }.joined(separator: "\n")
        }
    }

    // MARK: - Permissions

    private static func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }

    private static func requestMicrophoneAccess() async -> Bool {
        await withCheckedContinuation { continuation in
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                continuation.resume(returning: granted)
            }
        }
    }
}
