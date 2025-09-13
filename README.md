# BonjourScanner

A fast, lightweight network discovery and device identification app for macOS (SwiftUI + Swift 6). It discovers Bonjour/mDNS services, resolves devices, classifies them (HomePod, Apple TV, Mac, Printer, etc.), and persists snapshots locally and via iCloud KV.

## Features

- Bonjour/mDNS discovery via an event stream (no blocking UI)
- ARP table + subnet scanning on macOS to enrich devices with MAC/vendor
- Device classification with confidence and reasoning
- Local snapshots and iCloud KV sync keyed by network
- Minimal UI with live updates and throttled debug log

## Requirements

- macOS 14+
- Xcode 15+
- Swift 6

## Quick start

- Open the Xcode project and run the BonjourScanner scheme.
- The app loads any offline data, starts Bonjour discovery, then performs ARP scans in the background.

## Architecture (Option A)

- AppModel (@MainActor)
  - Orchestrates the pipeline: load offline → start Bonjour → ARP scan
  - Publishes devices and debug logs for SwiftUI
- DeviceStore + DeviceRepository
  - Actor-backed repository as the source of truth; DeviceStore exposes a published snapshot for the UI
- Services (single-purpose)
  - BonjourBrowser: wraps NetServiceBrowser/NetService and emits AsyncStream<BonjourEvent>
  - BonjourService: consumes BonjourBrowser events, resolves service instances, and updates DeviceStore (with simple dedupe)
  - ARPService: ARP table, subnet scan, and OUI vendor lookup (heavy work off-main)
  - DeviceClassificationService: pure classification logic; applied by DeviceStore
  - Persistence: ICloudKeyValueStore and DeviceSnapshotStore for cloud/local persistence
- Logging
  - Central LoggingCoordinator + ring buffer logger; UI receives throttled updates

## Development

Build (macOS):
```bash
xcodebuild -project BonjourScanner.xcodeproj -scheme BonjourScanner -destination 'platform=macOS' build
```

Run tests:
```bash
xcodebuild -project BonjourScanner.xcodeproj -scheme BonjourScanner -destination 'platform=macOS' test
```

### Tests included
- ServiceNameFormatter
- DeviceClassificationService (HomePod, Apple TV, Printer, Mac, Xiaomi, Unknown)
- BonjourBrowser events
- ARPService async helpers (subset)
- Device snapshot round-trip
- DeviceRepository CRUD

## Notes and limitations

- ARP and subnet scans rely on macOS tools; not available on iOS
- IPv6 handling is limited; primary focus is IPv4 local networks
- VPNs and link-local networks may affect MAC/vendor lookups

## Roadmap (highlights)

- Finish Phase 3 (service slimming and async boundaries)
- Phase 6+ UI polish and device details
- Broaden IPv6 support and add more classification rules

## License

TBD

## Acknowledgments

- IEEE OUI data for vendor identification
- Bonjour/mDNS on Apple platforms
- SwiftUI + Swift 6 concurrency

