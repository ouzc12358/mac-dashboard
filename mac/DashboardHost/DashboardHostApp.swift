import SwiftUI

@main
struct DashboardHostApp: App {
    @StateObject private var server = HTTPServer(port: 7331)
    @StateObject private var collector = MetricsCollector()

    private let hostName = Host.current().localizedName ?? "Mac"

    var body: some Scene {
        MenuBarExtra("⎔", systemImage: "waveform.path.ecg") {
            VStack(alignment: .leading, spacing: 10) {
                Text("DashboardHost")
                    .font(.headline)

                HStack {
                    Circle().fill(server.isRunning ? .green : .red)
                        .frame(width: 8, height: 8)
                    Text(server.isRunning ? "Serving /metrics" : "Stopped")
                }

                Text("URL: http://<this-mac-ip>:7331/metrics")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let err = server.lastError {
                    Text("Error: \(err)")
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                Divider()

                Button(server.isRunning ? "Stop" : "Start") {
                    if server.isRunning { server.stop() } else { server.start() }
                }

                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
            .padding(12)
            .onAppear {
                server.handler = {
                    let env = collector.snapshot(host: hostName)
                    let encoder = JSONEncoder()
                    encoder.outputFormatting = [.withoutEscapingSlashes]
                    return (try? encoder.encode(env)) ?? Data("{}".utf8)
                }
                server.start()
            }
        }
        .menuBarExtraStyle(.window)
    }
}
