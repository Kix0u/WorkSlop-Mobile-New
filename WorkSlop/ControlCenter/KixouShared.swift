import Foundation

/// Connection settings saved in the standard defaults store.
///
/// WorkSlop has no widget extension, so nothing reads these values outside
/// the app; the API keeps its own `kixou_*` keys.
enum KixouShared {
    static let defaults: UserDefaults = .standard

    static func save(host: String, port: String, token: String, useHTTPS: Bool) {
        defaults.set(host, forKey: "host")
        defaults.set(port, forKey: "port")
        defaults.set(token, forKey: "token")
        defaults.set(useHTTPS, forKey: "https")
    }
}
