@testable import BonjourScanner
import Testing

struct AppVersionTests {
    @Test func `Formats fleet version string from Info.plist dictionary`() {
        let version = AppVersion(infoDictionary: [
            "CFBundleShortVersionString": "2026.12.29",
            "CFBundleVersion": "2026122903",
            "GitCommit": "7399586"
        ])
        #expect(version.shortVersion == "2026.12.29")
        #expect(version.buildNumber == "2026122903")
        #expect(version.gitCommit == "7399586")
        #expect(version.displayString == "2026.12.29 (2026122903, 7399586)")
    }

    @Test func `Falls back cleanly when keys are missing or empty`() {
        let version = AppVersion(infoDictionary: [
            "CFBundleShortVersionString": "",
            "GitCommit": ""
        ])
        #expect(version.shortVersion == "dev")
        #expect(version.buildNumber == "0")
        #expect(version.gitCommit == "unknown")
        #expect(version.displayString == "dev (0, unknown)")
    }
}
