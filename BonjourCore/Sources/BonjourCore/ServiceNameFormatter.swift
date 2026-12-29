import Foundation

public enum ServiceNameFormatter {
    private struct ServiceRule: Sendable {
        let needles: [String]
        let label: String
        let standardPort: Int?
        let useStandardPortFormatting: Bool

        init(_ needles: [String], _ label: String, standardPort: Int? = nil, formatPort: Bool = false) {
            self.needles = needles
            self.label = label
            self.standardPort = standardPort
            useStandardPortFormatting = formatPort
        }
    }

    private static let rules: [ServiceRule] = [
        ServiceRule(["_ssh._tcp"], "SSH", standardPort: 22, formatPort: true),
        ServiceRule(["_https._tcp"], "HTTPS", standardPort: 443, formatPort: true),
        ServiceRule(["_http._tcp"], "HTTP", standardPort: 80, formatPort: true),
        ServiceRule(["_ftp._tcp"], "FTP", standardPort: 21, formatPort: true),
        ServiceRule(["_smb._tcp"], "SMB", standardPort: 445, formatPort: true),
        ServiceRule(["_afp._tcp", "_afpovertcp._tcp"], "AFP", standardPort: 548, formatPort: true),
        ServiceRule(["_printer._tcp"], "Printer"),
        ServiceRule(["_ipp._tcp", "_ipps._tcp"], "IPP", standardPort: 631, formatPort: true),
        ServiceRule(["_scanner._tcp"], "Scanner"),
        ServiceRule(["_airplay._tcp"], "AirPlay", standardPort: 7000, formatPort: true),
        ServiceRule(["_raop._tcp"], "AirPlay Audio", standardPort: 7000, formatPort: true),
        ServiceRule(["_homekit._tcp", "_hap._tcp"], "HomeKit"),
        ServiceRule(["_miio._udp"], "Mi IO"),
        ServiceRule(["_googlecast._tcp"], "Chromecast"),
        ServiceRule(["_spotify-connect._tcp"], "Spotify"),
        ServiceRule(["_sonos._tcp"], "Sonos"),
        ServiceRule(["_companion-link._tcp"], "Companion Link"),
        ServiceRule(["_asquic._udp"], "ASQUIC"),
        ServiceRule(["_rfb._tcp"], "VNC", standardPort: 5900, formatPort: true),
        ServiceRule(["_sftp-ssh._tcp"], "SFTP", standardPort: 22, formatPort: true),
        ServiceRule(["_mediaremotetv._tcp"], "Media Remote"),
        ServiceRule(["_adisk._tcp"], "Time Machine"),
        ServiceRule(["_remotepairing._tcp"], "Remote Pairing"),
        ServiceRule(["_apple-mobdev2._tcp"], "Mobile Device"),
        ServiceRule(["_telnet._tcp"], "Telnet", standardPort: 23, formatPort: true),
        ServiceRule(["_dns._udp"], "DNS", standardPort: 53, formatPort: true),
        ServiceRule(["_dhcp._udp"], "DHCP")
    ]

    private static let portToName: [Int: (base: String, standardPort: Int?)] = [
        20: ("FTP Data", 20), 21: ("FTP", 21), 22: ("SSH", 22), 23: ("Telnet", 23), 25: ("SMTP", 25),
        53: ("DNS", 53), 67: ("DHCP Server", 67), 68: ("DHCP Client", 68), 80: ("HTTP", 80), 110: ("POP3", 110),
        143: ("IMAP", 143), 443: ("HTTPS", 443), 993: ("IMAPS", 993), 995: ("POP3S", 995), 631: ("IPP", 631),
        5000: ("UPnP", 5000), 5353: ("mDNS", 5353), 8080: ("HTTP", 80), 8443: ("HTTPS", 443)
    ]

    public static func displayName(port: Int, type: String, instanceName: String) -> String {
        let lowerType = type.lowercased()
        if let rule = rules.first(where: { rule in rule.needles.contains { lowerType.contains($0) } }) {
            guard rule.useStandardPortFormatting else { return rule.label }
            return rule.standardPort == port ? rule.label : "\(rule.label) :\(port)"
        }
        if instanceName.lowercased().contains("homepodsensor") {
            return "HomePod Sensor"
        }
        if let entry = portToName[port] {
            return entry.standardPort == port ? entry.base : "\(entry.base) :\(port)"
        }
        return ":\(port)"
    }
}
