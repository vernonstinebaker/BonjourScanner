// filepath: BonjourScanner/Services/BonjourBrowser.swift
import Foundation

/// Minimal Bonjour event type for stream-based discovery
public enum BonjourEvent: Equatable {
    case found(name: String, type: String, domain: String)
    case removed(name: String, type: String, domain: String)
    case error(message: String)
}

/// Minimal browser that exposes an AsyncStream of BonjourEvent.
/// NOTE: This initial version is stream-first and testable; NetServiceBrowser wiring can be added incrementally.
public final class BonjourBrowser {
    public typealias Event = BonjourEvent

    private let stream: AsyncStream<Event>
    private var continuation: AsyncStream<Event>.Continuation?

    public init() {
        var localContinuation: AsyncStream<Event>.Continuation?
        self.stream = AsyncStream<Event> { continuation in
            continuation.onTermination = { _ in }
            localContinuation = continuation
        }
        self.continuation = localContinuation
    }

    /// Returns the event stream for consumers
    public func events() -> AsyncStream<Event> { stream }

    // MARK: - Test hooks (safe no-ops in release)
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
