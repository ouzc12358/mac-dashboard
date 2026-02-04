import SwiftUI

struct DashboardView: View {
    @StateObject var client = MetricsClient()
    let theme: MatrixTheme = .default

    @State private var showSettings: Bool = false

    @State private var cpuSeries: [TimeSeriesPoint] = []
    @State private var rxSeries: [TimeSeriesPoint] = []
    @State private var txSeries: [TimeSeriesPoint] = []
    @State private var memSeries: [TimeSeriesPoint] = []
    @State private var readSeries: [TimeSeriesPoint] = []
    @State private var writeSeries: [TimeSeriesPoint] = []

    var body: some View {
        ZStack {
            MatrixRainView(theme: theme, density: 60, speed: 0.55)
                .opacity(0.8)

            VStack(spacing: 10) {
                header
                overviewGrid
            }
            .padding(10)
        }
        .onAppear {
            // Default endpoint can be set from Settings (persisted). If empty, fall back to last-known LAN IP.
            if client.endpoint.isEmpty {
                client.endpoint = EndpointStore.load() ?? "http://192.168.31.182:7331/metrics"
            }
            client.startPolling(every: 1.0)
        }
        .onChange(of: client.latest?.ts ?? 0) { _, _ in
            guard let m = client.latest else { return }
            ingest(m)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(client: client)
                .preferredColorScheme(.dark)
        }
    }

    private var header: some View {
        HStack {
            Text("TARS // MATRIX DASH")
                .font(.custom(theme.fontName, size: 14).monospaced())
                .foregroundStyle(theme.glow)

            Spacer()

            Text(client.latest?.host ?? "-")
                .font(.custom(theme.fontName, size: 12).monospaced())
                .foregroundStyle(.white.opacity(0.7))

            Text(client.status.uppercased())
                .font(.custom(theme.fontName, size: 12).monospaced())
                .foregroundStyle(client.status == "ok" ? theme.glow : .orange)

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .foregroundStyle(.white.opacity(0.75))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 4)
    }

    private var overviewGrid: some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
        return LazyVGrid(columns: cols, spacing: 10) {
            MetricCardView(
                title: "CPU",
                valueText: pct(client.latest?.cpu.total ?? 0),
                subtitle: "load \(fmt(client.latest?.cpu.load1 ?? 0))/\(fmt(client.latest?.cpu.load5 ?? 0))/\(fmt(client.latest?.cpu.load15 ?? 0))",
                chart: AnyView(SparkChart(points: cpuSeries, color: theme.glow))
            )

            MetricCardView(
                title: "MEM",
                valueText: bytes(client.latest?.mem.usedBytes ?? 0),
                subtitle: "swap \(bytes(client.latest?.mem.swapUsedBytes ?? 0))",
                chart: AnyView(SparkChart(points: memSeries, color: theme.glow))
            )

            MetricCardView(
                title: "NET",
                valueText: "↑\(bps(client.latest?.net.txBps ?? 0)) ↓\(bps(client.latest?.net.rxBps ?? 0))",
                subtitle: client.latest?.net.iface,
                chart: AnyView(
                    ZStack {
                        SparkChart(points: rxSeries, color: theme.glow.opacity(0.9))
                        SparkChart(points: txSeries, color: .white.opacity(0.65))
                    }
                )
            )

            MetricCardView(
                title: "DISK R",
                valueText: bps(client.latest?.disk.readBps ?? 0),
                subtitle: "(P0 may be 0)",
                chart: AnyView(SparkChart(points: readSeries, color: theme.glow))
            )

            MetricCardView(
                title: "DISK W",
                valueText: bps(client.latest?.disk.writeBps ?? 0),
                subtitle: "(P0 may be 0)",
                chart: AnyView(SparkChart(points: writeSeries, color: theme.glow))
            )

            MetricCardView(
                title: "SPACE",
                valueText: pct(spaceUsedRatio()),
                subtitle: "free \(bytes(client.latest?.disk.freeBytes ?? 0))",
                chart: AnyView(EmptyView())
            )

            MetricCardView(title: "RX", valueText: bps(client.latest?.net.rxBps ?? 0), subtitle: nil,
                          chart: AnyView(SparkChart(points: rxSeries, color: theme.glow)))

            MetricCardView(title: "TX", valueText: bps(client.latest?.net.txBps ?? 0), subtitle: nil,
                          chart: AnyView(SparkChart(points: txSeries, color: .white.opacity(0.7))))

            MetricCardView(title: "UPTIME", valueText: "-", subtitle: nil,
                          chart: AnyView(EmptyView()))
        }
    }

    private func ingest(_ m: DashboardEnvelope) {
        let now = Date()
        append(&cpuSeries, now, m.cpu.total)
        append(&memSeries, now, m.mem.totalBytes == 0 ? 0 : Double(m.mem.usedBytes) / Double(m.mem.totalBytes))
        append(&rxSeries, now, m.net.rxBps)
        append(&txSeries, now, m.net.txBps)
        append(&readSeries, now, m.disk.readBps)
        append(&writeSeries, now, m.disk.writeBps)
    }

    private func append(_ series: inout [TimeSeriesPoint], _ t: Date, _ v: Double) {
        series.append(TimeSeriesPoint(t: t, v: v))
        if series.count > 90 { series.removeFirst(series.count - 90) }
    }

    private func spaceUsedRatio() -> Double {
        guard let d = client.latest?.disk, d.totalBytes > 0 else { return 0 }
        let used = Double(d.totalBytes - d.freeBytes) / Double(d.totalBytes)
        return max(0, min(1, used))
    }

    private func pct(_ v: Double) -> String { String(format: "%.0f%%", v * 100) }
    private func fmt(_ v: Double) -> String { String(format: "%.2f", v) }

    private func bytes(_ b: UInt64) -> String {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useGB, .useMB]
        f.countStyle = .memory
        return f.string(fromByteCount: Int64(b))
    }

    private func bps(_ v: Double) -> String {
        let units = ["B/s","KB/s","MB/s","GB/s"]
        var x = max(0, v)
        var i = 0
        while x > 1024 && i < units.count - 1 { x /= 1024; i += 1 }
        return String(format: "%.1f %@", x, units[i])
    }
}
