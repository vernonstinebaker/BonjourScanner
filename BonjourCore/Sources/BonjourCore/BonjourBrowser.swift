// filepath: BonjourScanner/Services/BonjourBrowser.swift
import Foundation

/// Minimal Bonjour event type for stream-based discovery
public enum BonjourEvent: Equatable, Sendable {
    case found(name: String, type: String, domain: String)
    case removed(name: String, type: String, domain: String)
    case error(message: String)
}

/// Main-actor isolated Bonjour browser exposing an AsyncStream of events.
/// NetServiceBrowser objects must be created and used on the main thread / main runloop.
@MainActor
public final class BonjourBrowser: NSObject, @MainActor NetServiceBrowserDelegate {
    public typealias Event = BonjourEvent

    // Stream + continuation
    private let stream: AsyncStream<Event>
    private var continuation: AsyncStream<Event>.Continuation?

    // Browsing state
    private var serviceBrowsers: [String: NetServiceBrowser] = [:]
    private var started = false
    private let enableSystemBrowsing: Bool

    /// Common service types to browse when started
    public static let commonServiceTypes: [String] = [
        "_http._tcp.", "_https._tcp.", "_ssh._tcp.", "_smb._tcp.",
        "_afpovertcp._tcp.", "_airplay._tcp.", "_raop._tcp.", "_hap._tcp.",
        "_homekit._tcp.", "_miio._udp.", "_ipp._tcp.", "_printer._tcp.",
        "_googlecast._tcp.", "_spotify-connect._tcp.", "_rfb._tcp.",
        "_mediaremotetv._tcp.", "_asquic._udp.", "_companion-link._tcp.",
        "_touch-able._tcp.", "_sleep-proxy._udp.", "_device-info._tcp.",
        "_adisk._tcp."
    ]

    public init(enableSystemBrowsing: Bool = true) {
        self.enableSystemBrowsing = enableSystemBrowsing
        var localContinuation: AsyncStream<Event>.Continuation?
        stream = AsyncStream<Event> { continuation in
            localContinuation = continuation
        }
        super.init()
        continuation = localContinuation
    }

    /// Returns the event stream for consumers.
    /// Marked nonisolated so iteration can occur off the main actor.
    nonisolated public func events() -> AsyncStream<Event> { stream }

    // MARK: - Control

    public func start(domain: String = "local.") {
        guard !started else { return }
        started = true
        guard enableSystemBrowsing else { return }
        for type in Self.commonServiceTypes {
            if serviceBrowsers[type] != nil { continue }
            let browser = NetServiceBrowser()
            browser.delegate = self
            browser.searchForServices(ofType: type, inDomain: domain)
            serviceBrowsers[type] = browser
        }
    }

    public func stop() {
        guard started else { return }
        started = false
        serviceBrowsers.values.forEach { $0.stop() }
        serviceBrowsers.removeAll()
    }

    public func restart(domain: String = "local.") {
        stop()
        start(domain: domain)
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

    public func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]) {
        let code = errorDict[NetService.errorCode]?.intValue ?? -1
        continuation?.yield(.error(message: "Browser search failed (code: \(code))"))
    }

    // MARK: - Test hooks

    public func testEmitFound(name: String, type: String, domain: String) {
        continuation?.yield(.found(name: name, type: type, domain: domain))
    }

    public func testEmitRemoved(name: String, type: String, domain: String) {
        continuation?.yield(.removed(name: name, type: type, domain: domain))
    }

    public func testEmitError(_ message: String) {
        continuation?.yield(.error(message: message))
    }
}

// MARK: - Lightweight Sendable handle

public struct BonjourBrowserHandle: Sendable {
    private let _start: @Sendable (_ domain: String) -> Void
    private let _stop: @Sendable () -> Void
    private let _restart: @Sendable (_ domain: String) -> Void
    private let _events: @Sendable () -> AsyncStream<BonjourEvent>

    init(
        start: @escaping @Sendable (_ domain: String) -> Void,
        stop: @escaping @Sendable () -> Void,
        restart: @escaping @Sendable (_ domain: String) -> Void,
        events: @escaping @Sendable () -> AsyncStream<BonjourEvent>
    ) {
        _start = start
        _stop = stop
        _restart = restart
        _events = events
    }

    public func start(domain: String = "local.") { _start(domain) }
    public func stop() { _stop() }
    public func restart(domain: String = "local.") { _restart(domain) }
    public func events() -> AsyncStream<BonjourEvent> { _events() }
}

public extension BonjourBrowser {
    func makeHandle() -> BonjourBrowserHandle {
        let stream = events()
        return BonjourBrowserHandle(start: { [weak self] domain in
            Task { @MainActor [weak self] in self?.start(domain: domain) }
        }, stop: { [weak self] in
            Task { @MainActor [weak self] in self?.stop() }
        }, restart: { [weak self] domain in
            Task { @MainActor [weak self] in self?.restart(domain: domain) }
        }, events: {
            stream
        })
    }
}
