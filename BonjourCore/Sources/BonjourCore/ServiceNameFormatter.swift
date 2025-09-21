import Foundation

public enum ServiceNameFormatter {
    public static func displayName(port: Int, type: String, instanceName: String) -> String {
        let lowerType = type.lowercased()
        func standardized(_ base: String, standardPort: Int?) -> String {
            if let sp = standardPort, sp == port { return base }
            if standardPort != nil { return "\(base) :\(port)" }
            return "\(base) :\(port)"
        }
        switch true {
        case lowerType.contains("_ssh._tcp"): return standardized("SSH", standardPort: 22)
        case lowerType.contains("_https._tcp"): return standardized("HTTPS", standardPort: 443)
        case lowerType.contains("_http._tcp"): return standardized("HTTP", standardPort: 80)
        case lowerType.contains("_ftp._tcp"): return standardized("FTP", standardPort: 21)
        case lowerType.contains("_smb._tcp"): return standardized("SMB", standardPort: 445)
        case lowerType.contains("_afp._tcp") || lowerType.contains("_afpovertcp._tcp"): return standardized("AFP", standardPort: 548)
        case lowerType.contains("_printer._tcp"): return "Printer"
        case lowerType.contains("_ipp._tcp") || lowerType.contains("_ipps._tcp"): return standardized("IPP", standardPort: 631)
        case lowerType.contains("_scanner._tcp"): return "Scanner"
        case lowerType.contains("_airplay._tcp"): return standardized("AirPlay", standardPort: 7000)
        case lowerType.contains("_raop._tcp"): return standardized("AirPlay Audio", standardPort: 7000)
        case lowerType.contains("_homekit._tcp") || lowerType.contains("_hap._tcp"): return "HomeKit"
        case lowerType.contains("_miio._udp"): return "Mi IO"
        case lowerType.contains("_googlecast._tcp"): return "Chromecast"
        case lowerType.contains("_spotify-connect._tcp"): return "Spotify"
        case lowerType.contains("_sonos._tcp"): return "Sonos"
        case lowerType.contains("_companion-link._tcp"): return "Companion Link"
        case lowerType.contains("_asquic._udp"): return "ASQUIC"
        case lowerType.contains("_rfb._tcp"): return standardized("VNC", standardPort: 5900)
        case lowerType.contains("_sftp-ssh._tcp"): return standardized("SFTP", standardPort: 22)
        case lowerType.contains("_remotepairing._tcp"): return "Remote Pairing"
        case lowerType.contains("_apple-mobdev2._tcp"): return "Mobile Device"
        case lowerType.contains("_telnet._tcp"): return standardized("Telnet", standardPort: 23)
        case lowerType.contains("_dns._udp"): return standardized("DNS", standardPort: 53)
        case lowerType.contains("_dhcp._udp"): return "DHCP"
        case instanceName.lowercased().contains("homepodsensor"): return "HomePod Sensor"
        default: break
        }
        let portToName: [Int:(String,Int?)] = [
            20:("FTP Data",20),21:("FTP",21),22:("SSH",22),23:("Telnet",23),25:("SMTP",25),
            53:("DNS",53),67:("DHCP Server",67),68:("DHCP Client",68),80:("HTTP",80),110:("POP3",110),
            143:("IMAP",143),443:("HTTPS",443),993:("IMAPS",993),995:("POP3S",995),631:("IPP",631),
            5000:("UPnP",5000),5353:("mDNS",5353),8080:("HTTP",80),8443:("HTTPS",443)
        ]
        if let (base,std) = portToName[port] { return std == port ? base : "\(base) :\(port)" }
        return ":\(port)"
    }
}
