// Device.swift
// Models for BonjourScanner devices

import Foundation

/// Method used to discover the device
public enum DiscoveryMethod: String, Codable, Sendable {
    case bonjour = "Bonjour"
    case arp = "ARP"
}

/// Represents a discovered network device
public struct Device: Codable, Equatable, Sendable {
    public var hostname: String
    public var ips: Set<String>
    public var services: Set<ServiceInfo>
    public var mac: String?
    public var vendor: String?
    public var deviceType: String?
    public var modelHint: String?
    public var deviceTypeConfidence: DeviceTypeConfidence = .unknown
    public var classificationReason: String?
    public var firstSeen: Date?
    public var lastSeen: Date?
    public var discoveryMethod: DiscoveryMethod?

    /// Determines if the device is considered online based on recent activity
    public var isOnline: Bool {
        guard let lastSeen = lastSeen else { return false }
        return Date().timeIntervalSince(lastSeen) < 300 // 5 minutes
    }

    public init(hostname: String, ips: Set<String>, services: Set<ServiceInfo>, mac: String? = nil, vendor: String? = nil, deviceType: String? = nil, modelHint: String? = nil, deviceTypeConfidence: DeviceTypeConfidence = .unknown, classificationReason: String? = nil, firstSeen: Date? = nil, lastSeen: Date? = nil, discoveryMethod: DiscoveryMethod? = nil) {
        self.hostname = hostname
        self.ips = ips
        self.services = services
        self.mac = mac
        self.vendor = vendor
        self.deviceType = deviceType
        self.modelHint = modelHint
        self.deviceTypeConfidence = deviceTypeConfidence
        self.classificationReason = classificationReason
        self.firstSeen = firstSeen
        self.lastSeen = lastSeen
        self.discoveryMethod = discoveryMethod
    }


    /// Returns the best IP address for display, prioritizing network IPs over localhost
    public var bestDisplayIP: String? {
        let ipv4Addresses = ips.filter { !$0.contains(":") } // Filter out IPv6

        // Prioritize: network IPs (192.168.x.x, 10.x.x.x, 172.16-31.x.x) > link-local (169.254.x.x) > localhost (127.x.x.x)
        let candidates = ipv4Addresses.map { ip -> (ip: String, priority: Int) in
            if ip.hasPrefix("127.") {
                return (ip, 0) // Lowest priority - localhost
            } else if ip.hasPrefix("169.254.") {
                return (ip, 1) // Low priority - link-local
            } else if ip.hasPrefix("192.168.") || ip.hasPrefix("10.") || (ip.hasPrefix("172.") && {
                // Check if it's in 172.16-31 range
                let components = ip.split(separator: ".")
                guard components.count >= 2, let secondOctet = Int(components[1]) else { return false }
                return secondOctet >= 16 && secondOctet <= 31
            }()) {
                return (ip, 3) // Highest priority - private network
            } else {
                return (ip, 2) // Medium priority - other IPs
            }
        }

        // Sort by priority (highest first) and return the best IP
        return candidates.sorted { $0.priority > $1.priority }.first?.ip
    }

    public static func == (lhs: Device, rhs: Device) -> Bool {
        lhs.hostname == rhs.hostname &&
        lhs.ips == rhs.ips &&
        lhs.services == rhs.services &&
        lhs.mac == rhs.mac &&
        lhs.vendor == rhs.vendor &&
        lhs.deviceType == rhs.deviceType &&
        lhs.modelHint == rhs.modelHint &&
        lhs.deviceTypeConfidence == rhs.deviceTypeConfidence &&
        lhs.classificationReason == rhs.classificationReason &&
        lhs.firstSeen == rhs.firstSeen &&
        lhs.lastSeen == rhs.lastSeen &&
        lhs.discoveryMethod == rhs.discoveryMethod
    }
}

/// Confidence level for device type classification
public enum DeviceTypeConfidence: Int, Comparable, CustomStringConvertible, Codable, Sendable {
}

/// Represents a fine-grained mutation to the device collection
public enum DeviceMutation: Sendable, Equatable {
    case create(key: String, device: Device)
    case update(key: String, device: Device)
    case remove(key: String)
    case clear
    case vendorEnriched(key: String, vendor: String)
    case classificationUpdated(key: String, deviceType: String?, confidence: DeviceTypeConfidence, reason: String)
}
    case unknown = 0, low = 1, medium = 2, high = 3

    public static func < (lhs: DeviceTypeConfidence, rhs: DeviceTypeConfidence) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var description: String {
        ["Unknown", "Low", "Medium", "High"][rawValue]
    }
}

/// Result of device classification
public struct Classification: Codable, Sendable {
    public let type: String?
    public let confidence: DeviceTypeConfidence
    public let reason: String

    public init(type: String?, confidence: DeviceTypeConfidence, reason: String) {
        self.type = type
        self.confidence = confidence
        self.reason = reason
    }
}
