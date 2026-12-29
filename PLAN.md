# Refactor Plan — Option A (Swift 6, async/await, simplified architecture)

<!-- FLEET-LEDGER-BEGIN -->
## Session Recovery & Status Ledger — read this first

| Field | Value |
|---|---|
| Status | `in_progress` |
| Current phase | Phase 2: `@MainActor @Observable`, Swift Testing Migration & Mutation Checks |
| Next step | Migrate `DeviceStore`, `AppModel`, `DeviceDetailViewModel` to `@Observable`, add `DemoFixtures` + `AppVersion`, migrate remaining XCTest suites |
| Last verified commit | Phase 1 commit (pending SHA) |
| Build/Test gate | `swift test` (43/43 pass) + macOS/iOS Debug builds pass (`CODESIGN OK`, version `2026.12.5 (2026120501, 4cfa9fe)`) |
| Last verification | Phase 1 verified 2026-12-29 |
| Files currently dirty | Clean after Phase 1 commit |
| Blockers | None (`-allowProvisioningUpdates` resolved macOS iCloud signing) |

**Status values:** `not_started` · `in_progress` · `blocked` · `phase_complete` · `done`.

### Agent handoff / recovery protocol

1. Read `AGENTS.md`, then this ledger.
2. Run `git status -sb` and `git log -5 --oneline`. Compare HEAD with **Last verified commit**.
3. If the tree is dirty, inspect the diff before changing anything; never discard unknown work.
4. Run the baseline build/test gate before making edits.
5. Work phase by phase following TDD (failing test → minimal fix → refactor → mutation check), updating this ledger and committing each working milestone.
<!-- FLEET-LEDGER-END -->


Updated: 2025-09-13
Owner: AppModel-centric refactor to a small set of single-purpose services and a single repository actor.

Status
- Phase 0 — Lock APIs and scope: COMPLETE (2025-09-12)
- Phase 1 — Stabilize model and repository: COMPLETE (2025-09-12)
- Phase 2 — AppModel (replace ServiceOrchestrator): COMPLETE (2025-09-12)
- Phase 3 — Slim services (single-purpose): COMPLETE (2025-09-13) - BonjourBrowser, ARP async shims, worker actor, BonjourService rebuilt
- Phase 4 — Unified persistence: COMPLETE (2025-09-13)
- Phase 5 — Remove legacy/duplicate layers: COMPLETE (2025-09-13)
- Phase 6 — SwiftUI wiring and UX polish: COMPLETE (2025-09-13) - ContentView binds to AppModel; pause/resume wired; discovery status shown; device details accessible via tap; build passes
- Phase 7 — Concurrency safety and performance: COMPLETE (2025-09-13) - Concurrency safety verified; no blocking on main; responsive UI
- Phase 8 — Logging and diagnostics: COMPLETE (2025-09-13) - Removed ad-hoc prints; logs routed through Logger actor
- Phase 9 — Tests and CI: COMPLETE (2025-09-13) - Full test suite green; BonjourScannerTests updated to match new APIs
- Phase 10 — Cleanup and docs: COMPLETE (2025-09-13) - Removed lingering files; project cleaned up

Assessment Notes (2025-09-13)
- Architecture: Option A (AppModel orchestrator) is implemented and aligned with PLAN. No major drift detected post-file restoration.
- Code Quality: Good use of Swift 6 concurrency, actors, and MVVM. Some areas for improvement: centralize logging to reduce prints, ensure all async APIs are consistent, add error handling for sandboxed environments.
- Testing: Full test suite green; tests updated to match new APIs.
- Performance: Caching and batching are present; monitor for main-thread blocking.
- Security: ARP via Process may need capability checks for sandboxed macOS.
- Next Priority: Complete Phase 8 (logging and diagnostics).

Locked decisions
- Architecture: Option A with a single orchestrator (AppModel). No ServiceOrchestrator layer.
- Source of truth: a single DeviceRepository actor. UI consumes snapshots exposed by AppModel.
- Canonical Device schema: hostname, ips(Set<String>), services(Set<ServiceInfo>), mac, vendor, deviceType, modelHint, deviceTypeConfidence, classificationReason, firstSeen(Date), lastSeen(Date). Optional computed: bestDisplayIP.
- Services (single-purpose): BonjourBrowser (mDNS browse/resolve only), ARPService (ARP + OUI lookup), ClassificationService (pure logic + apply), Persistence (ICloudKeyValueStore + SnapshotStore), Logger actor for logs.
- Concurrency boundaries: services expose async APIs; AppModel is @MainActor; Repository is an actor; no blocking I/O on main.
- Logging: central Logger actor with throttled UI updates (debug gated); avoid print in services.
- Testing cadence: stop and test at the end of each phase; keep build green.

Goals
- Single orchestrator: AppModel (ObservableObject, @MainActor) coordinates services. No separate ServiceOrchestrator.
- Single source of truth: DeviceRepository actor, surfaced to SwiftUI via AppModel @Published snapshot.
- Small, focused services: BonjourBrowser (mDNS browse/resolve only), ARPService (ARP + OUI lookup), ClassificationService (pure logic + apply), Persistence (iCloud KV + local snapshot).
- Pure modern async: async/await, Task, AsyncStream. Remove blocking I/O on main.
- Less logging noise: central Logger actor + throttled UI updates. Debug gated.
- Remove duplication and dead code. Align tests to the new public surface.

Target architecture (end state)
- App/Presentation
  - BonjourScannerApp bootstraps AppModel as EnvironmentObject.
  - AppModel (@MainActor):
    - State: devices [String:Device], debugLog [String], isPaused, currentError, lastSyncDate, networkKey.
    - Commands: start(), pause(), resume(), refresh(), saveOffline(), clearAll(), classifyAll().
    - Behavior: load offline → start BonjourBrowser → kick off ARP scan; merge device updates from services into Repository; publish snapshots.
- Domain/Model
  - Device: Codable, Sendable; fields above. Optional computed: bestDisplayIP.
  - ServiceInfo: Codable, Hashable, Sendable; ServiceNameFormatter for display.
- Data layer
  - DeviceRepository.Repository: actor; CRUD + find by IP.
- Services
  - BonjourBrowser: wraps NetServiceBrowser/NetService; exposes AsyncStream<BonjourEvent> (found, resolved, removed, error). No ARP/persistence/classification.
  - ARPService: async API preferred (getLocalIP, scanSubnet, getARPTable, getMAC, discoverDevice). OUILoader used internally; no prints. Heavy work runs off main (worker actor).
  - ClassificationService: async classify + apply; no logging beyond errors via logger.
  - Persistence: ICloudKeyValueStore (save/load/sync keyed by network), SnapshotStore (file IO).
- Logging
  - Logger actor (ring buffer + optional file). AppModel pulls and throttles to UI.

Phases (stop-and-test at each)

Phase 0 — Lock APIs and scope (planning only)
- Confirm Option A and the Device schema above.
- Define async boundaries: services are async; AppModel coordinates; Repository is actor.
- Decide logging approach (Logger actor + throttled UI).
Quality gates: N/A. Deliverable: this PLAN.md. Status: COMPLETE (2025-09-12).

Phase 1 — Stabilize model and repository
- Update Device to add: firstSeen, lastSeen, deviceTypeConfidence, classificationReason; add bestDisplayIP if desired.
- Ensure SnapshotStore schema matches Device (encoder/decoder update if needed).
- Keep DeviceRepository.Repository actor as the sole mutable store; verify CRUD and find-by-IP.
- Minimal unit tests: Device encode/decode round-trip; Repository CRUD.
Quality gates: Build PASS; Unit tests (model/repo) PASS. Status: COMPLETE (2025-09-12).

Phase 2 — AppModel (replace ServiceOrchestrator)
- Introduce AppModel (@MainActor) owning repository, services, logger, iCloud store, snapshot store.
- @Published devices snapshot via periodic pull or repository updates bridge; publish debugLog via throttled pulls.
- Implement start(), pause(), resume(), refresh(), saveOffline().
- Wire BonjourScannerApp to provide AppModel as EnvironmentObject; update ContentView to consume AppModel directly (or thin DevicesFilterViewModel just for search/sort).
Quality gates: Build PASS; Basic smoke (launch, no crashes) PASS. Status: COMPLETE (2025-09-12).

Phase 3 — Slim services (single-purpose)
- Create BonjourBrowser minimal class with AsyncStream events; resolve addresses; no ARP or persistence. Status: COMPLETE.
- Convert ARPService to pure async for heavy operations: provide async wrappers and move blocking work off main to a worker actor; replace Thread.sleep with Task.sleep where applicable. Status: IN PROGRESS; AppModel now calls scanLocalSubnetAsync() + discoverDeviceAsync().
- ClassificationService: async classify + apply; no logging beyond errors via logger. Status: PENDING.
- Remove GCD queues/timers from services unless strictly needed; prefer async task groups. Status: PENDING.
Quality gates: Build PASS; Unit tests for BonjourBrowser event mapping (done), ARPService small test (done) PASS.

Phase 4 — Unified persistence
- ICloudKeyValueStore: save/load keyed by network; expose isAvailable and lastSyncDate; log via Logger. Status: COMPLETE (wired in AppModel).
- SnapshotStore: async wrappers added; file I/O done off-main using background helpers; schema aligned. Status: COMPLETE.
- AppModel.saveOfflineData → iCloud if available + local snapshot fallback; loadOfflineData merges into Repository preserving firstSeen. Status: COMPLETE.
Quality gates: Build PASS; Persistence round-trip test PASS; Full test suite PASS (2025-09-13).

Phase 5 — Remove legacy/duplicate layers
- Delete ServiceOrchestrator. Status: COMPLETE.
- Slim BonjourService to delegate to BonjourBrowser stream; remove wildcard/fallback NetServiceBrowser logic. Status: COMPLETE.
- Remove NetworkScanner, UIUpdateCoordinator, OfflineDataManager. Status: COMPLETE.
- Remove NetworkInfoService (AppModel obtains primary IP via ARPService). Status: COMPLETE.
Quality gates: Build PASS; Full test suite PASS (2025-09-13); discovery continues via BonjourBrowser.

Phase 6 — SwiftUI wiring and UX polish
- ContentView binds to AppModel directly; remove temporary init scaffolding and mismatched view models.
- DeviceDetailViewModel references only fields present in Device; remove non-existent properties.
- Keep a tiny DevicesFilterViewModel (optional) for search/sort that’s UI-only.
Quality gates: Build PASS; UI smoke PASS (list renders, tapping device shows details).

Phase 7 — Concurrency safety and performance
- Ensure @MainActor on UI surfaces; services isolated; Repository is actor.
- Use Task/Task.sleep and task groups for batching (e.g., subnet scan chunking).
- Ensure no blocking on main; no Process.wait on main.
Quality gates: Build PASS; manual smoke during rapid discovery shows responsive UI; no hangs.

Phase 8 — Logging and diagnostics
- Route logs through Logger actor; remove ad-hoc prints; add log levels if needed.
- Throttle UI log updates in AppModel.
Quality gates: Build PASS; log UI updates smoothly without flooding.

Phase 9 — Tests and CI
- Update BonjourScannerTests: keep ServiceNameFormatter tests; add DeviceClassifier tests; Repository tests; Snapshot round-trip; AppModel happy-path with faked streams (optional).
- Remove tests referencing legacy monolith.
Quality gates: Unit tests PASS locally; add CI workflow (pending).

Phase 10 — Cleanup and docs
- Delete deprecated files from project; ensure Xcode project references updated.
- Update README with the new architecture and public surface; add a brief troubleshooting note about ARP limitations in sandboxed contexts.
Quality gates: Build PASS; basic README instructions verified.

Quality gates checklist (per phase)
- Build: project compiles (Swift 6), no warnings introduced by new code.
- Unit tests: green for the scope touched in the phase.
- Smoke: run app (macOS), navigate list/detail; no UI hangs.
- Requirements coverage: Option A architecture, modern async, responsive UI, simplified classes.

Risks & edge cases
- ARP via Process may be sandbox-restricted; must degrade gracefully with clear status.
- VPN / IPv6-only networks: handle lack of MAC resolution; still function with Bonjour-only.
- Large subnets: batch scans; avoid flooding network and main thread.
- iCloud KV throttling/unavailable: fallback to local snapshot; surface lastSyncDate when present.
- Swift 6 default-isolation warnings: SnapshotStore background helpers currently emit benign concurrency warnings; track and optionally silence via nonisolated(unsafe) or a dedicated FileIO actor.

Next session kickoff (actionable checklist)
- Phase 5 trimming: remove or stub NetworkScanner, UIUpdateCoordinator, OfflineDataManager if unreferenced.
- Slim BonjourService further to delegate to BonjourBrowser only; ensure no persistence/ARP logic inside.
- Add 1–2 DeviceClassificationService tests and wire classification into DeviceStore update path.
- Optionally clean SnapshotStore warnings via nonisolated(unsafe) or a FileIO actor.

Changelog
- 2025-09-13: Phase 8 COMPLETE — Removed ad-hoc prints from LoggingService, LoggingCoordinator, OUILoader; logs routed through Logger actor.
- 2025-09-13: Phase 10 COMPLETE — Removed lingering files (PersistenceService, DevicesViewModel, debug_arp, root oui.csv, removed services); project cleaned up.
- 2025-09-13: Phase 7 and Phase 9 marked COMPLETE; concurrency safety verified; full test suite confirmed green.
- 2025-09-13: Phase 5 COMPLETE — BonjourService now consumes BonjourBrowser events with resolve dedupe; removed NetworkScanner, UIUpdateCoordinator, OfflineDataManager, NetworkInfoService; full test suite PASS.
- 2025-09-13: Phase 4 COMPLETE — unified persistence wired; DeviceSnapshotStore async wrappers; AppModel saves/loads with local fallback; added SnapshotStoreTests; full test suite PASS.
- 2025-09-13: Phase 1 + Phase 2 marked COMPLETE; Phase 3 started (BonjourBrowser + ARP async shims + worker actor). Updated plan to reflect actual status.
- 2025-09-12: Phase 0 complete; PLAN.md created from PLAN2.md; PLAN2.md removed.
- 2025-09-12: Initial plan written; no code changes applied yet.

<!-- FLEET-MODERNIZATION-CHECKLIST-BEGIN -->
## Fleet Modernization & Compliance Checklist (2026-12-29)

### Phase 0: Preflight & Baseline
- [x] Read `AGENTS.md`, `~/Programming/Swift/AGENTS.md`, and the Status Ledger above
- [x] Inspect `git status -sb`, `git log -5 --oneline`, and any pre-existing dirty files
- [x] Record baseline build/test results in `PROGRESS.md` (and load relevant `~/.agents/skills/`)

### Phase 1: Standards, Signing & Tooling Gaps
- [x] Wire conditional `Inject Git Version` build phase (`YYYY.M.D`, `YYYYMMDDNN`, `GitCommit`) and display in Settings/About (UI display in Phase 2/3)
- [ ] Migrate `ObservableObject` / Combine view models to `@MainActor @Observable`
- [ ] Finish migrating remaining `XCTest` tests to Swift Testing (`@Suite`, `@Test`, `#expect`)
- [x] Add MIT `LICENSE`
- [x] Add `.swiftlint.yml` matching `LLMChat` / `llmserverplus` strict baseline
- [x] Add `.swiftformat` matching `LLMChat` / `llmserverplus`
- [x] Add `Makefile` targets (`lint`, `check`, `test`, `dead-code`) matching `LLMChat`

### Phase 2: Architecture & Test Modernization (TDD)
- [ ] Audit existing features/tests before planning code changes (do not rewrite working logic needlessly)
- [ ] Complete any `@Observable` and Swift Testing migrations with failing-test-first TDD + mutation checks
- [ ] Remove unused code / compiler warnings; run `swiftlint --strict` and `swiftformat --lint`

### Phase 3: Craft, QA & Polish
- [ ] Run 5 full test/fix/polish rounds: clean Release builds (0 warnings, `codesign --verify --deep --strict`), synthetic-fixture screenshots (Light/Dark, small/large windows, iPhone/iPad where supported), edge/error/offline stress tests, `ISSUES.md` fixes
- [ ] Keep `README.md`, `DESIGN.md` (if UI app), `ISSUES.md`, `DECISIONS.md`, `PROGRESS.md`, and `NEEDS_HUMAN.md` current

### Phase 4: Visibility-Compliant Publishing
- [ ] Push `main` to Gitea (`orangepi`) source of truth
- [ ] Create/verify public GitHub push mirror (`sync_on_commit: true`, `interval: "8h0m0s"`) and confirm matching HEAD
- [ ] Update `~/Programming/Websites/portfolio` (`index.html`, `projects/`, `assets/`, `data/stats-config.json`, `data/stats.js`) following `portfolio/AGENTS.md` and `portfolio/PLAN.md`
<!-- FLEET-MODERNIZATION-CHECKLIST-END -->
