import SwiftUI

public func serviceChipColor(for label: String) -> Color {
    let l = label.lowercased()
    switch true {
    case l.hasPrefix("ssh"): return Color(red: 190/255, green: 80/255, blue: 80/255)
    case l.hasPrefix("https") || l.contains("https alt"): return Color(red: 44/255, green: 97/255, blue: 170/255)
    case l.hasPrefix("http"): return Color(red: 44/255, green: 97/255, blue: 170/255).opacity(0.85)
    case l.hasPrefix("dns"): return Color(red: 120/255, green: 80/255, blue: 160/255)
    case l.hasPrefix("dhcp"): return Color.gray.opacity(0.30)
    case l.hasPrefix("smb"): return Color(red: 40/255, green: 120/255, blue: 80/255)
    case l.hasPrefix("airplay audio"): return Color(red: 100/255, green: 149/255, blue: 237/255).opacity(0.75)
    case l.hasPrefix("airplay"): return Color(red: 100/255, green: 149/255, blue: 237/255)
    case l.hasPrefix("homekit") || l.hasPrefix("homepod"): return Color(red: 255/255, green: 149/255, blue: 0/255)
    case l.hasPrefix("printer") || l == "ipp": return Color(red: 75/255, green: 75/255, blue: 130/255)
    case l.hasPrefix("mi io"): return Color.orange
    case l.hasPrefix("chromecast"): return Color(red: 219/255, green: 68/255, blue: 55/255)
    case l.hasPrefix("spotify"): return Color(red: 29/255, green: 185/255, blue: 84/255)
    case l.hasPrefix(":"): return Color.gray.opacity(0.5)
    default: return Color.white.opacity(0.08)
    }
}
