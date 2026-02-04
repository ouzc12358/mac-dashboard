import Foundation

@MainActor
final class MetricsClient: ObservableObject {
    @Published var endpoint: String = "" // e.g. http://192.168.1.10:7331/metrics
    @Published var status: String = "disconnected"
    @Published var latest: DashboardEnvelope?

    private var task: Task<Void, Never>?

    func startPolling(every seconds: Double = 1.0) {
        stop()
        task = Task {
            while !Task.isCancelled {
                await pollOnce()
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        status = "disconnected"
    }

    private func pollOnce() async {
        guard let url = URL(string: endpoint) else {
            status = "bad url"
            return
        }
        do {
            status = "polling"
            var req = URLRequest(url: url)
            req.cachePolicy = .reloadIgnoringLocalCacheData
            req.timeoutInterval = 2

            let (data, _) = try await URLSession.shared.data(for: req)
            let env = try JSONDecoder().decode(DashboardEnvelope.self, from: data)
            latest = env
            status = "ok"
        } catch {
            status = "error"
        }
    }
}
