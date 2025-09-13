# Refactor Plan — Option A (Swift 6, async/await, simplified architecture)

Updated: 2025-09-13
Owner: AppModel-centric refactor to a small set of single-purpose services and a single repository actor.

Status
- Phase 0 — Lock APIs and scope: COMPLETE (2025-09-12)
- Phase 1 — Stabilize model and repository: COMPLETE (2025-09-12)
- Phase 2 — AppModel (replace ServiceOrchestrator): COMPLETE (2025-09-12)
- Phase 3 — Slim services (single-purpose): IN PROGRESS (BonjourBrowser done; ARP async shims + worker actor added)
- Phase 4 — Unified persistence: PENDING
- Phase 5 — Remove legacy/duplicate layers: PARTIAL (trimmed NetworkScanner/UIUpdateCoordinator/OfflineDataManager; BonjourService slimming still in progress)
- Phase 6 — SwiftUI wiring and UX polish: PENDING
- Phase 7 — Concurrency safety and performance: PENDING
- Phase 8 — Logging and diagnostics: PENDING
- Phase 9 — Tests and CI: PENDING
- Phase 10 — Cleanup and docs: PENDING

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
- Convert ARPService to pure async for heavy operations: provide async wrappers and move blocking work off main to a worker actor; replace Thread.sleep with Task.sleep where applicable. Status: IN PROGRESS (async shims + worker actor added).
- ClassificationService: async classify + apply; no logging beyond errors via logger. Status: PENDING.
- Remove GCD queues/timers from services unless strictly needed; prefer async task groups. Status: PENDING.
Quality gates: Build PASS; Unit tests for BonjourBrowser event mapping (done), ARPService small test (done) PASS.

Phase 4 — Unified persistence
- ICloudKeyValueStore: save/load keyed by network; expose isAvailable and lastSyncDate; log via Logger.
- SnapshotStore: add async wrappers; ensure schema aligned.
- AppModel.saveOfflineData → iCloud if available + local snapshot fallback; loadOfflineData merges into Repository preserving firstSeen.
Quality gates: Build PASS; Persistence round-trip test PASS. Status: PENDING.

Phase 5 — Remove legacy/duplicate layers
- Delete ServiceOrchestrator. Status: COMPLETE.
- Replace monolithic BonjourService with BonjourBrowser; migrate only browse/resolve logic; remove ARP/persistence/command/factory from it. Status: IN PROGRESS.
- Remove NetworkScanner, UIUpdateCoordinator, OfflineDataManager if no longer referenced. Status: COMPLETE (2025-09-13) — excluded from build via compile-time guards to preserve history while trimming.
- Trim NetworkInfoService to one-shot primary IP (or move this into AppModel). Status: PENDING.
Quality gates: Build PASS; App launches; discovery still functions minimally.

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
Quality gates: Unit tests PASS locally.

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

Changelog
- 2025-09-13: Phase 1 + Phase 2 marked COMPLETE; Phase 3 started (BonjourBrowser + ARP async shims + worker actor). Updated plan to reflect actual status.
- 2025-09-12: Phase 0 complete; PLAN.md created from PLAN2.md; PLAN2.md removed.
- 2025-09-12: Initial plan written; no code changes applied yet.


