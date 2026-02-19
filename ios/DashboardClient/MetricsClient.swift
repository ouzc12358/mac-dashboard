import Foundation

@MainActor
final class MetricsClient: ObservableObject {
    @Published var endpoint: String = "" // e.g. http://192.168.1.10:7331/metrics
    @Published var status: String = "disconnected"
    @Published var latest: DashboardEnvelope?

    private var task: Task<Void, Never>?
    private let discovery = BonjourEndpointDiscovery()
    private var discoveredEndpoint: String?
    private var consecutiveFailures: Int = 0

    init() {
        discovery.onResolved = { [weak self] endpoint in
            Task { @MainActor in
                self?.handleDiscoveredEndpoint(endpoint)
            }
        }
        discovery.start()
    }

    deinit {
        discovery.stop()
    }

    func startPolling(every seconds: Double = 1.0) {
        stop()
        if endpoint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            endpoint = EndpointStore.load() ?? ""
        }
        discovery.start()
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
        let trimmed = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed) else {
            status = "discovering"
            return
        }

        do {
            if latest == nil && status != "ok" {
                status = "polling"
            }
            var req = URLRequest(url: url)
            req.cachePolicy = .reloadIgnoringLocalCacheData
            req.timeoutInterval = 2

            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }
            let env = try JSONDecoder().decode(DashboardEnvelope.self, from: data)
            latest = env
            consecutiveFailures = 0
            status = "ok"
        } catch {
            consecutiveFailures += 1
            status = latest == nil ? "error" : "ok"

            // If saved/manual endpoint became stale (IP changed), switch to discovered host automatically.
            if consecutiveFailures >= 2,
               let discoveredEndpoint,
               discoveredEndpoint != endpoint {
                endpoint = discoveredEndpoint
                EndpointStore.save(discoveredEndpoint)
            }
        }
    }

    private func handleDiscoveredEndpoint(_ candidate: String) {
        discoveredEndpoint = candidate

        let trimmed = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || status == "discovering" || (status == "error" && consecutiveFailures >= 1) {
            endpoint = candidate
            EndpointStore.save(candidate)
        }
    }
}

final class BonjourEndpointDiscovery: NSObject, NetServiceBrowserDelegate, NetServiceDelegate {
    var onResolved: ((String) -> Void)?

    private let browser = NetServiceBrowser()
    private var services: [NetService] = []
    private var started: Bool = false

    func start() {
        guard !started else { return }
        started = true
        browser.delegate = self
        browser.searchForServices(ofType: "_matrixdash._tcp.", inDomain: "local.")
    }

    func stop() {
        browser.stop()
        started = false
        services.forEach { $0.stop() }
        services.removeAll()
    }

    func netServiceBrowser(
        _ browser: NetServiceBrowser,
        didFind service: NetService,
        moreComing: Bool
    ) {
        service.delegate = self
        services.append(service)
        service.resolve(withTimeout: 2.0)
    }

    func netServiceDidResolveAddress(_ sender: NetService) {
        guard sender.port > 0 else { return }

        let rawHost = sender.hostName ?? sender.name
        let host = rawHost.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        if host.isEmpty { return }

        let endpoint = "http://\(host):\(sender.port)/metrics"
        onResolved?(endpoint)
    }
}
