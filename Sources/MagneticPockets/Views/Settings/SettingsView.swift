import ServiceManagement
import SwiftUI

/// Native macOS Settings window: General, Profiles, Features, Appearance,
/// Support. The app is free; Support carries the Buy Me a Coffee link.
/// Tabs use a custom bar so the selection pill glides between tabs and the
/// content crossfades with a spring, instead of the stock TabView hard cut.
struct SettingsView: View {
    let controller: PocketController

    /// Debug aid: `MP_SETTINGS_TAB=support` preselects a tab for captures.
    @State private var selectedTab = ProcessInfo.processInfo.environment["MP_SETTINGS_TAB"] ?? "general"
    @Namespace private var tabIndicator

    private static let tabs: [(id: String, label: String, icon: String)] = [
        ("general", "General", "gearshape"),
        ("profiles", "Profiles", "person.2"),
        ("features", "Features", "square.grid.2x2"),
        ("appearance", "Appearance", "paintbrush"),
        ("support", "Support", "heart"),
    ]

    private var tabAnimation: Animation {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? .linear(duration: 0.01)
            : .spring(response: 0.34, dampingFraction: 0.82)
    }

    var body: some View {
        VStack(spacing: 0) {
            settingsTabBar
            Divider().opacity(0.7)

            Group {
                switch selectedTab {
                case "general": GeneralSettingsView(controller: controller)
                case "profiles": ProfilesSettingsView(controller: controller)
                case "features": FeaturesSettingsView(controller: controller)
                case "appearance": AppearanceSettingsView(controller: controller)
                default: SupportSettingsView()
                }
            }
            .id(selectedTab)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .transition(
                NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                    ? .opacity
                    : .opacity.combined(with: .offset(x: 14))
            )
        }
        .animation(tabAnimation, value: selectedTab)
        .frame(width: 520, height: 480)
    }

    private var settingsTabBar: some View {
        HStack(spacing: 4) {
            ForEach(Self.tabs, id: \.id) { tab in
                let isSelected = selectedTab == tab.id
                Button {
                    selectedTab = tab.id
                } label: {
                    Label(tab.label, systemImage: tab.icon)
                        .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(Color.primary.opacity(0.1))
                                    .matchedGeometryEffect(id: "settings-tab-pill", in: tabIndicator)
                            }
                        }
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .contentShape(Capsule())
                        .symbolEffect(.bounce, value: isSelected)
                }
                .buttonStyle(.plain)
                .help(tab.label)
                .accessibilityLabel(tab.label)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

// MARK: - General

struct GeneralSettingsView: View {
    let controller: PocketController

    @State private var launchAtLogin = false
    @State private var launchAtLoginError: String?
    @State private var autoCheckUpdates = UpdateController.shared.automaticallyChecksForUpdates
    @State private var disturbStatus: String?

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

    /// The global shortcut's on/off toggle: every change re-registers the
    /// Carbon hotkey so it never drifts from what the settings say.
    private var hotkeyEnabledBinding: Binding<Bool> {
        Binding(
            get: { settings.settings.globalHotkeyEnabled },
            set: { value in
                settings.update { $0.globalHotkeyEnabled = value }
                controller.applyGlobalHotkey()
            }
        )
    }

    // Continuous sliders update in memory (persist: false) while dragged and
    // save once on release, the same single-atomic-write pattern the drawer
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

            Section("Keyboard Shortcut") {
                Toggle("Open or close the pocket from any app", isOn: hotkeyEnabledBinding)
                if settings.settings.globalHotkeyEnabled {
                    HStack {
                        Text("Shortcut")
                        Spacer(minLength: 0)
                        ShortcutRecorder(
                            keyCode: settings.settings.globalHotkeyKeyCode,
                            modifiers: settings.settings.globalHotkeyModifiers
                        ) { keyCode, modifiers in
                            settings.update {
                                $0.globalHotkeyKeyCode = keyCode
                                $0.globalHotkeyModifiers = modifiers
                            }
                            controller.applyGlobalHotkey()
                        }
                    }
                }
                Text("The shortcut toggles the pocket no matter which app is frontmost. If it clashes with another app's shortcut, record a different one.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Do Not Disturb") {
                Text("The pocket never slides out on its own while these apps are frontmost. The menu and the keyboard shortcut always work.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ForEach(settings.settings.pocketIgnoredApps, id: \.self) { bundleID in
                    ignoredAppRow(bundleID)
                }

                Button("Add App…") { pickIgnoredApp() }
                    .controlSize(.small)

                if let disturbStatus {
                    Text(disturbStatus)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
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

    // MARK: - Do Not Disturb list

    private func ignoredAppRow(_ bundleID: String) -> some View {
        HStack(spacing: 8) {
            if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: appURL.path))
                    .resizable()
                    .frame(width: 22, height: 22)
                Text(ignoredAppName(for: appURL))
                    .lineLimit(1)
            } else {
                Image(systemName: "app.dashed")
                    .frame(width: 22, height: 22)
                Text(bundleID)
                    .lineLimit(1)
                    .font(.caption)
            }
            Spacer(minLength: 0)
            Button {
                settings.update { current in
                    current.pocketIgnoredApps.removeAll { $0 == bundleID }
                }
                disturbStatus = nil
            } label: {
                Image(systemName: "minus.circle.fill")
                    .foregroundStyle(.red)
            }
            .buttonStyle(.borderless)
            .help("Remove \(bundleID) from the list")
        }
    }

    private func ignoredAppName(for appURL: URL) -> String {
        (Bundle(url: appURL)?.localizedInfoDictionary?["CFBundleDisplayName"] as? String)
            ?? appURL.deletingPathExtension().lastPathComponent
    }

    private func pickIgnoredApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = "Ignore This App"

        guard panel.runModal() == .OK, let url = panel.url,
              let bundle = Bundle(url: url),
              let bundleID = bundle.bundleIdentifier
        else { return }

        guard bundleID != Bundle.main.bundleIdentifier else {
            disturbStatus = "MagneticPockets itself cannot be on the list."
            return
        }
        var added = false
        settings.update { current in
            guard !current.pocketIgnoredApps.contains(bundleID) else { return }
            current.pocketIgnoredApps.append(bundleID)
            current.pocketIgnoredApps.sort()
            added = true
        }
        disturbStatus = added
            ? "The pocket stays quiet in this app."
            : "That app is already on the list."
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
