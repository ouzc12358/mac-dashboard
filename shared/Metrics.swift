import Foundation

// MARK: - Shared Models (P0)

public struct DashboardEnvelope: Codable {
    public var type: String = "metrics"
    public var ts: TimeInterval
    public var host: String
    public var cpu: CPU
    public var mem: Mem
    public var net: Net
    public var disk: Disk
    public var thermals: Thermals?
    public var hostInfo: HostInfo?
    public var topProcesses: [ProcessSnapshot]?

    public init(ts: TimeInterval,
                host: String,
                cpu: CPU,
                mem: Mem,
                net: Net,
                disk: Disk,
                thermals: Thermals? = nil,
                hostInfo: HostInfo? = nil,
                topProcesses: [ProcessSnapshot]? = nil) {
        self.ts = ts
        self.host = host
        self.cpu = cpu
        self.mem = mem
        self.net = net
        self.disk = disk
        self.thermals = thermals
        self.hostInfo = hostInfo
        self.topProcesses = topProcesses
    }

    public struct CPU: Codable {
        /// 0.0 ~ 1.0
        public var total: Double
        public var load1: Double
        public var load5: Double
        public var load15: Double
        /// optional per-core usage values, each 0.0 ~ 1.0
        public var coreUsages: [Double]? = nil
        public var physicalCores: Int? = nil
        public var logicalCores: Int? = nil
    }

    public struct Mem: Codable {
        public var usedBytes: UInt64
        public var totalBytes: UInt64
        public var swapUsedBytes: UInt64
        /// 0.0 ~ 1.0 (optional-ish; iOS side can ignore)
        public var pressure: Double?
        public var activeBytes: UInt64? = nil
        public var inactiveBytes: UInt64? = nil
        public var wiredBytes: UInt64? = nil
        public var compressedBytes: UInt64? = nil
    }

    public struct Net: Codable {
        /// bytes per second
        public var rxBps: Double
        public var txBps: Double
        public var iface: String
        public var localIPv4: String? = nil
    }

    public struct Disk: Codable {
        /// bytes per second (P0 can be 0 if not implemented)
        public var readBps: Double
        public var writeBps: Double
        public var freeBytes: UInt64
        public var totalBytes: UInt64
        public var usedBytes: UInt64? = nil
    }

    public struct Thermals: Codable {
        /// e.g. "nominal" / "fair" / "serious" / "critical" (best-effort)
        public var pressure: String
    }

    public struct HostInfo: Codable {
        public var model: String?
        public var machine: String?
        public var osVersion: String?
        public var uptimeSec: Double?
        public var primaryIP: String?
    }

    public struct ProcessSnapshot: Codable {
        public var pid: Int
        public var name: String
        public var cpuPercent: Double
        public var memMB: Double
    }
}
