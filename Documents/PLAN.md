# Magnetic Pockets — Implementation Plan

**Governing documents:** `Documents/PRD.md` (features & phase scope) and
`Documents/claude.md` (engineering rules & hard invariants). This plan maps
them onto the actual state of the repository as of 2026-12-04.

---

## Where the code stands

| Area | State | Evidence |
|---|---|---|
| **Phase 1** — menu bar agent (`LSUIElement`), non-activating panel, frosted pocket, test slot | ✅ Complete & verified | `lsappinfo` → `type="UIElement"`; MP_DEBUG log: 5 slot clicks, **0** key-window acquisitions; clipboard string verified by user; panel frame math verified |
| **Phase 2** — 6pt peek, 180ms hover dwell, slide-out/retract, Pin, rightmost-display anchoring, screen-change re-anchor | ✅ Complete & verified | Hover cycle proven live (user hover logged `expanded`/`retracted`); scripted cycle (`MP_DEBUG_CYCLE`) re-verifies expand, synthetic slot click, pin on/off, retract on every run |
| **Phase 2 close-out** — `@Observable` migration, PRD directory tree, verify-command workflow | ✅ Complete (2026-12-04) | Zero `ObservableObject`/`@Published`/Combine; sources restructured to PRD §5.1; `xcodebuild … -destination 'platform=macOS'` → BUILD SUCCEEDED, 0 warnings |
| **Phase 3** — models, ProfileStore, AppContextManager, profile-driven slots, switcher | ✅ Implemented & verified | `profiles.json` seeded atomically; scripted click log: slot copied with *no key window*; expanded capture shows profile header + 3 slot rows; auto-switch stubbed to Global until the Phase 5 license gate |
| **Phase 4** — 5 slot modules, add-slot flow, Free 3-slot limit, hover actions | ✅ Implemented & verified (2026-12-04) | Scripted cycle: snippet copy with no key window, Quick Note editing is the only key grant; URL favicon/title fetch confirmed (Apple logo rendered); Free-tier lock at 3/3; drag-in/out + typing need a manual pass |
| **Phase 5** — Settings (4 tabs), LicenseManager, dual-edge Pro, configurable delays, appearance | ✅ Implemented & verified (2026-12-05) | Dual-edge verified with `MP_PRO=1`: left pocket at `{-234, 335}` (6pt left bezel, mirrored corners), right at `{1464, 335}`; refactored coordinator + per-edge instances; Settings scene wired (⌘,); License tab uses Lemon Squeezy validate API + Keychain |
| **Phase 6** — Sparkle, launch-at-login, icon, release tooling, wake re-anchor | ✅ Tooling complete; external steps pending | Sparkle 2.10 embedded (rpath + Frameworks copy in bundle script, verified launch); `SUFeedURL`/`SUPublicEDKey` are placeholders; launch-at-login via SMAppService; `Scripts/package-release.sh` (dmg + optional notarization); generated `Resources/AppIcon.icns`; wake observer re-anchors |

**Build system:** SwiftPM executable + `Scripts/build-app.sh` (assembles
`.app`, ad-hoc signs). The `claude.md` verify command works against the
package scheme, but Swift packages require a destination:

```sh
xcodebuild -scheme MagneticPockets -configuration Debug \
  -destination 'platform=macOS' build
```

(The literal command without `-destination` errors out — xcodebuild demands
it for Swift packages. Keep this adapted form as the standard verify command.)

---

## Phase 2 close-out — compliance pass (do first; small & mechanical)

1. **State management (claude.md §1):** `PocketModel` is an `ObservableObject`
   with `@Published`, observed via `@ObservedObject` — explicitly forbidden.
   Migrate to `@Observable` (Observation framework); pass it as a plain
   property; `@Bindable` only where two-way bindings appear later.
2. **Directory layout (claude.md §3, PRD §5.1):** restructure
   `Sources/MagneticPockets/` into the PRD tree — `App/` (app + delegate
   split), `Core/` (panel, controller, debug capture), `Models/` (empty until
   Phase 3), `Views/` (pocket view, magnet components), `Views/Slots/`,
   `Views/Settings/`, `Resources/Info.plist`. Update `Package.swift` path and
   `Scripts/build-app.sh`.
3. **Verification workflow:** adopt the destination-form xcodebuild command;
   `swift build` + bundle script remain the runnable-artifact path.
4. **Re-run acceptance:** Phase 1 non-activating clicks (MP_DEBUG key log),
   Phase 2 hover → slide → retract (already log-verified), interactive Pin
   test (pin on → stays open when pointer leaves; unpin → retracts).

**Exit criteria:** build zero errors / zero warnings; all four items verified;
no `ObservableObject`/`@Published`/Combine anywhere in the drawer path.

---

## Phase 3 — App Context & Persistence

**New files**

| File | Responsibility |
|---|---|
| `Models/PocketProfile.swift` | `SlotType` enum (`snippet`, `fileDrop`, `colorSwatch`, `urlStash`, `quickNote`); `PocketSlot` (`Identifiable, Codable, Equatable`); `PocketProfile` (id, name, optional `bundleID` = nil→Global, `iconName`, slots) — exactly PRD §5.2 |
| `Models/ProfileStore.swift` | `@MainActor @Observable`; load/save `~/Library/Application Support/MagneticPockets/profiles.json` with `.atomic` writes; `os.Logger(subsystem: "com.magneticpockets.app")` on every disk error; seeds defaults: **Global, VS Code, Figma, Safari** with sample slots |
| `Core/AppContextManager.swift` | `@MainActor @Observable`; observes `NSWorkspace.didActivateApplicationNotification`; ignores self; resolves profile: Pro && `autoSwitchEnabled` → `bundleID` match, else fallback Global; exposes `activeProfile`, active app name/icon |

**Edits**
- `Views/PocketView.swift` — header shows the active profile's icon + name;
  slot area renders `activeProfile.slots` (simple rows this phase, full module
  views in Phase 4); header click opens the profile switcher (manual override,
  Free + Pro). **Implemented as an inline switcher card rather than an
  `NSPopover`** — popover windows can become key, which would break the
  zero-focus-theft invariant (hard invariant takes precedence over PRD wording).
- `App/…` wiring: create `ProfileStore` + `AppContextManager` in the delegate;
  inject into the pocket view.
- License seam: a `LicenseState.isPro` stub (false) consumed by
  `AppContextManager`; replaced by the real `LicenseManager` in Phase 5.
- Replace the Phase 1 test slot with seeded profile slots (keep a seeded
  "copy timestamp" snippet in **Global** so the Phase 1 acceptance test
  survives).

**Acceptance:** switching apps cross-fades to the right profile (Pro path
stubbed off → Global); manual override works; profiles round-trip through
JSON; zero polling (event-driven only).

---

## Phase 4 — Core Slot Modules

**Status: implemented 2026-12-04.** Implementation notes / deviations:

- The slot list moved into a `ScrollView` — the note editor and add form
  exceed the panel height and were pushing the header off the panel (real bug
  caught during verification); this also gives Pro's "scrollable vertical
  list" its architecture early.
- Snippets stay Free (PRD §4.3 marks only the Hex Color module `(Pro)`;
  the feature matrix's "Code/SSH Snippets = Pro" line is read as a conflict
  resolved in favor of §4.3). The color module renders a locked state until
  Phase 5's `LicenseManager` unlocks it.
- Quick Note is the single key-focus exception: `needsPanelToBecomeKey` is now
  dynamic (controller `wantsKeyFocus`), flipped only for editor sessions; the
  debug log proves key is granted there and nowhere else.
- Categories: one color per colorSwatch slot; favicons fetched from
  `https://<host>/favicon.ico`, titles parsed from `<title>`, in-memory cache,
  graceful fallbacks.
- URL stash accepts dragged URLs and plain-text URLs, in addition to the add
  form.
- File drop-zone is a multi-file shelf (model extended with `filePaths`;
  legacy single `filePath` migrates on load). Dropped files append with
  dedupe; each is individually draggable/removable. Drag-out hands over the
  real file URL with `suggestedName` (so Finder keeps "abc.png" rather than
  the type name) and registers a redundant broad set (file-url, url, content,
  item, data, directory, folder, image, text/plain-text/utf8-plain-text,
  source-code, movie, archive, executables, concrete UTI) with
  `openInPlace: true`. Rationale: SwiftUI's drag machinery in-place-probes
  types as the drag passes over drop targets; an unregistered type yields a
  nil URL that SwiftUI force-bridges → SIGTRAP mid-drag (reproduced in
  `public.content` and then in the text types probed by the URL stash's
  former `.plainText` acceptance — the stash now advertises only
  `public.url`).
- The scripted `MP_DEBUG_CYCLE` clicks by fixed coordinates for the default
  seed layout; with a user-customized slot list the probes hit other rows
  (still exercises key-focus/retract, but the "copied" probe may not fire).

**New files** (`Views/Slots/`)

| File | Notes |
|---|---|
| `SnippetSlotView.swift` | Click → `NSPasteboard` copy + "Copied" badge `1.2s` |
| `FileDropSlotView.swift` | `.onDrop(of: [.fileURL])` in; icon/name/size; drag **out** via `NSItemProvider`; store paths / security-scoped bookmarks (no file duplication) |
| `ColorSlotView.swift` (Pro) | `NSColorSampler().show` on click; save `#RRGGBB` swatches to profile; click swatch → copy |
| `URLStashSlotView.swift` | Drag URL in / paste; async `<title>` + favicon fetch with domain/globe fallback; click opens browser; context menu copy/delete |
| `QuickNoteSlotView.swift` | Inline `TextEditor`, autosave (debounced, `.atomic` writes) |

**Edits**
- `"+ Add Slot"` inline flow inside the drawer; module picker; Free tier caps
  at 3 slots with a subtle upgrade prompt (Pro seam).
- **Key-focus nuance (critical):** `NonActivatingHostingView` currently pins
  `needsPanelToBecomeKey = false` unconditionally. Quick Note must be the one
  exception (PRD §7): make the property dynamic — a controller flag set by
  the text editor's focus state; everything else stays non-key. Re-verify the
  zero-focus-theft log afterwards (only text-editor clicks may show
  `became key`).
- Destructive actions: reversible or light confirmation (claude.md §4);
  reorder support.
- Copied/swatch micro-feedback per claude.md §4.

**Acceptance:** drag file Finder→pocket→Slack/Chrome works; snippet copy and
badge; color picker round-trip; URL stash title/favicon; note persists across
restart; free-tier limit enforced; keyboard focus only entered via text
editors.

---

## Phase 5 — Settings, Dual-Edge & Pro Gating

**New files**

| File | Responsibility |
|---|---|
| `Views/Settings/SettingsView.swift` | Native `Settings` scene, 4 tabs (General, Profiles, Appearance, License). `NSApp.activate` allowed **only** for this window (claude.md invariant) |
| `Core/LicenseManager.swift` | `@MainActor @Observable`; Lemon Squeezy REST validation (choose vendor in this phase — PRD allows Paddle too); Keychain storage; offline grace window |

**Edits**
- **General:** `SMAppService.mainApp` launch-at-login; edge choice
  Left/Right/Both; hover-delay slider 100–500ms; auto-hide slider — wire into
  `PocketController.Metrics` (make them configurable, persisted in settings
  JSON).
- **Profiles:** profile list; "Add App Profile" via `NSOpenPanel` into
  `/Applications`, reading bundle ID + icon.
- **Appearance:** glass tint/opacity (may need an overlay or
  `NSVisualEffectView` backing — flag), accent color, peek visibility.
- **License:** key entry, status, upgrade link, restore.
- **Dual-edge (Pro):** generalize `PocketController` with an `Edge` enum;
  second panel anchored to the leftmost display (`min(by: frame.minX)`) with
  mirrored corner radii; both pockets independent.
- **Pro gating:** auto-switch, unlimited slots, Pro modules, customization
  sliders.
- Menu: add **Settings** (`⌘,`) item.

**Acceptance:** settings persist and apply live; license states (active /
invalid / offline) behave; dual pockets on multi-monitor setups trigger only
on outermost edges; single-edge fallback for Free.

---

## Phase 6 — Polish & Distribution

- **Sparkle** (first and only third-party dependency, per claude.md §1):
  appcast, EdDSA keys, **Check for Updates** menu item.
- Signing/notarization: Developer ID, hardened runtime, notarize + staple,
  `.dmg` build; decide SPM-bundle vs generated Xcode project for the release
  pipeline.
- **Performance budget (PRD §7):** idle CPU 0% (event-driven only), RAM
  < 35 MB — Instruments pass.
- Edge cases: sleep/wake re-anchor, full-screen Spaces over multiple displays,
  display hot-plug, reduced-transparency/accessibility, app icon, final
  README.

---

## Remaining roadmap — Phase 1 through Phase 5 (awaiting go-ahead)

**How we'll execute:** one phase at a time. For each phase: file-by-file
plan → implementation → `xcodebuild` with zero warnings → scripted +
visual verification (focus-safety, screenshots) → short report. You approve
before the next phase starts.

Phase numbers here restart at 1 for the remaining roadmap. The PRD labels
these Phases 3–7 (its Phases 1–2 are the already-delivered baseline: edge
engine, hover/pin, non-activating panel).

### Scope corrections adopted (from the Gemini-feature verification)

- **X-Ray:** WebP encoding is checked at runtime; if the OS can't encode
  WebP, fall back to JPEG/PNG silently. Metadata stripping = re-encode.
- **Memory Trigger v1:** per-app triggers only. Per-website/document
  matching is an opt-in follow-up (needs Automation/Accessibility; not v1).
- **Cross-App Bridge v1:** manual collection (drag/paste items into the
  basket). Automatic capture of highlights/screenshots is **out of scope**
  (future opt-in; needs permissions + monitoring).
- **Loupe:** measuring uses explicit **Lock/Pin points** (one click per
  point); no automatic edge detection. Screen Recording permission required
  with graceful degradation when denied.
- **Whisper:** Record/Stop toggle (press-release), on-device recognition
  preferred; Microphone + Speech permission flow with a System Settings link.
- **File Burner safety:** burns **only its own shelf copies** (app cache) —
  never the user's original files. Free: 3 items / 1h; Pro: unlimited +
  custom TTLs + burn-after-drag.

---

### Phase 1 — Bigger, Clearer Drawer (PRD Phase 3)

**Status: ✅ Completed 2026-12-05.** Peek tab `{1462, 235, 340×520}` (8pt
visible edge); expanded `{1130, 235}`; settings-driven size 420×600 verified
via logs + capture (840×1200 px); cards render labelled Copy / Up / Down /
Delete footers with an explicit Cancel/Confirm Delete row; header Add Slot
lock (3/3) and pinned footer verified visually; xcodebuild BUILD SUCCEEDED,
0 warnings; non-activating cycle re-verified (key granted only for text
editing). Resize handles + sliders need a manual drag pass.

**What you'll see:** the pocket opens at a roomy **340×520** by default;
drag its edge to resize (300–460 wide, height never taller than the screen
minus 32pt). A clearer **8pt** peek tab. Every card shows labelled
**Copy / Move Up / Move Down / Delete** buttons; Delete asks
**Confirm / Cancel** in plain words; long text wraps instead of showing
"…". The header and a bottom action bar stay pinned while the list scrolls.

**What gets built:** dynamic drawer size in `SettingsStore` +
`MagneticPanel`/`PocketInstance` geometry; inner-edge resize handle;
`PocketView` layout at 340pt with pinned header/footer and ScrollView
(12pt spacing, 16pt padding); `SlotCard` footer buttons replacing
hover-only micro icons; `.fixedSize` / `.lineLimit(2)` wrapping.

**Done when:** zero clipped labels/buttons at default size; non-activating
clicks, hover, pin and dual-edge still verified; screenshots captured.

---

### Phase 2 — Smart X-Ray + Temporary File Burner (PRD Phase 4)

**Status: ✅ Completed 2026-12-05.** New slot types `smartXRay` and
`fileBurner`; `SmartXRayEngine` (ImageIO compress/convert with runtime WebP
probe — **this macOS cannot encode WebP, so JPEG falls back in as designed**;
metadata stripped by re-encode; PDFKit text + page extraction; text clean +
email/URL/phone extraction), `FileBurnerManager` (copy-only safety, TTL
sweep on launch + minute timer, burn-after-drag via drag load callback),
shared `FileDragProvider`, `Views/Modules/{SmartXRayView,FileBurnerView}`.
Verified: expired burner copy swept from JSON and disk while the unexpired
copy and its file were kept; X-Ray + Burner cards captured with visible
buttons and the live "burns in 30m" countdown; xcodebuild BUILD SUCCEEDED,
0 warnings. Manual pass still needed: real drops/saves into the X-Ray card,
PDF Pro flows, drag-out burn-after-drag.

**Deviations:** the X-Ray drop target accepts file URLs only (text arrives
through the visible "Paste Text" button) — advertising plain-text made
SwiftUI probe text representations on foreign file providers mid-drag,
reproducing the earlier crash class. Free/Pro split per PRD: image compress
+ text clean Free; PDF & contact extraction Pro.

**Post-Phase-2 fix (2026-12-05):** drag-out crashed repeatedly (same
SIGTRAP signature) despite broad provider type registrations. Root fix:
replaced SwiftUI `.onDrag`/NSItemProvider with an AppKit `NSDraggingSession`
(`Views/Components/FileDragHandle.swift`) for the file shelf, burner items,
and X-Ray results. The pasteboard carries `public.file-url` + `public.url` +
text, so receivers keep names and all in-pocket drop targets answer; the
handle does not accept first responder. Awaiting the user's manual
drag-out confirmation.

**What you'll see:** drop a file or messy text onto the **X-Ray** card and
pick a transform — clean text, extract emails/links/phone numbers, shrink/
convert an image (size before → after), or pull text/pages out of a PDF —
then **Copy / Drag Out / Save As / Delete**. The **Burner** is a scratch
shelf: dropped files show "Burns in 42m", can be dragged out, and delete
themselves; **Burn Now** removes them immediately.

**What gets built:** `Core/SmartXRayEngine.swift` (ImageIO compress/convert
with WebP runtime-check + JPEG/PNG fallback, metadata stripping via
re-encode; PDFKit text/page extraction; text cleaner + email/URL/phone
extractors), `Views/Modules/SmartXRayView.swift`;
`Core/FileBurnerManager.swift` (copies in `~/Library/Caches/…/Burner/`,
TTL sweep on launch/open + 1-minute timer, originals never touched),
`Views/Modules/FileBurnerView.swift`; `SlotType` gains `smartXRay` and
`fileBurner`.

**Gating:** Free = basic text clean + image compress; burner ≤3 items/1h.
Pro = PDF/batch/full suite; unlimited + 15m/1h/4h/24h + burn-after-drag.

**Done when:** image transform with before/after sizes; PDF text copy;
email/phone extraction; burner countdown + auto-delete of shelf copies
(originals untouched); zero focus theft maintained.

---

### Phase 3 — Memory Trigger + Cross-App Bridge (PRD Phase 5)

**Status: ✅ Completed 2026-12-06.** Memory Trigger: `PocketProfile.autoPeek`
(tolerant decode), `AppContextManager.triggerSource` + `triggerLabel`
("Triggered by: <App>", "Manual · <profile>", "Global fallback") shown as the
header badge, `onAutoPeekTrigger` → `PocketInstance.autoPeek()` (4s
non-activating peek; retracts unless pinned or the pointer is inside the
drawer). Profiles settings rows get an Auto-peek toggle (Pro). Verified
end-to-end with a Finder profile: log showed `auto-peek → expanded →
auto-peek ended → retracting → retracted`, and the capture showed the
"Triggered by: Finder" badge with the profile's note. Cross-App Bridge:
`SlotType.crossAppBridge`, `BridgeItem` model, `Views/Modules/CrossAppBridgeView`
(manual collection via Paste Item / file drops; per-row Copy/Up/Down/Delete
with confirm; pinned action bar with 4 format pills, Copy All, Send… to a
running app on explicit click, Clear with confirm; Free keeps 1 item, Pro a
batch). Bridge card captured with injected items. xcodebuild BUILD
SUCCEEDED, 0 warnings.

**Scope (approved):** v1 app-level triggers only (website/document matching
is a future opt-in); Bridge collection is manual — automatic highlight/
screenshot capture is explicitly out of scope.

**What you'll see:** when a chosen app becomes active, its notes/knowledge
card slides out briefly (~4s, non-activating) and the header shows
**"Triggered by: Figma"** (or "Global fallback"). The **Bridge** is a
basket: collect items while you work (drag or copy them in), reorder/copy/
delete with visible buttons, then a pinned bottom bar formats everything
(bullets / numbered / markdown / plain) and **Copy All** — optionally
**Send** (copy + bring the target app forward on your explicit click).

**What gets built:** `MemoryTriggerRule` model + resolver in
`AppContextManager` (bundle ID matching, auto-peek); trigger badge in the
header; notes/trigger editor with visible Add / Save / Done / Delete;
`BridgeItem` model + `Views/Modules/CrossAppBridgeView.swift`.

**Scope:** v1 = per-app triggers, manual bridge collection. Website/domain
matching and automatic highlight capture are **future opt-in** (permissions
required; explicitly not in this phase).

**Gating:** Free = manual profiles + single-item copy. Pro = automatic
triggers + auto-peek + multi-item batches.

**Done when:** app switch pops the right notes with the badge; Bridge
formats and copies a reordered batch; no polling; focus safety kept.

---

### Phase 4 — Whisper Drop + Live Screen Loupe & Ruler (PRD Phase 6)

**Status: ✅ Completed 2026-12-06.** Whisper Drop: `Core/WhisperDropEngine`
(AVAudioEngine + SFSpeechRecognizer, on-device preferred; Microphone + Speech
permission flow with System Settings deep links; live editable transcript;
Free 20s clips & 3/day via a persisted daily counter, auto-stop at 20s; Pro
unlimited + Clean Paragraph / Bullet Points / Quick Reply presets; Copy /
Drag Text / Save to Slot / Delete; text drag uses the AppKit handle with a
temp .txt carrying the transcript; stops when the pocket collapses). Screen
Loupe: `Core/ScreenLoupeEngine` (event-driven capture around the cursor via
the shared dlsym screen grabber; live X/Y + hex for all tiers; Pro 2×–8×
canvas + Pin A/B measuring dx/dy/diagonal; Screen Recording permission gate
with Settings deep link; stops on collapse). Info.plist usage strings added
(bundle verified). Layout hardened for narrow drawers (visible labels).
xcodebuild BUILD SUCCEEDED, 0 warnings. Manual TCC pass still required:
grant mic/speech/screen-recording and verify live behavior.

**What you'll see:** press **Record**, speak, press **Stop** → clean,
punctuated text with **Copy / Drag / Save to Slot / Delete** (style presets
on Pro). The **Loupe** shows a live 2×–8× magnified view with cursor
coordinates and hex color; press **Pin** at two points to measure
dx / dy / diagonal distance, then Copy or Reset.

**What gets built:** `Core/WhisperDropEngine.swift` (AVAudioEngine +
SFSpeechRecognizer, on-device preferred; Microphone + Speech permission
flow incl. System Settings deep link; Info.plist usage strings) +
`Views/Modules/WhisperDropView.swift`; `Core/ScreenLoupeEngine.swift`
(ScreenCaptureKit / window-server sampling; Screen Recording permission
flow with graceful degradation) + `Views/Modules/ScreenLoupeView.swift`.

**Gating:** Free = 20s clips / 3 per day; basic pixel + color readout.
Pro = unlimited + style presets; full measuring.

**Done when:** denied permissions handled gracefully; transcript becomes
clean text; loupe measures between pinned points; audio/capture torn down
cleanly on close and quit.

---

### Monetization update — made completely free (2026-12-06)

Per the owner's decision, MagneticPockets is now **entirely free** with an
optional Buy Me a Coffee tip link; this **supersedes the PRD's freemium
matrix** (§3, monetization line) and the Phase 5 gating described below.

Implementation: `LicenseManager` is reduced to an always-active seam
(`isProActive == true`), so every existing gate call site (slot limits, both
edges, tools, appearance/timing controls) unlocks without touching feature
code; the `MP_PRO` override was removed; `LicenseSettingsView` was deleted
and replaced by `Views/Settings/SupportSettingsView` (Settings → Support:
"free" card with a yellow **Buy Me a Coffee** button, handle placeholder
`magneticpockets`). Verified with captured Settings screenshots: the Support
tab renders, and every Appearance control (glass slider, accent picker,
peek toggle) is enabled — no greyed-out tabs. Debug additions:
`MP_OPEN_SETTINGS` + `MP_SETTINGS_TAB` harness window for tab captures.

### Phase 5 — Features Settings, Free/Pro & Release Finish (PRD Phase 7)

**Status: ✅ Completed 2026-12-06 — the roadmap is complete.** New
`FeaturesSettingsView` tab: per-tool availability toggles (hidden tools are
filtered out of the Add Slot picker via `AppSettings.disabledTools`), burner
lifetime + burn-after-drag (moved out of General), and a Permissions section
(Microphone / Speech / Screen Recording status with direct Settings links and
a Refresh button). Free/Pro sweep: hover/auto-hide timing, accent, glass
thickness and peek-tab visibility are now Pro-gated with visible hints;
drawer sizing and edge choice remain Free; Both edges, unlimited slots,
auto-switch/auto-peek, X-Ray PDF/extraction, burner limits, Whisper limits,
Bridge batch and Loupe zoom/measure stay gated as built. Release finish:
`Scripts/package-release.sh` now uses the modern diskutil image API via a
staging folder (root contains `MagneticPockets.app` with embedded
Sparkle.framework) — produced `build/MagneticPockets-0.1.0.dmg` (1.9 MB,
ad-hoc signed); notarization skips with instructions until
`CODESIGN_IDENTITY`/`NOTARY_PROFILE` are provided. Final cycle: expand →
safe-skip click → retract; xcodebuild BUILD SUCCEEDED, 0 warnings.

**Remaining external steps:** real Sparkle feed/EdDSA key, Developer ID
signing + notarization credentials, Buy Me a Coffee handle in
`SupportSettingsView.swift`, and the manual TCC pass (mic/speech/screen recording).

---

### Post-Roadmap — Modular UI, Monochrome HUD & Dynamic Island Motion (2026-12-08)

**Status: ✅ Completed 2026-12-08.**

- **Free-for-everyone cleanup:** `LicenseManager.isProActive` now always returns
  `true`; stale Pro-gate copy was removed from `PocketView` (`profileSwitcher`)
  and `FeaturesSettingsView`, and `AddSlotView` saves `.colorSwatch` directly.
- **Monochromatic Dark HUD Palette:** Replaced multi-color module tints and
  bright accents with a distraction-free monochromatic palette across
  `PocketView`, `SlotCard`, `AddSlotView`, `SlotTypeUI`, and
  `FeaturesSettingsView`:
  - `PocketView`: deep charcoal HUD scrim (`0.58 + glassLevel * 0.28`) behind
    translucent material with `.preferredColorScheme(.dark)` and a specular
    `LinearGradient` hairline, keeping text and icons crisp over any wallpaper.
  - `SlotCard`: elevated `Color.white.opacity(0.06/0.095)` card surface,
    monochrome hierarchical icon badge, neutral `Copied` / `Confirm Delete`
    states, and `Color.white.opacity(0.26)` hover border.
  - `AddSlotView`: 2-column `LazyVGrid` module catalog with monochrome icon
    badges, 1-line descriptions, and permission pills (`Mic + Speech`,
    `Screen Recording`).
  - `FeaturesSettingsView`: modular rows with monochrome icon badges,
    descriptions, and permission pills.
- **Footer & Peek Polish (`PocketView.swift`):** Collapsed `8×112pt` bezel pill
  monochrome activity indicator (when pinned or File Burner items are active),
  profile switcher hover/active highlights, and pinned footer `"Copied <title>"`
  status pill + active burner count badge.
- **Dynamic Island-Style Morph & Trackpad Haptics (`PocketInstance.swift`,
  `PocketView.swift`):** `MagneticPanel` remains anchored at `expandedFrame`
  with `ignoresMouseEvents = !expanded` (click-through when collapsed) so
  SwiftUI morphs the glass silhouette in-place between an `8×112pt` bezel pill
  and the `340×520pt` drawer (`.spring(response: 0.36, dampingFraction: 0.82)`
  open / `.spring(response: 0.26, dampingFraction: 0.88)` close, with blur +
  edge-anchored scale reveal). `NSHapticFeedbackManager.defaultPerformer` fires
  `.alignment` on expand/pin and `.levelChange` on collapse.
- **Verified:** `Scripts/build-app.sh` (`build/MagneticPockets.app`).

---

### Post-Roadmap — Full Settings Control, Monochrome Cleanup & JSON Backup (2026-12-08)

**Status: ✅ Completed 2026-12-08.**

- **Monochrome & UI Bug Sweep:**
  - Removed leftover green/orange/accent tints in `SnippetSlotView`,
    `ColorSlotView`, `FileDropSlotView`, `URLStashSlotView`, `SmartXRayView`,
    `CrossAppBridgeView`, `FileBurnerView`, `ScreenLoupeView`, `WhisperDropView`,
    and `SettingsView`.
  - Removed the dead `Accent color` picker from `AppearanceSettingsView` and
    duplicate top-right module icons from `SmartXRayView` and `ScreenLoupeView`.
  - Aligned `PocketInstance.isInTriggerZone(_:)` with the configured collapsed
    bezel pill height (`+6pt` pad) and fixed `FileDropSlotView`'s trailing
    `FileDragHandle` layout and `.fixedSize` wrapping on slot subtitles.
- **Full User Control in Settings (`AppSettings`, `SettingsView`,
  `FeaturesSettingsView`, `ProfilesSettingsView`):**
  - **General:** automatic Sparkle update checks + `Check Now…`, vertical
    alignment (`Top / Center / Bottom`), edge trigger strip (`2–10pt`), retract
    margin (`12–48pt`), Memory Trigger peek duration (`2–8s`), animation style
    (`Dynamic Spring / Snappy / Reduced Motion`), and trackpad haptics toggle.
  - **Appearance:** pocket theme (`Dark HUD / System / Light`), collapsed pill
    width (`6–12pt`) & height (`60–180pt`), pill activity indicator toggle, and
    card module-badge density toggle.
  - **Features:** all 10 modules toggleable, per-module defaults (X-Ray format
    & JPEG quality, Whisper preset, Bridge format, Loupe zoom), and File Burner
    cache size + `Burn All Copies Now`.
  - **Profiles & Data:** inline Rename, Duplicate, **Export JSON…** /
    **Import JSON…** (`MagneticPocketsBackup` + legacy profile array support),
    **Open Data Folder**, and **Reset Defaults…**.
- **Verified:** `Scripts/build-app.sh` (`Build complete! (13.69 secs)`).

**What you'll see:** Settings gains a **Features** tab (turn tools on/off,
burner timers, permission status, trigger overview) with the same visible
button rules. Free/Pro limits apply to all six tools. A signed, notarized
`.dmg` is produced for release.

**What gets built:** Features tab; enforcement matrix for every tool;
distribution finish — replace Sparkle's `SUFeedURL`/`SUPublicEDKey`
placeholders, generate the appcast, and notarize via
`Scripts/package-release.sh` with your credentials.

**Done when:** the Free/Pro matrix is enforced everywhere; the notarized
installer builds; docs and the roadmap are updated.

---

### Approval checklist before Phase 1 starts

1. Keep the current five slot types **and add** the six new tools.
2. Burner deletes **only its own copies** — never originals.
3. Bridge = manual collection; **Send** activates the target app only on
   your explicit click (default Copy All).
4. Approve the new **340×520** resizable drawer.
5. Say "start Phase 1".

## Open items (post-Phase 6, updated 2026-12-09)

1. **Finish the de-licensing refactor (blocks a green build):** clean the
   remaining stale gating references listed under "Current build status"
   below, then re-run `swift build`, the `xcodebuild` verify command, and the
   scripted cycle.
2. **Wire per-module defaults:** Settings → Features exposes them; module
   views still need to consume them (X-Ray format/quality, Whisper preset,
   Bridge format, Loupe zoom).
3. **Memory footprint:** idle RSS ≈ 90 MB vs the PRD's 35 MB target (idle CPU
   is 0% ✓). Needs an Instruments pass before shipping.
4. **Release credentials:** replace Sparkle placeholders (`SUFeedURL`,
   `SUPublicEDKey`), set `CODESIGN_IDENTITY` / `NOTARY_PROFILE`, run
   `Scripts/package-release.sh`, publish the notarized `.dmg`.
5. **Manual pass still needed:** Microphone/Speech (Whisper) and Screen
   Recording (Loupe) TCC checks, file drag-out to Finder (name preservation
   and no-crash), Quick Note typing with a real keyboard. (The Buy Me a
   Coffee handle is set: `iamrakesh1m`.)

## Post-roadmap updates (2026-12-08 → 2026-12-09)

### Licensing fully removed (supersedes the freemium model entirely)

- `LicenseManager` deleted; `PocketController.start(store:context:settings:)`,
  `AppContextManager` (no `isProActive` / `canAddSlot` / `freeSlotLimit`),
  `FileBurnerManager` (no `isPro` / `freeItemLimit`), and
  `WhisperDropEngine` (`init()` only) were de-licensed. Settings has no
  License tab; **Support** carries the Buy Me a Coffee link (handle:
  `iamrakesh1m`). No limits remain: unlimited slots, both edges, every tool.
- The migration is landing across views right now — see "Current build
  status" below.

### UX fixes (2026-12-08)

- **Whisper continuous sessions:** recognition segments are chained —
  partials commit on `isFinal`/error, a fresh segment restarts with capped
  backoff, and the audio tap appends through a lock-protected `RequestBox`.
  The transcript accumulates without resetting until **Stop**.
- **Record Again:** `continueRecording()` seeds `committedText` from the
  current (possibly edited) transcript so new speech appends; only fresh
  sessions increment counters. Failure UI offers **Keep Transcript** /
  **Discard** (`dismissFailure()`), so dictated text is never lost.
- **One-tap Add Slot:** tapping a module in the 2-column catalog grid adds a
  ready-to-use card with a default title; only Snippet/Link open a
  content-only form (snippet title from first line, link title from host).
- **Screen Loupe auto-pin:** a successful Start calls
  `instance.pinForLoupe()` so coordinates/hex/measure stay visible while the
  cursor roams; Stop / capture failure / collapse release exactly that pin
  (`unpinForLoupe`, `isLoupePinned`). Manual pins are preserved and
  `togglePinned()` takes ownership.

### Vorssaint-style UI & expanded settings

- Redesigned catalog (`Views/Components/SlotTypeUI.swift`: display names,
  summaries, icons, permission badges) and module cards; dark HUD shell.
- `AppSettings` grew: vertical alignment (Top/Center/Bottom), theme mode
  (Dark HUD / System / Light), animation style (Dynamic Spring / Snappy /
  Reduced), haptics toggle, edge-trigger strip and retract margins, Memory
  Trigger peek duration, customizable bezel pill (visibility, 6–12 pt width,
  60–180 pt height, activity indicator), module header badges, and
  per-module defaults (X-Ray format + JPEG quality, Whisper preset, Bridge
  format, Loupe zoom) surfaced in Settings → Features.
- Settings window: 520×480; General adds Sparkle auto-check +
  **Check Now…** (`UpdateController.automaticallyChecksForUpdates`).

### Data management

- Profiles tab: rename, duplicate, auto-peek toggles, **Export JSON…** /
  **Import JSON…** (versioned backup containing settings + profiles;
  profiles-only files also accepted), **Open Data Folder**, and
  **Reset Defaults…** (resets settings and profiles, with confirmation).
  Stores gained `replaceAll(with:)` / `resetToDefaults()`.

### Current build status — refactor in flight (2026-12-09)

`swift build` is currently **red** while views finish de-gating. Remaining
compile errors observed:

- `SmartXRayView` — stale `showProHint` references (the gating state was
  removed).
- `PocketView` — `AddSlotView` call signature mismatch (extra/missing
  arguments incl. `onClose`) and an extra `isPro` argument passed to a
  module view.
- `WhisperDropView` — still calls `WhisperDropEngine(isPro:)`, removed.
- `FileBurnerView` — `isPro` / `freeItemLimit` references (may already be
  cleaned).
- `AppDelegate` — legacy `license` reference in the `AppContextManager`
  initializer (verify).

Docs (README) now describe the intended end state above. Reconcile the
remaining view call sites and re-run the build + scripted cycle before
claiming a green build again.

## Cross-cutting rules (apply in every phase)

1. `@MainActor` on every controller/store/manager; monitors & notification
   callbacks dispatched safely to the main actor (current code uses
   `MainActor.assumeIsolated` — in line with claude.md's intent; `os.Logger`
   replaces ad-hoc logging from Phase 3).
2. Event-driven only — no `Timer.scheduledTimer`, no `Task.sleep` polling.
   (Dwell timers are one-shot `DispatchWorkItem`s, which the rules permit.)
3. Never `NSApp.activate` for the drawer; Settings window is the only
   exception.
4. Preserve Phase 1 (zero focus theft) and Phase 2 (peek/slide/pin) after
   **every** phase; re-run the MP_DEBUG verification.
5. One phase at a time: plan → implement → xcodebuild (destination form) →
   interactive verification → report. `README.md` and this plan's status
   table updated at each close-out.

## Open decisions (resolve before the phase that needs them)

| Decision | Needed by |
|---|---|
| Final bundle ID (currently placeholder `dev.magneticpockets.MagneticPockets`) | Before release |
| Distribution pipeline: SPM bundle vs generated `.xcodeproj` (signing/notarization) | Release |
