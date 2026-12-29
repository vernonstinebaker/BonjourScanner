import Foundation

/// Synthetic RFC 5737 / locally-administered MAC fixtures for previews, tests, and demo screenshots.
/// Never contains real private hostnames, LAN/Tailscale IPs, or hardware addresses.
public enum DemoFixtures {
    public static func sampleDevices(referenceDate: Date = Date()) -> [String: Device] {
        let recent = referenceDate.addingTimeInterval(-30)
        let twoMin = referenceDate.addingTimeInterval(-120)
        let fourMin = referenceDate.addingTimeInterval(-240)
        let twoHours = referenceDate.addingTimeInterval(-7200)
        let threeDays = referenceDate.addingTimeInterval(-259_200)
        let oneWeek = referenceDate.addingTimeInterval(-604_800)

        var devices: [String: Device] = [:]
        for device in appleDevices(recent: recent, twoMin: twoMin, threeDays: threeDays, oneWeek: oneWeek) {
            if let key = device.bestDisplayIP { devices[key] = device }
        }
        let infra = infraDevices(
            twoMin: twoMin,
            fourMin: fourMin,
            twoHours: twoHours,
            threeDays: threeDays,
            oneWeek: oneWeek
        )
        for device in infra {
            if let key = device.bestDisplayIP { devices[key] = device }
        }
        return devices
    }

    public static func sampleLogs() -> [String] {
        [
            "[INFO] Loaded 8 devices from synthetic demo fixture",
            "[INFO] Bonjour browser paused for deterministic preview session",
            "[DEBUG] Classified studio-mac.local. -> Mac (High: Model hint: Mac14,13)",
            "[DEBUG] Classified living-room-tv.local. -> Apple TV (High: Model hint: AppleTV14,1)",
            "[DEBUG] Classified kitchen-homepod.local. -> HomePod (High: AirPlay + RAOP + HomeKit signature)",
            "[INFO] Snapshot persistence ready (local fallback active)",
            "[WARN] bench-pi-01.local. last seen 2h ago — marked offline"
        ]
    }
}

private extension DemoFixtures {
    static func appleDevices(recent: Date, twoMin: Date, threeDays: Date, oneWeek: Date) -> [Device] {
        [
            studioMac(oneWeek: oneWeek, recent: recent),
            livingRoomAppleTV(oneWeek: oneWeek, recent: recent),
            kitchenHomePod(threeDays: threeDays, twoMin: twoMin),
            fieldMacBookAir(threeDays: threeDays, recent: recent)
        ]
    }

    static func infraDevices(
        twoMin: Date,
        fourMin: Date,
        twoHours: Date,
        threeDays: Date,
        oneWeek: Date
    ) -> [Device] {
        [
            officePrinter(oneWeek: oneWeek, twoMin: twoMin),
            backupNAS(oneWeek: oneWeek, fourMin: fourMin),
            lightingHub(threeDays: threeDays, twoMin: twoMin),
            offlineSensor(oneWeek: oneWeek, twoHours: twoHours)
        ]
    }

    static func studioMac(oneWeek: Date, recent: Date) -> Device {
        Device(
            hostname: "studio-mac.local.",
            ips: ["192.0.2.10", "2001:db8::10"],
            services: [
                ServiceInfo(name: "Studio Mac", port: 22, type: "_ssh._tcp."),
                ServiceInfo(name: "Studio Mac SMB", port: 445, type: "_smb._tcp."),
                ServiceInfo(name: "Studio Screen", port: 5900, type: "_rfb._tcp."),
                ServiceInfo(name: "Studio AirPlay", port: 7000, type: "_airplay._tcp."),
                ServiceInfo(name: "Local Docs", port: 8443, type: "_https._tcp.")
            ],
            mac: "02:00:5E:10:00:01",
            vendor: "Apple, Inc.",
            deviceType: "Mac",
            modelHint: "Mac14,13",
            deviceTypeConfidence: .high,
            classificationReason: "Model hint: Mac14,13",
            firstSeen: oneWeek,
            lastSeen: recent,
            discoveryMethod: .bonjour
        )
    }

    static func livingRoomAppleTV(oneWeek: Date, recent: Date) -> Device {
        Device(
            hostname: "living-room-tv.local.",
            ips: ["192.0.2.14", "2001:db8::14"],
            services: [
                ServiceInfo(name: "Living Room TV", port: 7000, type: "_airplay._tcp."),
                ServiceInfo(name: "Living Room Remote", port: 49152, type: "_mediaremotetv._tcp."),
                ServiceInfo(name: "Companion Link", port: 49153, type: "_companion-link._tcp.")
            ],
            mac: "02:00:5E:10:00:02",
            vendor: "Apple, Inc.",
            deviceType: "Apple TV",
            modelHint: "AppleTV14,1",
            deviceTypeConfidence: .high,
            classificationReason: "Model hint: AppleTV14,1",
            firstSeen: oneWeek,
            lastSeen: recent,
            discoveryMethod: .bonjour
        )
    }

    static func kitchenHomePod(threeDays: Date, twoMin: Date) -> Device {
        Device(
            hostname: "kitchen-homepod.local.",
            ips: ["192.0.2.18"],
            services: [
                ServiceInfo(name: "Kitchen", port: 7000, type: "_airplay._tcp."),
                ServiceInfo(name: "Kitchen Audio", port: 7000, type: "_raop._tcp."),
                ServiceInfo(name: "Kitchen HomeKit", port: 80, type: "_hap._tcp.")
            ],
            mac: "02:00:5E:10:00:03",
            vendor: "Apple, Inc.",
            deviceType: "HomePod",
            modelHint: "AudioAccessory5,1",
            deviceTypeConfidence: .high,
            classificationReason: "AirPlay + RAOP + HomeKit signature",
            firstSeen: threeDays,
            lastSeen: twoMin,
            discoveryMethod: .bonjour
        )
    }

    static func fieldMacBookAir(threeDays: Date, recent: Date) -> Device {
        Device(
            hostname: "field-macbook-air.local.",
            ips: ["198.51.100.12"],
            services: [
                ServiceInfo(name: "Field Air", port: 22, type: "_ssh._tcp."),
                ServiceInfo(name: "AirPlay Receiver", port: 7000, type: "_airplay._tcp."),
                ServiceInfo(name: "Air Companion", port: 49154, type: "_companion-link._tcp.")
            ],
            mac: "02:00:5E:10:00:07",
            vendor: "Apple, Inc.",
            deviceType: "MacBook Air",
            modelHint: "Mac15,12",
            deviceTypeConfidence: .high,
            classificationReason: "Hostname contains 'macbook air'",
            firstSeen: threeDays,
            lastSeen: recent,
            discoveryMethod: .bonjour
        )
    }

    static func officePrinter(oneWeek: Date, twoMin: Date) -> Device {
        Device(
            hostname: "office-laserjet.local.",
            ips: ["192.0.2.25"],
            services: [
                ServiceInfo(name: "Office LaserJet", port: 631, type: "_ipp._tcp."),
                ServiceInfo(name: "Office Printer", port: 515, type: "_printer._tcp."),
                ServiceInfo(name: "Printer Admin", port: 80, type: "_http._tcp."),
                ServiceInfo(name: "Printer TLS", port: 443, type: "_https._tcp.")
            ],
            mac: "02:00:5E:10:00:04",
            vendor: "Example Print Co.",
            deviceType: "Network Printer",
            modelHint: "LaserJet-MFP",
            deviceTypeConfidence: .high,
            classificationReason: "IPP + Printer services",
            firstSeen: oneWeek,
            lastSeen: twoMin,
            discoveryMethod: .bonjour
        )
    }

    static func backupNAS(oneWeek: Date, fourMin: Date) -> Device {
        Device(
            hostname: "vault-nas.local.",
            ips: ["192.0.2.30", "198.51.100.30"],
            services: [
                ServiceInfo(name: "Vault SMB", port: 445, type: "_smb._tcp."),
                ServiceInfo(name: "Vault SSH", port: 22, type: "_ssh._tcp."),
                ServiceInfo(name: "Vault UI", port: 5001, type: "_https._tcp."),
                ServiceInfo(name: "Time Machine", port: 445, type: "_adisk._tcp.")
            ],
            mac: "02:00:5E:10:00:05",
            vendor: "Storage Labs",
            deviceType: "File Server",
            modelHint: "NAS-4Bay",
            deviceTypeConfidence: .medium,
            classificationReason: "SMB file sharing",
            firstSeen: oneWeek,
            lastSeen: fourMin,
            discoveryMethod: .bonjour
        )
    }

    static func lightingHub(threeDays: Date, twoMin: Date) -> Device {
        Device(
            hostname: "lighting-hub.local.",
            ips: ["192.0.2.42"],
            services: [
                ServiceInfo(name: "Lighting Hub", port: 80, type: "_http._tcp."),
                ServiceInfo(name: "Bridge HomeKit", port: 80, type: "_hap._tcp.")
            ],
            mac: "02:00:5E:10:00:06",
            vendor: "Lumen Systems",
            deviceType: "HomeKit Accessory",
            modelHint: "Bridge-v2",
            deviceTypeConfidence: .medium,
            classificationReason: "HomeKit service signature",
            firstSeen: threeDays,
            lastSeen: twoMin,
            discoveryMethod: .bonjour
        )
    }

    static func offlineSensor(oneWeek: Date, twoHours: Date) -> Device {
        Device(
            hostname: "bench-pi-01.local.",
            ips: ["203.0.113.19"],
            services: [
                ServiceInfo(name: "Bench SSH", port: 22, type: "_ssh._tcp."),
                ServiceInfo(name: "Metrics", port: 9100, type: "_http._tcp.")
            ],
            mac: "02:00:5E:10:00:08",
            vendor: "Raspberry Pi Foundation",
            deviceType: "Raspberry Pi",
            modelHint: "Pi-5",
            deviceTypeConfidence: .medium,
            classificationReason: "Hostname contains 'pi' and SSH service",
            firstSeen: oneWeek,
            lastSeen: twoHours,
            discoveryMethod: .arp
        )
    }
}
