import Foundation
import BonjourCore

/// Protocol abstraction for vendor lookups (MAC -> Vendor)
public protocol VendorLookupServiceProtocol: Sendable {
    func lookup(mac: String) async -> String?
}

/// Actor-backed vendor lookup service that owns a single OUILoader instance
/// and provides lightweight caching (including negative results) to avoid
/// repeated dictionary lookups or file reload work.
public actor VendorLookupService: VendorLookupServiceProtocol {
    private let loader: OUILoader

    /// Simple in-memory cache. We cache optionals so that negative lookups
    /// (nil vendor) are also remembered and we avoid repeated work.
    private var cache: [String: String?] = [:]

    public init() {
        self.loader = OUILoader()
    }

    public func lookup(mac: String) async -> String? {
        // Normalize MAC to uppercase OUI key (first 6 hex chars w/out colons)
        let key = mac.replacingOccurrences(of: ":", with: "").prefix(6).uppercased()
        if let cached = cache[key] { return cached }
        // OUILoader is internally thread-safe; synchronous call here is fine
        let vendor = await MainActor.run { loader.getVendorSync(for: mac) }
        cache[key] = vendor
        return vendor
    }
}
