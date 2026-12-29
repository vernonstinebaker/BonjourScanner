import Foundation

extension DeviceClassifier {
    struct HostnamePatternStrategy: ClassificationStrategy {
        let patterns: [HostnameRule]
        let priority: Int

        func classify(context: Context) -> Classification? {
            let lowerHostname = context.hostname.lowercased()
            for rule in patterns where lowerHostname.contains(rule.pattern) {
                return Classification(
                    type: rule.deviceType,
                    confidence: rule.confidence,
                    reason: "Hostname contains '\(rule.pattern)'"
                )
            }
            return nil
        }
    }

    struct ServiceSignatureStrategy: ClassificationStrategy {
        let servicePatterns: [ServicePattern]
        let priority: Int

        struct ServicePattern: Sendable {
            let requiredServices: Set<String>
            let excludedServices: Set<String>
            let deviceType: String
            let confidence: DeviceTypeConfidence
            let reason: String
        }

        func classify(context: Context) -> Classification? {
            let serviceTypes = Set(
                context.services.map {
                    $0.type.lowercased()
                        .replacingOccurrences(of: ".local.", with: "")
                        .replacingOccurrences(of: ".", with: "")
                }
            )
            for pattern in servicePatterns {
                let required = Set(
                    pattern.requiredServices
                        .map { $0.lowercased().replacingOccurrences(of: ".", with: "") }
                )
                let excluded = Set(
                    pattern.excludedServices
                        .map { $0.lowercased().replacingOccurrences(of: ".", with: "") }
                )
                if required.isSubset(of: serviceTypes), excluded.isDisjoint(with: serviceTypes) {
                    if
                        pattern.deviceType == "Xiaomi Device",
                        let parsed = DeviceClassifier.parseXiaomiDeviceName(context.hostname.lowercased())
                    {
                        return Classification(type: parsed, confidence: .high, reason: "Xiaomi device name parsing")
                    }
                    return Classification(
                        type: pattern.deviceType,
                        confidence: pattern.confidence,
                        reason: pattern.reason
                    )
                }
            }
            return nil
        }
    }

    struct VendorServiceStrategy: ClassificationStrategy {
        let vendorPatterns: [String]
        let servicePatterns: [String]
        let deviceTypeBuilder: @Sendable (String) -> String
        let priority: Int

        func classify(context: Context) -> Classification? {
            guard let vendor = context.vendor?.lowercased() else { return nil }
            let lowerHostname = context.hostname.lowercased()
            let serviceTypes = Set(context.services.map { $0.type.lowercased() })
            let vendorMatch = vendorPatterns.contains { vendor.contains($0) }
            let serviceMatch = servicePatterns.contains { svc in serviceTypes.contains { $0.contains(svc) } }
            guard vendorMatch, serviceMatch else { return nil }
            let svcList = servicePatterns
                .filter { svc in serviceTypes.contains { $0.contains(svc) } }
                .joined(separator: ",")
            return Classification(
                type: deviceTypeBuilder(lowerHostname),
                confidence: .high,
                reason: "Vendor + service match (\(svcList))"
            )
        }
    }

    struct ModelHintStrategy: ClassificationStrategy {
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
                let deviceType = lowerHostname.contains("mini")
                    ? "Mac Mini"
                    : (lowerHostname.contains("book") ? "MacBook" : "Mac")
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

    static let strategies: [ClassificationStrategy] = [
        ModelHintStrategy(),
        HostnamePatternStrategy(
            patterns: [
                HostnameRule(pattern: "macbook air", deviceType: "MacBook Air", confidence: .high),
                HostnameRule(pattern: "macbook pro", deviceType: "MacBook Pro", confidence: .high),
                HostnameRule(pattern: "macbook", deviceType: "MacBook", confidence: .high),
                HostnameRule(pattern: "mac-mini", deviceType: "Mac Mini", confidence: .high),
                HostnameRule(pattern: "mac mini", deviceType: "Mac Mini", confidence: .high),
                HostnameRule(pattern: "imac", deviceType: "iMac", confidence: .high),
                HostnameRule(pattern: "iphone", deviceType: "iPhone", confidence: .high),
                HostnameRule(pattern: "ipad", deviceType: "iPad", confidence: .high),
                HostnameRule(pattern: "apple-tv", deviceType: "Apple TV", confidence: .medium),
                HostnameRule(pattern: "appletv", deviceType: "Apple TV", confidence: .medium),
                HostnameRule(pattern: "apple tv", deviceType: "Apple TV", confidence: .medium),
                HostnameRule(pattern: "tv", deviceType: "Apple TV", confidence: .low),
                HostnameRule(pattern: "homepod", deviceType: "HomePod", confidence: .medium),
                HostnameRule(pattern: "raspberrypi", deviceType: "Raspberry Pi", confidence: .medium),
                HostnameRule(pattern: "raspberry-pi", deviceType: "Raspberry Pi", confidence: .medium),
                HostnameRule(pattern: "mini", deviceType: "Mac Mini", confidence: .medium)
            ],
            priority: 90
        ),
        ServiceSignatureStrategy(
            servicePatterns: [
                .init(
                    requiredServices: ["_mediaremotetv._tcp"],
                    excludedServices: ["_raop._tcp", "_ssh._tcp", "_smb._tcp"],
                    deviceType: "Apple TV",
                    confidence: .high,
                    reason: "Media Remote TV signature"
                ),
                .init(
                    requiredServices: ["_airplay._tcp", "_raop._tcp", "_hap._tcp"],
                    excludedServices: ["_ssh._tcp", "_smb._tcp", "_afp._tcp", "_rfb._tcp", "_mediaremotetv._tcp"],
                    deviceType: "HomePod",
                    confidence: .high,
                    reason: "AirPlay + RAOP + HomeKit signature"
                ),
                .init(
                    requiredServices: ["_airplay._tcp"],
                    excludedServices: ["_hap._tcp", "_ssh._tcp", "_smb._tcp", "_afp._tcp", "_rfb._tcp"],
                    deviceType: "Apple TV",
                    confidence: .medium,
                    reason: "AirPlay without HomeKit (Apple TV)"
                ),
                .init(
                    requiredServices: ["_ipp._tcp", "_printer._tcp"],
                    excludedServices: [],
                    deviceType: "Network Printer",
                    confidence: .medium,
                    reason: "IPP + Printer services"
                ),
                .init(
                    requiredServices: ["_miio._udp"],
                    excludedServices: [],
                    deviceType: "Xiaomi Device",
                    confidence: .low,
                    reason: "MiIO service (generic)"
                )
            ],
            priority: 80
        ),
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
        ServiceSignatureStrategy(
            servicePatterns: [
                .init(
                    requiredServices: ["_hap._tcp"],
                    excludedServices: [],
                    deviceType: "HomeKit Accessory",
                    confidence: .low,
                    reason: "HomeKit service only"
                ),
                .init(
                    requiredServices: ["_ssh._tcp"],
                    excludedServices: [],
                    deviceType: "SSH Server",
                    confidence: .low,
                    reason: "SSH service only"
                ),
                .init(
                    requiredServices: ["_smb._tcp"],
                    excludedServices: [],
                    deviceType: "File Server",
                    confidence: .low,
                    reason: "SMB file sharing"
                )
            ],
            priority: 60
        )
    ]

    public static func parseXiaomiDeviceName(_ hostname: String) -> String? {
        let lowerHostname = hostname.lowercased()
        let devicePatterns: [(pattern: String, deviceType: String)] = [
            ("airpurifier", "Air Purifier"), ("air-purifier", "Air Purifier"),
            ("zhimi-airpurifier", "Air Purifier"), ("humidifier", "Humidifier"),
            ("zhimi-humidifier", "Humidifier"), ("fan", "Fan"), ("zhimi-fan", "Fan"),
            ("bulb", "Smart Bulb"), ("light", "Smart Light"), ("yeelink-light", "Smart Light"),
            ("switch", "Smart Switch"), ("plug", "Smart Plug"), ("socket", "Smart Socket"),
            ("sensor", "Sensor"), ("gateway", "Smart Gateway"), ("weather", "Weather Station"),
            ("camera", "Smart Camera"), ("xiaofang", "Smart Camera"), ("vacuum", "Robot Vacuum"),
            ("sweeper", "Robot Vacuum"), ("repeater", "Network Repeater"),
            ("extender", "Network Extender"), ("amplifier", "WiFi Amplifier"),
            ("lock", "Smart Lock"), ("door", "Smart Door Lock"),
            ("thermostat", "Thermostat"), ("heater", "Smart Heater"),
            ("xiaomi", "Xiaomi Device"), ("yeelink", "Yeelight Device"),
            ("zhimi", "Zhimi Device"), ("miot", "MiOT Device")
        ]
        for (pattern, deviceType) in devicePatterns where lowerHostname.contains(pattern) {
            return deviceType
        }
        if lowerHostname.contains("xiaomi") || lowerHostname.contains("miio") {
            return "Xiaomi Device"
        }
        return nil
    }
}
