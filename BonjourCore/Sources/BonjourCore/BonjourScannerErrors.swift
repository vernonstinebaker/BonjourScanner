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
            return "Unable to find active network interface. Check your network connection."
        case .arpResolutionFailed(let ip):
            return "Failed to resolve ARP for IP \(ip). Device may be offline or unreachable."
        case .macLookupFailed(let ip):
            return "Unable to retrieve MAC address for \(ip). ARP resolution may have failed."
        case .vendorLookupFailed(let mac):
            return "Failed to lookup vendor for MAC address \(mac)."
        case .subnetCalculationFailed(let ip):
            return "Invalid IP address format: \(ip). Cannot calculate subnet."
        case .arpCommandFailed(let output):
            return "ARP command failed with output: \(output)"
        case .repositoryAccessFailed(let key):
            return "Failed to access device repository for key: \(key)"
        case .classificationFailed(let hostname, let reason):
            return "Device classification failed for \(hostname): \(reason)"
        case .snapshotSaveFailed(let reason):
            return "Failed to save device snapshot: \(reason)"
        case .snapshotLoadFailed(let reason):
            return "Failed to load device snapshot: \(reason)"
        case .jsonEncodingFailed(let reason):
            return "Failed to encode data to JSON: \(reason)"
        case .jsonDecodingFailed(let reason):
            return "Failed to decode data from JSON: \(reason)"
        case .fileSystemError(let path, let reason):
            return "File system error at \(path): \(reason)"
        case .bonjourServiceNotAvailable:
            return "Bonjour service discovery is not available. Check network settings."
        case .serviceResolutionFailed(let name, let type):
            return "Failed to resolve service \(name) of type \(type)"
        case .networkConnectivityIssue(let reason):
            return "Network connectivity issue: \(reason)"
        case .vpnDetectionFailed:
            return "Unable to detect VPN status"
        case .unknownError(let description):
            return "An unknown error occurred: \(description)"
        }
    }

    public var recoverySuggestion: String? {
        switch self {
        case .networkInterfaceNotFound:
            return "Ensure you're connected to a network and try again."
        case .arpResolutionFailed:
            return "The device may be offline. Try refreshing the scan."
        case .macLookupFailed:
            return "MAC address lookup requires administrative privileges on some systems."
        case .vendorLookupFailed:
            return "Vendor information may not be available for this MAC address."
        case .subnetCalculationFailed:
            return "Ensure the IP address is in valid IPv4 format."
        case .arpCommandFailed:
            return "ARP command requires system permissions. Run with elevated privileges."
        case .repositoryAccessFailed:
            return "Try restarting the application."
        case .classificationFailed:
            return "Classification may improve with more device information."
        case .snapshotSaveFailed:
            return "Check available disk space and file permissions."
        case .snapshotLoadFailed:
            return "The snapshot file may be corrupted. Try scanning fresh."
        case .jsonEncodingFailed, .jsonDecodingFailed:
            return "Data format issue. Try refreshing the scan."
        case .fileSystemError:
            return "Check file permissions and available disk space."
        case .bonjourServiceNotAvailable:
            return "Ensure Bonjour/mDNS is enabled in network settings."
        case .serviceResolutionFailed:
            return "The service may be temporarily unavailable. Try again later."
        case .networkConnectivityIssue:
            return "Check your network connection and firewall settings."
        case .vpnDetectionFailed:
            return "VPN detection may not be available on this system."
        case .unknownError:
            return "Try restarting the application or check system logs."
        }
    }
}

/// Result type alias for operations that may fail
public typealias BonjourScannerResult<T> = Result<T, BonjourScannerError>