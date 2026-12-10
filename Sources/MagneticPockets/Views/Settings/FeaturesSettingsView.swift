import AVFoundation
import AppKit
import Speech
import SwiftUI

/// Features tab: turn all 10 modules on/off, configure per-module defaults,
/// tune and clean the File Burner, and inspect permission status.
struct FeaturesSettingsView: View {
    let controller: PocketController

    @State private var micStatus: AVAuthorizationStatus = .notDetermined
    @State private var speechStatus: SFSpeechRecognizerAuthorizationStatus = .notDetermined
    @State private var screenGranted = false
    @State private var confirmingBurnAll = false
    @State private var burnerCacheBytes: Int64 = 0

    private var settings: SettingsStore { controller.settings }

    private let microphoneURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
    )!
    private let speechURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition"
    )!
    private let screenURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
    )!

    var body: some View {
        Form {
            Section("Modules") {
                ForEach(SlotType.allCases, id: \.self) { type in
                    HStack(spacing: 10) {
                        Image(systemName: type.symbolName)
                            .font(.system(size: 12, weight: .semibold))
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(Color.primary.opacity(0.88))
                            .frame(width: 26, height: 26)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color.primary.opacity(0.08))
                            )

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(type.displayName)
                                    .font(.body)
                                if let perm = type.permissionBadge {
                                    Text(perm)
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Capsule().fill(.primary.opacity(0.07)))
                                }
                            }
                            Text(type.summary)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 8)

                        Toggle("", isOn: toolBinding(type))
                            .labelsHidden()
                    }
                    .padding(.vertical, 2)
                }
                Text("Disabled modules are hidden from the Add Slot grid. Memory Trigger is configured per profile in the Profiles tab.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Module Defaults") {
                Picker("Smart X-Ray image format", selection: xrayFormatBinding) {
                    Text("JPEG").tag("jpeg")
                    Text("PNG").tag("png")
                }

                Slider(
                    value: xrayQualityBinding,
                    in: 0.30...0.95,
                    step: 0.05,
                    onEditingChanged: { if !$0 { settings.save() } }
                ) {
                    Text("Smart X-Ray JPEG quality: \(Int((settings.settings.defaultXRayJPEGQuality * 100).rounded()))%")
                }

                Picker("Whisper Drop preset", selection: whisperPresetBinding) {
                    ForEach(WhisperDropEngine.Preset.allCases) { preset in
                        Text(preset.label).tag(preset.rawValue)
                    }
                }

                Picker("Cross-App Bridge format", selection: bridgeFormatBinding) {
                    ForEach(CrossAppBridgeView.BridgeFormat.allCases) { format in
                        Text(format.label).tag(format.rawValue)
                    }
                }

                Slider(
                    value: loupeZoomBinding,
                    in: 2...8,
                    step: 1,
                    onEditingChanged: { if !$0 { settings.save() } }
                ) {
                    Text("Screen Loupe default zoom: \(Int(settings.settings.defaultLoupeZoom))×")
                }
            }

            Section("File Burner") {
                Picker("Lifetime", selection: burnerTTLBinding) {
                    Text("15 minutes").tag(15.0)
                    Text("1 hour").tag(60.0)
                    Text("4 hours").tag(240.0)
                    Text("24 hours").tag(1440.0)
                }

                Toggle("Burn copies after dragging them out", isOn: burnAfterDragBinding)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Burner cache")
                        Text("\(controller.burner?.totalItemCount ?? 0) active copies · \(formattedCacheSize)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if confirmingBurnAll {
                        Button("Cancel") {
                            confirmingBurnAll = false
                        }
                        .controlSize(.small)
                        Button("Confirm Burn All") {
                            controller.burner?.burnAll()
                            confirmingBurnAll = false
                            refreshBurnerCache()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.secondary)
                        .controlSize(.small)
                    } else {
                        Button("Burn All Copies Now") {
                            confirmingBurnAll = true
                        }
                        .controlSize(.small)
                        .disabled((controller.burner?.totalItemCount ?? 0) == 0 && burnerCacheBytes == 0)
                    }
                }
            }

            Section("Permissions") {
                permissionRow(
                    "Microphone",
                    granted: micStatus == .authorized,
                    detail: microphoneDetail,
                    settingsURL: microphoneURL
                )
                permissionRow(
                    "Speech Recognition",
                    granted: speechStatus == .authorized,
                    detail: speechDetail,
                    settingsURL: speechURL
                )
                permissionRow(
                    "Screen Recording",
                    granted: screenGranted,
                    detail: screenGranted ? "Granted" : "Not granted",
                    settingsURL: screenURL
                )
                HStack {
                    Button("Refresh Status") {
                        refreshPermissions()
                    }
                    .controlSize(.small)
                    Text("Changes take effect after retrying the feature (screen recording may need an app restart).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            refreshPermissions()
            refreshBurnerCache()
        }
    }

    // MARK: - Bindings

    private func toolBinding(_ type: SlotType) -> Binding<Bool> {
        Binding(
            get: { !settings.settings.disabledTools.contains(type.rawValue) },
            set: { enabled in
                settings.update { current in
                    var disabled = Set(current.disabledTools)
                    if enabled {
                        disabled.remove(type.rawValue)
                    } else {
                        disabled.insert(type.rawValue)
                    }
                    current.disabledTools = disabled.sorted()
                }
            }
        )
    }

    private var xrayFormatBinding: Binding<String> {
        Binding(
            get: { settings.settings.defaultXRayImageFormat },
            set: { value in settings.update { $0.defaultXRayImageFormat = value } }
        )
    }

    private var xrayQualityBinding: Binding<Double> {
        Binding(
            get: { settings.settings.defaultXRayJPEGQuality },
            set: { value in settings.update(persist: false) { $0.defaultXRayJPEGQuality = value } }
        )
    }

    private var whisperPresetBinding: Binding<String> {
        Binding(
            get: { settings.settings.defaultWhisperPreset },
            set: { value in settings.update { $0.defaultWhisperPreset = value } }
        )
    }

    private var bridgeFormatBinding: Binding<String> {
        Binding(
            get: { settings.settings.defaultBridgeFormat },
            set: { value in settings.update { $0.defaultBridgeFormat = value } }
        )
    }

    private var loupeZoomBinding: Binding<Double> {
        Binding(
            get: { settings.settings.defaultLoupeZoom },
            set: { value in settings.update(persist: false) { $0.defaultLoupeZoom = value } }
        )
    }

    private var burnerTTLBinding: Binding<Double> {
        Binding(
            get: { settings.settings.burnerTTLMinutes },
            set: { value in settings.update { $0.burnerTTLMinutes = value } }
        )
    }

    private var burnAfterDragBinding: Binding<Bool> {
        Binding(
            get: { settings.settings.burnAfterDrag },
            set: { value in settings.update { $0.burnAfterDrag = value } }
        )
    }

    // MARK: - Helpers

    private var formattedCacheSize: String {
        ByteCountFormatter.string(fromByteCount: burnerCacheBytes, countStyle: .file)
    }

    private func refreshBurnerCache() {
        burnerCacheBytes = controller.burner?.cacheSizeBytes ?? 0
    }

    private var microphoneDetail: String {
        switch micStatus {
        case .authorized: "Granted"
        case .denied: "Denied"
        case .restricted: "Restricted"
        case .notDetermined: "Not requested"
        @unknown default: "Unknown"
        }
    }

    private var speechDetail: String {
        switch speechStatus {
        case .authorized: "Granted"
        case .denied: "Denied"
        case .restricted: "Restricted"
        case .notDetermined: "Not requested"
        @unknown default: "Unknown"
        }
    }

    private func permissionRow(
        _ title: String,
        granted: Bool,
        detail: String,
        settingsURL: URL
    ) -> some View {
        HStack {
            Text(title)
            Spacer(minLength: 0)
            Label(detail, systemImage: granted ? "checkmark.circle.fill" : "xmark.circle")
                .font(.caption)
                .foregroundStyle(granted ? Color.primary.opacity(0.88) : Color.secondary)
            Button("Open Settings") {
                NSWorkspace.shared.open(settingsURL)
            }
            .controlSize(.small)
        }
    }

    private func refreshPermissions() {
        micStatus = AVCaptureDevice.authorizationStatus(for: .audio)
        speechStatus = SFSpeechRecognizer.authorizationStatus()
        screenGranted = CGPreflightScreenCaptureAccess()
    }
}
