import Foundation
import Darwin

/// Best-effort metrics with normal user privileges.
final class MetricsCollector: ObservableObject {
    private var lastNet: (rx: UInt64, tx: UInt64, ts: TimeInterval)?

    func snapshot(host: String) -> DashboardEnvelope {
        let ts = Date().timeIntervalSince1970

        let cpuTotal = cpuUsageTotal() // 0..1
        let (l1, l5, l15) = loadAverages()

        let mem = memoryInfo()
        let net = networkBps(preferInterfacePrefix: "en")
        let disk = diskSpace()

        return DashboardEnvelope(
            ts: ts,
            host: host,
            cpu: .init(total: cpuTotal, load1: l1, load5: l5, load15: l15),
            mem: .init(usedBytes: mem.used, totalBytes: mem.total, swapUsedBytes: mem.swapUsed, pressure: nil),
            net: .init(rxBps: net.rxBps, txBps: net.txBps, iface: net.iface),
            disk: .init(readBps: 0, writeBps: 0, freeBytes: disk.free, totalBytes: disk.total),
            thermals: nil
        )
    }

    // MARK: CPU

    private var lastCPU: (user: UInt64, sys: UInt64, idle: UInt64, nice: UInt64)?

    private func cpuUsageTotal() -> Double {
        var count: mach_msg_type_number_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPU: natural_t = 0

        let result = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &numCPU, &cpuInfo, &count)
        guard result == KERN_SUCCESS, let cpuInfo else { return 0 }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: cpuInfo), vm_size_t(count * UInt32(MemoryLayout<integer_t>.stride))) }

        // Sum across cores.
        var user: UInt64 = 0, sys: UInt64 = 0, idle: UInt64 = 0, nice: UInt64 = 0
        let stride = Int(CPU_STATE_MAX)
        for i in 0..<Int(numCPU) {
            let base = i * stride
            user += UInt64(cpuInfo[base + Int(CPU_STATE_USER)])
            sys  += UInt64(cpuInfo[base + Int(CPU_STATE_SYSTEM)])
            idle += UInt64(cpuInfo[base + Int(CPU_STATE_IDLE)])
            nice += UInt64(cpuInfo[base + Int(CPU_STATE_NICE)])
        }

        guard let last = lastCPU else {
            lastCPU = (user, sys, idle, nice)
            return 0
        }

        let du = user &- last.user
        let ds = sys  &- last.sys
        let di = idle &- last.idle
        let dn = nice &- last.nice
        lastCPU = (user, sys, idle, nice)

        let total = Double(du + ds + di + dn)
        guard total > 0 else { return 0 }
        let busy = Double(du + ds + dn)
        return max(0, min(1, busy / total))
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

    private func memoryInfo() -> (used: UInt64, total: UInt64, swapUsed: UInt64) {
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
        if kerr == KERN_SUCCESS {
            let pageSize = UInt64(vm_kernel_page_size)
            // Rough estimate: active + inactive + wired
            used = (UInt64(stats.active_count) + UInt64(stats.inactive_count) + UInt64(stats.wire_count)) * pageSize
        }

        // swap usage (best-effort via sysctl)
        var swap: xsw_usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        let s = sysctlbyname("vm.swapusage", &swap, &size, nil, 0)
        let swapUsed = (s == 0) ? UInt64(swap.xsu_used) : 0

        return (min(used, total), total, swapUsed)
    }

    // MARK: Network

    private func networkBps(preferInterfacePrefix: String) -> (rxBps: Double, txBps: Double, iface: String) {
        // Choose a likely primary interface: en0 (Wi‑Fi) first.
        let candidates = ["en0", "en1", "en2"]
        let iface = candidates.first(where: { hasInterface($0) }) ?? "en0"

        let now = Date().timeIntervalSince1970
        let (rx, tx) = interfaceBytes(iface)

        defer { lastNet = (rx, tx, now) }

        guard let last = lastNet else {
            return (0, 0, iface)
        }
        let dt = max(0.001, now - last.ts)
        let rxBps = Double(rx &- last.rx) / dt
        let txBps = Double(tx &- last.tx) / dt
        return (max(0, rxBps), max(0, txBps), iface)
    }

    private func hasInterface(_ name: String) -> Bool {
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0, let first = addrs else { return false }
        defer { freeifaddrs(addrs) }

        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifaName = String(cString: ptr.pointee.ifa_name)
            if ifaName == name { return true }
        }
        return false
    }

    private func interfaceBytes(_ name: String) -> (UInt64, UInt64) {
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0, let first = addrs else { return (0, 0) }
        defer { freeifaddrs(addrs) }

        var rx: UInt64 = 0
        var tx: UInt64 = 0

        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = ptr.pointee
            let ifaName = String(cString: ifa.ifa_name)
            guard ifaName == name else { continue }
            guard let data = ifa.ifa_data else { continue }
            let ifd = data.assumingMemoryBound(to: if_data.self).pointee
            rx = UInt64(ifd.ifi_ibytes)
            tx = UInt64(ifd.ifi_obytes)
            break
        }
        return (rx, tx)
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
}
