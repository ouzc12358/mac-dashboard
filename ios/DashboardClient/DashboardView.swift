import SwiftUI
import UIKit

struct DashboardView: View {
    @StateObject var client = MetricsClient()
    let theme: MatrixTheme = .default

    @AppStorage("dashboard.uiMode") private var uiMode: String = "reference" // reference | simple | dense
    @AppStorage("dashboard.migratedReferenceLayout") private var migratedReferenceLayout: Bool = false
    @AppStorage("dashboard.background") private var background: String = "plain" // plain | matrix

    @State private var showSettings: Bool = false
    @State private var referencePage: Int = 0

    @State private var cpuSeries: [TimeSeriesPoint] = []
    @State private var rxSeries: [TimeSeriesPoint] = []
    @State private var txSeries: [TimeSeriesPoint] = []
    @State private var memSeries: [TimeSeriesPoint] = []
    @State private var readSeries: [TimeSeriesPoint] = []
    @State private var writeSeries: [TimeSeriesPoint] = []
    @State private var matrixNow: Date = .now
    @State private var lastLayoutLogSignature: String = ""
    private var isMatrixDataMode: Bool { background == "matrix" }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                backgroundView
                rootLayout(for: geo.size)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .onAppear {
                logLayout(prefix: "root.appear", geometrySize: geo.size, safeAreaInsets: geo.safeAreaInsets)
            }
            .onChange(of: geo.size) { _, newValue in
                logLayout(prefix: "root.size", geometrySize: newValue, safeAreaInsets: geo.safeAreaInsets)
            }
        }
        .ignoresSafeArea(.all)
        .onAppear {
            if !migratedReferenceLayout || uiMode != "reference" {
                uiMode = "reference"
                migratedReferenceLayout = true
            }

            // Default endpoint can be set from Settings (persisted). If empty, fall back to last-known LAN IP.
            if client.endpoint.isEmpty {
                client.endpoint = EndpointStore.load() ?? ""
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

    private func rootLayout(for viewport: CGSize) -> some View {
        Group {
            if isMatrixDataMode {
                matrixCinematicStream(size: viewport)
            } else {
                dashboardScaffold()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func dashboardScaffold() -> some View {
        let windowInsets = currentWindowSafeAreaInsets()
        let notchInsets = resolvedLandscapeNotchInsets(windowInsets: windowInsets)
        let leadingPadding = 8 + notchInsets.left
        let trailingPadding = 8 + notchInsets.right
        let topPadding: CGFloat = 8
        let bottomPadding: CGFloat = 8

        return VStack(spacing: 8) {
            header
                .frame(height: 24)
            GeometryReader { contentGeo in
                content(for: contentGeo.size)
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: .infinity,
                        alignment: .topLeading
                    )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.leading, leadingPadding)
        .padding(.trailing, trailingPadding)
        .padding(.top, topPadding)
        .padding(.bottom, bottomPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .bottom) {
            statusBanner
        }
    }

    private var header: some View {
        HStack {
            Text("MAC MINI // DASHBOARD")
                .font(.custom(theme.fontName, size: 14).monospaced())
                .foregroundStyle(theme.glow)

            if !isMatrixDataMode {
                Text(referencePageName(referencePage))
                    .font(.custom(theme.fontName, size: 11).monospaced())
                    .foregroundStyle(.white.opacity(0.5))
            }

            Spacer()

            Text(client.latest?.host ?? "-")
                .font(.custom(theme.fontName, size: 12).monospaced())
                .foregroundStyle(.white.opacity(0.7))

            Text(client.status.uppercased())
                .font(.custom(theme.fontName, size: 12).monospaced())
                .foregroundStyle(client.status == "ok" ? theme.glow : .orange)

            if !isMatrixDataMode, referencePage > 0 {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        referencePage = 0
                    }
                } label: {
                    Image(systemName: "house.fill")
                        .foregroundStyle(theme.glow.opacity(0.9))
                }
                .buttonStyle(.plain)
            }

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .foregroundStyle(.white.opacity(0.75))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statusBanner: some View {
        // If we have no payload yet, or we're in an error state, show a small actionable hint.
        let show = client.latest == nil || (client.status != "ok" && client.status != "polling")
        return Group {
            if show {
                VStack(alignment: .leading, spacing: 6) {
                    Text(client.latest == nil ? "NO DATA" : client.status.uppercased())
                        .font(.custom(theme.fontName, size: 11).monospaced())
                        .foregroundStyle(.orange)

                    Text("Check: DashboardHost running on your Mac, same Wi-Fi, endpoint reachable.")
                        .font(.custom(theme.fontName, size: 11).monospaced())
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(2)

                    Text(client.endpoint)
                        .font(.custom(theme.fontName, size: 10).monospaced())
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(1)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.black.opacity(0.55))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(.orange.opacity(0.7), lineWidth: 1)
                        )
                )
                .padding(.bottom, 6)
            }
        }
    }

    private var backgroundView: some View {
        Group {
            if isMatrixDataMode {
                LinearGradient(
                    colors: [
                        Color(red: 0.005, green: 0.02, blue: 0.015),
                        Color(red: 0.01, green: 0.03, blue: 0.02),
                        Color(red: 0.005, green: 0.015, blue: 0.01)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .overlay {
                    MatrixRainView(theme: theme, density: 38, speed: 0.45)
                        .opacity(0.22)
                }
                .overlay {
                    Rectangle().fill(Color.black.opacity(0.2))
                }
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.01, green: 0.02, blue: 0.05),
                        Color(red: 0.02, green: 0.03, blue: 0.09),
                        Color(red: 0.01, green: 0.01, blue: 0.03)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .overlay {
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    .white.opacity(0.03),
                                    .clear,
                                    .white.opacity(0.02),
                                    .clear
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                }
            }
        }
        .ignoresSafeArea()
    }

    private func content(for size: CGSize) -> some View {
        referenceTabs(size: size)
    }

    private func matrixCinematicStream(size: CGSize) -> some View {
        let now = matrixNow
        let activity = matrixActivityScore()
        let glyphSize: CGFloat = size.height >= 360 ? 12.0 : 10.2
        let lineHeight: CGFloat = glyphSize + 1
        let columnWidth = max(14, glyphSize * 1.45)
        let columnCount = max(22, min(56, Int(ceil(size.width / columnWidth)) + 2))
        let visibleRows = max(20, Int(ceil(size.height / lineHeight)) + 10)
        let glyphPool = matrixDataCharacterPool(now: now)

        return ZStack {
            HStack(alignment: .top, spacing: 0) {
                ForEach(0..<columnCount, id: \.self) { column in
                    matrixCinematicColumn(
                        column: column,
                        rows: visibleRows,
                        lineHeight: lineHeight,
                        columnWidth: columnWidth,
                        glyphSize: glyphSize,
                        now: now,
                        activity: activity,
                        glyphPool: glyphPool,
                        intensity: 1.0
                    )
                    .frame(width: columnWidth)
                    .frame(maxHeight: .infinity, alignment: .topLeading)
                    .clipped()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            HStack(alignment: .top, spacing: 0) {
                ForEach(0..<max(12, columnCount / 2), id: \.self) { column in
                    matrixCinematicColumn(
                        column: column * 2 + 1,
                        rows: visibleRows,
                        lineHeight: lineHeight,
                        columnWidth: columnWidth * 2,
                        glyphSize: glyphSize + 1,
                        now: now.addingTimeInterval(-0.25),
                        activity: max(0.1, activity * 0.65),
                        glyphPool: glyphPool,
                        intensity: 0.72
                    )
                    .frame(width: columnWidth * 2)
                    .frame(maxHeight: .infinity, alignment: .topLeading)
                    .clipped()
                }
            }
            .opacity(0.26)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            matrixScanlineOverlay(now: now, activity: activity)
                .allowsHitTesting(false)

            matrixVignetteOverlay()
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 3) {
            showSettings = true
        }
        .onLongPressGesture(minimumDuration: 0.7) {
            showSettings = true
        }
        .task(id: isMatrixDataMode) {
            guard isMatrixDataMode else { return }
            while !Task.isCancelled {
                matrixNow = .now
                try? await Task.sleep(nanoseconds: 66_000_000)
            }
        }
        .ignoresSafeArea(.all)
    }

    private func matrixCinematicColumn(
        column: Int,
        rows: Int,
        lineHeight: CGFloat,
        columnWidth: CGFloat,
        glyphSize: CGFloat,
        now: Date,
        activity: Double,
        glyphPool: [Character],
        intensity: Double
    ) -> some View {
        let speed = 2.8 + activity * 4.6 + Double(column % 6) * 0.35
        let phase = now.timeIntervalSince1970 * speed + Double(column) * 2.1
        let shift = Int(floor(phase))
        let fractional = phase - floor(phase)
        let trailLength = Int(10 + activity * 16) + (column % 5)
        let head = Int((phase * 1.7).truncatingRemainder(dividingBy: Double(rows + trailLength + 8))) - 4
        let stream = matrixColumnString(
            column: column,
            rows: rows + 2,
            shift: shift,
            now: now,
            pool: glyphPool
        )
        let highlights = matrixColumnString(
            column: column,
            rows: rows + 2,
            shift: shift,
            now: now,
            pool: glyphPool,
            head: head,
            trail: trailLength
        )

        return ZStack(alignment: .top) {
            Text(stream)
                .font(.custom(theme.fontName, size: glyphSize).monospaced())
                .lineSpacing(0)
                .kerning(-0.4)
                .foregroundStyle(Color(red: 0.32, green: 0.95, blue: 0.56).opacity(0.24 + intensity * 0.24))
                .frame(width: columnWidth, alignment: .center)

            Text(highlights)
                .font(.custom(theme.fontName, size: glyphSize).monospaced())
                .lineSpacing(0)
                .kerning(-0.4)
                .foregroundStyle(Color(red: 0.9, green: 1.0, blue: 0.92).opacity(0.62 * intensity))
                .frame(width: columnWidth, alignment: .center)
        }
        .offset(y: -CGFloat(fractional) * lineHeight)
        .blendMode(.plusLighter)
    }

    private func matrixScanlineOverlay(now: Date, activity: Double) -> some View {
        let speed = 8.0 + activity * 22.0
        let phase = CGFloat((now.timeIntervalSince1970 * speed).truncatingRemainder(dividingBy: 5.0))
        return Canvas { context, canvasSize in
            var y = -phase
            while y < canvasSize.height + 5 {
                let rect = CGRect(x: 0, y: y, width: canvasSize.width, height: 1)
                context.fill(Path(rect), with: .color(Color.black.opacity(0.14)))
                y += 5
            }
        }
        .opacity(0.35)
    }

    private func matrixDataCharacterPool(now: Date) -> [Character] {
        let lines = matrixReadableDataLines(now: now)
        let raw = lines.joined(separator: " | ").uppercased()
        let allowed = raw.filter { ch in
            ch.isNumber || ch.isLetter || ch == "." || ch == ":" || ch == "/" || ch == "_" || ch == "-"
        }
        let extra = "01CPUCOREMEMNETDISKHOSTUPTIMELOADRXTXIPSWAPTHERMAL"
        let merged = allowed + extra
        let chars = Array(merged)
        if chars.isEmpty { return Array("01MATRIXDASHBOARD") }
        return chars
    }

    private func matrixReadableDataLines(now: Date) -> [String] {
        let cpu = client.latest?.cpu
        let mem = client.latest?.mem
        let net = client.latest?.net
        let disk = client.latest?.disk
        let info = client.latest?.hostInfo
        let top = client.latest?.topProcesses ?? []
        let endpointHost = URL(string: client.endpoint)?.host ?? "--"
        var lines: [String] = [
            "HOST \(client.latest?.host ?? "--")",
            "MODEL \(info?.model ?? info?.machine ?? "--")",
            "OS \(shortOS(info?.osVersion))",
            "UPTIME \(displayUptime(info?.uptimeSec))",
            "STATE \(client.status.uppercased())",
            "HEALTH \(displayPercent(healthRatio()))",
            "CPU TOTAL \(displayPercent(cpu?.total))",
            "CPU LOAD \(displayNumber(cpu?.load1))/\(displayNumber(cpu?.load5))/\(displayNumber(cpu?.load15))",
            "CPU CORE \(cpu?.physicalCores ?? 0)P/\(cpu?.logicalCores ?? 0)L",
            "MEM USED \(displayBytes(mem?.usedBytes)) /\(displayBytes(mem?.totalBytes))",
            "MEM ACTIVE \(displayBytes(mem?.activeBytes))",
            "MEM WIRED \(displayBytes(mem?.wiredBytes))",
            "MEM CMPRS \(displayBytes(mem?.compressedBytes))",
            "SWAP \(displayBytes(mem?.swapUsedBytes))",
            "NET IFACE \(net?.iface ?? "--")",
            "NET IP \(net?.localIPv4 ?? info?.primaryIP ?? "--")",
            "NET UP \(displayBps(net?.txBps))",
            "NET DOWN \(displayBps(net?.rxBps))",
            "DISK READ \(displayBps(disk?.readBps))",
            "DISK WRITE \(displayBps(disk?.writeBps))",
            "DISK USED \(displayBytes(disk?.usedBytes))",
            "DISK FREE \(displayBytes(disk?.freeBytes))",
            "DISK TOTAL \(displayBytes(disk?.totalBytes))",
            "ENDPOINT \(endpointHost)",
            "THERMAL \(client.latest?.thermals?.pressure.uppercased() ?? "UNKNOWN")",
            "LATENCY \(displayLatency())",
            "TS \(Int(now.timeIntervalSince1970))"
        ]

        let cores = displayCoreUsages()
        for (idx, value) in cores.prefix(8).enumerated() {
            lines.append("CORE\(idx) \(displayTinyPercent(value))%")
        }

        if top.isEmpty {
            lines.append("PROC SNAPSHOT PENDING")
        } else {
            for p in top.prefix(8) {
                lines.append("PROC \(p.name) \(String(format: "%.0f%%", p.cpuPercent)) \(String(format: "%.0fM", p.memMB))")
            }
        }
        return lines
    }

    private func matrixReadableGlyph(
        column: Int,
        streamRow: Int,
        tick: Int,
        pool: [Character]
    ) -> Character {
        guard !pool.isEmpty else { return "0" }
        let seed = abs(column * 131 + streamRow * 47 + tick * 3)
        if seed % 17 == 0 { return " " }
        if seed % 31 == 0 { return "." }
        if seed % 43 == 0 { return "|" }
        return pool[seed % pool.count]
    }

    private func matrixColumnString(
        column: Int,
        rows: Int,
        shift: Int,
        now: Date,
        pool: [Character],
        head: Int? = nil,
        trail: Int = 0
    ) -> String {
        let tick = Int(now.timeIntervalSince1970 * 8)
        var out: [Character] = []
        out.reserveCapacity(rows * 2)

        for row in 0..<rows {
            let streamRow = row + shift
            var glyph = matrixReadableGlyph(
                column: column,
                streamRow: streamRow,
                tick: tick,
                pool: pool
            )

            if let head {
                let distance = head - row
                if distance < 0 || distance > trail {
                    glyph = " "
                } else if distance > 0, distance % 2 == 0, (streamRow + column) % 3 != 0 {
                    glyph = " "
                }
            } else if (streamRow + column) % 19 == 0 {
                glyph = " "
            }

            out.append(glyph)
            if row < rows - 1 { out.append("\n") }
        }
        return String(out)
    }

    private func matrixVignetteOverlay() -> some View {
        ZStack {
            LinearGradient(
                colors: [Color.black.opacity(0.56), .clear, .clear, Color.black.opacity(0.56)],
                startPoint: .leading,
                endPoint: .trailing
            )

            LinearGradient(
                colors: [Color.black.opacity(0.26), .clear, .clear, Color.black.opacity(0.38)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea(.all)
    }

    private func selectedColumnCount(for size: CGSize) -> Int {
        switch uiMode {
        case "simple":
            return size.width >= 760 ? 2 : 1
        case "dense":
            if size.width >= 1200 { return 4 }
            if size.width >= 760 { return 3 }
            return 2
        default:
            if size.width >= 1200 { return 4 }
            if size.width >= 760 { return 3 }
            return 2
        }
    }

    private func cardMinHeight(for size: CGSize, columns: Int) -> CGFloat {
        let items: CGFloat
        if uiMode == "dense" {
            items = 9
        } else if uiMode == "simple" {
            items = 4
        } else if uiMode == "reference" {
            items = 6
        } else {
            items = 6
        }

        let rows = max(1, CGFloat(Int(ceil(items / CGFloat(max(1, columns))))))
        let availableHeight = max(180, size.height - 70)
        let totalSpacing = (rows - 1) * 10
        return max(92, (availableHeight - totalSpacing) / rows)
    }

    private func simpleGrid(columns: Int, minCardHeight: CGFloat) -> some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: max(1, columns))
        let rx = client.latest?.net.rxBps ?? 0
        let tx = client.latest?.net.txBps ?? 0
        let iface = client.latest?.net.iface ?? "-"

        return LazyVGrid(columns: cols, spacing: 10) {
            MetricCardView(
                title: "CPU",
                valueText: pct(client.latest?.cpu.total ?? 0),
                subtitle: "load \(fmt(client.latest?.cpu.load1 ?? 0))/\(fmt(client.latest?.cpu.load5 ?? 0))/\(fmt(client.latest?.cpu.load15 ?? 0))",
                chart: nil,
                style: .large
            )
            .frame(minHeight: minCardHeight)

            MetricCardView(
                title: "MEM",
                valueText: bytes(client.latest?.mem.usedBytes ?? 0),
                subtitle: "total \(bytes(client.latest?.mem.totalBytes ?? 0)) • swap \(bytes(client.latest?.mem.swapUsedBytes ?? 0))",
                chart: nil,
                style: .large
            )
            .frame(minHeight: minCardHeight)

            MetricCardView(
                title: "NET",
                valueText: "↓\(bps(rx))",
                subtitle: "↑\(bps(tx)) • \(iface)",
                chart: nil,
                style: .large
            )
            .frame(minHeight: minCardHeight)

            MetricCardView(
                title: "DISK",
                valueText: bytes(client.latest?.disk.freeBytes ?? 0),
                subtitle: "free • used \(pct(spaceUsedRatio())) of \(bytes(client.latest?.disk.totalBytes ?? 0))",
                chart: nil,
                style: .large
            )
            .frame(minHeight: minCardHeight)
        }
    }

    private func referenceTabs(size: CGSize) -> some View {
        let pages: [(name: String, panels: [AnyView])] = [
            (
                name: "HOME",
                panels: [
                    AnyView(homeOverviewReferencePanel),
                    AnyView(cpuReferencePanel),
                    AnyView(networkReferencePanel),
                    AnyView(systemReferencePanel),
                    AnyView(memoryReferencePanel),
                    AnyView(storageReferencePanel),
                    AnyView(statusReferencePanel),
                    AnyView(hostInfoReferencePanel),
                    AnyView(processesReferencePanel),
                    AnyView(cpuDetailsReferencePanel)
                ]
            ),
            (
                name: "DETAIL",
                panels: [
                    AnyView(networkDetailsReferencePanel),
                    AnyView(storageDetailsReferencePanel),
                    AnyView(memoryDetailsReferencePanel),
                    AnyView(cpuDetailsReferencePanel),
                    AnyView(hostInfoReferencePanel),
                    AnyView(processesReferencePanel),
                    AnyView(cpuReferencePanel),
                    AnyView(memoryReferencePanel),
                    AnyView(networkReferencePanel),
                    AnyView(statusReferencePanel)
                ]
            )
        ]

        return TabView(selection: $referencePage) {
            ForEach(Array(pages.enumerated()), id: \.offset) { idx, page in
                referenceGrid(size: size, panels: page.panels)
                    .tag(idx)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .bottomLeading) {
            Text(referencePageHint(for: referencePage, total: pages.count))
                .font(.custom(theme.fontName, size: 9).monospaced())
                .foregroundStyle(.white.opacity(0.45))
                .padding(.leading, 2)
                .padding(.bottom, 2)
        }
        .overlay(alignment: .bottomTrailing) {
            HStack(spacing: 6) {
                ForEach(0..<pages.count, id: \.self) { idx in
                    Capsule()
                        .fill(idx == referencePage ? theme.glow.opacity(0.9) : .white.opacity(0.2))
                        .frame(width: idx == referencePage ? 16 : 8, height: 4)
                        .animation(.easeInOut(duration: 0.2), value: referencePage)
                }
            }
            .padding(.trailing, 4)
            .padding(.bottom, 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var homeOverviewReferencePanel: some View {
        let host = client.latest?.host ?? "--"
        let model = client.latest?.hostInfo?.model ?? client.latest?.hostInfo?.machine ?? "--"
        let endpointHost = URL(string: client.endpoint)?.host ?? "--"
        let uptime = displayUptime(client.latest?.hostInfo?.uptimeSec)

        return referencePanel(title: "HOME", icon: "house.fill", accent: .yellow) {
            Text(streamIfNeeded(host, salt: 91))
                .font(.custom(theme.fontName, size: 18).monospaced())
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
                .minimumScaleFactor(0.65)

            Text(streamIfNeeded(model, salt: 92))
                .font(.custom(theme.fontName, size: 10).monospaced())
                .foregroundStyle(.white.opacity(0.58))
                .lineLimit(1)
                .minimumScaleFactor(0.65)

            HStack(spacing: 6) {
                homeMetricBadge(label: "CPU", value: displayPercent(client.latest?.cpu.total), color: .mint)
                homeMetricBadge(label: "MEM", value: pct(memoryUsedRatio()), color: .orange)
                homeMetricBadge(label: "HEALTH", value: displayPercent(healthRatio()), color: .green)
            }

            HStack(spacing: 6) {
                homeMetricBadge(label: "RX", value: displayBps(client.latest?.net.rxBps), color: .cyan)
                homeMetricBadge(label: "TX", value: displayBps(client.latest?.net.txBps), color: .cyan)
            }

            referenceMeter(value: healthRatio(), color: .green)
                .frame(height: 7)

            Text(streamIfNeeded("UP \(uptime) • ENDPOINT \(endpointHost) • \(displayLatency())", salt: 93))
                .font(.custom(theme.fontName, size: 9).monospaced())
                .foregroundStyle(.white.opacity(0.5))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
    }

    private func homeMetricBadge(label: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.custom(theme.fontName, size: 8).monospaced())
                .foregroundStyle(.white.opacity(0.5))
            Text(value)
                .font(.custom(theme.fontName, size: 9).monospaced())
                .foregroundStyle(.white.opacity(0.86))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(color.opacity(0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(color.opacity(0.4), lineWidth: 0.8)
                )
        )
    }

    private func referencePageName(_ index: Int) -> String {
        switch index {
        case 0:
            return "HOME"
        case 1:
            return "DETAIL"
        default:
            return "PAGE \(index + 1)"
        }
    }

    private func referencePageHint(for index: Int, total: Int) -> String {
        if index == 0 {
            return "HOME PAGE • SWIPE LEFT FOR DETAILS (\(total) PAGES)"
        }
        if index == total - 1 {
            return "DETAIL PAGE • TAP HOUSE TO RETURN HOME"
        }
        return "PAGE \(index + 1) / \(total)"
    }

    private func referenceGrid(size: CGSize, panels: [AnyView]) -> some View {
        let rowSpacing: CGFloat = 8
        let colSpacing: CGFloat = 8
        let rows = 2
        let columns = 5
        let verticalInset: CGFloat = 8
        let availableWidth = max(1, size.width)
        let availableHeight = max(1, size.height - verticalInset * 2)
        let totalColSpacing = colSpacing * CGFloat(columns - 1)
        let totalRowSpacing = rowSpacing * CGFloat(rows - 1)
        let cardWidth = (availableWidth - totalColSpacing) / CGFloat(columns)
        let cardHeight = max(1, floor((availableHeight - totalRowSpacing) / CGFloat(rows)))
        let safePanels = (panels + Array(repeating: AnyView(EmptyView()), count: max(0, 10 - panels.count))).prefix(10)
        let p = Array(safePanels)

        return VStack(spacing: rowSpacing) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: colSpacing) {
                    ForEach(0..<columns, id: \.self) { col in
                        let idx = row * columns + col
                        p[idx]
                            .frame(width: cardWidth, height: cardHeight, alignment: .topLeading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, verticalInset)
        .frame(width: availableWidth, height: availableHeight, alignment: .topLeading)
    }

    private var cpuReferencePanel: some View {
        let cpu = client.latest?.cpu
        let perCore = displayCoreUsages()

        return referencePanel(title: "CPU", icon: "cpu", accent: .mint) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(displayPercent(cpu?.total))
                        .font(.custom(theme.fontName, size: 28).monospaced())
                        .foregroundStyle(Color(red: 0.52, green: 1.0, blue: 0.78))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text("LOAD \(displayNumber(cpu?.load1)) / \(displayNumber(cpu?.load5)) / \(displayNumber(cpu?.load15))")
                        .font(.custom(theme.fontName, size: 10).monospaced())
                        .foregroundStyle(.white.opacity(0.58))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text("CORE \(cpu?.physicalCores ?? 0)P / \(cpu?.logicalCores ?? 0)L")
                        .font(.custom(theme.fontName, size: 9).monospaced())
                        .foregroundStyle(.white.opacity(0.52))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(perCore.prefix(4).enumerated()), id: \.offset) { idx, value in
                        HStack(spacing: 4) {
                            Text("C\(idx)")
                                .font(.custom(theme.fontName, size: 9).monospaced())
                                .foregroundStyle(.white.opacity(0.52))
                            referenceMeter(value: value, color: .mint)
                                .frame(width: 42, height: 5)
                            Text(displayTinyPercent(value))
                                .font(.custom(theme.fontName, size: 8).monospaced())
                                .foregroundStyle(.white.opacity(0.52))
                        }
                    }
                }
            }
            SparkChart(points: cpuSeries, color: .mint.opacity(0.9))
                .frame(height: 20)
                .opacity(cpuSeries.isEmpty ? 0.2 : 1.0)
        }
    }

    private var networkReferencePanel: some View {
        let rx = client.latest?.net.rxBps
        let tx = client.latest?.net.txBps
        let iface = client.latest?.net.iface ?? "-"
        let ip = client.latest?.net.localIPv4 ?? client.latest?.hostInfo?.primaryIP ?? "--"

        return referencePanel(title: "NETWORK", icon: "antenna.radiowaves.left.and.right", accent: .cyan, trailing: iface) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("UP")
                        .font(.custom(theme.fontName, size: 9).monospaced())
                        .foregroundStyle(.white.opacity(0.45))
                    Text(displayBps(tx))
                        .font(.custom(theme.fontName, size: 16).monospaced())
                        .foregroundStyle(Color(red: 0.57, green: 0.93, blue: 1.0))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("DOWN")
                        .font(.custom(theme.fontName, size: 9).monospaced())
                        .foregroundStyle(.white.opacity(0.45))
                    Text(displayBps(rx))
                        .font(.custom(theme.fontName, size: 16).monospaced())
                        .foregroundStyle(Color(red: 0.57, green: 0.93, blue: 1.0))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
            }

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("TX")
                        .font(.custom(theme.fontName, size: 9).monospaced())
                        .foregroundStyle(.white.opacity(0.45))
                    referenceMeter(value: normalizedThroughput(tx), color: .cyan)
                        .frame(height: 6)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("RX")
                        .font(.custom(theme.fontName, size: 9).monospaced())
                        .foregroundStyle(.white.opacity(0.45))
                    referenceMeter(value: normalizedThroughput(rx), color: .cyan)
                        .frame(height: 6)
                }
            }

            Text(streamIfNeeded("IP \(ip)", salt: 11))
                .font(.custom(theme.fontName, size: 9).monospaced())
                .foregroundStyle(.white.opacity(0.52))
                .lineLimit(1)

            ZStack {
                SparkChart(points: rxSeries, color: .cyan.opacity(0.9))
                SparkChart(points: txSeries, color: .white.opacity(0.6))
            }
            .frame(height: 24)
            .opacity((rxSeries.isEmpty && txSeries.isEmpty) ? 0.2 : 1.0)
        }
    }

    private var systemReferencePanel: some View {
        let host = client.latest?.host ?? "--"
        let endpointHost = URL(string: client.endpoint)?.host ?? "--"
        let iface = client.latest?.net.iface ?? "--"
        let hostModel = client.latest?.hostInfo?.model ?? client.latest?.hostInfo?.machine ?? "--"
        let os = shortOS(client.latest?.hostInfo?.osVersion)
        let uptime = displayUptime(client.latest?.hostInfo?.uptimeSec)
        let ip = client.latest?.hostInfo?.primaryIP ?? client.latest?.net.localIPv4 ?? "--"

        return referencePanel(title: "SYSTEM", icon: "macmini", accent: .purple) {
            Text(streamIfNeeded(host, salt: 12))
                .font(.custom(theme.fontName, size: 17).monospaced())
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            Text(streamIfNeeded("\(hostModel) • \(os)", salt: 13))
                .font(.custom(theme.fontName, size: 10).monospaced())
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text(streamIfNeeded("iface \(iface) • ip \(ip) • up \(uptime)", salt: 14))
                .font(.custom(theme.fontName, size: 9).monospaced())
                .foregroundStyle(.white.opacity(0.5))
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            HStack(spacing: 6) {
                Text("MEM")
                    .font(.custom(theme.fontName, size: 9).monospaced())
                    .foregroundStyle(.white.opacity(0.45))
                referenceMeter(value: memoryUsedRatio(), color: .purple)
                    .frame(height: 6)
            }

            HStack(spacing: 6) {
                Text("DISK")
                    .font(.custom(theme.fontName, size: 9).monospaced())
                    .foregroundStyle(.white.opacity(0.45))
                referenceMeter(value: spaceUsedRatio(), color: .purple)
                    .frame(height: 6)
            }

            Text(streamIfNeeded("endpoint \(endpointHost)", salt: 15))
                .font(.custom(theme.fontName, size: 9).monospaced())
                .foregroundStyle(.white.opacity(0.46))
                .lineLimit(1)
        }
    }

    private var memoryReferencePanel: some View {
        let used = client.latest?.mem.usedBytes
        let total = client.latest?.mem.totalBytes
        let swap = client.latest?.mem.swapUsedBytes

        return referencePanel(title: "MEMORY", icon: "memorychip", accent: .orange) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(displayBytes(used))
                    .font(.custom(theme.fontName, size: 23).monospaced())
                    .foregroundStyle(Color(red: 1.0, green: 0.74, blue: 0.45))
                Text("/ \(displayBytes(total))")
                    .font(.custom(theme.fontName, size: 13).monospaced())
                    .foregroundStyle(.white.opacity(0.62))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("USED")
                        .font(.custom(theme.fontName, size: 9).monospaced())
                        .foregroundStyle(.white.opacity(0.45))
                    referenceMeter(value: memoryUsedRatio(), color: .orange)
                        .frame(height: 6)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("SWAP \(displayBytes(swap))")
                        .font(.custom(theme.fontName, size: 9).monospaced())
                        .foregroundStyle(.white.opacity(0.45))
                    referenceMeter(value: swapPressureRatio(), color: .orange)
                        .frame(height: 6)
                }
            }

            HStack(spacing: 8) {
                Text("A \(displayBytes(client.latest?.mem.activeBytes))")
                    .font(.custom(theme.fontName, size: 9).monospaced())
                    .foregroundStyle(.white.opacity(0.5))
                Text("W \(displayBytes(client.latest?.mem.wiredBytes))")
                    .font(.custom(theme.fontName, size: 9).monospaced())
                    .foregroundStyle(.white.opacity(0.5))
                Text("C \(displayBytes(client.latest?.mem.compressedBytes))")
                    .font(.custom(theme.fontName, size: 9).monospaced())
                    .foregroundStyle(.white.opacity(0.5))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            SparkChart(points: memSeries, color: .orange.opacity(0.9))
                .frame(height: 18)
                .opacity(memSeries.isEmpty ? 0.2 : 1.0)
        }
    }

    private var storageReferencePanel: some View {
        let disk = client.latest?.disk

        return referencePanel(title: "STORAGE", icon: "internaldrive", accent: .pink) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("READ")
                        .font(.custom(theme.fontName, size: 9).monospaced())
                        .foregroundStyle(.white.opacity(0.45))
                    Text(displayBps(disk?.readBps))
                        .font(.custom(theme.fontName, size: 15).monospaced())
                        .foregroundStyle(Color(red: 1.0, green: 0.62, blue: 0.64))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("WRITE")
                        .font(.custom(theme.fontName, size: 9).monospaced())
                        .foregroundStyle(.white.opacity(0.45))
                    Text(displayBps(disk?.writeBps))
                        .font(.custom(theme.fontName, size: 15).monospaced())
                        .foregroundStyle(Color(red: 1.0, green: 0.62, blue: 0.64))
                }
            }

            Text("\(displayBytes(disk?.usedBytes)) used / \(displayBytes(disk?.totalBytes)) total")
                .font(.custom(theme.fontName, size: 10).monospaced())
                .foregroundStyle(.white.opacity(0.58))
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            referenceMeter(value: spaceUsedRatio(), color: .pink)
                .frame(height: 7)

            Text("\(displayBytes(disk?.freeBytes)) free • \(displayPercent(spaceUsedRatio())) used")
                .font(.custom(theme.fontName, size: 9).monospaced())
                .foregroundStyle(.white.opacity(0.5))
                .lineLimit(1)
        }
    }

    private var statusReferencePanel: some View {
        let health = healthRatio()
        let statusText = client.status.uppercased()

        return referencePanel(title: "STATUS", icon: "waveform.path.ecg", accent: .green, trailing: statusText) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("THERMAL")
                        .font(.custom(theme.fontName, size: 9).monospaced())
                        .foregroundStyle(.white.opacity(0.45))
                    Text(client.latest?.thermals?.pressure.uppercased() ?? "UNKNOWN")
                        .font(.custom(theme.fontName, size: 12).monospaced())
                        .foregroundStyle(.white.opacity(0.75))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("HEALTH")
                        .font(.custom(theme.fontName, size: 9).monospaced())
                        .foregroundStyle(.white.opacity(0.45))
                    Text(displayPercent(health))
                        .font(.custom(theme.fontName, size: 18).monospaced())
                        .foregroundStyle(Color(red: 0.55, green: 1.0, blue: 0.69))
                }
            }

            referenceMeter(value: health, color: .green)
                .frame(height: 7)

            Text("last update \(displayLatency())")
                .font(.custom(theme.fontName, size: 10).monospaced())
                .foregroundStyle(.white.opacity(0.58))

            if let top = client.latest?.topProcesses, !top.isEmpty {
                Text(topProcessLine(top))
                    .font(.custom(theme.fontName, size: 9).monospaced())
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
        }
    }

    private var hostInfoReferencePanel: some View {
        let info = client.latest?.hostInfo
        let ip = info?.primaryIP ?? client.latest?.net.localIPv4 ?? "--"
        let os = shortOS(info?.osVersion)
        let model = info?.model ?? info?.machine ?? "--"

        return referencePanel(title: "HOST INFO", icon: "desktopcomputer", accent: .indigo) {
            Text(streamIfNeeded(model, salt: 16))
                .font(.custom(theme.fontName, size: 13).monospaced())
                .foregroundStyle(.white.opacity(0.86))
                .lineLimit(1)
                .minimumScaleFactor(0.65)

            Text(streamIfNeeded(os, salt: 17))
                .font(.custom(theme.fontName, size: 10).monospaced())
                .foregroundStyle(.white.opacity(0.56))
                .lineLimit(1)

            Text(streamIfNeeded("IP \(ip)", salt: 18))
                .font(.custom(theme.fontName, size: 10).monospaced())
                .foregroundStyle(.white.opacity(0.56))
                .lineLimit(1)

            Text(streamIfNeeded("UPTIME \(displayUptime(info?.uptimeSec))", salt: 19))
                .font(.custom(theme.fontName, size: 10).monospaced())
                .foregroundStyle(.white.opacity(0.56))
                .lineLimit(1)

            referenceMeter(value: healthRatio(), color: .indigo)
                .frame(height: 7)
        }
    }

    private var processesReferencePanel: some View {
        let top = client.latest?.topProcesses ?? []
        return referencePanel(title: "TOP PROC", icon: "list.bullet.rectangle.portrait", accent: .teal) {
            if top.isEmpty {
                Text("No process snapshot")
                    .font(.custom(theme.fontName, size: 10).monospaced())
                    .foregroundStyle(.white.opacity(0.45))
            } else {
                ForEach(Array(top.prefix(4)), id: \.pid) { p in
                    HStack(spacing: 6) {
                        Text(streamIfNeeded(p.name, salt: 20 + p.pid))
                            .font(.custom(theme.fontName, size: 10).monospaced())
                            .foregroundStyle(.white.opacity(0.78))
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                        Spacer(minLength: 2)
                        Text(streamIfNeeded(String(format: "%2.0f%%", p.cpuPercent), salt: 21 + p.pid))
                            .font(.custom(theme.fontName, size: 10).monospaced())
                            .foregroundStyle(.cyan.opacity(0.9))
                        Text(streamIfNeeded(String(format: "%4.0fM", p.memMB), salt: 22 + p.pid))
                            .font(.custom(theme.fontName, size: 10).monospaced())
                            .foregroundStyle(.white.opacity(0.58))
                    }
                }
            }
        }
    }

    private var cpuDetailsReferencePanel: some View {
        let cores = displayCoreUsages()
        return referencePanel(title: "CPU DETAIL", icon: "gauge.with.dots.needle.bottom.50percent", accent: .mint) {
            HStack(spacing: 8) {
                Text("L1 \(displayNumber(client.latest?.cpu.load1))")
                Text("L5 \(displayNumber(client.latest?.cpu.load5))")
                Text("L15 \(displayNumber(client.latest?.cpu.load15))")
            }
            .font(.custom(theme.fontName, size: 9).monospaced())
            .foregroundStyle(.white.opacity(0.55))
            .lineLimit(1)

            ForEach(Array(cores.prefix(6).enumerated()), id: \.offset) { idx, value in
                HStack(spacing: 6) {
                    Text("CORE\(idx)")
                        .font(.custom(theme.fontName, size: 9).monospaced())
                        .foregroundStyle(.white.opacity(0.5))
                    referenceMeter(value: value, color: .mint)
                        .frame(height: 6)
                    Text(displayTinyPercent(value))
                        .font(.custom(theme.fontName, size: 9).monospaced())
                        .foregroundStyle(.white.opacity(0.58))
                }
            }
        }
    }

    private var memoryDetailsReferencePanel: some View {
        let total = Double(client.latest?.mem.totalBytes ?? 1)
        let active = Double(client.latest?.mem.activeBytes ?? 0)
        let inactive = Double(client.latest?.mem.inactiveBytes ?? 0)
        let wired = Double(client.latest?.mem.wiredBytes ?? 0)
        let compressed = Double(client.latest?.mem.compressedBytes ?? 0)

        func ratio(_ v: Double) -> Double { total > 0 ? max(0, min(1, v / total)) : 0 }

        return referencePanel(title: "MEM DETAIL", icon: "square.stack.3d.forward.dottedline", accent: .orange) {
            HStack(spacing: 8) {
                Text("TOTAL \(displayBytes(client.latest?.mem.totalBytes))")
                Text("SWAP \(displayBytes(client.latest?.mem.swapUsedBytes))")
            }
            .font(.custom(theme.fontName, size: 9).monospaced())
            .foregroundStyle(.white.opacity(0.55))
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            memoryBreakdownRow(name: "ACTIVE", bytes: active, ratio: ratio(active), color: .orange)
            memoryBreakdownRow(name: "INACTV", bytes: inactive, ratio: ratio(inactive), color: .orange)
            memoryBreakdownRow(name: "WIRED ", bytes: wired, ratio: ratio(wired), color: .orange)
            memoryBreakdownRow(name: "CMPRS ", bytes: compressed, ratio: ratio(compressed), color: .orange)
        }
    }

    private var networkDetailsReferencePanel: some View {
        let iface = client.latest?.net.iface ?? "--"
        let ip = client.latest?.net.localIPv4 ?? client.latest?.hostInfo?.primaryIP ?? "--"
        let endpoint = URL(string: client.endpoint)?.host ?? "--"
        return referencePanel(title: "NET DETAIL", icon: "network", accent: .cyan) {
            Text(streamIfNeeded("iface \(iface) • ip \(ip)", salt: 23))
                .font(.custom(theme.fontName, size: 10).monospaced())
                .foregroundStyle(.white.opacity(0.58))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(streamIfNeeded("endpoint \(endpoint)", salt: 24))
                .font(.custom(theme.fontName, size: 9).monospaced())
                .foregroundStyle(.white.opacity(0.5))
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            HStack(spacing: 10) {
                Text("TX \(displayBps(client.latest?.net.txBps))")
                Text("RX \(displayBps(client.latest?.net.rxBps))")
            }
            .font(.custom(theme.fontName, size: 10).monospaced())
            .foregroundStyle(.cyan.opacity(0.9))
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            ZStack {
                SparkChart(points: rxSeries, color: .cyan.opacity(0.9))
                SparkChart(points: txSeries, color: .white.opacity(0.6))
            }
            .frame(height: 24)
        }
    }

    private var storageDetailsReferencePanel: some View {
        let disk = client.latest?.disk
        return referencePanel(title: "DISK DETAIL", icon: "externaldrive.connected.to.line.below", accent: .pink) {
            Text("USED \(displayBytes(disk?.usedBytes))")
                .font(.custom(theme.fontName, size: 11).monospaced())
                .foregroundStyle(.white.opacity(0.76))
                .lineLimit(1)
            Text("FREE \(displayBytes(disk?.freeBytes))")
                .font(.custom(theme.fontName, size: 10).monospaced())
                .foregroundStyle(.white.opacity(0.56))
                .lineLimit(1)
            Text("TOTAL \(displayBytes(disk?.totalBytes))")
                .font(.custom(theme.fontName, size: 10).monospaced())
                .foregroundStyle(.white.opacity(0.56))
                .lineLimit(1)

            referenceMeter(value: spaceUsedRatio(), color: .pink)
                .frame(height: 7)

            HStack(spacing: 8) {
                Text("R \(displayBps(disk?.readBps))")
                Text("W \(displayBps(disk?.writeBps))")
            }
            .font(.custom(theme.fontName, size: 10).monospaced())
            .foregroundStyle(.pink.opacity(0.82))
        }
    }

    private func memoryBreakdownRow(name: String, bytes: Double, ratio: Double, color: Color) -> some View {
        HStack(spacing: 6) {
            Text(name)
                .font(.custom(theme.fontName, size: 9).monospaced())
                .foregroundStyle(.white.opacity(0.5))
            referenceMeter(value: ratio, color: color)
                .frame(height: 6)
            Text(displayBytes(UInt64(max(0, bytes))))
                .font(.custom(theme.fontName, size: 9).monospaced())
                .foregroundStyle(.white.opacity(0.58))
                .lineLimit(1)
        }
    }

    private func referencePanel(
        title: String,
        icon: String,
        accent: Color,
        trailing: String? = nil,
        @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(title, systemImage: icon)
                    .font(.custom(theme.fontName, size: 10).monospaced())
                    .foregroundStyle(isMatrixDataMode ? theme.glow.opacity(0.95) : accent.opacity(0.95))
                Spacer()
                if let trailing {
                    Text(streamIfNeeded(trailing, salt: 33))
                        .font(.custom(theme.fontName, size: 10).monospaced())
                        .foregroundStyle(.white.opacity(0.62))
                        .lineLimit(1)
                }
            }

            content()
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 11)
                .fill(
                    isMatrixDataMode
                    ? Color(red: 0.01, green: 0.05, blue: 0.03).opacity(0.9)
                    : Color(red: 0.02, green: 0.03, blue: 0.08).opacity(0.94)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11)
                        .stroke((isMatrixDataMode ? theme.glow : accent).opacity(0.45), lineWidth: 1)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11)
                        .stroke((isMatrixDataMode ? theme.glow : .white).opacity(0.08), lineWidth: 0.5)
                )
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipped()
    }

    private func referenceMeter(value: Double?, color: Color) -> some View {
        let clamped = max(0, min(1, value ?? 0))
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.08))
                Capsule()
                    .fill(color.opacity(value == nil ? 0.3 : 0.9))
                    .frame(width: max(1, geo.size.width * clamped))
            }
        }
    }

    private func cardsGrid(columns: Int, minCardHeight: CGFloat) -> some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: max(2, columns))
        let rx = client.latest?.net.rxBps ?? 0
        let tx = client.latest?.net.txBps ?? 0
        let iface = client.latest?.net.iface ?? "-"

        return LazyVGrid(columns: cols, spacing: 10) {
            MetricCardView(
                title: "CPU",
                valueText: pct(client.latest?.cpu.total ?? 0),
                subtitle: "load \(fmt(client.latest?.cpu.load1 ?? 0))/\(fmt(client.latest?.cpu.load5 ?? 0))/\(fmt(client.latest?.cpu.load15 ?? 0))",
                chart: AnyView(SparkChart(points: cpuSeries, color: theme.glow))
            )
            .frame(minHeight: minCardHeight)

            MetricCardView(
                title: "NETWORK",
                valueText: "↓\(bps(rx))",
                subtitle: "↑\(bps(tx)) • \(iface)",
                chart: AnyView(
                    ZStack {
                        SparkChart(points: rxSeries, color: theme.glow.opacity(0.9))
                        SparkChart(points: txSeries, color: .white.opacity(0.65))
                    }
                )
            )
            .frame(minHeight: minCardHeight)

            MetricCardView(
                title: "SYSTEM",
                valueText: client.latest?.host ?? "-",
                subtitle: "wifi \(client.latest?.net.iface ?? "-") • disk \(bytes(client.latest?.disk.totalBytes ?? 0))",
                chart: nil
            )
            .frame(minHeight: minCardHeight)

            MetricCardView(
                title: "MEMORY",
                valueText: bytes(client.latest?.mem.usedBytes ?? 0),
                subtitle: "total \(bytes(client.latest?.mem.totalBytes ?? 0)) • swap \(bytes(client.latest?.mem.swapUsedBytes ?? 0))",
                chart: AnyView(SparkChart(points: memSeries, color: theme.glow))
            )
            .frame(minHeight: minCardHeight)

            MetricCardView(
                title: "STORAGE",
                valueText: pct(spaceUsedRatio()),
                subtitle: "free \(bytes(client.latest?.disk.freeBytes ?? 0))",
                chart: nil
            )
            .frame(minHeight: minCardHeight)

            MetricCardView(
                title: "STATUS",
                valueText: client.status.uppercased(),
                subtitle: nil,
                chart: nil
            )
            .frame(minHeight: minCardHeight)
        }
    }

    private func overviewGrid(columns: Int, minCardHeight: CGFloat) -> some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: max(2, columns))
        return LazyVGrid(columns: cols, spacing: 10) {
            MetricCardView(
                title: "CPU",
                valueText: pct(client.latest?.cpu.total ?? 0),
                subtitle: "load \(fmt(client.latest?.cpu.load1 ?? 0))/\(fmt(client.latest?.cpu.load5 ?? 0))/\(fmt(client.latest?.cpu.load15 ?? 0))",
                chart: AnyView(SparkChart(points: cpuSeries, color: theme.glow))
            )
            .frame(minHeight: minCardHeight)

            MetricCardView(
                title: "MEM",
                valueText: bytes(client.latest?.mem.usedBytes ?? 0),
                subtitle: "swap \(bytes(client.latest?.mem.swapUsedBytes ?? 0))",
                chart: AnyView(SparkChart(points: memSeries, color: theme.glow))
            )
            .frame(minHeight: minCardHeight)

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
            .frame(minHeight: minCardHeight)

            MetricCardView(
                title: "DISK R",
                valueText: bps(client.latest?.disk.readBps ?? 0),
                subtitle: "(P0 may be 0)",
                chart: AnyView(SparkChart(points: readSeries, color: theme.glow))
            )
            .frame(minHeight: minCardHeight)

            MetricCardView(
                title: "DISK W",
                valueText: bps(client.latest?.disk.writeBps ?? 0),
                subtitle: "(P0 may be 0)",
                chart: AnyView(SparkChart(points: writeSeries, color: theme.glow))
            )
            .frame(minHeight: minCardHeight)

            MetricCardView(
                title: "SPACE",
                valueText: pct(spaceUsedRatio()),
                subtitle: "free \(bytes(client.latest?.disk.freeBytes ?? 0))",
                chart: nil
            )
            .frame(minHeight: minCardHeight)

            MetricCardView(
                title: "RX",
                valueText: bps(client.latest?.net.rxBps ?? 0),
                subtitle: nil,
                chart: AnyView(SparkChart(points: rxSeries, color: theme.glow))
            )
            .frame(minHeight: minCardHeight)

            MetricCardView(
                title: "TX",
                valueText: bps(client.latest?.net.txBps ?? 0),
                subtitle: nil,
                chart: AnyView(SparkChart(points: txSeries, color: .white.opacity(0.7)))
            )
            .frame(minHeight: minCardHeight)

            MetricCardView(
                title: "UPTIME",
                valueText: "-",
                subtitle: nil,
                chart: nil
            )
            .frame(minHeight: minCardHeight)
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

    private func memoryUsedRatio() -> Double {
        guard let m = client.latest?.mem, m.totalBytes > 0 else { return 0 }
        return max(0, min(1, Double(m.usedBytes) / Double(m.totalBytes)))
    }

    private func swapPressureRatio() -> Double {
        guard let m = client.latest?.mem else { return 0 }
        let base = max(m.swapUsedBytes, m.totalBytes / 12)
        if base == 0 { return 0 }
        return max(0, min(1, Double(m.swapUsedBytes) / Double(base)))
    }

    private func healthRatio() -> Double {
        guard let env = client.latest else { return 0 }
        let age = Date().timeIntervalSince1970 - env.ts
        if client.status != "ok" { return 0.18 }
        if age < 2 { return 1.0 }
        if age < 4 { return 0.78 }
        if age < 8 { return 0.52 }
        return 0.25
    }

    private func displayLatency() -> String {
        guard let ts = client.latest?.ts else { return "--" }
        let age = max(0, Date().timeIntervalSince1970 - ts)
        return String(format: "%.1fs ago", age)
    }

    private func displayCoreUsages() -> [Double] {
        if let cores = client.latest?.cpu.coreUsages, !cores.isEmpty {
            return cores
        }
        if let total = client.latest?.cpu.total {
            return Array(repeating: total, count: 8)
        }
        return Array(repeating: 0, count: 8)
    }

    private func displayPercent(_ value: Double?) -> String {
        guard let value else { return "--" }
        return pct(value)
    }

    private func displayTinyPercent(_ value: Double?) -> String {
        guard let value else { return "--" }
        return String(format: "%2.0f", value * 100)
    }

    private func displayNumber(_ value: Double?) -> String {
        guard let value else { return "--" }
        return fmt(value)
    }

    private func displayBytes(_ value: UInt64?) -> String {
        guard let value else { return "--" }
        return bytes(value)
    }

    private func displayBps(_ value: Double?) -> String {
        guard let value else { return "--" }
        return bps(value)
    }

    private func displayUptime(_ sec: Double?) -> String {
        guard let sec else { return "--" }
        let total = Int(sec)
        let days = total / 86_400
        let hours = (total % 86_400) / 3_600
        let mins = (total % 3_600) / 60
        if days > 0 { return "\(days)d \(hours)h" }
        return "\(hours)h \(mins)m"
    }

    private func shortOS(_ input: String?) -> String {
        guard let input, !input.isEmpty else { return "--" }
        if let ver = input.split(separator: "(").first {
            return String(ver).trimmingCharacters(in: .whitespaces)
        }
        return input
    }

    private func topProcessLine(_ processes: [DashboardEnvelope.ProcessSnapshot]) -> String {
        processes.prefix(2).map {
            "\($0.name) \(String(format: "%.0f", $0.cpuPercent))% \(String(format: "%.0f", $0.memMB))MB"
        }.joined(separator: " | ")
    }

    private func normalizedThroughput(_ value: Double?) -> Double {
        guard let value else { return 0 }
        return min(1, log10(max(1, value + 1)) / 6.0)
    }

    private func matrixActivityScore() -> Double {
        let cpuScore = client.latest?.cpu.total ?? 0
        let memScore = memoryUsedRatio()
        let netScore = max(
            normalizedThroughput(client.latest?.net.txBps),
            normalizedThroughput(client.latest?.net.rxBps)
        )
        let ioScore = max(
            normalizedThroughput(client.latest?.disk.readBps),
            normalizedThroughput(client.latest?.disk.writeBps)
        )
        let score = cpuScore * 0.4 + memScore * 0.22 + netScore * 0.2 + ioScore * 0.18
        return max(0.12, min(1.0, score))
    }

    private func logLayout(prefix: String, geometrySize: CGSize, safeAreaInsets: EdgeInsets) {
        let screen = UIScreen.main.bounds
        let native = UIScreen.main.nativeBounds
        let scale = UIScreen.main.scale
        let windowInsets = currentWindowSafeAreaInsets()
        let screenText = "\(Int(screen.width))x\(Int(screen.height))"
        let nativeText = "\(Int(native.width))x\(Int(native.height))@\(String(format: "%.2f", scale))"
        let geoText = "\(Int(geometrySize.width))x\(Int(geometrySize.height))"
        let safeText = String(
            format: "t%.1f l%.1f b%.1f r%.1f",
            safeAreaInsets.top,
            safeAreaInsets.leading,
            safeAreaInsets.bottom,
            safeAreaInsets.trailing
        )
        let windowSafeText = String(
            format: "t%.1f l%.1f b%.1f r%.1f",
            windowInsets.top,
            windowInsets.left,
            windowInsets.bottom,
            windowInsets.right
        )
        let interfaceOrientation = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.interfaceOrientation }
            .first
        let orientationText = interfaceOrientation.map { "\($0.rawValue)" } ?? "nil"
        let deviceOrientationText = "\(UIDevice.current.orientation.rawValue)"
        let deviceName = UIDevice.current.model
        let compatibilityHint = (screen.width <= 480 && screen.height <= 320 && native.width >= 1000) ? "legacy-compat-mode" : "normal"
        let signature = "\(screenText)|\(nativeText)|\(geoText)|\(safeText)|\(windowSafeText)|\(orientationText)|\(deviceOrientationText)|\(compatibilityHint)"
        guard signature != lastLayoutLogSignature else { return }
        lastLayoutLogSignature = signature
        print("[LAYOUT] \(prefix) screen=\(screenText) native=\(nativeText) geo=\(geoText) safe=\(safeText) windowSafe=\(windowSafeText) device=\(deviceName) interface=\(orientationText) deviceOrientation=\(deviceOrientationText) mode=\(compatibilityHint)")
    }

    private func currentWindowSafeAreaInsets() -> UIEdgeInsets {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        return scene?.windows.first(where: \.isKeyWindow)?.safeAreaInsets
            ?? scene?.windows.first?.safeAreaInsets
            ?? .zero
    }

    private func resolvedLandscapeNotchInsets(windowInsets: UIEdgeInsets) -> (left: CGFloat, right: CGFloat) {
        let leftInset = max(0, windowInsets.left)
        let rightInset = max(0, windowInsets.right)
        if leftInset > 0 || rightInset > 0 {
            // Prefer real runtime safe-area insets; this stays stable across TabView pages.
            return (leftInset, rightInset)
        }

        let screen = UIScreen.main.bounds
        let longSide = max(screen.width, screen.height)
        let shortSide = min(screen.width, screen.height)
        let isiPhone13Class = UIDevice.current.userInterfaceIdiom == .phone
            && abs(longSide - 844) < 1
            && abs(shortSide - 390) < 1
        guard isiPhone13Class else { return (0, 0) }

        // Fallback only when safe-area isn't ready yet.
        let orientation = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.interfaceOrientation }
            .first
        switch orientation {
        case .landscapeRight:
            return (0, 47)
        case .landscapeLeft:
            fallthrough
        default:
            return (47, 0)
        }
    }

    private func streamIfNeeded(_ raw: String, salt: Int) -> String {
        _ = salt
        return raw
    }

    private func matrixTrail(base: String, salt: Int, now: Date, length: Int, intensity: Double) -> String {
        let symbols = Array("01|/\\<>-+*[]{}")
        let anchor = Array(base.uppercased().filter { $0.isNumber || $0.isLetter || $0 == "." || $0 == "/" || $0 == ":" })
        let speed = 6.0 + max(0, min(1, intensity)) * 22.0
        let tick = Int(now.timeIntervalSince1970 * speed)

        var state = UInt64(abs(salt + tick) + 17)
        for ch in anchor {
            state = state &* 1_664_525 &+ UInt64(ch.asciiValue ?? 0) &+ 1_013_904_223
        }

        var out: [Character] = []
        for idx in 0..<max(1, length) {
            if idx % 5 == 0, !anchor.isEmpty {
                let anchorIndex = abs(tick + salt + idx) % anchor.count
                out.append(anchor[anchorIndex])
            } else {
                state = state &* 6_364_136_223_846_793_005 &+ 1
                let symbolIndex = Int(state % UInt64(symbols.count))
                out.append(symbols[symbolIndex])
            }
            if idx % 4 == 3 { out.append(" ") }
        }
        return String(out)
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
