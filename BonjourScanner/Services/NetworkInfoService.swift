import Foundation
import Combine
import Network
#if canImport(CoreWLAN)
import CoreWLAN
#endif
#if canImport(SystemConfiguration)
import SystemConfiguration
#endif
#if canImport(NetworkExtension)
import NetworkExtension
#endif
#if canImport(SystemConfiguration.CaptiveNetwork)
import SystemConfiguration.CaptiveNetwork
#endif
#if canImport(CoreLocation)
import CoreLocation
#endif
import Darwin

// NetworkInfoService removed: out of scope; AppModel uses ARPService for primary IP detection.
