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
