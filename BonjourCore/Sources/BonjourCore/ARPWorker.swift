import Foundation

/// Performs ARP and network-heavy operations off the MainActor.
actor ARPWorker {
    #if os(macOS)
        private var activeProcesses: [ObjectIdentifier: Process] = [:]

        private func track(_ proc: Process) {
            activeProcesses[ObjectIdentifier(proc)] = proc
            proc.terminationHandler = { [weak self] process in
                Task { await self?.processDidTerminate(process) }
            }
        }

        private func processDidTerminate(_ proc: Process) {
            activeProcesses.removeValue(forKey: ObjectIdentifier(proc))
        }

        func cancelActiveProcesses() {
            for process in activeProcesses.values where process.isRunning {
                process.terminate()
            }
            activeProcesses.removeAll()
        }
    #else
        func cancelActiveProcesses() {}
    #endif

    // MARK: - Public APIs (async)

    func getLocalIP() throws -> String? {
        ARPTableParser.primaryLocalIPv4()
    }

    func calculateSubnetIPs(from ip: String) throws -> [String] {
        let components = ip.split(separator: ".")
        guard components.count == 4 else { throw BonjourScannerError.subnetCalculationFailed(ip: ip) }
        let baseIP = "\(components[0]).\(components[1]).\(components[2])."
        let hostOctet = Int(components[3]) ?? 0
        var ips: [String] = []
        ips.reserveCapacity(253)
        for octet in 1 ... 254 where octet != hostOctet {
            ips.append("\(baseIP)\(octet)")
        }
        return ips
    }

    func scanLocalSubnet() throws -> [String] {
        guard let localIP = try getLocalIP() else { throw BonjourScannerError.networkInterfaceNotFound }
        return try calculateSubnetIPs(from: localIP)
    }

    func getMAC(for ip: String) async throws -> String? {
        guard !ip.contains(":") else { throw BonjourScannerError.macLookupFailed(ip: ip) }
        if let mac = getMACFromARP(for: ip) { return mac }
        triggerARPResolution(ip: ip)

        let delays: [UInt64] = [200_000_000, 500_000_000, 1_000_000_000]
        for (index, delay) in delays.enumerated() {
            try await Task.sleep(nanoseconds: delay)
            if let mac = getMACFromARP(for: ip) { return mac }
            if index == 1 { triggerARPResolutionAggressive(ip: ip) }
        }
        return nil
    }

    // MARK: - Internals

    private func getMACFromARP(for ip: String) -> String? {
        let table = ARPTableParser.readRoutingARPTable()
        if let mac = table[ip] { return mac }
        return getMACFromARPCommand(ip: ip)
    }

    private func getMACFromARPCommand(ip: String) -> String? {
        #if os(macOS)
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/sbin/arp")
            proc.arguments = ["-n", ip]
            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = Pipe()
            guard (try? proc.run()) != nil else { return nil }
            proc.waitUntilExit()
            guard proc.terminationStatus == 0 else { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            guard let output = String(bytes: data, encoding: .utf8) else { return nil }
            return parseARPCommandOutput(output, for: ip)
        #else
            return nil
        #endif
    }

    private func parseARPCommandOutput(_ output: String, for ip: String) -> String? {
        for line in output.split(separator: "\n") where line.contains(ip) && line.contains("at") {
            let parts = line.split(separator: " ")
            if let macIndex = parts.firstIndex(of: "at"), macIndex + 1 < parts.count {
                let macString = String(parts[macIndex + 1])
                if macString.range(of: "^[0-9a-f]{2}(:[0-9a-f]{2}){5}$", options: .regularExpression) != nil {
                    return macString
                }
            }
        }
        return nil
    }

    private func triggerARPResolution(ip: String) {
        #if os(macOS)
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/sbin/ping")
            proc.arguments = ["-c", "1", "-W", "500", ip]
            proc.standardOutput = Pipe()
            proc.standardError = Pipe()
            track(proc)
            try? proc.run()
        #endif
    }

    private func triggerARPResolutionAggressive(ip: String) {
        #if os(macOS)
            let ping = Process()
            ping.executableURL = URL(fileURLWithPath: "/sbin/ping")
            ping.arguments = ["-c", "3", "-W", "200", ip]
            ping.standardOutput = Pipe()
            ping.standardError = Pipe()
            track(ping)
            try? ping.run()

            let arping = Process()
            arping.executableURL = URL(fileURLWithPath: "/usr/sbin/arping")
            arping.arguments = ["-c", "2", "-w", "1", ip]
            arping.standardOutput = Pipe()
            arping.standardError = Pipe()
            track(arping)
            try? arping.run()
        #endif
    }
}
