# Progress Log — BonjourScanner

## 2026-12-29 — Phase 0: Preflight & Baseline

- **HEAD:** `4cfa9fe` (`build: use optional Local.xcconfig for signing`) on `main`, tracking `origin/main` (`git@orangepi:vds/BonjourScanner.git`).
- **Pre-existing dirty tree:**
  - `M AGENTS.md`, `M PLAN.md` (fleet prep updates)
  - `D BonjourScanner.xcodeproj/project.pbxproj.backup` (staged)
  - `D BonjourScanner.xcodeproj/xcuserdata/...` (staged)
  - `D BonjourCore/Sources/BonjourCore/ServiceChipColor.swift` (moved out of core because it imports SwiftUI)
  - `?? BonjourScanner/Views/ServiceChipColor.swift` (conflicts with duplicate `BonjourScanner/Models/ServiceChipColor.swift`)
  - `?? BonjourCore/Tests/` (untracked test target)
- **Toolchain & Environment:**
  - Xcode `27.3` (`27C47`)
  - `xcprojformatter`: `/Applications/Xcode.app/Contents/Developer/usr/bin/xcprojformatter`
  - `xcodeproj`: `/Applications/Xcode.app/Contents/Developer/usr/bin/xcodeproj`
  - `swiftlint`: `/opt/homebrew/bin/swiftlint`
  - `swiftformat`: `/opt/homebrew/bin/swiftformat`
  - `gt`: `2.1.0` (`/opt/homebrew/bin/gt`)
  - `gh`: authenticated as `vernonstinebaker` (scopes include `repo`, `delete_repo`, `user`, `gist`, `read:org`)
  - Disk free: `443Gi` available on `/System/Volumes/Data`
- **Simulators available (iOS 27.3):**
  - `iPhone 17` (`A7EF925A-C0F1-455C-B5CF-A0F1F389AD00`)
  - `iPhone 17e` (`4DFFEF3B-FA83-4C47-B050-B82E680C4ACB`)
  - `iPad Pro 13-inch (M5)` (`2226F403-B0C6-4A47-A0A0-A593FB63E436`)
  - `iPad mini (A20 Pro)` (`C01F5EAD-DAC0-4D1B-A11E-E4F7099B4E65`)
  - Note: `iPhone 17 Pro Max, iOS 26.0` is not installed on this host.
- **Remotes:**
  - Gitea `vds/BonjourScanner` exists (public, default branch `main`, SSH `git@orangepi:vds/BonjourScanner.git`).
  - GitHub `vernonstinebaker/BonjourScanner` does not exist yet.
- **Baseline failures identified:**
  1. `cd BonjourCore && swift test` fails to compile `DeviceListModelTests.swift` because `DeviceListModel` still lives in `BonjourScanner/ViewModels/DeviceListModel.swift` instead of `BonjourCore`.
  2. `xcodebuild` iOS Simulator build fails with `Multiple commands produce .../ServiceChipColor.stringsdata` due to duplicate `BonjourScanner/Models/ServiceChipColor.swift` and `BonjourScanner/Views/ServiceChipColor.swift`.
  3. `xcodebuild` macOS build fails with provisioning error: `Mac Team Provisioning Profile: *` does not include the iCloud capability (`com.apple.developer.icloud-container-identifiers` and `com.apple.developer.ubiquity-kvstore-identifier`).
- **Known modernization gaps verified:**
  - Legacy `ObservableObject` / `@Published` / Combine in `AppModel`, `DeviceStore`, and `DeviceDetailViewModel`.
  - Duplicate core source files in `BonjourScanner/` mirroring `BonjourCore/Sources/BonjourCore/`.
  - Duplicate `BonjourCore` entry in `project.xcproj` `package-product-members`.
  - Mixed Swift Testing + XCTest (4 XCTest files in `BonjourCore/Tests/BonjourCoreTests/`, 6 in `BonjourScannerTests/`).
  - Missing `Inject Git Version` build phase (`ENABLE_USER_SCRIPT_SANDBOXING = YES`).
  - Missing `LICENSE` (MIT), `.swiftlint.yml`, `.swiftformat`, `Makefile`, `DESIGN.md`, `ISSUES.md`, `NEEDS_HUMAN.md`.

## 2026-12-29 — Phase 1: Core Consolidation, Versioning & Tooling

- Moved `DeviceListModel.swift` to `BonjourCore/Sources/BonjourCore/DeviceListModel.swift` (`Sendable`).
- Removed all duplicate core files and `oui.csv` from `BonjourScanner/` (single source of truth in `BonjourCore`).
- Kept `ServiceChipColor.swift` in `BonjourScanner/Views/` (removed duplicate `BonjourScanner/Models/ServiceChipColor.swift`).
- Bumped `BonjourCore/Package.swift` to `swift-tools-version: 6.0` / `.iOS(.v17), .macOS(.v14)`.
- Fixed Swift 6 strict concurrency issues in `BonjourCore`:
  - `ServiceLabelCompiler`: bounded `NSLock`-guarded `@unchecked Sendable` cache.
  - `DeviceClassifier`: `Sendable` strategy protocols and structs.
  - `BonjourBrowser` / `BonjourService`: `@MainActor` delegate conformances, fixed `[weak self]` capture in `makeHandle()`.
  - `ICloudKeyValueStore`: `@MainActor`, real `FileManager.default.ubiquityIdentityToken != nil` check.
  - `ARPService`: `final class` + `Sendable`, replaced deprecated `String(cString:)`.
  - `ARPWorker`: fixed `withMemoryRebound` double-advance bug & removed force-unwrap on `offset(of:)`, replaced deprecated `String(cString:)`.
  - `OUILoader`: cached parsed 37,975-line `oui.csv` once per process (static immutable `[String: String]`), removed `url!.path` force-unwrap — cut test suite runtime from >9s with failures to 5.28s green!
  - `TestWait.swift`: `@MainActor` async predicate signatures.
- Configured `BonjourScanner.xcodeproj` via `xcodeproj` + `xcprojformatter --update`:
  - `ENABLE_USER_SCRIPT_SANDBOXING = NO`
  - `CLANG_WARN_IMPLICIT_FALLTHROUGH = YES`
  - Added conditional `Inject Git Version` shell script build phase.
  - Removed stale `DeviceListModel.swift` reference from `Recovered References`.
  - Verified zero `DEVELOPMENT_TEAM` in `project.xcproj`.
- Added MIT `LICENSE`, `.swiftlint.yml`, `.swiftformat`, and `Makefile`.
- **Verification:**
  - `cd BonjourCore && swift test`: **43/43 tests in 19 suites PASSED** (5.281s).
  - `xcodebuild` iOS Simulator (`iPhone 17`): **BUILD SUCCEEDED**.
  - `xcodebuild` macOS (`-allowProvisioningUpdates`): **BUILD SUCCEEDED** (iCloud entitlements preserved!).
  - Built macOS `.app` plist stamp: `2026.12.5` / `2026120501` / `4cfa9fe`, `codesign --verify --deep --strict`: **OK**.

## 2026-12-29 — Phase 2: `@Observable`, Swift Testing, Mutation Checks, `DESIGN.md` & Lint Clean

- Migrated `DeviceStore`, `AppModel`, and `DeviceDetailViewModel` to `@MainActor @Observable` (zero `ObservableObject` / `@Published` / `@StateObject` / `@ObservedObject` / `@EnvironmentObject` / `Combine` remaining).
- Added `DemoFixtures.swift` (8 RFC 5737 synthetic devices with `02:xx:...` MACs + sample logs) and `AppVersion.swift` (`YYYY.M.D (YYYYMMDDNN, <short-commit>)`).
- Migrated all 4 XCTest files in `BonjourCore/Tests/BonjourCoreTests/` to Swift Testing; removed duplicate test files from `BonjourScannerTests/`; migrated `ServiceChipColorTests.swift`; added `AppVersionTests.swift` and `DeviceDetailViewModelTests.swift`. Zero `import XCTest` left.
- Configured `TEST_HOST` & `BUNDLE_LOADER` on `BonjourScannerTests` via `xcodeproj setting set` + `xcprojformatter --update`.
- Added `DESIGN.md`, `AppTheme.swift`, `SettingsUIComponents.swift`, `SettingsSections.swift`, `ContentViewComponents.swift`, and restyled `ContentView`, `DeviceCardView`, `StatView`, `DeviceDetail*`, and `SettingsView` (`llmchat-mac-settings-ui`).
- Deduplicated routing-table/interface parsing into `ARPTableParser.swift`; split `AppModel+Discovery.swift`, `DeviceStore+Integration.swift`, and `DeviceClassifier+Strategies.swift`; removed all force-unwraps (`SnapshotStore`, `OUILoader`, `ARPWorker`, `ARPService`, `LoggingService`, `DeviceDetailViewModel`).
- **Mutation checks (3/3 caught):**
  1. `DeviceClassifier` HomePod signature mutated -> `DeviceClassificationServiceTests` CAUGHT.
  2. `DeviceListModel` `deviceType` filter inverted -> `DeviceListModelTests` CAUGHT (`rc=1`).
  3. `ServiceLabelCompiler` overflow cap shifted -> `ServiceLabelCompilerTests` CAUGHT (`rc=1`).
- **Verification:**
  - `make lint`: **0 violations, 0 serious in 46 files; 0/46 files require formatting**.
  - `cd BonjourCore && swift test`: **61/61 tests in 24 suites PASSED**.
  - `xcodebuild test` macOS & iOS Simulator (`iPhone 17`): **7/7 tests in 3 suites PASSED** on both platforms.

## 2026-12-29 — Phase 3: 5 QA Rounds, Release Verification & Screenshots Complete

- Completed 5 full build/test/screenshot/critique/fix rounds (`ISSUES.md`).
- Key bugs caught & fixed during QA:
  - `BUG-R1-01`: `AppModel` failed to retain `BonjourBrowser` strongly (deallocated immediately in Release).
  - `BUG-R1-02`: `ServiceChipColor.chipColorRules` lacked `nonisolated` in Release.
  - `BUG-R2-01`: Two-token `--demo-appearance dark` / `--demo-settings about` args caused LaunchServices to skip opening a default `WindowGroup` window on macOS 27 — switched to single-token flags.
  - `BUG-R3-01`: Async `cancelSubnetScan`/`stopDiscovery` logs overwrote synthetic fixture logs in Diagnostics.
  - `BUG-R3-02`: Settings sidebar version footer truncated full stamp.
  - `BUG-R3-03`: `AirPlay :7,000` locale comma in port number (`Text(verbatim:)` fix).
- Generated emerald-radar `AppIcon.appiconset` for iOS (light/dark/tinted) and macOS (16–1024px).
- Captured & inspected full synthetic-fixture screenshot suite in `docs/screenshots/`.

## 2026-12-29 — Phase 4: Publishing & Closeout

- **Round 5 verification (task-656, exit 0):**
  - `make lint`: `swiftlint --strict` 0 violations, 0 serious in 46 files; `swiftformat --lint` 0/46 require formatting.
  - `BonjourCore` `swift test`: 61 tests in 24 suites passed.
  - macOS & iOS Simulator (`iPhone 17`) `xcodebuild test`: 7 tests in 3 suites passed on both platforms.
  - `codesign --verify --deep --strict`: `CODESIGN OK`. Release stamp: `2026.12.29` / `2026122905` / `f09c064`.
  - Zero booted simulators and zero lingering `BonjourScanner` processes.
- **Privacy & project check:** No `DEVELOPMENT_TEAM` in `project.xcproj`, `Config/Local.xcconfig` gitignored, privacy grep clean.
- **Gitea & GitHub:**
  - Pushed `main` to Gitea `vds/BonjourScanner` (`fd04158`).
  - Created public GitHub repo `https://github.com/vernonstinebaker/BonjourScanner`.
  - Configured Gitea push mirror `remote_mirror_xpTT9wK9mI` (`sync_on_commit: true`, `interval: 8h0m0s`, `last_error: ""`); initial sync verified matching `HEAD` `fd041580363c2fb3b7927432cc064493a8067779`.
- **Portfolio (`vernonstinebaker.github.io`):**
  - Published commit `8a60873` on `master` adding `projects/bonjourscanner.html`, `assets/bonjourscanner-card.svg`, 6 synthetic screenshots + `-sm.jpg` thumbnails, `#apps` card in `index.html`, alphabetical `data/stats-config.json` entry, and refreshed `data/stats.js`. Privacy grep clean; only public site files committed.
  - Targeted update recorded in `portfolio/PLAN.md` (with pre/post backups in `/tmp/portfolio-tmp/backups/`).
- **Closeout:** Removed resolved mirror item from `NEEDS_HUMAN.md`, marked `PLAN.md` ledger `done` (`Complete`), committed and pushed to Gitea + synced mirror.

## 2026-12-29 — Post-Deploy Fix: iOS `NSBonjourServices` & Discovery Restart

- **`BUG-IOS-01` (Missing `NSBonjourServices` in built `Info.plist`):** `INFOPLIST_KEY_NSBonjourServices` is ignored by Xcode when `GENERATE_INFOPLIST_FILE = YES`, so iOS silently rejected `NetServiceBrowser` queries (`kDNSServiceErr_PolicyDenied / -72008`). Added partial `BonjourScanner/Info.plist` declaring all 22 service types without trailing dots, wired via `xcodeproj` (`INFOPLIST_FILE = BonjourScanner/Info.plist`, unset `INFOPLIST_KEY_NSBonjourServices`, excluded `Info.plist` from synchronized folder Copy Bundle Resources), and verified all 22 entries merge into `Release-iphoneos/BonjourScanner.app/Info.plist`.
- **`BUG-IOS-02` (Stuck pause & single-consumer `AsyncStream` termination on restart):** `BonjourService.stopDiscovery()` permanently set `isPaused = true` and cancelled `eventsTask`, permanently terminating the single-consumer `AsyncStream` from `BonjourBrowser`. Reset `isPaused = false` on `startDiscovery()`, kept `eventsTask` alive across stop/start/restart (filtering `.found`/`.removed` while paused), added `restartDiscovery()` / `BonjourBrowser.restart()`, and updated `AppModel.performRefresh()` to call `restartDiscovery()`.
- **Regression tests added:** `BonjourCore/Tests/BonjourCoreTests/BonjourRestartTests.swift` and `BonjourScannerTests/InfoPlistBonjourServicesTests.swift`.
- **Verification:** `make lint` 0/46 violations & 0/46 formatting diffs; `BonjourCore` `swift test` **63/63 in 25 suites**; macOS app tests **8/8 in 4 suites**; iOS Simulator app tests **8/8 in 4 suites**; clean Release builds for macOS and `generic/platform=iOS` (0 Swift warnings).
- **Live confirmation (`vdsiPadMini`):** `b661a25` resolved **34 live services across 12 service types** with **0 errors**.

## 2026-12-29 — Post-Deploy Fix: `AppTheme` Background Render Thread Crash (`BUG-IOS-03`)

- Crash report `BonjourScanner-2026-12-29-180842.ips` on `vdsiPadMini` pinpointed `EXC_BREAKPOINT` inside `AppTheme.accent` dynamic `UIColor` closure when SwiftUI's `renderAsync` thread resolved colors off the main actor under `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`.
- Marked `nonisolated enum AppTheme` and cached `accent` / `onAccent` as `static let`.
- Added detached-thread regression test `BonjourScannerTests/AppThemeTests.swift`.
