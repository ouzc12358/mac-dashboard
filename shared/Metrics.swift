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

    public init(ts: TimeInterval,
                host: String,
                cpu: CPU,
                mem: Mem,
                net: Net,
                disk: Disk,
                thermals: Thermals? = nil) {
        self.ts = ts
        self.host = host
        self.cpu = cpu
        self.mem = mem
        self.net = net
        self.disk = disk
        self.thermals = thermals
    }

    public struct CPU: Codable {
        /// 0.0 ~ 1.0
        public var total: Double
        public var load1: Double
        public var load5: Double
        public var load15: Double
    }

    public struct Mem: Codable {
        public var usedBytes: UInt64
        public var totalBytes: UInt64
        public var swapUsedBytes: UInt64
        /// 0.0 ~ 1.0 (optional-ish; iOS side can ignore)
        public var pressure: Double?
    }

    public struct Net: Codable {
        /// bytes per second
        public var rxBps: Double
        public var txBps: Double
        public var iface: String
    }

    public struct Disk: Codable {
        /// bytes per second (P0 can be 0 if not implemented)
        public var readBps: Double
        public var writeBps: Double
        public var freeBytes: UInt64
        public var totalBytes: UInt64
    }

    public struct Thermals: Codable {
        /// e.g. "nominal" / "fair" / "serious" / "critical" (best-effort)
        public var pressure: String
    }
}
