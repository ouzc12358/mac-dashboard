import SwiftUI
import Charts

struct TimeSeriesPoint: Identifiable {
    let id = UUID()
    let t: Date
    let v: Double
}

struct SparkChart: View {
    var points: [TimeSeriesPoint]
    var color: Color

    var body: some View {
        Chart(points) { p in
            LineMark(
                x: .value("t", p.t),
                y: .value("v", p.v)
            )
            .interpolationMethod(.catmullRom)
            .foregroundStyle(color)
            .lineStyle(.init(lineWidth: 2))
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
    }
}
