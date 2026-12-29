# Needs Human Verification — BonjourScanner

Items that cannot be verified unattended with synthetic fixtures and simulators:

1. **Live LAN Bonjour/mDNS discovery:** Run the signed macOS and iOS apps on a real home/office Wi-Fi network to verify Local Network permission prompts, live `NetService` resolution, and device classification accuracy on physical Apple/IoT/printer hardware.
2. **macOS App Sandbox ARP behavior:** Confirm whether `sysctl` routing-table reads and `/usr/sbin/arp` / `/sbin/ping` fallback behave as expected under your final distribution entitlements (App Store vs Developer ID).
3. **iCloud Key-Value Sync across devices:** Test saving on macOS and restoring on a physical iPhone/iPad signed into the same Apple ID to confirm `NSUbiquitousKeyValueStore` external change notifications and merge logic.
4. **`Inject Git Version` dependency-analysis checkbox (optional warning cleanup):** In Xcode GUI, uncheck "Based on dependency analysis" on the `Inject Git Version` Run Script phase of target `BonjourScanner` so Xcode writes `"run-on-every-build": true` and removes the single benign script-phase warning. (`xcodeproj` CLI does not currently expose that flag.)
