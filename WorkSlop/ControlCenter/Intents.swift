import AppIntents
import Foundation

// MARK: - Client

/// Minimal authenticated client for Siri / Shortcuts actions.
///
/// Intents run in the app process but without the SwiftUI state, so they read
/// the connection settings directly and never touch the UI or the Face ID gate
/// (Shortcuts owns its own confirmation).
struct KixouIntentClient {
    let host: String
    let port: String
    let useHTTPS: Bool
    let token: String

    init() {
        let defaults = UserDefaults.standard
        host = defaults.string(forKey: "kixou_host") ?? "192.168.137.1"
        port = defaults.string(forKey: "kixou_port") ?? "8080"
        useHTTPS = defaults.bool(forKey: "kixou_https")
        token = KixouKeychain.string(for: "api_token") ?? ""
    }

    private func url(_ path: String) throws -> URL {
        var components = URLComponents()
        components.scheme = useHTTPS ? "https" : "http"
        components.host = host
        components.port = Int(port)
        components.path = path
        guard let url = components.url else { throw APIError.badURL }
        return url
    }

    func get(_ path: String) async throws -> Data {
        var request = URLRequest(url: try url(path))
        request.timeoutInterval = 15
        if !token.isEmpty { request.setValue(token, forHTTPHeaderField: "X-Kixou-Token") }
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(data: data, response: response)
        return data
    }

    func post(_ path: String, body: [String: Any] = [:]) async throws {
        var request = URLRequest(url: try url(path))
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !token.isEmpty { request.setValue(token, forHTTPHeaderField: "X-Kixou-Token") }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(data: data, response: response)
    }

    private func validate(data: Data, response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        if http.statusCode == 401 {
            throw APIError.server("Access token required: open the Control Center tab to pair the app.")
        }
        guard (200..<300).contains(http.statusCode) else {
            var message = "HTTP \(http.statusCode)"
            if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let error = object["error"] as? String {
                message = error
            }
            throw APIError.server(message)
        }
    }
}

// MARK: - Intents

struct PCStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "PC status"
    static var description = IntentDescription("Reads the PC processor, temperatures and power draw.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let data = try await KixouIntentClient().get("/api/telemetry")
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let snapshot = try decoder.decode(TelemetrySnapshot.self, from: data)

        var parts: [String] = []
        if let profile = snapshot.profile {
            parts.append(profile.replacingOccurrences(of: "_", with: " "))
        }
        if let cpu = snapshot.cpu?.totalUsagePct {
            parts.append(String(format: "CPU %.0f %%", cpu))
        }
        if let temp = snapshot.cpu?.packageTempC {
            parts.append(String(format: "%.0f °C", temp))
        }
        if let gpu = snapshot.gpu?.coreTempC {
            parts.append(String(format: "GPU %.0f °C", gpu))
        }
        if let watts = snapshot.power?.totalWallWatts {
            parts.append(String(format: "%.0f W", watts))
        }
        let text = parts.isEmpty ? "The PC is online." : parts.joined(separator: " · ")
        return .result(dialog: IntentDialog(stringLiteral: text))
    }
}

struct LockSessionIntent: AppIntent {
    static var title: LocalizedStringResource = "Lock the PC"
    static var description = IntentDescription("Locks the PC Windows session.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await KixouIntentClient().post("/api/system/lock")
        return .result(dialog: "Session locked.")
    }
}

struct ShutdownPCIntent: AppIntent {
    static var title: LocalizedStringResource = "Shut down the PC"
    static var description = IntentDescription("Shuts down the PC after confirmation.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        if #available(iOS 18.0, *) {
            try await requestConfirmation(actionName: .turnOff,
                                          dialog: "Shut down the PC now?")
        } else {
            try await requestConfirmation()
        }
        try await KixouIntentClient().post("/api/system/shutdown", body: ["timer_seconds": 0])
        return .result(dialog: "PC shutdown started.")
    }
}

struct NightModeIntent: AppIntent {
    static var title: LocalizedStringResource = "Night mode"
    static var description = IntentDescription("Turns the PC night mode on or off.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Enable", default: true)
    var enabled: Bool

    init() {}

    init(enabled: Bool) {
        self.enabled = enabled
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await KixouIntentClient().post("/api/night/toggle", body: ["enabled": enabled])
        return .result(dialog: IntentDialog(stringLiteral: enabled ? "Night mode enabled." : "Night mode disabled."))
    }
}

// MARK: - Siri phrases

struct KixouShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        // Optional-typed title and icon select the iOS 16 initializer, so the
        // shortcuts keep working on the iOS 16 deployment target.
        AppShortcut(
            intent: PCStatusIntent(),
            phrases: ["PC status with \(.applicationName)", "PC status \(.applicationName)"],
            shortTitle: "PC status" as LocalizedStringResource?,
            systemImageName: "cpu" as String?
        )
        AppShortcut(
            intent: LockSessionIntent(),
            phrases: ["Lock the PC with \(.applicationName)"],
            shortTitle: "Lock the PC" as LocalizedStringResource?,
            systemImageName: "lock.fill" as String?
        )
        AppShortcut(
            intent: ShutdownPCIntent(),
            phrases: ["Shut down the PC with \(.applicationName)"],
            shortTitle: "Shut down the PC" as LocalizedStringResource?,
            systemImageName: "power" as String?
        )
        AppShortcut(
            intent: NightModeIntent(enabled: true),
            phrases: ["Turn on night mode with \(.applicationName)"],
            shortTitle: "Night mode" as LocalizedStringResource?,
            systemImageName: "moon.fill" as String?
        )
    }
}
