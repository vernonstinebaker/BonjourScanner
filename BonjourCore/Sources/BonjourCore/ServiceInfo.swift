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
}

public extension ServiceInfo {
    var displayName: String { ServiceNameFormatter.displayName(port: port, type: type, instanceName: name) }
}
