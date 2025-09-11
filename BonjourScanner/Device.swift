// Device.swift
// Models for BonjourScanner devices

import Foundation

/// Represents a discovered network device
public struct Device: Codable {
    public var hostname: String
    public var ips: Set<String>
    public var services: Set<ServiceInfo>
    public var mac: String?
    public var vendor: String?
    public var deviceType: String?
    public var modelHint: String?
    public var deviceTypeConfidence: DeviceTypeConfidence = .unknown
    public var classificationReason: String?

    public init(hostname: String, ips: Set<String>, services: Set<ServiceInfo>, mac: String? = nil, vendor: String? = nil, deviceType: String? = nil, modelHint: String? = nil, deviceTypeConfidence: DeviceTypeConfidence = .unknown, classificationReason: String? = nil) {
        self.hostname = hostname
        self.ips = ips
        self.services = services
        self.mac = mac
        self.vendor = vendor
        self.deviceType = deviceType
        self.modelHint = modelHint
        self.deviceTypeConfidence = deviceTypeConfidence
        self.classificationReason = classificationReason
    }
}

/// Confidence level for device type classification
public enum DeviceTypeConfidence: Int, Comparable, CustomStringConvertible, Codable {
    case unknown = 0, low = 1, medium = 2, high = 3

    public static func < (lhs: DeviceTypeConfidence, rhs: DeviceTypeConfidence) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var description: String {
        ["Unknown", "Low", "Medium", "High"][rawValue]
    }
}

/// Result of device classification
public struct Classification: Codable {
    public let type: String?
    public let confidence: DeviceTypeConfidence
    public let reason: String

    public init(type: String?, confidence: DeviceTypeConfidence, reason: String) {
        self.type = type
        self.confidence = confidence
        self.reason = reason
    }
}