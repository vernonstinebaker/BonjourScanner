// filepath: BonjourScanner/Services/BonjourBrowser.swift
import Foundation

/// Minimal Bonjour event type for stream-based discovery
public enum BonjourEvent: Equatable {
    case found(name: String, type: String, domain: String)
    case removed(name: String, type: String, domain: String)
    case error(message: String)
}

/// Minimal browser that exposes an AsyncStream of BonjourEvent.
/// Stream-first and testable; system NetServiceBrowser wiring can be disabled for tests.
public final class BonjourBrowser: NSObject, NetServiceBrowserDelegate {
    public typealias Event = BonjourEvent

    private let stream: AsyncStream<Event>
    private var continuation: AsyncStream<Event>.Continuation?

    // Feature flag: allow tests to disable spawning real NetServiceBrowser instances
    private let enableSystemBrowsing: Bool

    // Active browsers and state
    private var serviceBrowsers: [String: NetServiceBrowser] = [:]
    private var started = false

    // Common service types to browse when started
    private let commonServiceTypes: [String] = [
        "_http._tcp.", "_https._tcp.", "_ssh._tcp.", "_smb._tcp.",
        "_afpovertcp._tcp.", "_airplay._tcp.", "_raop._tcp.", "_hap._tcp.",
        "_homekit._tcp.", "_miio._udp.", "_ipp._tcp.", "_printer._tcp.",
        "_googlecast._tcp.", "_spotify-connect._tcp.", "_rfb._tcp.",
        "_mediaremotetv._tcp.", "_asquic._udp.", "_companion-link._tcp.",
        "_touch-able._tcp.", "_sleep-proxy._udp.", "_device-info._tcp."
    ]

    public init(enableSystemBrowsing: Bool = true) {
        self.enableSystemBrowsing = enableSystemBrowsing
        var localContinuation: AsyncStream<Event>.Continuation?
        self.stream = AsyncStream<Event> { continuation in
            continuation.onTermination = { _ in }
            localContinuation = continuation
        }
        self.continuation = localContinuation
        super.init()
    }

    /// Legacy test compatibility initializer retained (flag now honored)

    /// Returns the event stream for consumers
    public func events() -> AsyncStream<Event> { stream }

    // MARK: - Control
    public func start(domain: String = "local.") {
        if started { return }
        started = true
        guard enableSystemBrowsing else { return }
        for type in commonServiceTypes {
            if serviceBrowsers[type] != nil { continue }
            let browser = NetServiceBrowser()
            browser.delegate = self
            browser.searchForServices(ofType: type, inDomain: domain)
            serviceBrowsers[type] = browser
        }
    }

    public func stop() {
        if !started { return }
        started = false
        serviceBrowsers.values.forEach { $0.stop() }
        serviceBrowsers.removeAll()
    }

    // MARK: - NetServiceBrowserDelegate
    public func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        let type = service.type
        let domain = service.domain.isEmpty ? "local." : service.domain
        continuation?.yield(.found(name: service.name, type: type, domain: domain))
    }

    public func netServiceBrowser(_ browser: NetServiceBrowser, didRemove service: NetService, moreComing: Bool) {
        let type = service.type
        let domain = service.domain.isEmpty ? "local." : service.domain
        continuation?.yield(.removed(name: service.name, type: type, domain: domain))
    }

    public func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String : NSNumber]) {
        let code = errorDict[NetService.errorCode]?.intValue ?? -1
        continuation?.yield(.error(message: "Browser search failed (code: \(code))"))
    }

    // MARK: - Test hooks
    /// Emits a found event (used by tests; in production wired from NetServiceBrowser delegate callbacks)
    public func testEmitFound(name: String, type: String, domain: String) {
        continuation?.yield(.found(name: name, type: type, domain: domain))
    }

    /// Emits a removed event (used by tests; in production wired from NetServiceBrowser delegate callbacks)
    public func testEmitRemoved(name: String, type: String, domain: String) {
        continuation?.yield(.removed(name: name, type: type, domain: domain))
    }

    /// Emits an error event (used by tests; in production wired from delegate)
    public func testEmitError(_ message: String) {
        continuation?.yield(.error(message: message))
    }
}
