import Foundation
import Network

/// Minimal HTTP server: GET /metrics -> JSON.
/// P0: simple, stable, no third-party deps.
final class HTTPServer: ObservableObject {
    @Published var isRunning: Bool = false
    @Published var lastError: String? = nil

    private let port: NWEndpoint.Port
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "DashboardHost.HTTPServer")

    var handler: (() -> Data)?

    init(port: UInt16 = 7331) {
        self.port = NWEndpoint.Port(rawValue: port)!
    }

    func start() {
        do {
            let listener = try NWListener(using: .tcp, on: port)
            listener.service = .init(name: Host.current().localizedName ?? "DashboardHost", type: "_matrixdash._tcp")
            self.listener = listener

            listener.newConnectionHandler = { [weak self] conn in
                conn.start(queue: self?.queue ?? .global())
                self?.receive(on: conn)
            }

            listener.stateUpdateHandler = { [weak self] state in
                DispatchQueue.main.async {
                    switch state {
                    case .ready:
                        self?.isRunning = true
                        self?.lastError = nil
                    case .failed(let err):
                        self?.isRunning = false
                        self?.lastError = String(describing: err)
                    default:
                        break
                    }
                }
            }

            listener.start(queue: queue)
        } catch {
            DispatchQueue.main.async {
                self.isRunning = false
                self.lastError = error.localizedDescription
            }
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        DispatchQueue.main.async { self.isRunning = false }
    }

    private func receive(on conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            if let error {
                conn.cancel()
                DispatchQueue.main.async { self?.lastError = error.localizedDescription }
                return
            }
            if isComplete {
                conn.cancel()
                return
            }
            guard let data, !data.isEmpty else {
                self?.receive(on: conn)
                return
            }

            let req = String(decoding: data, as: UTF8.self)
            let isMetrics = req.hasPrefix("GET /metrics")

            let body: Data
            let statusLine: String
            let contentType: String

            if isMetrics, let payload = self?.handler?() {
                body = payload
                statusLine = "HTTP/1.1 200 OK\r\n"
                contentType = "application/json; charset=utf-8"
            } else {
                body = Data("Not Found".utf8)
                statusLine = "HTTP/1.1 404 Not Found\r\n"
                contentType = "text/plain; charset=utf-8"
            }

            let headers = statusLine +
            "Content-Type: \(contentType)\r\n" +
            "Content-Length: \(body.count)\r\n" +
            "Connection: close\r\n" +
            "Cache-Control: no-store\r\n" +
            "\r\n"

            var out = Data(headers.utf8)
            out.append(body)

            conn.send(content: out, completion: .contentProcessed { _ in
                conn.cancel()
            })
        }
    }
}
