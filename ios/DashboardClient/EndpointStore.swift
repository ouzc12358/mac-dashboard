import Foundation

enum EndpointStore {
    private static let key = "MatrixDash.endpoint"

    static func load() -> String? {
        UserDefaults.standard.string(forKey: key)
    }

    static func save(_ value: String) {
        UserDefaults.standard.set(value, forKey: key)
    }
}
