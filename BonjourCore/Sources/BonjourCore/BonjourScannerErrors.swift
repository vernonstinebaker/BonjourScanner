// BonjourScannerErrors.swift
// Comprehensive error types for BonjourScanner components

import Foundation

/// Comprehensive error types for the BonjourScanner system
public enum BonjourScannerError: LocalizedError, Equatable {
    // MARK: - Network Scanner Errors

    case networkInterfaceNotFound
    case arpResolutionFailed(ip: String)
    case macLookupFailed(ip: String)
    case vendorLookupFailed(mac: String)
    case subnetCalculationFailed(ip: String)
    case arpCommandFailed(output: String)

    // MARK: - Device Classification Errors

    case repositoryAccessFailed(key: String)
    case classificationFailed(hostname: String, reason: String)

    // MARK: - Persistence Errors

    case snapshotSaveFailed(reason: String)
    case snapshotLoadFailed(reason: String)
    case jsonEncodingFailed(reason: String)
    case jsonDecodingFailed(reason: String)
    case fileSystemError(path: String, reason: String)

    // MARK: - Service Discovery Errors

    case bonjourServiceNotAvailable
    case serviceResolutionFailed(name: String, type: String)
    case networkConnectivityIssue(reason: String)
    case vpnDetectionFailed

    // MARK: - General Errors

    case unknownError(description: String)

    // MARK: - Localized Error Conformance

    public var errorDescription: String? {
        switch self {
        case .networkInterfaceNotFound:
            "Unable to find active network interface. Check your network connection."
        case let .arpResolutionFailed(ip):
            "Failed to resolve ARP for IP \(ip). Device may be offline or unreachable."
        case let .macLookupFailed(ip):
            "Unable to retrieve MAC address for \(ip). ARP resolution may have failed."
        case let .vendorLookupFailed(mac):
            "Failed to lookup vendor for MAC address \(mac)."
        case let .subnetCalculationFailed(ip):
            "Invalid IP address format: \(ip). Cannot calculate subnet."
        case let .arpCommandFailed(output):
            "ARP command failed with output: \(output)"
        case let .repositoryAccessFailed(key):
            "Failed to access device repository for key: \(key)"
        case let .classificationFailed(hostname, reason):
            "Device classification failed for \(hostname): \(reason)"
        case let .snapshotSaveFailed(reason):
            "Failed to save device snapshot: \(reason)"
        case let .snapshotLoadFailed(reason):
            "Failed to load device snapshot: \(reason)"
        case let .jsonEncodingFailed(reason):
            "Failed to encode data to JSON: \(reason)"
        case let .jsonDecodingFailed(reason):
            "Failed to decode data from JSON: \(reason)"
        case let .fileSystemError(path, reason):
            "File system error at \(path): \(reason)"
        case .bonjourServiceNotAvailable:
            "Bonjour service discovery is not available. Check network settings."
        case let .serviceResolutionFailed(name, type):
            "Failed to resolve service \(name) of type \(type)"
        case let .networkConnectivityIssue(reason):
            "Network connectivity issue: \(reason)"
        case .vpnDetectionFailed:
            "Unable to detect VPN status"
        case let .unknownError(description):
            "An unknown error occurred: \(description)"
        }
    }

    public var recoverySuggestion: String? {
        switch self {
        case .networkInterfaceNotFound:
            "Ensure you're connected to a network and try again."
        case .arpResolutionFailed:
            "The device may be offline. Try refreshing the scan."
        case .macLookupFailed:
            "MAC address lookup requires administrative privileges on some systems."
        case .vendorLookupFailed:
            "Vendor information may not be available for this MAC address."
        case .subnetCalculationFailed:
            "Ensure the IP address is in valid IPv4 format."
        case .arpCommandFailed:
            "ARP command requires system permissions. Run with elevated privileges."
        case .repositoryAccessFailed:
            "Try restarting the application."
        case .classificationFailed:
            "Classification may improve with more device information."
        case .snapshotSaveFailed:
            "Check available disk space and file permissions."
        case .snapshotLoadFailed:
            "The snapshot file may be corrupted. Try scanning fresh."
        case .jsonEncodingFailed, .jsonDecodingFailed:
            "Data format issue. Try refreshing the scan."
        case .fileSystemError:
            "Check file permissions and available disk space."
        case .bonjourServiceNotAvailable:
            "Ensure Bonjour/mDNS is enabled in network settings."
        case .serviceResolutionFailed:
            "The service may be temporarily unavailable. Try again later."
        case .networkConnectivityIssue:
            "Check your network connection and firewall settings."
        case .vpnDetectionFailed:
            "VPN detection may not be available on this system."
        case .unknownError:
            "Try restarting the application or check system logs."
        }
    }
}

/// Result type alias for operations that may fail
public typealias BonjourScannerResult<T> = Result<T, BonjourScannerError>
