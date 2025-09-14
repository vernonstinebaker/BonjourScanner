import Foundation
import SwiftUI

struct ServiceLabelCompiler {
    struct Result { let pillLabels: [String]; let overflow: Int }
    func compile(for services: Set<ServiceInfo>, maxVisible: Int = 8) -> Result {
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
        return Result(pillLabels: labels, overflow: overflow)
    }
}
