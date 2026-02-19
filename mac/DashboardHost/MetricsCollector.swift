import Foundation
import Darwin

/// Best-effort metrics with normal user privileges.
final class MetricsCollector: ObservableObject {
    private var lastNetByIface: [String: (rx: UInt64, tx: UInt64, ts: TimeInterval)] = [:]
    private var cachedTopProcesses: [DashboardEnvelope.ProcessSnapshot] = []
    private var lastTopProcessFetchAt: TimeInterval = 0

    func snapshot(host: String) -> DashboardEnvelope {
        let ts = Date().timeIntervalSince1970

        let cpu = cpuUsage() // 0..1
        let (l1, l5, l15) = loadAverages()

        let mem = memoryInfo()
        let net = networkBps(preferInterfacePrefix: "en")
        let disk = diskSpace()
        let hostInfo = collectHostInfo(primaryIP: net.localIPv4)
        let topProcesses = fetchTopProcesses(now: ts)

        return DashboardEnvelope(
            ts: ts,
            host: host,
            cpu: .init(
                total: cpu.total,
                load1: l1,
                load5: l5,
                load15: l15,
                coreUsages: cpu.perCore,
                physicalCores: physicalCoreCount(),
                logicalCores: logicalCoreCount()
            ),
            mem: .init(
                usedBytes: mem.used,
                totalBytes: mem.total,
                swapUsedBytes: mem.swapUsed,
                pressure: nil,
                activeBytes: mem.active,
                inactiveBytes: mem.inactive,
                wiredBytes: mem.wired,
                compressedBytes: mem.compressed
            ),
            net: .init(rxBps: net.rxBps, txBps: net.txBps, iface: net.iface, localIPv4: net.localIPv4),
            disk: .init(readBps: 0, writeBps: 0, freeBytes: disk.free, totalBytes: disk.total, usedBytes: disk.total > disk.free ? (disk.total - disk.free) : 0),
            thermals: .init(pressure: thermalPressure()),
            hostInfo: hostInfo,
            topProcesses: topProcesses
        )
    }

    // MARK: CPU

    private var lastCoreCPU: [(user: UInt64, sys: UInt64, idle: UInt64, nice: UInt64)] = []

    private func cpuUsage() -> (total: Double, perCore: [Double]) {
        var count: mach_msg_type_number_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPU: natural_t = 0

        let result = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &numCPU, &cpuInfo, &count)
        guard result == KERN_SUCCESS, let cpuInfo else { return (0, []) }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: cpuInfo), vm_size_t(count * UInt32(MemoryLayout<integer_t>.stride))) }

        var current: [(user: UInt64, sys: UInt64, idle: UInt64, nice: UInt64)] = []
        let stride = Int(CPU_STATE_MAX)
        for i in 0..<Int(numCPU) {
            let base = i * stride
            current.append((
                UInt64(cpuInfo[base + Int(CPU_STATE_USER)]),
                UInt64(cpuInfo[base + Int(CPU_STATE_SYSTEM)]),
                UInt64(cpuInfo[base + Int(CPU_STATE_IDLE)]),
                UInt64(cpuInfo[base + Int(CPU_STATE_NICE)])
            ))
        }

        guard lastCoreCPU.count == current.count else {
            lastCoreCPU = current
            return (0, Array(repeating: 0, count: current.count))
        }

        var totalBusy: Double = 0
        var totalTicks: Double = 0
        var perCore: [Double] = []

        for i in 0..<current.count {
            let c = current[i]
            let p = lastCoreCPU[i]

            let du = c.user &- p.user
            let ds = c.sys &- p.sys
            let di = c.idle &- p.idle
            let dn = c.nice &- p.nice

            let ticks = Double(du + ds + di + dn)
            let busy = Double(du + ds + dn)
            let usage = ticks > 0 ? max(0, min(1, busy / ticks)) : 0
            perCore.append(usage)

            totalBusy += busy
            totalTicks += ticks
        }

        lastCoreCPU = current
        let total = totalTicks > 0 ? max(0, min(1, totalBusy / totalTicks)) : 0
        return (total, perCore)
    }

    private func loadAverages() -> (Double, Double, Double) {
        var loads = [Double](repeating: 0, count: 3)
        let n = getloadavg(&loads, 3)
        if n == 3 {
            return (loads[0], loads[1], loads[2])
        }
        return (0, 0, 0)
    }

    // MARK: Memory

    private func memoryInfo() -> (used: UInt64, total: UInt64, swapUsed: UInt64, active: UInt64, inactive: UInt64, wired: UInt64, compressed: UInt64) {
        // total
        let total = ProcessInfo.processInfo.physicalMemory

        // vm statistics
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let kerr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }

        var used: UInt64 = 0
        var active: UInt64 = 0
        var inactive: UInt64 = 0
        var wired: UInt64 = 0
        var compressed: UInt64 = 0
        if kerr == KERN_SUCCESS {
            let pageSize = UInt64(vm_kernel_page_size)
            active = UInt64(stats.active_count) * pageSize
            inactive = UInt64(stats.inactive_count) * pageSize
            wired = UInt64(stats.wire_count) * pageSize
            compressed = UInt64(stats.compressor_page_count) * pageSize
            // Rough estimate: active + inactive + wired
            used = active + inactive + wired
        }

        // swap usage (best-effort via sysctl)
        var swap: xsw_usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        let s = sysctlbyname("vm.swapusage", &swap, &size, nil, 0)
        let swapUsed = (s == 0) ? UInt64(swap.xsu_used) : 0

        return (min(used, total), total, swapUsed, active, inactive, wired, compressed)
    }

    // MARK: Network

    private func networkBps(preferInterfacePrefix: String) -> (rxBps: Double, txBps: Double, iface: String, localIPv4: String?) {
        let now = Date().timeIntervalSince1970

        // Pull counters for all interfaces.
        let samples = allInterfaceBytes()

        var best: (iface: String, rxBps: Double, txBps: Double, score: Double)?

        for s in samples {
            // Ignore loopback and tunnels.
            if s.name.hasPrefix("lo") { continue }
            if s.name.hasPrefix("utun") { continue }
            if s.name.hasPrefix("llw") { continue }
            if s.name.hasPrefix("awdl") { continue }

            let last = lastNetByIface[s.name]
            let dt = max(0.001, now - (last?.ts ?? now))
            let rxBps = last == nil ? 0 : Double(s.rx &- (last?.rx ?? 0)) / dt
            let txBps = last == nil ? 0 : Double(s.tx &- (last?.tx ?? 0)) / dt

            // Favor 'en' interfaces when score ties.
            let base = max(0, rxBps) + max(0, txBps)
            let score = base + (s.name.hasPrefix(preferInterfacePrefix) ? 1.0 : 0.0)

            if best == nil || score > best!.score {
                best = (s.name, max(0, rxBps), max(0, txBps), score)
            }
        }

        // Update history.
        for s in samples {
            lastNetByIface[s.name] = (s.rx, s.tx, now)
        }

        if let best {
            return (best.rxBps, best.txBps, best.iface, ipv4Address(for: best.iface))
        }

        return (0, 0, "-", nil)
    }

    private struct IfaceSample {
        var name: String
        var rx: UInt64
        var tx: UInt64
    }

    private func allInterfaceBytes() -> [IfaceSample] {
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0, let first = addrs else { return [] }
        defer { freeifaddrs(addrs) }

        var out: [String: IfaceSample] = [:]

        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = ptr.pointee
            guard let data = ifa.ifa_data else { continue }
            let name = String(cString: ifa.ifa_name)
            let ifd = data.assumingMemoryBound(to: if_data.self).pointee
            let rx = UInt64(ifd.ifi_ibytes)
            let tx = UInt64(ifd.ifi_obytes)
            out[name] = IfaceSample(name: name, rx: rx, tx: tx)
        }

        return Array(out.values)
    }

    private func ipv4Address(for iface: String) -> String? {
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0, let first = addrs else { return nil }
        defer { freeifaddrs(addrs) }

        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = ptr.pointee
            guard String(cString: ifa.ifa_name) == iface else { continue }
            guard let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) else { continue }

            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let len = socklen_t(addr.pointee.sa_len)
            let result = getnameinfo(addr, len, &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            if result == 0 {
                return String(cString: host)
            }
        }
        return nil
    }

    // MARK: Disk

    private func diskSpace() -> (free: UInt64, total: UInt64) {
        let url = URL(fileURLWithPath: "/")
        do {
            let values = try url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
            let free = UInt64(values.volumeAvailableCapacityForImportantUsage ?? 0)
            let total = UInt64(values.volumeTotalCapacity ?? 0)
            return (free, total)
        } catch {
            return (0, 0)
        }
    }

    private func thermalPressure() -> String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "nominal"
        case .fair: return "fair"
        case .serious: return "serious"
        case .critical: return "critical"
        @unknown default: return "unknown"
        }
    }

    private func collectHostInfo(primaryIP: String?) -> DashboardEnvelope.HostInfo {
        DashboardEnvelope.HostInfo(
            model: sysctlString("hw.model"),
            machine: sysctlString("hw.machine"),
            osVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            uptimeSec: ProcessInfo.processInfo.systemUptime,
            primaryIP: primaryIP
        )
    }

    private func physicalCoreCount() -> Int? {
        sysctlInt("hw.physicalcpu")
    }

    private func logicalCoreCount() -> Int? {
        sysctlInt("hw.logicalcpu")
    }

    private func fetchTopProcesses(now: TimeInterval) -> [DashboardEnvelope.ProcessSnapshot] {
        if now - lastTopProcessFetchAt < 4.0, !cachedTopProcesses.isEmpty {
            return cachedTopProcesses
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/ps")
        proc.arguments = ["-Ao", "pid=,%cpu=,rss=,comm=", "-r"]

        let output = Pipe()
        proc.standardOutput = output
        proc.standardError = Pipe()

        do {
            try proc.run()
            // Drain stdout before waitUntilExit to avoid pipe-buffer deadlock
            // when `ps` output is large.
            let data = output.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            guard proc.terminationStatus == 0 else {
                return cachedTopProcesses
            }

            guard let text = String(data: data, encoding: .utf8) else {
                return cachedTopProcesses
            }

            let parsed = text
                .split(separator: "\n")
                .prefix(8)
                .compactMap { parseProcessLine(String($0)) }
                .filter { $0.cpuPercent >= 0 || $0.memMB > 0 }
                .prefix(5)

            let result = Array(parsed)
            if !result.isEmpty {
                cachedTopProcesses = result
                lastTopProcessFetchAt = now
            }
            return cachedTopProcesses
        } catch {
            return cachedTopProcesses
        }
    }

    private func parseProcessLine(_ line: String) -> DashboardEnvelope.ProcessSnapshot? {
        let parts = line.split(maxSplits: 3, omittingEmptySubsequences: true, whereSeparator: { $0.isWhitespace })
        guard parts.count >= 4 else { return nil }

        let pid = Int(parts[0]) ?? -1
        let cpu = Double(parts[1]) ?? 0
        let rssKB = Double(parts[2]) ?? 0
        let memMB = rssKB / 1024.0
        let cmd = String(parts[3])

        if pid <= 0 { return nil }
        return DashboardEnvelope.ProcessSnapshot(pid: pid, name: commandName(cmd), cpuPercent: cpu, memMB: memMB)
    }

    private func commandName(_ pathOrName: String) -> String {
        let trimmed = pathOrName.trimmingCharacters(in: .whitespacesAndNewlines)
        if let last = trimmed.split(separator: "/").last {
            return String(last)
        }
        return trimmed
    }

    private func sysctlString(_ name: String) -> String? {
        var size: size_t = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: Int(size))
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }

    private func sysctlInt(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return Int(value)
    }
}
