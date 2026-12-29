import Foundation

public enum DeviceClassifier {
    public struct Classification: Sendable {
        let type: String?
        let confidence: DeviceTypeConfidence
        let reason: String
    }

    public enum DeviceTypeConfidence: Int, Comparable, CustomStringConvertible, Sendable {
        case unknown = 0, low = 1, medium = 2, high = 3

        public static func < (lhs: DeviceTypeConfidence, rhs: DeviceTypeConfidence) -> Bool {
            lhs.rawValue < rhs.rawValue
        }

        public static func == (lhs: DeviceTypeConfidence, rhs: DeviceTypeConfidence) -> Bool {
            lhs.rawValue == rhs.rawValue
        }

        public var description: String {
            switch self {
            case .unknown: "Unknown"
            case .low: "Low"
            case .medium: "Medium"
            case .high: "High"
            }
        }
    }

    public struct Context: Sendable {
        let hostname: String
        let vendor: String?
        let modelHint: String?
        let services: Set<ServiceInfo>
    }

    struct HostnameRule: Sendable {
        let pattern: String
        let deviceType: String
        let confidence: DeviceTypeConfidence
    }

    protocol ClassificationStrategy: Sendable {
        func classify(context: Context) -> Classification?
        var priority: Int { get }
    }

    public static func classify(_ ctx: Context) -> Classification {
        for strategy in strategies.sorted(by: { $0.priority > $1.priority }) {
            if let result = strategy.classify(context: ctx) {
                return result
            }
        }
        return fallbackClassify(ctx)
    }

    private static func fallbackClassify(_ ctx: Context) -> Classification {
        let lowerHostname = ctx.hostname.lowercased()
        let serviceTypes = Set(
            ctx.services.map {
                $0.type.lowercased()
                    .replacingOccurrences(of: ".local.", with: "")
                    .replacingOccurrences(of: ".", with: "")
            }
        )
        let vendorLower = (ctx.vendor ?? "").lowercased()

        if vendorLower.contains("raspberry") {
            return Classification(type: "Raspberry Pi", confidence: .medium, reason: "Raspberry vendor OUI")
        }

        if serviceTypes.contains(where: { $0.contains("asquic") }) {
            return classifyASQUIC(serviceTypes: serviceTypes, lowerHostname: lowerHostname)
        }

        return Classification(type: nil, confidence: .unknown, reason: "Insufficient signals")
    }

    private static func classifyASQUIC(serviceTypes: Set<String>, lowerHostname: String) -> Classification {
        let hasRAOP = serviceTypes.contains { $0.contains("raop") }
        let hasAirPlay = serviceTypes.contains { $0.contains("airplay") }
        let hasHomeKit = serviceTypes.contains { $0.contains("hap") }
        let hasCompanion = serviceTypes.contains { $0.contains("companion") }

        if hasRAOP, hasAirPlay, hasHomeKit {
            return Classification(type: "HomePod", confidence: .medium, reason: "ASQUIC + AirPlay + RAOP + HomeKit")
        }
        if hasRAOP, hasAirPlay, !hasHomeKit {
            return Classification(type: "Apple TV", confidence: .medium, reason: "ASQUIC + AirPlay + RAOP (no HomeKit)")
        }
        if hasAirPlay, !hasRAOP {
            return Classification(type: "Apple TV", confidence: .medium, reason: "ASQUIC + AirPlay")
        }
        if hasCompanion {
            let type = lowerHostname.contains("ipad") ? "iPad" : "iPhone"
            return Classification(type: type, confidence: .low, reason: "ASQUIC + Companion Link")
        }
        return Classification(type: nil, confidence: .unknown, reason: "Insufficient signals")
    }
}
