import ServiceManagement
import SwiftUI

/// Native macOS Settings window: General, Profiles, Features, Appearance,
/// Support. The app is free; Support carries the Buy Me a Coffee link.
struct SettingsView: View {
    let controller: PocketController

    /// Debug aid: `MP_SETTINGS_TAB=support` preselects a tab for captures.
    @State private var selectedTab = ProcessInfo.processInfo.environment["MP_SETTINGS_TAB"] ?? "general"

    var body: some View {
        TabView(selection: $selectedTab) {
            GeneralSettingsView(controller: controller)
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag("general")
            ProfilesSettingsView(controller: controller)
                .tabItem { Label("Profiles", systemImage: "person.2") }
                .tag("profiles")
            FeaturesSettingsView(controller: controller)
                .tabItem { Label("Features", systemImage: "square.grid.2x2") }
                .tag("features")
            AppearanceSettingsView(controller: controller)
                .tabItem { Label("Appearance", systemImage: "paintbrush") }
                .tag("appearance")
            SupportSettingsView()
                .tabItem { Label("Support", systemImage: "heart") }
                .tag("support")
        }
        .frame(width: 520, height: 480)
    }
}

// MARK: - General

struct GeneralSettingsView: View {
    let controller: PocketController

    @State private var launchAtLogin = false
    @State private var launchAtLoginError: String?
    @State private var autoCheckUpdates = UpdateController.shared.automaticallyChecksForUpdates

    private var settings: SettingsStore { controller.settings }

    private var edgeBinding: Binding<PocketEdgeSetting> {
        Binding(
            get: { settings.settings.edge },
            set: { newValue in
                settings.update { $0.edge = newValue }
                controller.applyEdges()
            }
        )
    }

    private var verticalAlignmentBinding: Binding<PocketVerticalAlignment> {
        Binding(
            get: { settings.settings.verticalAlignment },
            set: { newValue in
                settings.update { $0.verticalAlignment = newValue }
                controller.refreshGeometry()
            }
        )
    }

    // Continuous sliders update in memory (persist: false) while dragged and
    // save once on release — the same single-atomic-write pattern the drawer
    // size sliders already used. Without this, every slider tick encoded and
    // rewrote settings.json.
    private var hoverDelayBinding: Binding<Double> {
        Binding(
            get: { settings.settings.hoverDelay },
            set: { value in settings.update(persist: false) { $0.hoverDelay = value } }
        )
    }

    private var autoHideBinding: Binding<Double> {
        Binding(
            get: { settings.settings.autoHideDelay },
            set: { value in settings.update(persist: false) { $0.autoHideDelay = value } }
        )
    }

    private var triggerMarginBinding: Binding<Double> {
        Binding(
            get: { settings.settings.edgeTriggerMargin },
            set: { value in settings.update(persist: false) { $0.edgeTriggerMargin = value } }
        )
    }

    private var retractMarginBinding: Binding<Double> {
        Binding(
            get: { settings.settings.retractMargin },
            set: { value in settings.update(persist: false) { $0.retractMargin = value } }
        )
    }

    private var autoPeekDurationBinding: Binding<Double> {
        Binding(
            get: { settings.settings.autoPeekDuration },
            set: { value in settings.update(persist: false) { $0.autoPeekDuration = value } }
        )
    }

    private var animationStyleBinding: Binding<PocketAnimationStyle> {
        Binding(
            get: { settings.settings.animationStyle },
            set: { value in settings.update { $0.animationStyle = value } }
        )
    }

    private var hapticsBinding: Binding<Bool> {
        Binding(
            get: { settings.settings.hapticsEnabled },
            set: { value in settings.update { $0.hapticsEnabled = value } }
        )
    }

    // Drawer size: update in-memory (persist: false) while dragging so the
    // panel follows live; the single atomic write happens on release.
    private var drawerWidthBinding: Binding<Double> {
        Binding(
            get: { settings.settings.drawerWidth },
            set: { value in
                settings.update(persist: false) { $0.drawerWidth = value }
                controller.refreshGeometry()
            }
        )
    }

    private var drawerHeightBinding: Binding<Double> {
        Binding(
            get: { settings.settings.drawerHeight },
            set: { value in
                settings.update(persist: false) { $0.drawerHeight = value }
                controller.refreshGeometry()
            }
        )
    }

    var body: some View {
        Form {
            Section("Startup & Updates") {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        applyLaunchAtLogin(newValue)
                    }
                if let launchAtLoginError {
                    Text(launchAtLoginError)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if UpdateController.isAvailable {
                    Toggle("Check for updates automatically", isOn: $autoCheckUpdates)
                        .onChange(of: autoCheckUpdates) { _, newValue in
                            UpdateController.shared.automaticallyChecksForUpdates = newValue
                        }
                    HStack {
                        Text("Software Updates")
                        Spacer(minLength: 0)
                        Button("Check Now…") {
                            UpdateController.shared.checkForUpdates()
                        }
                        .controlSize(.small)
                    }
                }
            }

            Section("Pocket & Position") {
                Picker("Edge", selection: edgeBinding) {
                    ForEach(PocketEdgeSetting.allCases) { option in
                        Text(option.label)
                            .tag(option)
                    }
                }
                .pickerStyle(.menu)

                Picker("Vertical alignment", selection: verticalAlignmentBinding) {
                    ForEach(PocketVerticalAlignment.allCases) { option in
                        Text(option.label)
                            .tag(option)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("Hover & Motion") {
                Slider(
                    value: hoverDelayBinding,
                    in: 0.1...0.5,
                    step: 0.01,
                    onEditingChanged: { if !$0 { settings.save() } }
                ) {
                    Text("Hover delay: \(Int(settings.settings.hoverDelay * 1000)) ms")
                }

                Slider(
                    value: autoHideBinding,
                    in: 0.15...1.0,
                    step: 0.05,
                    onEditingChanged: { if !$0 { settings.save() } }
                ) {
                    Text("Auto-hide delay: \(Int(settings.settings.autoHideDelay * 1000)) ms")
                }

                Slider(
                    value: triggerMarginBinding,
                    in: 2...10,
                    step: 1,
                    onEditingChanged: { if !$0 { settings.save() } }
                ) {
                    Text("Edge trigger strip: \(Int(settings.settings.edgeTriggerMargin)) pt")
                }

                Slider(
                    value: retractMarginBinding,
                    in: 12...48,
                    step: 2,
                    onEditingChanged: { if !$0 { settings.save() } }
                ) {
                    Text("Retract margin: \(Int(settings.settings.retractMargin)) pt")
                }

                Slider(
                    value: autoPeekDurationBinding,
                    in: 2...8,
                    step: 0.5,
                    onEditingChanged: { if !$0 { settings.save() } }
                ) {
                    Text("Memory Trigger peek: \(String(format: "%.1fs", settings.settings.autoPeekDuration))")
                }

                Picker("Animation style", selection: animationStyleBinding) {
                    ForEach(PocketAnimationStyle.allCases) { style in
                        Text(style.label)
                            .tag(style)
                    }
                }
                .pickerStyle(.menu)

                Toggle("Trackpad haptic feedback", isOn: hapticsBinding)
            }

            Section("Drawer") {
                Slider(
                    value: drawerWidthBinding,
                    in: 300...460,
                    step: 1,
                    onEditingChanged: { editing in
                        if !editing { settings.save() }
                    }
                ) {
                    Text("Drawer width: \(Int(settings.settings.drawerWidth)) pt")
                }
                Slider(
                    value: drawerHeightBinding,
                    in: 380...900,
                    step: 10,
                    onEditingChanged: { editing in
                        if !editing { settings.save() }
                    }
                ) {
                    Text("Drawer height: \(Int(settings.settings.drawerHeight)) pt")
                }
                Text("You can also drag the drawer's inner/bottom edges while it is open. Height is capped to fit the screen.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func applyLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = "Could not update login item: \(error.localizedDescription)"
        }
    }
}

// MARK: - Appearance

struct AppearanceSettingsView: View {
    let controller: PocketController

    private var settings: SettingsStore { controller.settings }

    private var themeModeBinding: Binding<PocketThemeMode> {
        Binding(
            get: { settings.settings.themeMode },
            set: { value in settings.update { $0.themeMode = value } }
        )
    }

    private var glassBinding: Binding<Double> {
        Binding(
            get: { settings.settings.glassLevel },
            set: { value in settings.update(persist: false) { $0.glassLevel = value } }
        )
    }

    private var peekBinding: Binding<Bool> {
        Binding(
            get: { settings.settings.peekTabVisible },
            set: { value in
                settings.update { $0.peekTabVisible = value }
                controller.applyEdges()
            }
        )
    }

    private var peekWidthBinding: Binding<Double> {
        Binding(
            get: { settings.settings.peekPillWidth },
            set: { value in settings.update(persist: false) { $0.peekPillWidth = value } }
        )
    }

    private var peekHeightBinding: Binding<Double> {
        Binding(
            get: { settings.settings.peekPillHeight },
            set: { value in settings.update(persist: false) { $0.peekPillHeight = value } }
        )
    }

    private var peekActivityBinding: Binding<Bool> {
        Binding(
            get: { settings.settings.peekActivityIndicator },
            set: { value in settings.update { $0.peekActivityIndicator = value } }
        )
    }

    private var moduleBadgesBinding: Binding<Bool> {
        Binding(
            get: { settings.settings.showModuleBadges },
            set: { value in settings.update { $0.showModuleBadges = value } }
        )
    }

    var body: some View {
        Form {
            Section("Theme") {
                Picker("Pocket theme", selection: themeModeBinding) {
                    ForEach(PocketThemeMode.allCases) { mode in
                        Text(mode.label)
                            .tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("Glass") {
                Slider(
                    value: glassBinding,
                    in: 0...1,
                    onEditingChanged: { if !$0 { settings.save() } }
                ) {
                    Text("Thickness")
                }
                Text("Thin → ultra-thin · Thick → regular material")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Collapsed Bezel Pill") {
                Toggle("Show bezel pill when collapsed", isOn: peekBinding)
                Slider(
                    value: peekWidthBinding,
                    in: 6...12,
                    step: 1,
                    onEditingChanged: { if !$0 { settings.save() } }
                ) {
                    Text("Pill width: \(Int(settings.settings.peekPillWidth)) pt")
                }
                .disabled(!settings.settings.peekTabVisible)
                Slider(
                    value: peekHeightBinding,
                    in: 60...180,
                    step: 4,
                    onEditingChanged: { if !$0 { settings.save() } }
                ) {
                    Text("Pill height: \(Int(settings.settings.peekPillHeight)) pt")
                }
                .disabled(!settings.settings.peekTabVisible)
                Toggle("Show pin / burner activity indicator on pill", isOn: peekActivityBinding)
                    .disabled(!settings.settings.peekTabVisible)
                Text("With the pill hidden, hovering the center bezel edge still opens the pocket.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Card Density") {
                Toggle("Show module header badges on slot cards", isOn: moduleBadgesBinding)
            }
        }
        .formStyle(.grouped)
    }
}
