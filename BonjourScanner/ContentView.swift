# ROADMAP

This document tracks the phased refactor and feature work for BonjourScanner. It is written so progress can continue even if prior session context is lost.

## Completed (Phase 0 / 1)
- Removed hard‑coded network SSID/IP; introduced NetworkInfoService (dynamic SSID + primary IPv4 selection now prefers Wi‑Fi (en0) > other en* > eth* > others).
- Initial extraction scaffolding: ServiceInfo (top‑level), ServiceNameFormatter, DeviceClassifier (extracted logic, pending full integration into BonjourScanner file – in progress now).
- Step 1 (Interface selection heuristic + build cleanup) COMPLETED on 2025-09-10. Build is clean (no warnings/errors) at this milestone.

## Recovery Note
The original ROADMAP.md was accidentally committed essentially empty (commit e06c4d0b7557...). This file was fully reconstructed on 2025-09-10 and now serves as the authoritative roadmap. A synchronized backup (ROADMAP2.md) is maintained for redundancy.

## Current Step (Step 2)
Add Pause / Resume / Refresh controls fully decoupled from automatic browsing.
Deliverables for Step 2:
- UI buttons (Pause/Resume toggle + Refresh) placed in header area.
- State reflects correctly (isPaused published state). When paused: all browsers stopped; when resumed: browsing restarts with wildcard then fallback.
- Refresh clears state, restarts scan (if not paused), does not reset pause state.
- ROADMAP updated & commit after success.

## In Progress (Current Sprint Goals 1–4)
1. Interface selection heuristic enhancement (DONE) – implemented Wi‑Fi > Ethernet > others priority.
2. Add pause / resume / refresh controls (NEXT - Step 2).
3. Finish separation of concerns + unit tests:
   - Integrate DeviceClassifier fully (remove duplicated classifyDevice in BonjourScanner).
   - Delegate service display names to ServiceNameFormatter.
   - Add unit tests: ServiceNameFormatter (standard vs non‑standard ports), DeviceClassifier (model hint, hostname patterns, service signatures for Apple TV vs HomePod, printers, generic unknown).
4. Create this ROADMAP (DONE) and keep updated as steps complete.

## Next Concrete Refactors (After Current Sprint)
### A. Scanner Core Decomposition
- OUILoader: isolate OUI CSV parsing + vendor lookup (inject into BonjourScanner).
- DeviceRepository: thread‑safe mutations (serial queue or actor) for devices dictionary operations to simplify delegate code.
- ServiceNameFormatter: already extracted; make it pure & add unit tests (WIP tests now).
- DeviceClassifier: already extracted; after integration, remove legacy classification code & map confidence enums cleanly.
- LoggingService: abstract log buffering (capacity limit) for potential future persistence or log export.

### B. View Model Layer
- DevicesViewModel: supplies sorted/filterable device list & derived stats (service counts, online counts) so ContentView sheds logic (search filtering moves here).
- DeviceDetailViewModel: encapsulate grouping & formatting of services, IP sorting, vendor + MAC formatting.

### C. Persistence & Caching
- SnapshotStore: persist last discovered devices (JSON) to display immediately on cold start while active scan warms up.
- Cache vendor lookups & classification results keyed by MAC + service signature for faster incremental rescans.

### D. Network Enhancements
- IPv6 surface: show best IPv6 address alongside IPv4; allow user toggle.
- Multi‑interface awareness: display interface name (en0 / eth0) for each IP in the detail sheet.
- Optional passive mode: load only cached snapshot without initiating browsing until user taps Scan.

### E. UX Improvements
- Header controls (Pause/Resume/Refresh) – implementing now.
- Status indicator: scanning / paused / refreshing with subtle animation.
- Export: JSON export of current device snapshot (with timestamps and confidence reasons).
- Filter pills (e.g., Type: Apple TV, Service: AirPlay) auto‑generated from current dataset.

### F. Advanced Classification (Future)
- Confidence scoring explainability: show rule contributions (e.g., AirPlay + RAOP + HAP → HomePod 3/3 signals).
- ML/heuristic plugin point (strategy pattern) allowing alternative classification modules.
- Vendor enrichment via optional local JSON mapping overrides.

### G. Testing Strategy Expansion
- DeviceClassifier exhaustive matrix tests (combinatorial service sets).
- Snapshot serialization/deserialization round‑trip tests.
- Performance tests (time to classify 500 synthetic devices).
- Concurrency tests for DeviceRepository (data race detection under parallel delegate calls).

### H. Architecture / Patterns Recap
Pattern usage plan:
- Single Responsibility: Break monolithic BonjourScanner into smaller focused types (Classifier, Formatter, Repository, OUILoader, Logger).
- Strategy: Pluggable device classification strategies (future ML/heuristic variants).
- Observer / Publisher: @Published already used; eventually move to structured reactive streams for snapshot diffs.
- Builder / Factory (optional): For constructing synthetic test devices / services.
- Adapter: Wrap legacy system APIs (NetServiceBrowser) if future cross‑platform abstractions are needed.

## Implementation Order Proposal (After Sprint)
1. Finish current sprint integration + tests.
2. Extract OUILoader & DeviceRepository (low risk, high readability gain).
3. Introduce DevicesViewModel & migrate ContentView filtering.
4. Add snapshot persistence + passive mode.
5. Add export & advanced filtering UI.
6. IPv6 + interface labeling.
7. Extended classification explainability.
8. Performance & concurrency test suite expansion.

## Risks / Mitigations
- Tight coupling during phased extraction: Keep adapter functions (e.g., BonjourScanner.getServiceDisplayName still delegating to ServiceNameFormatter) until full removal safe.
- UI churn: Introduce view models before adding advanced controls to avoid duplication.
- Classification regressions: Guard with unit tests capturing current rule behavior before refactors.

## Definition of Done For Current Sprint
- Pause/Resume/Refresh buttons functional and reflected in scanner state.
- Legacy classification removed or fully delegated to DeviceClassifier.
- ServiceNameFormatter used everywhere for display names.
- Unit tests added & passing (formatter + classifier core cases).
- ROADMAP updated to mark completed items.

## Tracking Table (Update as Progresses)
| Item | Status | Notes |
|------|--------|-------|
| Interface priority heuristic | Done | Wi‑Fi > Ethernet > others implemented. |
| ROADMAP.md | Done | Initial version created & Step 1 recorded. |
| Pause/Resume/Refresh | Pending | Step 2 target. |
| DeviceClassifier integration | Partial | File created; legacy code still present. |
| Tests (Formatter + Classifier) | Pending | To be added after integration. |
| Remove nested ServiceInfo | Pending | Will remove after Step 2 if needed for clarity. |

---

Re‑open this file and mark statuses as work completes. Commit after each milestone.
