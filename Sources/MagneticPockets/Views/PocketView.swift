import AppKit
import SwiftUI

/// The pocket's face. Phase 1 (Drawer UI Overhaul, PRD §4):
/// - spacious configurable drawer (default 340×520, drag handles to resize),
/// - pinned header (profile switcher, Add Slot, Pin) and pinned footer,
/// - scrollable slot list (12pt between cards, 16pt outer padding),
/// - every card exposes labelled Copy / Up / Down / Delete buttons.
struct PocketView: View {
    let instance: PocketInstance
    let store: ProfileStore
    let context: AppContextManager
    let settings: SettingsStore

    @State private var mode: ViewMode = .slots
    @State private var resizeStartWidth: CGFloat?
    @State private var resizeStartHeight: CGFloat?
    @State private var hoveredProfileID: UUID?
    @State private var footerStatus: String?
    @State private var footerStatusTask: Task<Void, Never>?

    enum ViewMode: Equatable {
        case slots
        case switcher
        case addSlot
    }

    /// 18pt radius on the inner edge when expanded, compact 10pt capsule
    /// radius when collapsed against the bezel.
    private var outline: UnevenRoundedRectangle {
        let radius: CGFloat = instance.isExpanded ? 18 : 10
        switch instance.edge {
        case .right:
            return UnevenRoundedRectangle(
                topLeadingRadius: radius,
                bottomLeadingRadius: radius,
                bottomTrailingRadius: 0,
                topTrailingRadius: 0,
                style: .continuous
            )
        case .left:
            return UnevenRoundedRectangle(
                topLeadingRadius: 0,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: radius,
                topTrailingRadius: radius,
                style: .continuous
            )
        }
    }

    @Environment(\.colorScheme) private var systemColorScheme

    private var effectiveColorScheme: ColorScheme? {
        switch settings.settings.themeMode {
        case .darkHUD: .dark
        case .lightHUD: .light
        case .system: nil
        }
    }

    @ViewBuilder
    private var glassBackground: some View {
        let isDark: Bool = switch settings.settings.themeMode {
        case .darkHUD: true
        case .lightHUD: false
        case .system: systemColorScheme == .dark
        }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
            // Solid fallback when the user prefers reduced transparency.
            (isDark
                ? Color(red: 0.10, green: 0.11, blue: 0.13)
                : Color(red: 0.96, green: 0.97, blue: 0.98))
        } else {
            ZStack {
                // Deep charcoal (or clean frosted light) HUD scrim keeps text and
                // icons crisp over any wallpaper while honoring glassLevel.
                (isDark
                    ? Color(red: 0.08, green: 0.09, blue: 0.11)
                    : Color(red: 0.94, green: 0.95, blue: 0.97))
                    .opacity(0.58 + settings.settings.glassLevel * 0.28)
                Rectangle().fill(glassMaterial).opacity(0.85)
            }
        }
    }

    private var accentColor: Color {
        settings.settings.accent.color
    }

    private var glassMaterial: Material {
        switch settings.settings.glassLevel {
        case ..<0.34: .ultraThinMaterial
        case ..<0.67: .thinMaterial
        default: .regularMaterial
        }
    }

    private var activeProfile: PocketProfile? {
        context.activeProfile ?? store.globalProfile
    }

    private var morphAnimation: Animation {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            return .linear(duration: 0.01)
        }
        switch settings.settings.animationStyle {
        case .fluid:
            // Showy Dynamic Island feel: a slower spring with visible
            // overshoot while opening, a quicker settling retract.
            return instance.isExpanded
                ? .spring(response: 0.5, dampingFraction: 0.78)
                : .spring(response: 0.32, dampingFraction: 0.9)
        case .spring:
            return instance.isExpanded
                ? .spring(response: 0.36, dampingFraction: 0.82)
                : .spring(response: 0.26, dampingFraction: 0.88)
        case .snappy:
            return .easeOut(duration: 0.16)
        case .reduced:
            return .linear(duration: 0.01)
        }
    }

    /// Whether the current preset choreographs the Fluid cascade.
    private var fluidMotion: Bool {
        settings.settings.animationStyle == .fluid
    }

    /// Instant-motion guard shared by every choreographed reveal.
    private var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            || settings.settings.animationStyle == .reduced
    }

    /// Animation for cascading reveals. Non-fluid presets get instant
    /// no-op motion so their single-block feel stays unchanged; callers
    /// pass `fluidOnly: false` for the always-on mode-switch stagger.
    private func choreographyAnimation(delay: Double, fluidOnly: Bool) -> Animation {
        if reduceMotion || (fluidOnly && !fluidMotion) {
            return .linear(duration: 0.01)
        }
        let base: Animation = .spring(response: 0.42, dampingFraction: 0.82)
        return delay > 0 ? base.delay(delay) : base
    }

    /// Slide-in distance (points) for content entering from the bezel edge.
    private var bezelSlide: CGFloat {
        instance.edge == .right ? 26 : -26
    }

    var body: some View {
        ZStack(alignment: instance.edge == .right ? .trailing : .leading) {
            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 12)
                    .modifier(FluidCascade(
                        expanded: instance.isExpanded,
                        active: fluidMotion,
                        slide: bezelSlide * 0.55,
                        anchor: instance.edge == .right ? .trailing : .leading,
                        animation: choreographyAnimation(delay: 0.02, fluidOnly: true)
                    ))

                Divider().opacity(0.6)

                // Scrollable body; header and footer stay pinned.
                ScrollView(.vertical) {
                    Group {
                        switch mode {
                        case .slots:
                            slotsList
                        case .switcher:
                            profileSwitcher
                        case .addSlot:
                            if let profile = activeProfile {
                                AddSlotView(
                                    profileID: profile.id,
                                    store: store,
                                    instance: instance,
                                    settings: settings
                                ) {
                                    mode = .slots
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id(modeKey)
                    .transition(.opacity)
                    .animation(.easeInOut(duration: 0.18), value: mode)
                    .animation(.easeInOut(duration: 0.18), value: activeProfile?.id)
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                    .padding(.bottom, 12)
                }
                .scrollIndicators(.visible)

                footer
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                    .modifier(FluidCascade(
                        expanded: instance.isExpanded,
                        active: fluidMotion,
                        slide: bezelSlide * 0.4,
                        anchor: instance.edge == .right ? .trailing : .leading,
                        animation: choreographyAnimation(delay: 0.06, fluidOnly: true)
                    ))
            }
            .frame(width: instance.drawerSize.width, height: instance.drawerSize.height)
            // Inner content blooms out from the bezel with subtle blur + scale.
            .opacity(instance.isExpanded ? 1 : 0)
            .blur(radius: instance.isExpanded ? 0 : 6)
            .scaleEffect(
                x: instance.isExpanded ? 1 : 0.88,
                y: instance.isExpanded ? 1 : 0.94,
                anchor: instance.edge == .right ? .trailing : .leading
            )
            .allowsHitTesting(instance.isExpanded)
            // Morph the glass container itself between the configured bezel pill
            // and the full drawer, Dynamic Island style.
            .frame(
                width: instance.isExpanded
                    ? instance.drawerSize.width
                    : (settings.settings.peekTabVisible ? CGFloat(settings.settings.peekPillWidth) : 0.5),
                height: instance.isExpanded
                    ? instance.drawerSize.height
                    : CGFloat(settings.settings.peekPillHeight),
                alignment: instance.edge == .right ? .trailing : .leading
            )
            .clipShape(outline)
            .background {
                glassBackground.clipShape(outline)
            }
            .opacity(instance.isExpanded || settings.settings.peekTabVisible ? 1 : 0)
            // Specular top-to-bottom hairline highlight, inset half a point so no
            // stroke bleeds past the window edge.
            .overlay(
                outline.inset(by: 0.5).stroke(
                    LinearGradient(
                        colors: [
                            .white.opacity(0.24),
                            .white.opacity(0.11),
                            .white.opacity(0.06),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
                .opacity(instance.isExpanded || settings.settings.peekTabVisible ? 1 : 0)
            )
            // Subtle peek-tab activity indicator on the bezel pill when collapsed.
            .overlay(alignment: instance.edge == .right ? .leading : .trailing) {
                if !instance.isExpanded
                    && settings.settings.peekTabVisible
                    && settings.settings.peekActivityIndicator
                    && (instance.isPinned || activeBurnerCount > 0) {
                    Capsule()
                        .fill(Color.primary.opacity(0.78))
                        .frame(width: 3, height: 28)
                        .padding(instance.edge == .right ? .leading : .trailing, 2.5)
                        .allowsHitTesting(false)
                }
            }
            // Resize handles along the inner edge and the bottom edge.
            .overlay(alignment: instance.edge == .right ? .leading : .trailing) {
                if instance.isExpanded {
                    widthResizeHandle
                }
            }
            .overlay(alignment: .bottom) {
                if instance.isExpanded {
                    heightResizeHandle
                }
            }
            .animation(morphAnimation, value: instance.isExpanded)
        }
        .frame(
            width: instance.drawerSize.width,
            height: instance.drawerSize.height,
            alignment: instance.edge == .right ? .trailing : .leading
        )
        .preferredColorScheme(effectiveColorScheme)
        .tint(Color.primary.opacity(0.92))
    }

    private var modeKey: String {
        switch mode {
        case .slots: "slots-\(activeProfile?.id.uuidString ?? "none")"
        case .switcher: "switcher"
        case .addSlot: "addSlot"
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            Button {
                mode = mode == .switcher ? .slots : .switcher
            } label: {
                HStack(spacing: 10) {
                    headerProfileIcon

                    VStack(alignment: .leading, spacing: 2) {
                        Text(activeProfile?.name ?? "Pocket")
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        Text(subtitle)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Switch profile")

            Spacer(minLength: 6)

            headerAddButton

            Button(action: instance.togglePinned) {
                Image(systemName: instance.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(instance.isPinned ? .primary : .secondary)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(instance.isPinned ? "Unpin pocket" : "Pin pocket open")
            .accessibilityLabel(instance.isPinned ? "Unpin pocket" : "Pin pocket")
        }
    }

    @ViewBuilder
    private var headerProfileIcon: some View {
        if let path = activeProfile?.appPath,
           FileManager.default.fileExists(atPath: path) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                .resizable()
                .frame(width: 30, height: 30)
        } else {
            Image(systemName: activeProfile?.iconName ?? "globe")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(Circle().fill(accentColor.gradient))
        }
    }

    /// Memory Trigger badge: explains why this profile is active.
    private var subtitle: String {
        context.triggerLabel
    }

    private var headerAddButton: some View {
        Button {
            mode = .addSlot
        } label: {
            Label("Add Slot", systemImage: "plus")
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .background(Capsule().fill(.primary.opacity(0.06)))
        .help("Add a slot")
    }

    // MARK: - Slots

    @ViewBuilder
    private var slotsList: some View {
        VStack(alignment: .leading, spacing: LayoutTokens.cardSpacing) {
            Text("SLOTS")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)

            if let profile = activeProfile {
                ForEach(Array(profile.slots.enumerated()), id: \.element.id) { index, slot in
                    SlotCard(
                        slotType: slot.type,
                        index: index,
                        count: profile.slots.count,
                        copyText: copyableText(for: slot),
                        copyLabel: slot.title,
                        onMove: { offset in
                            store.moveSlot(id: slot.id, by: offset, inProfileWithID: profile.id)
                        },
                        onDelete: {
                            store.deleteSlot(id: slot.id, fromProfileWithID: profile.id)
                        },
                        showModuleBadge: settings.settings.showModuleBadges,
                        onCopied: {
                            showFooterStatus("Copied \(slot.title)")
                        }
                    ) {
                        slotContent(slot, profile: profile)
                    }
                    .modifier(FluidCascade(
                        expanded: instance.isExpanded,
                        active: fluidMotion,
                        slide: bezelSlide,
                        anchor: instance.edge == .right ? .trailing : .leading,
                        animation: choreographyAnimation(
                            delay: instance.isExpanded ? Double(index) * 0.024 : 0,
                            fluidOnly: true
                        )
                    ))
                }

                if profile.slots.isEmpty {
                    Text("No slots yet, use Add Slot in the header")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 4)
                        .padding(.top, 2)
                }
            }
        }
    }

    /// Text the generic Copy footer may copy. Bridge and Burner slots store
    /// a placeholder count ("3 items") in `content`, their own buttons
    /// handle copying properly, so the generic Copy is disabled there.
    private func copyableText(for slot: PocketSlot) -> String? {
        switch slot.type {
        case .crossAppBridge, .fileBurner:
            return nil
        default:
            return slot.content.isEmpty ? nil : slot.content
        }
    }

    @ViewBuilder
    private func slotContent(_ slot: PocketSlot, profile: PocketProfile) -> some View {
        switch slot.type {
        case .snippet:
            SnippetSlotView(slot: slot)
        case .fileDrop:
            FileDropSlotView(slot: slot, profileID: profile.id, store: store)
        case .colorSwatch:
            ColorSlotView(slot: slot, profileID: profile.id, store: store)
        case .urlStash:
            URLStashSlotView(slot: slot, profileID: profile.id, store: store)
        case .quickNote:
            QuickNoteSlotView(slot: slot, profileID: profile.id, store: store, instance: instance)
        case .smartXRay:
            SmartXRayView(slot: slot)
        case .fileBurner:
            if let burner = PocketController.shared.burner {
                FileBurnerView(
                    slot: slot,
                    profileID: profile.id,
                    store: store,
                    burner: burner
                )
            }
        case .crossAppBridge:
            CrossAppBridgeView(
                slot: slot,
                profileID: profile.id,
                store: store
            )
        case .whisperDrop:
            WhisperDropView(
                slot: slot,
                profileID: profile.id,
                store: store,
                instance: instance
            )
        case .screenLoupe:
            ScreenLoupeView(
                slot: slot,
                instance: instance
            )
        }
    }

    // MARK: - Profile switcher

    private var profileSwitcher: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("SWITCH PROFILE")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.bottom, 4)

            ForEach(Array(store.profiles.enumerated()), id: \.element.id) { index, profile in
                let isSelected = profile.id == activeProfile?.id
                let isHovered = hoveredProfileID == profile.id
                Button {
                    context.selectProfile(profile)
                    mode = .slots
                } label: {
                    HStack(spacing: 8) {
                        switcherIcon(for: profile)
                            .frame(width: 18, height: 18)
                        Text(profile.name)
                            .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.tint)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(
                                isSelected
                                    ? Color.primary.opacity(0.14)
                                    : (isHovered ? Color.primary.opacity(0.07) : Color.clear)
                            )
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    hoveredProfileID = hovering ? profile.id : (hoveredProfileID == profile.id ? nil : hoveredProfileID)
                }
                .scaleEffect(mode == .switcher ? 1 : 0.97, anchor: .top)
                .offset(x: mode == .switcher ? 0 : 10)
                .animation(
                    choreographyAnimation(delay: Double(index) * 0.03, fluidOnly: false),
                    value: mode
                )
            }

            Text("Automatic per-app switching follows the General settings")
                .font(.system(size: 9.5))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)
                .padding(.top, 6)
        }
    }

    @ViewBuilder
    private func switcherIcon(for profile: PocketProfile) -> some View {
        if let path = profile.appPath, FileManager.default.fileExists(atPath: path) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                .resizable()
        } else {
            Image(systemName: profile.iconName)
                .font(.system(size: 11))
        }
    }

    // MARK: - Footer (pinned bottom bar)

    private var slotCountLabel: String {
        let count = activeProfile?.slots.count ?? 0
        return "\(count) slot\(count == 1 ? "" : "s")"
    }

    private var activeBurnerCount: Int {
        guard let profile = activeProfile else { return 0 }
        return profile.slots.reduce(0) { sum, slot in
            sum + (slot.burnerItems?.count ?? 0)
        }
    }

    private func showFooterStatus(_ message: String) {
        withAnimation(statusAnimation) {
            footerStatus = message
        }
        footerStatusTask?.cancel()
        footerStatusTask = Task {
            try? await Task.sleep(for: .seconds(1.6))
            if !Task.isCancelled {
                withAnimation(statusAnimation) {
                    footerStatus = nil
                }
            }
        }
    }

    /// Springy pop for the footer's "Copied" flash, instant with Reduce
    /// Motion.
    private var statusAnimation: Animation {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? .linear(duration: 0.01)
            : .spring(response: 0.3, dampingFraction: 0.75)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if let footerStatus {
                Label(footerStatus, systemImage: "checkmark.circle.fill")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.92))
                    .lineLimit(1)
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
            } else {
                Label(slotCountLabel, systemImage: "square.stack.3d.up")
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            if activeBurnerCount > 0 {
                Label("\(activeBurnerCount)", systemImage: "flame.fill")
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Color.primary.opacity(0.82))
                    .help("\(activeBurnerCount) active burner file\(activeBurnerCount == 1 ? "" : "s")")
            }

            if instance.isPinned {
                Label("Pinned", systemImage: "pin.fill")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.88))
            }
        }
    }

    // MARK: - Resize handles

    private var widthResizeHandle: some View {
        ZStack {
            Rectangle()
                .fill(Color.white.opacity(0.001))
                .frame(width: 12)
            Capsule()
                .fill(.primary.opacity(0.18))
                .frame(width: 3, height: 40)
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                NSCursor.resizeLeftRight.push()
            } else {
                NSCursor.pop()
            }
        }
        .gesture(
            DragGesture(minimumDistance: 1)
                .onChanged { value in
                    if resizeStartWidth == nil {
                        resizeStartWidth = instance.drawerSize.width
                    }
                    let base = resizeStartWidth ?? instance.drawerSize.width
                    let delta = instance.edge == .right ? -value.translation.width : value.translation.width
                    instance.resizeLive(to: NSSize(width: base + delta, height: instance.drawerSize.height))
                }
                .onEnded { _ in
                    resizeStartWidth = nil
                    instance.endResize()
                }
        )
        .help("Drag to resize width")
    }

    private var heightResizeHandle: some View {
        ZStack {
            Rectangle()
                .fill(Color.white.opacity(0.001))
                .frame(height: 12)
            Capsule()
                .fill(.primary.opacity(0.18))
                .frame(width: 40, height: 3)
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                NSCursor.resizeUpDown.push()
            } else {
                NSCursor.pop()
            }
        }
        .gesture(
            DragGesture(minimumDistance: 1)
                .onChanged { value in
                    if resizeStartHeight == nil {
                        resizeStartHeight = instance.drawerSize.height
                    }
                    let base = resizeStartHeight ?? instance.drawerSize.height
                    instance.resizeLive(to: NSSize(width: instance.drawerSize.width, height: base + value.translation.height))
                }
                .onEnded { _ in
                    resizeStartHeight = nil
                    instance.endResize()
                }
        )
        .help("Drag to resize height")
    }
}

/// Fluid-preset reveal choreography shared by cards, the header, and the
/// footer: content slides in from the bezel edge with a slight scale-up,
/// staggered by position. Inactive presets render at rest values, so the
/// modifier is a visible no-op for them.
private struct FluidCascade: ViewModifier {
    let expanded: Bool
    let active: Bool
    let slide: CGFloat
    let anchor: UnitPoint
    let animation: Animation

    func body(content: Content) -> some View {
        content
            .scaleEffect(expanded || !active ? 1 : 0.96, anchor: anchor)
            .offset(x: expanded || !active ? 0 : slide)
            .animation(animation, value: expanded)
    }
}

extension AccentTheme {
    var color: Color {
        switch self {
        case .blue: .blue
        case .purple: .purple
        case .pink: .pink
        case .orange: .orange
        case .green: .green
        }
    }
}
