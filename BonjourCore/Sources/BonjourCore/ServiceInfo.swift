import Foundation

public struct ServiceInfo: Hashable, Codable, Sendable {
    public let name: String
    public let port: Int
    public let type: String

    public init(name: String, port: Int, type: String) {
        self.name = name
        self.port = port
        self.type = type
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(name)
        hasher.combine(port)
        hasher.combine(type)
    }

    public static func == (lhs: ServiceInfo, rhs: ServiceInfo) -> Bool {
        lhs.name == rhs.name && lhs.port == rhs.port && lhs.type == rhs.type
    }
}

public extension ServiceInfo {
    var displayName: String { ServiceNameFormatter.displayName(port: port, type: type, instanceName: name) }
}
