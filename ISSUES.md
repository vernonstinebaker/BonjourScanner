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
