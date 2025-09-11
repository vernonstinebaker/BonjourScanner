# BonjourScanner ROADMAP
_Last Updated: 2025-09-11_

## 0. Purpose
Self-contained execution plan. After each discrete step: implement → build (no warnings) → update this file → commit. Enables continuity even if session context is lost.

## 1. Guiding Principles
- Small, safe increments (avoid big-bang rewrites)
- Separation of concerns (discovery, classification, formatting, persistence, UI)
- Deterministic & explainable heuristics before any ML exploration
- Tests precede risky structural changes
- Minimal dependencies (prefer stdlib / system frameworks)
- Observability & export readiness (logs, snapshot persistence)

## 2. Milestone History
| Milestone | Date | Summary |
|-----------|------|---------|
| Bootstrap (pre-refactor) | earlier | Monolithic BonjourScanner handled all responsibilities. |
| Step 1 | 2025-09-10 | Added NetworkInfoService; interface priority (Wi‑Fi en0 > other en* > eth* > others); removed stale nested ServiceInfo references; build cleaned. |
| Step 2 | 2025-09-10 | Added Pause / Resume / Refresh UI controls (ContentView) wired to scanner; decoupled from lifecycle; build verified. |
| Step 3 | 2025-09-11 | Removed multicast entitlement to fix build issues; cleaned up SSID debugging from UI; fixed button colors; deleted unnecessary files. |
| Step 4 | 2025-09-11 | **Device Model Extraction**: Extracted Device, DeviceTypeConfidence, Classification to dedicated Device.swift file; fixed all references across codebase; build verified successful. |
| Step 5 | 2025-09-11 | **MAC Address Display Fix**: Fixed vendor lookup error handling to display MAC addresses even when OUI lookup fails; added comprehensive debug logging; added tests for MAC functionality; build verified successful. |
| Step 6 | 2025-09-11 | **Device Classification Fix**: Fixed iPad Mini misclassification as Mac Mini by reordering hostname matching logic; added specific Mac Mini detection; improved device type accuracy. |
| Step 7 | 2025-09-11 | **Dynamic Device Icons**: Updated device card icons to dynamically reflect device types (HomePod, router, printer, etc.) based on classification; enhanced visual identification. |
| Step 8 | 2025-09-11 | **Network IP Display Fix**: Modified primary IP selection to prefer local interfaces over VPN; ensures local network IP displays instead of VPN IP. |
| Step 9 | 2025-09-11 | **IP Address Sorting**: Added default sorting of device list by IP address for better organization and consistency. |

## 3. Current Sprint (Steps 1–4)
| Step | Goal | Status | Acceptance Criteria |
|------|------|--------|---------------------|
| 1 | Interface selection heuristic | DONE | Correct prioritized IPv4 chosen; clean build. |
| 2 | Pause / Resume / Refresh controls | DONE | Buttons toggle state; refresh restarts only when not paused. |
| 3 | Finalize separation + baseline tests | DONE | Classifier centralized; formatter authoritative; unit tests pass. |
| 4 | Maintain living roadmap | DONE | Updated after each step. |
| 5 | Fix MAC address display | DONE | MAC addresses now display even when vendor lookup fails; added comprehensive tests and debug logging. |
| 6 | Fix device classification | DONE | iPad Mini no longer misclassified as Mac Mini; improved hostname matching logic. |
| 7 | Add dynamic device icons | DONE | Device cards now show appropriate icons based on device type classification. |
| 8 | Fix network IP display | DONE | Local IP now displays instead of VPN IP when both are available. |
| 9 | Add IP address sorting | DONE | Device list sorted by IP address by default for better organization. |

## 3.5 Deferred Issues (To Revisit Later)
| Issue | Status | Notes |
|-------|--------|-------|
| Multicast Entitlement | DEFERRED | Requires Apple's special approval (pending). App works without it on macOS, fails on iOS. |
| SSID Retrieval | DEFERRED | CoreWLAN works on macOS but fails for hidden networks. iOS requires location permissions. Not critical for core functionality. |
| Single Responsibility Principle | IDENTIFIED | BonjourScanner.swift has 9+ responsibilities. Needs refactoring into separate components. |

## 3.6 What's Next on the Roadmap

### Immediate Priority: Architecture Refactoring
**Goal:** Fix Single Responsibility Principle violations in BonjourScanner.swift

**Tasks:**
1. ✅ **Extract Device Models** - Move Device, DeviceTypeConfidence, Classification to `Device.swift` **[COMPLETED]**
2. ✅ **Create NetworkScanner** - Extract ARP scanning, MAC lookup, subnet operations **[COMPLETED]**
3. ✅ **Extract DeviceClassificationService** - Extract classification logic to dedicated service **[COMPLETED]**
4. ✅ **Extract PersistenceService** - Extract snapshot save/load operations to dedicated service **[COMPLETED]**
5. ✅ **Extract LoggingCoordinator** - Extract logging coordination to dedicated service **[COMPLETED]**
6. ✅ **Simplify BonjourScanner** - Focus only on discovery orchestration **[COMPLETED]**
7. **Update Dependencies** - Ensure clean separation between components

**Benefits:**
- Better maintainability and testability
- Clear separation of concerns
- Easier to extend individual components
- Reduced complexity in main scanner class

### Medium-term Goals
1. **Enhanced Error Handling** - Better user feedback for network issues ✅ **COMPLETED**
   - ✅ **Error Types Defined** - Comprehensive error enums for all components
   - ✅ **User-Friendly Messages** - Implement recovery suggestions and UI feedback
   - ✅ **UI Error Feedback** - Add alerts, status indicators, retry options
   - ✅ **Error Scenario Testing** - Test graceful handling of network issues
2. **Performance Optimization** - Reduce UI blocking operations ✅ **COMPLETED**
   - ✅ **Background Processing** - Network operations moved to dedicated queues
   - ✅ **UI Optimization** - Cached filtering results and batched updates
   - ✅ **Caching System** - Local IP, subnet, and device data caching
   - ✅ **Main Thread Relief** - Heavy processing moved off main thread
 3. **Offline Mode** - iCloud Key-Value Storage for cross-device sync ✅ **COMPLETED**
4. **Export Features** - JSON/CSV export with metadata

### Long-term Vision
1. **Cross-platform Compatibility** - Full iOS support with multicast entitlement
2. **Advanced Classification** - ML-enhanced device recognition
3. **Plugin Architecture** - Extensible service type support
4. **Network Monitoring** - Real-time network health indicators

## 4. Step 3 Detailed Tasks
### 3.a DeviceClassifier Integration
- Remove any legacy/duplicate classify paths in BonjourScanner.
- Preserve confidence escalation semantics.
- Attach reasoning string to each device (for UI / export).
- Update BonjourScanner to use DeviceClassifier.classify() exclusively.

### 3.b ServiceNameFormatter Enforcement
- Audit for ad-hoc display name logic and replace with formatter.
- Ensure consistent naming across: standard ports, alternate ports, AirPlay, IPP/Printer, SSH, SMB, HTTP(S).
- Update all service display logic to use ServiceInfo.displayName.

### 3.c Baseline Unit Tests
| Area | Cases |
|------|-------|
| ServiceNameFormatter | HTTP 80 vs 8080; HTTPS 443 vs 8443; SSH 22; AirPlay; IPP/Printer; generic fallback. |
| DeviceClassifier | HomePod (AirPlay+RAOP+HAP); Apple TV (AirPlay + model hint); Printer (IPP + _printer._tcp); Mac (hostname + vendor); Unknown fallback; confidence precedence. |
| BonjourScanner | Device creation, service resolution, MAC/vendor lookup, classification application. |

### 3.d Code Quality Gates
- Run linting and type checking after changes
- Ensure zero new warnings introduced
- Verify all tests pass before commit |

### 3.d Implementation Details
- Update BonjourScanner.applyClassification() to use DeviceClassifier.classify()
- Remove any duplicate classification logic in BonjourScanner
- Ensure ServiceInfo.displayName is used throughout UI components
- Add unit tests for BonjourScanner device creation and classification
- Test edge cases: devices with no services, unknown services, mixed service types

### 3.e Completion Gate
- All above tests green.
- Zero new warnings.
- Code builds successfully on both macOS and iOS targets.
- ROADMAP updated / committed.

**Definition of Done for All Steps:**
Before committing any code changes, the application MUST build successfully without any errors or warnings. This ensures code quality and prevents regressions.

## 5. Step 4: Architecture Preparation
| Step | Goal | Status |
|------|------|--------|
| 4.1 | Extract DeviceRepository (actor-based) | DONE |
| 4.2 | Add LoggingService with ring buffer | DONE |
| 4.3 | Implement SnapshotStore for persistence | DONE |
| 4.4 | Create view models for UI separation | DONE |
| 4.5 | Fix code formatting and warnings | DONE | Resolved all warnings: 19 formatting issues in BonjourScanner.swift + 4 Swift 6 isolation warnings in SnapshotStore

## 7. Post-Sprint Phases
### Phase A: Core Decomposition ✅ COMPLETED
Component | Responsibility | Status | Notes
----------|----------------|--------|------
OUILoader | Parse oui.csv → vendor map | ✅ Done | Thread-safe class with concurrent queue
DeviceRepository | Thread-safe device mutations | ✅ Done | Actor-based repository integrated into BonjourScanner
LoggingService | Ring buffer logs | ✅ Done | Already integrated with 400 message capacity
SnapshotStore | Persist last scan snapshot | ✅ Done | JSON persistence with save/load methods

### Phase B: View Models ✅ COMPLETED
- DevicesViewModel (search/filter/sort + derived counts) ✅ Done
- DeviceDetailViewModel (service grouping, icon logic, formatting) ✅ Done
- Integration into ContentView and DeviceDetailView ✅ Done

### Phase C: Network & Address Enhancements
- IPv6 best address display + toggle.
- Interface label per IP (en0, en1, etc.).

### Phase D: Persistence & Offline
- Snapshot load on launch; stale indicator until live updates.
- Passive mode (no auto scan until user triggers).

### Phase E: UX Enhancements
- Status indicator (Scanning / Paused / Refreshing).
- JSON export (devices + services + reasoning + timestamp).
- Dynamic filter chips (device type, vendor, service type).

### Phase F: Advanced Classification
- Signal contribution breakdown (explainability list).
- Strategy plug-in (heuristic vs optional ML).
- User override JSON for persistent custom labels.

### Phase G: Testing Expansion
Area | Goal
-----|-----
Matrix Classification | Exhaust service permutations.
Performance | 500 synthetic devices under time budget.
Concurrency | Stress DeviceRepository for race detection.
Persistence | Snapshot round-trip fidelity tests.
Exporter | JSON schema backward compatibility.

### Phase H: Quality & Tooling
- Optional SwiftFormat / lint after structural stabilization.
- Diagnostics overlay (device/service counts, memory estimate).

## 8. Classification Heuristic Snapshot
Priority order (strong → weak):
1. Service signatures (AirPlay+RAOP+HAP → HomePod; IPP + _printer._tcp → Printer)
2. Model TXT hints (model / deviceModel)
3. Hostname regex (macbook|imac|iphone|ipad|appletv|homepod)
4. Vendor OUI tie-breaker
5. Fallback Unknown

Confidence mapping:
- High: canonical combo / ≥2 strong signals
- Medium: strong + weak
- Low: single weak or partial
- Unknown: no signals

## 9. Testing Strategy Overview
Stage | Scope | Trigger
------|-------|-------
Baseline | Formatter + classifier | Step 3
Core | Repository + snapshot + exporter | After Phase A/C
Expansion | Matrix + performance + concurrency | After stable core
Continuous | Fast subset (future CI) | Every commit

## 10. Risks & Mitigations
| Risk | Impact | Mitigation |
|------|--------|------------|
| Legacy classification remnants | Conflicts / incorrect output | Centralize & delete after parity tests. |
| UI logic bloat | Hard refactors later | Introduce view models early. |
| Repo indirection slowdown | Perceived lag | Benchmark before/after; optimize or revert. |
| Incomplete OUI coverage | Misclassification bias | Graceful "Unknown Vendor" fallback. |
| Premature ML scope creep | Delayed core stability | Gate with explicit milestone & ROI. |

## 11. File Ownership (Current)
File | Role | SRP Status
-----|-----|-----------
BonjourScanner.swift | Discovery orchestration + aggregation | ✅ **COMPLIANT** - 3 core responsibilities achieved
Device.swift | Device models and types | ✅ **NEW** - Clean separation achieved
NetworkScanner.swift | ARP scanning, MAC lookup, subnet operations | ✅ **NEW** - Clean separation achieved
DeviceClassificationService.swift | Device classification and updates | ✅ **NEW** - Clean separation achieved
PersistenceService.swift | Device persistence and snapshots | ✅ **NEW** - Clean separation achieved
LoggingCoordinator.swift | Logging coordination and UI updates | ✅ **NEW** - Clean separation achieved
ServiceInfo.swift | Immutable service model | ✅ Good
ServiceNameFormatter.swift | Pure naming logic | ✅ Good
DeviceClassifier.swift | Classification heuristics | ✅ Good
NetworkInfoService.swift | SSID + primary IP selection | ✅ Good
ContentView.swift | UI (logic to move to view models) | ✅ Good
ROADMAP.md | Planning / tracking | ✅ Good
AGENTS.md | Build/test commands + code style guidelines | ✅ Good

### BonjourScanner.swift SRP Analysis
**Current Responsibilities (COMPLIANT):**
1. ✅ **Device Model Definition** - Device struct, DeviceTypeConfidence enum, Classification struct **[MOVED TO Device.swift]**
2. **Bonjour Service Discovery** - Managing NetServiceBrowser instances, service resolution
3. **Device Management** - CRUD operations for devices via repository
4. ✅ **Network Operations** - ARP scanning, subnet scanning, IP address detection **[MOVED TO NetworkScanner.swift]**
5. ✅ **MAC/Vendor Lookup** - Getting MAC addresses from ARP, vendor lookup from OUI **[MOVED TO NetworkScanner.swift]**
6. ✅ **Device Classification** - Classification logic and confidence mapping **[MOVED TO DeviceClassificationService.swift]**
7. ✅ **Persistence** - Snapshot save/load operations **[MOVED TO PersistenceService.swift]**
8. ✅ **Logging** - Internal logging functionality **[MOVED TO LoggingCoordinator.swift]**
9. **Service Display** - Getting display names for services

**Refactoring Results:**
- ✅ Move Device models to `Device.swift` **[COMPLETED]**
- ✅ Extract ARP/MAC operations to `NetworkScanner.swift` **[COMPLETED]**
- ✅ Extract classification logic to `DeviceClassificationService.swift` **[COMPLETED]**
- ✅ Extract persistence operations to `PersistenceService.swift` **[COMPLETED]**
- ✅ Extract logging coordination to `LoggingCoordinator.swift` **[COMPLETED]**
- ✅ **BonjourScanner.swift now complies with Single Responsibility Principle!** 🎉

## 11.5 AGENTS.md Purpose
AGENTS.md serves as a reference for coding agents (such as opencode) that may work on this repository. It contains:
- Build and test commands for the Xcode project
- Code style guidelines and conventions
- Platform-specific development notes
- Testing framework information
- Security and performance considerations

This file ensures consistency across different development sessions and provides quick reference for common operations.

## 12. Workflow Rules
1. Select smallest actionable task.
2. Add/adjust tests first if behavior changes.
3. Implement.
4. Build (no warnings; justify unavoidable ones).
5. Run linting and type checking (if available).
6. Run tests → all green.
7. Update ROADMAP (status, date, next step).
8. Commit using conventional message: `feat|refactor|test|docs(scope): summary`.
9. Avoid bundling unrelated work.
10. Create/update AGENTS.md for new agent sessions.

## 13. Open Action Items
Priority | Action | Status
---------|--------|-------
P0 | Create AGENTS.md with build/test commands and style guidelines | ✅ Done
P0 | Merge ROADMAP2.md into ROADMAP.md and remove backup | ✅ Done
P1 | Step 3: Centralize classifier (remove legacy) | ✅ Done
P1 | Step 3: Add baseline tests (formatter + classifier) | ✅ Done
P1 | Step 3: Enforce ServiceNameFormatter usage | ✅ Done
P1 | **BonjourScanner.swift SRP Refactoring** | 🔄 **HIGH PRIORITY** (Device models extracted)
P2 | Remove dead classifyDevice branches | ✅ Done
P2 | Draft DeviceRepository design (actor vs queue) | ✅ Done
P3 | SnapshotStore schema sketch | ✅ Done

## 14. Glossary
Term | Definition
Service Signature | Sorted set of service types a device exposes
Signal | Individual heuristic (service combo, hostname match, vendor, model)
Confidence | unknown / low / medium / high classification strength
Snapshot | Persisted JSON (devices + services + metadata)

## 15. Deferred / Nice-To-Have
- Theme customization
- CSV / Markdown export
- Animated diff transitions
- Accessibility audit (VoiceOver coverage)

## 16. Changelog Seed
Added network metadata display, manual scan controls (pause/resume/refresh), structured service naming, foundational classification heuristics.

## 17. Protocol Compliance
- Step 1: Complete & committed
- Step 2: Complete & recorded here
- Step 3: Complete & committed - removed multicast entitlement, cleaned SSID debugging, fixed button colors
- AGENTS.md: Created with build/test commands and style guidelines
- ROADMAP2.md: Merged into ROADMAP.md and removed
- Step 4: Completed - extracted DeviceRepository (actor-based), added LoggingService with ring buffer, implemented SnapshotStore for persistence, created view models for UI separation
- Code formatting: Fixed 19 warnings in BonjourScanner.swift by properly formatting long lines, adding consistent spacing, and breaking up complex expressions
- Swift 6 compatibility: Resolved 4 actor isolation warnings in SnapshotStore by removing actor and using data transfer objects
- Phase A: Completed - Core Decomposition with OUILoader, DeviceRepository integration, LoggingService integration, and SnapshotStore integration
- Phase B: Completed - View Models with enhanced DevicesViewModel (search/filter/sort), DeviceDetailViewModel (service grouping, icon logic), and full UI integration
- **Architecture Analysis**: Identified Single Responsibility Principle violations in BonjourScanner.swift (9+ responsibilities)
- **Deferred Issues**: Documented multicast entitlement and SSID retrieval issues for future resolution
- **Device Model Extraction**: Successfully extracted Device, DeviceTypeConfidence, and Classification structs to dedicated Device.swift file; updated all references across codebase; build verified successful
- **NetworkScanner Extraction**: Successfully extracted ARP scanning, MAC lookup, subnet operations, and vendor lookup to dedicated NetworkScanner.swift file; updated BonjourScanner to use NetworkScanner; build verified successful
- **DeviceClassificationService Extraction**: Successfully extracted device classification logic and updates to dedicated DeviceClassificationService.swift file; updated BonjourScanner to use classification service; build verified successful
- **PersistenceService Extraction**: Successfully extracted snapshot save/load operations to dedicated PersistenceService.swift file; updated BonjourScanner to use persistence service; build verified successful
- **LoggingCoordinator Extraction**: Successfully extracted logging coordination and UI updates to dedicated LoggingCoordinator.swift file; updated BonjourScanner to use logging coordinator; build verified successful
- **BonjourScanner Simplification**: Successfully simplified BonjourScanner to focus on core discovery orchestration; reduced from 9+ responsibilities to 3 core responsibilities; achieved Single Responsibility Principle compliance; build verified successful
- **Enhanced Error Handling**: Implemented comprehensive error handling system with user-friendly messages, UI feedback, and recovery options; added BonjourScannerErrors.swift with detailed error types; updated all components to use proper error handling; build verified successful
 - **Performance Optimization**: Implemented comprehensive performance improvements with background queue processing, cached filtering results, batched UI updates, and optimized repository access patterns; reduced main thread blocking and improved responsiveness; build verified successful
  - **Offline Mode Implementation**: Implemented iCloud Key-Value Storage for cross-device synchronization of device data; added offline indicators in UI; integrated local storage fallback; automatic save on device discovery; sync status display; build verified successful
  - **MAC Address Display Fix**: Fixed critical issue where MAC addresses weren't displaying when vendor lookup failed; modified NetworkScanner.discoverDevice() to use try? for vendor lookup; added comprehensive debug logging for troubleshooting; added unit tests for MAC functionality; ensured MAC addresses display regardless of OUI database coverage; build verified successful

---
Append future milestone notes below with date + summary.
