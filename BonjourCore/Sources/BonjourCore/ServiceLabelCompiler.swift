import Foundation

public struct ServiceLabelCompiler: Sendable {
    public struct Result: Sendable {
        public let pillLabels: [String]
        public let overflow: Int

        public init(pillLabels: [String], overflow: Int) {
            self.pillLabels = pillLabels
            self.overflow = overflow
        }
    }

    private struct Key: Hashable, Sendable {
        let servicesHash: Int
        let maxVisible: Int

        init(services: Set<ServiceInfo>, maxVisible: Int) {
            var hasher = Hasher()
            for service in services.sorted(by: { ($0.name, $0.port, $0.type) < ($1.name, $1.port, $1.type) }) {
                hasher.combine(service.name)
                hasher.combine(service.port)
                hasher.combine(service.type)
            }
            hasher.combine(maxVisible)
            servicesHash = hasher.finalize()
            self.maxVisible = maxVisible
        }
    }

    private final class CacheState: @unchecked Sendable {
        private let lock = NSLock()
        private let maxEntries = 256
        private var cache: [Key: Result] = [:]
        private var hits: Int = 0
        private var misses: Int = 0

        func lookup(_ key: Key) -> Result? {
            lock.lock()
            defer { lock.unlock() }
            if let cached = cache[key] {
                hits += 1
                return cached
            }
            return nil
        }

        func store(_ result: Result, for key: Key) {
            lock.lock()
            defer { lock.unlock() }
            if cache.count >= maxEntries {
                cache.removeAll(keepingCapacity: true)
            }
            cache[key] = result
            misses += 1
        }

        func reset() {
            lock.lock()
            defer { lock.unlock() }
            cache.removeAll()
            hits = 0
            misses = 0
        }

        func stats() -> (hits: Int, misses: Int) {
            lock.lock()
            defer { lock.unlock() }
            return (hits, misses)
        }
    }

    public static let shared = ServiceLabelCompiler()
    private static let state = CacheState()

    public func compile(for services: Set<ServiceInfo>, maxVisible: Int = 8) -> Result {
        let key = Key(services: services, maxVisible: maxVisible)
        if let cached = Self.state.lookup(key) {
            return cached
        }
        if services.isEmpty {
            return Result(pillLabels: [], overflow: 0)
        }
        let grouped = Dictionary(grouping: services) { $0.displayName }
        var labels: [String] = []
        for name in grouped.keys.sorted() {
            if let list = grouped[name] {
                labels.append(list.count > 1 ? "\(name) ×\(list.count)" : name)
            }
        }
        var overflow = 0
        if labels.count > maxVisible {
            overflow = labels.count - maxVisible
            labels = Array(labels.prefix(maxVisible))
            labels.append("+\(overflow)")
        }
        let result = Result(pillLabels: labels, overflow: overflow)
        Self.state.store(result, for: key)
        return result
    }

    public static func resetStats() {
        state.reset()
    }

    public static func stats() -> (hits: Int, misses: Int) {
        state.stats()
    }
}
