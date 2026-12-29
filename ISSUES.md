# Issues Log — BonjourScanner

Tracking bugs, visual flaws, accessibility gaps, and polish items discovered across 5+ QA rounds.

## Round 1 — 2026-12-29

### Fixed in Round 1
- **[BUG-R1-01] Critical Release-mode Bonjour browser deallocation (`AppModel.swift:59`):** `AppModel.init` passed an ephemeral `BonjourBrowser()` into `BonjourService`, whose handle closures held `[weak self]`. In optimized Release builds the browser was immediately deallocated before discovery could start. Fixed by retaining `private let bonjourBrowser: BonjourBrowser` on `AppModel`.
- **[BUG-R1-02] Release compile error under `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` (`ServiceChipColor.swift:34`):** `chipColorRules` was implicitly `@MainActor` while referenced from `nonisolated public func serviceChipColor(for:)`. Marked `nonisolated private let chipColorRules`.

### Findings from Round 1 Screenshots (Fixed in Round 2)
- **[UX-R1-03]** Empty right detail pane ("Select a Device") on macOS/regular-width launch -> auto-select `filteredKeys.first` when selection is nil or disappears.
- **[UX-R1-04]** `living-room-tv` rendered raw `:49152` badge -> added `_mediaremotetv._tcp` ("Media Remote") and `_adisk._tcp` ("Time Machine") to `ServiceNameFormatter` with unit tests.
- **[UX-R1-05]** Duplicate "No Devices in Session" empty state in both sidebar and detail panes of `NavigationSplitView` -> show compact hint in sidebar and full `ContentUnavailableView` in detail pane.
- **[UX-R1-06]** `DEMO` status badge used emerald/gray tint instead of `.orange` matching the orange demo dot -> fixed tint logic in `DiscoveryStatusHeader`.
- **[UX-R1-07]** `Type`/`Vendor` filter pills had inconsistent height vs `All`/`Online`/`Offline` pills -> unified `.frame(minHeight: 28)` and padding across all pills.
- **[UX-R1-08]** macOS toolbar lacked tooltips and detail title stayed `"BonjourScanner"` -> added `.help(...)` tooltips with shortcut hints and moved `.navigationTitle` to detail pane.
- **[A11Y-R1-09]** White text on luminous Dark-mode emerald (`#10D995`) selected pill had suboptimal contrast -> added adaptive `AppTheme.onAccent` (dark ink in Dark mode, white ink in Light mode).
- **[UX-R1-10]** iOS 27 floating glass search bar overlapped bottom of scrolled device cards -> added `.padding(.bottom, isCompact ? 80 : 12)` on iOS list scroll content.
- **[QA-R1-11]** Added `--demo-appearance light|dark` and `--demo-settings [general|diagnostics|storage|about]` launch args for deterministic Light/Dark/Settings/About screenshot verification without modifying host appearance.

## Round 2 — 2026-12-29
- Verified `make lint` (0/46 violations, 0/46 format diffs), `swift test` (61/61 pass), macOS & iOS Release builds (0 Swift warnings), `CODESIGN OK`, version `2026.12.29 (2026122903, 0ddc91e)`.
- Inspected Round 2 `ios-main-light.png` and `ios-main-dark.png`: `Media Remote` label, orange `DEMO` badge, uniform filter pills, and dark-mode `All` pill contrast all verified.
- **[BUG-R2-01]** A/B test proved calling `NSApp?.appearance` in `App.init()` / `.preferredColorScheme` on macOS prevented `WindowGroup` from creating a window (`0` content windows). Fixed by applying `NSApp.appearance` only inside `.task`/`.onAppear`.
- **[QA-R2-02]** `ipad-main-dark.png` captured the iPad Home Screen before launch finished and revealed the missing AppIcon.

## Round 3 — Apple Designer Critique (10 Weakest Details)
1. Blank AppIcon on iOS/iPadOS/macOS -> **Fixed:** generated crisp emerald-radar `AppIcon.appiconset` (iOS light/dark/tinted 1024px + macOS 16–1024px).
2. Secondary IP addresses hidden on device cards -> **Fixed:** added `+N` IP count badge on `DeviceCardView`.
3. `DeviceDetailHeaderView` showed bare MAC with no label or copy action -> **Fixed:** added `MAC` micro-label + copy button with checkmark feedback.
4. `DeviceCardView` lacked hover feedback on macOS -> **Fixed:** subtle accent hover border on unselected cards.
5. `DeviceDetailIPsSection` copy button gave no confirmation -> **Fixed:** emerald checkmark for 1.2s after copy.
6. `SettingsDiagnosticsSection` `Copy Logs` gave no confirmation -> **Fixed:** `Copied` label + checkmark for 1.2s.
7. `DeviceDetailDiscoverySection` `Last Seen` showed only absolute timestamp -> **Fixed:** appended relative age (e.g., `2 min ago`).
8. `macOS` state restoration after force-kill suppressed window reopen -> capture harness uses `open -F` + `osascript quit`.
9. `iPad Pro 13-inch` capture waited only 3s after boot -> capture harness now waits until app foregrounds before shooting.
10. Compact iPhone floating search bar sits close to scrolled bottom card -> verified `.padding(.bottom, 80)` ensures full scroll clearance.

## Round 4 — First-Time User Critique & Polish — 2026-12-29
- **[BUG-R3-01]** `loadSyntheticFixtures` / `enableEmptyDemoMode` called `cancelSubnetScan()` / `stopDiscovery()`, whose async log entries overwrote the 7 synthetic sample logs in Diagnostics -> removed redundant cancel/stop calls before starting demo mode and added `LoggingService.Logger.replaceLogs(_:)` so `setDebugLogs` keeps UI and logger actor in sync.
- **[BUG-R3-02]** macOS Settings sidebar `VERSION` footer truncated the full stamp (`2026.12.29 (2026122904, 33a7…`) -> switched sidebar footer to concise `YYYY.M.D · <commit>` with full stamp `.help(...)` tooltip (full stamp remains prominently displayed inside About).
- **[BUG-R3-03]** `DeviceDetailServicesSection` rendered `AirPlay :7,000` with a locale comma because `Text(":\(service.port)")` uses `LocalizedStringKey` interpolation -> changed to `Text(verbatim: ":\(service.port)")`.
- **[QA-R3-04]** `ipad-main-dark.png` showed the Home Screen during cold boot (revealed the new emerald-radar AppIcon renders cleanly on both Home Screen and Dock!). Recapturing with a post-launch wait so the actual iPad `NavigationSplitView` is verified.

## Round 5 — Clean Verification Pass — 2026-12-29
- Visually verified all Round 4 screenshots (`macos-main-light.png`, `macos-main-dark.png`, `macos-settings-about-dark.png`, `macos-settings-diagnostics-dark.png`, `ipad-main-dark.png`, `ios-main-light.png`, `ios-main-dark.png`, `macos-empty-dark.png`).
- Confirmed: `AirPlay :7000` (no comma), `Media Remote`, `Time Machine`, `+1` multi-IP badge, `MAC` copy chip, `2026.12.29 · f09c064` sidebar footer (untruncated), full version stamp in About, `RECENT LOGS (7)` in Diagnostics, crisp emerald-radar AppIcon on iPad Home Screen and Dock, clean single empty state.
- Zero functional bugs or embarrassing visual flaws remaining.

## Post-Deploy Device Validation — 2026-12-29
- **[BUG-IOS-01] Missing `NSBonjourServices` in built iOS `Info.plist`:** `INFOPLIST_KEY_NSBonjourServices` is ignored by Xcode when `GENERATE_INFOPLIST_FILE = YES`, causing iOS 14+ to deny `NetServiceBrowser` searches (`-72008`). Fixed by adding partial `BonjourScanner/Info.plist` with all 22 service types (no trailing dots), setting `INFOPLIST_FILE = BonjourScanner/Info.plist`, unsetting `INFOPLIST_KEY_NSBonjourServices`, and excluding `Info.plist` from synchronized folder Copy Bundle Resources via `xcodeproj`. Covered by `InfoPlistBonjourServicesTests`.
- **[BUG-IOS-02] Stuck `isPaused` and single-consumer `AsyncStream` termination on restart:** `BonjourService.stopDiscovery()` permanently set `isPaused = true` and cancelled `eventsTask`, which terminated the single-consumer `AsyncStream` across stop/start/restart; `AppModel.performRefresh()` also never restarted stopped browsers. Fixed by resetting `isPaused = false` in `startDiscovery()`, keeping `eventsTask` alive across stop/start/restart (ignoring `.found`/`.removed` while paused), adding `BonjourBrowser.restart()` / `BonjourService.restartDiscovery()`, and calling `restartDiscovery()` on refresh. Covered by `BonjourRestartTests`.
- **[BUG-IOS-03] iPad crash on device tap (`EXC_BREAKPOINT` in `AppTheme.accent.getter`):** Device crash log (`BonjourScanner-2026-12-29-180842.ips` on `vdsiPadMini`) showed SwiftUI's background render thread (`ViewGraphRootValueUpdater.renderAsync`) calling `UIDynamicProviderColor._resolvedColorWithTraitCollection:` → `AppTheme.accent` closure → `_swift_task_checkIsolatedSwift` → `_dispatch_assert_queue_fail` because `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` isolated `AppTheme` and its dynamic `UIColor`/`NSColor` closures to `@MainActor`. Fixed by marking `nonisolated enum AppTheme` and caching `accent` / `onAccent` as `static let`. Covered by detached-thread regression test `AppThemeTests`.
