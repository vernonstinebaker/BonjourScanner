# Issues Log — BonjourScanner

Tracking bugs, visual flaws, accessibility gaps, and polish items discovered across 5+ QA rounds.

## Round 1 — 2026-12-29

### Fixed in Round 1
- **[BUG-R1-01] Critical Release-mode Bonjour browser deallocation (`AppModel.swift:59`):** `AppModel.init` passed an ephemeral `BonjourBrowser()` into `BonjourService`, whose handle closures held `[weak self]`. In optimized Release builds the browser was immediately deallocated before discovery could start. Fixed by retaining `private let bonjourBrowser: BonjourBrowser` on `AppModel`.
- **[BUG-R1-02] Release compile error under `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` (`ServiceChipColor.swift:34`):** `chipColorRules` was implicitly `@MainActor` while referenced from `nonisolated public func serviceChipColor(for:)`. Marked `nonisolated private let chipColorRules`.
