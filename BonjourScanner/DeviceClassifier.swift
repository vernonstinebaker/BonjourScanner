import Foundation

struct DeviceClassifier {
    struct Classification {
        let type: String?
        let confidence: DeviceTypeConfidence
        let reason: String
    }

    enum DeviceTypeConfidence: Int, Comparable, CustomStringConvertible {
        case unknown = 0, low = 1, medium = 2, high = 3
        static func < (lhs: DeviceTypeConfidence, rhs: DeviceTypeConfidence) -> Bool { lhs.rawValue < rhs.rawValue }
        var description: String { switch self { case .unknown: return "Unknown"; case .low: return "Low"; case .medium: return "Medium"; case .high: return "High" } }
    }

    struct Context {
        let hostname: String
        let vendor: String?
        let modelHint: String?
        let services: Set<ServiceInfo>
    }

    // MARK: - Strategy Pattern for Extensible Classification

    /// Protocol for classification strategies
    protocol ClassificationStrategy {
        func classify(context: Context) -> Classification?
        var priority: Int { get } // Higher priority = evaluated first
    }

    /// Configuration-based hostname pattern strategy
    struct HostnamePatternStrategy: ClassificationStrategy {
        let patterns: [(pattern: String, deviceType: String, confidence: DeviceTypeConfidence)]
        let priority: Int

        func classify(context: Context) -> Classification? {
            let lowerHostname = context.hostname.lowercased()
            for (pattern, deviceType, confidence) in patterns {
                if lowerHostname.contains(pattern) {
                    return Classification(type: deviceType, confidence: confidence, reason: "Hostname contains '\(pattern)'")
                }
            }
            return nil
        }
    }

    /// Service signature-based strategy
    struct ServiceSignatureStrategy: ClassificationStrategy {
        let servicePatterns: [ServicePattern]
        let priority: Int

        struct ServicePattern {
            let requiredServices: Set<String>
            let excludedServices: Set<String>
            let deviceType: String
            let confidence: DeviceTypeConfidence
            let reason: String
        }

        func classify(context: Context) -> Classification? {
            let serviceTypes = Set(context.services.map { $0.type.lowercased().replacingOccurrences(of: ".local.", with: "").replacingOccurrences(of: ".", with: "") })

            for pattern in servicePatterns {
                let normalizedRequired = Set(pattern.requiredServices.map { $0.lowercased().replacingOccurrences(of: ".", with: "") })
                let normalizedExcluded = Set(pattern.excludedServices.map { $0.lowercased().replacingOccurrences(of: ".", with: "") })

                let hasRequired = normalizedRequired.isSubset(of: serviceTypes)
                let hasExcluded = !normalizedExcluded.isDisjoint(with: serviceTypes)

                if hasRequired && !hasExcluded {
                    return Classification(type: pattern.deviceType, confidence: pattern.confidence, reason: pattern.reason)
                }
            }
            return nil
        }
    }

    /// Vendor + service combination strategy
    struct VendorServiceStrategy: ClassificationStrategy {
        let vendorPatterns: [String]
        let servicePatterns: [String]
        let deviceTypeBuilder: (String) -> String
        let priority: Int

        func classify(context: Context) -> Classification? {
            guard let vendor = context.vendor?.lowercased() else { return nil }
            let lowerHostname = context.hostname.lowercased()
            let serviceTypes = Set(context.services.map { $0.type.lowercased() })

            let vendorMatch = vendorPatterns.contains { vendor.contains($0) }
            let serviceMatch = servicePatterns.contains { svc in
                serviceTypes.contains { $0.contains(svc) }
            }

            if vendorMatch && serviceMatch {
                let deviceType = deviceTypeBuilder(lowerHostname)
                let svcList = servicePatterns.filter { svc in
                    serviceTypes.contains { $0.contains(svc) }
                }.joined(separator: ",")
                return Classification(
                    type: deviceType,
                    confidence: .high,
                    reason: "Vendor + service match (\(svcList))"
                )
            }
            return nil
        }
    }
    // MARK: - Configurable Classification Strategies

    private static let strategies: [ClassificationStrategy] = [
        // High priority: Model hint patterns
        ModelHintStrategy(),

        // High priority: Specific hostname patterns (most specific first)
        HostnamePatternStrategy(patterns: [
            ("macbook air", "MacBook Air", .high),
            ("macbook pro", "MacBook Pro", .high),
            ("macbook", "MacBook", .high),
            ("mac-mini", "Mac Mini", .high),
            ("mac mini", "Mac Mini", .high),
            ("imac", "iMac", .high),
            ("iphone", "iPhone", .high),
            ("ipad", "iPad", .high),
             ("apple-tv", "Apple TV", .medium),
             ("appletv", "Apple TV", .medium),
             ("apple tv", "Apple TV", .medium),
             ("AppleTV", "Apple TV", .medium),
             ("tv", "Apple TV", .low), // Lower priority fallback
            ("homepod", "HomePod", .medium),
            ("raspberrypi", "Raspberry Pi", .medium),
            ("raspberry-pi", "Raspberry Pi", .medium),
            ("mini", "Mac Mini", .medium) // Lower priority fallback
        ], priority: 90),

        // Medium priority: Service signature patterns
        ServiceSignatureStrategy(servicePatterns: [
            // High confidence patterns first
            ServiceSignatureStrategy.ServicePattern(
                requiredServices: ["_mediaremotetv._tcp"],
                excludedServices: ["_raop._tcp", "_ssh._tcp", "_smb._tcp"],
                deviceType: "Apple TV",
                confidence: .high,
                reason: "Media Remote TV signature"
            ),
            ServiceSignatureStrategy.ServicePattern(
                requiredServices: ["_airplay._tcp", "_raop._tcp", "_hap._tcp"],
                excludedServices: ["_ssh._tcp", "_smb._tcp", "_afp._tcp", "_rfb._tcp", "_mediaremotetv._tcp"],
                deviceType: "HomePod",
                confidence: .high,
                reason: "AirPlay + RAOP + HomeKit signature"
            ),
            // Medium confidence patterns - Apple TV patterns before HomePod to avoid misclassification
            ServiceSignatureStrategy.ServicePattern(
                requiredServices: ["_airplay._tcp"],
                excludedServices: ["_raop._tcp", "_hap._tcp", "_ssh._tcp", "_smb._tcp", "_afp._tcp", "_rfb._tcp"],
                deviceType: "Apple TV",
                confidence: .medium,
                reason: "AirPlay without RAOP/HomeKit (Apple TV)"
            ),
            ServiceSignatureStrategy.ServicePattern(
                requiredServices: ["_airplay._tcp", "_raop._tcp"],
                excludedServices: ["_ssh._tcp", "_smb._tcp", "_afp._tcp", "_rfb._tcp", "_mediaremotetv._tcp"],
                deviceType: "HomePod",
                confidence: .medium,
                reason: "AirPlay + RAOP signature"
            ),
            ServiceSignatureStrategy.ServicePattern(
                requiredServices: ["_airplay._tcp", "_hap._tcp", "_raop._tcp"],
                excludedServices: ["_ssh._tcp", "_smb._tcp", "_afp._tcp", "_rfb._tcp", "_mediaremotetv._tcp"],
                deviceType: "HomePod",
                confidence: .medium,
                reason: "AirPlay + HomeKit + RAOP signature"
            ),
            ServiceSignatureStrategy.ServicePattern(
                requiredServices: ["_airplay._tcp", "_raop._tcp"],
                excludedServices: ["_ssh._tcp", "_smb._tcp", "_afp._tcp", "_rfb._tcp", "_mediaremotetv._tcp"],
                deviceType: "HomePod",
                confidence: .medium,
                reason: "AirPlay + RAOP signature"
            ),
            ServiceSignatureStrategy.ServicePattern(
                requiredServices: ["_airplay._tcp", "_hap._tcp", "_raop._tcp"],
                excludedServices: ["_ssh._tcp", "_smb._tcp", "_afp._tcp", "_rfb._tcp", "_mediaremotetv._tcp"],
                deviceType: "HomePod",
                confidence: .medium,
                reason: "AirPlay + HomeKit + RAOP signature"
            ),
            ServiceSignatureStrategy.ServicePattern(
                requiredServices: ["_mediaremotetv._tcp"],
                excludedServices: ["_raop._tcp", "_ssh._tcp", "_smb._tcp"],
                deviceType: "Apple TV",
                confidence: .high,
                reason: "Media Remote TV signature"
            ),
            ServiceSignatureStrategy.ServicePattern(
                requiredServices: ["_airplay._tcp"],
                excludedServices: ["_raop._tcp", "_hap._tcp", "_ssh._tcp", "_smb._tcp", "_afp._tcp", "_rfb._tcp"],
                deviceType: "Apple TV",
                confidence: .medium,
                reason: "AirPlay without RAOP/HomeKit (Apple TV)"
            ),
            ServiceSignatureStrategy.ServicePattern(
                requiredServices: ["_ipp._tcp", "_printer._tcp"],
                excludedServices: [],
                deviceType: "Network Printer",
                confidence: .medium,
                reason: "IPP + Printer services"
            ),
            ServiceSignatureStrategy.ServicePattern(
                requiredServices: ["_miio._udp"],
                excludedServices: [],
                deviceType: "Xiaomi Mi Device",
                confidence: .medium,
                reason: "MiIO service"
            )
        ], priority: 80),

        // Medium priority: Vendor + service combinations
        VendorServiceStrategy(
            vendorPatterns: ["apple"],
            servicePatterns: ["_ssh._tcp", "_smb._tcp", "_afp._tcp", "_rfb._tcp", "_sleep-proxy._udp"],
            deviceTypeBuilder: { hostname in
                if hostname.contains("mini") { return "Mac Mini" }
                if hostname.contains("imac") { return "iMac" }
                if hostname.contains("macbook") {
                    if hostname.contains("air") { return "MacBook Air" }
                    if hostname.contains("pro") { return "MacBook Pro" }
                    return "MacBook"
                }
                return "Mac"
            },
            priority: 70
        ),

        // Low priority: Individual service patterns
        ServiceSignatureStrategy(servicePatterns: [
            ServiceSignatureStrategy.ServicePattern(
                requiredServices: ["_hap._tcp"],
                excludedServices: [],
                deviceType: "HomeKit Accessory",
                confidence: .low,
                reason: "HomeKit service only"
            ),
            ServiceSignatureStrategy.ServicePattern(
                requiredServices: ["_ssh._tcp"],
                excludedServices: [],
                deviceType: "SSH Server",
                confidence: .low,
                reason: "SSH service only"
            ),
            ServiceSignatureStrategy.ServicePattern(
                requiredServices: ["_smb._tcp"],
                excludedServices: [],
                deviceType: "File Server",
                confidence: .low,
                reason: "SMB file sharing"
            )
        ], priority: 60)
    ]

    static func classify(_ ctx: Context) -> Classification {
        // Execute strategies in priority order
        for strategy in strategies.sorted(by: { $0.priority > $1.priority }) {
            if let result = strategy.classify(context: ctx) {
                return result
            }
        }

        // Fallback: Check for additional patterns not covered by strategies
        let lowerHostname = ctx.hostname.lowercased()
        let serviceTypes = Set(ctx.services.map { $0.type.lowercased() })
        let vendorLower = (ctx.vendor ?? "").lowercased()

        // Additional fallback patterns
        if vendorLower.contains("raspberry") {
            return Classification(type: "Raspberry Pi", confidence: .medium, reason: "Raspberry vendor OUI")
        }

        if serviceTypes.contains(where: { $0.contains("asquic") }) {
            let hasRAOP = serviceTypes.contains(where: { $0.contains("raop") })
            let hasAirPlay = serviceTypes.contains(where: { $0.contains("airplay") })
            let hasCompanion = serviceTypes.contains(where: { $0.contains("companion") })

            if hasRAOP && hasAirPlay {
                return Classification(type: "HomePod", confidence: .medium, reason: "ASQUIC + AirPlay + RAOP")
            }
            if hasAirPlay && !hasRAOP {
                return Classification(type: "Apple TV", confidence: .medium, reason: "ASQUIC + AirPlay")
            }
            if hasCompanion {
                return Classification(type: lowerHostname.contains("ipad") ? "iPad" : "iPhone", confidence: .low, reason: "ASQUIC + Companion Link")
            }
        }

        return Classification(type: nil, confidence: .unknown, reason: "Insufficient signals")
    }

    // MARK: - Model Hint Strategy (High Priority)

    private struct ModelHintStrategy: ClassificationStrategy {
        let priority: Int = 100

        func classify(context: Context) -> Classification? {
            guard let modelHint = context.modelHint, !modelHint.isEmpty else { return nil }
            let lowerHint = modelHint.lowercased()
            let lowerHostname = context.hostname.lowercased()

            if lowerHint.contains("appletv") {
                return Classification(type: "Apple TV", confidence: .high, reason: "Model hint: \(modelHint)")
            }
            if lowerHint.contains("audioaccessory") || lowerHint.contains("homepod") {
                return Classification(type: "HomePod", confidence: .high, reason: "Model hint: \(modelHint)")
            }
            if lowerHint.contains("mac") {
                let deviceType = lowerHostname.contains("mini") ? "Mac Mini" :
                                (lowerHostname.contains("book") ? "MacBook" : "Mac")
                return Classification(type: deviceType, confidence: .high, reason: "Model hint: \(modelHint)")
            }
            if lowerHint.contains("iphone") {
                return Classification(type: "iPhone", confidence: .high, reason: "Model hint: \(modelHint)")
            }
            if lowerHint.contains("ipad") {
                return Classification(type: "iPad", confidence: .high, reason: "Model hint: \(modelHint)")
            }

            return nil
        }
    }
}
