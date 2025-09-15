import Foundation

struct ServiceLabelCompiler {
    struct Result { let pillLabels: [String]; let overflow: Int }
    private struct Key: Hashable {
        let servicesHash: Int
        let maxVisible: Int
        init(services: Set<ServiceInfo>, maxVisible: Int) {
            var hasher = Hasher()
            for s in services.sorted(by: { ($0.name, $0.port, $0.type) < ($1.name, $1.port, $1.type) }) {
                hasher.combine(s.name)
                hasher.combine(s.port)
                hasher.combine(s.type)
            }
            hasher.combine(maxVisible)
            servicesHash = hasher.finalize()
            self.maxVisible = maxVisible
        }
    }

    static let shared = ServiceLabelCompiler()

    private static var cache: [Key: Result] = [:]
    private static var hits: Int = 0
    private static var misses: Int = 0

    func compile(for services: Set<ServiceInfo>, maxVisible: Int = 8) -> Result {
        let key = Key(services: services, maxVisible: maxVisible)
        if let cached = ServiceLabelCompiler.cache[key] { ServiceLabelCompiler.hits += 1; return cached }
        if services.isEmpty { return Result(pillLabels: [], overflow: 0) }
        let grouped = Dictionary(grouping: services) { $0.displayName }
        var labels: [String] = []
        for name in grouped.keys.sorted() {
            if let list = grouped[name] { labels.append(list.count > 1 ? "\(name) ×\(list.count)" : name) }
        }
        var overflow = 0
        if labels.count > maxVisible {
            overflow = labels.count - maxVisible
            labels = Array(labels.prefix(maxVisible))
            labels.append("+\(overflow)")
        }
        let result = Result(pillLabels: labels, overflow: overflow)
        ServiceLabelCompiler.cache[key] = result
        ServiceLabelCompiler.misses += 1
        return result
    }

    static func resetStats() { cache.removeAll(); hits = 0; misses = 0 }
    static func stats() -> (hits: Int, misses: Int) { (hits, misses) }
}
