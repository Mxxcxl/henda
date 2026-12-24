import Foundation

// MARK: - Zugangsdaten

/// Dein eigener Anthropic-API-Schlüssel – nur im Schlüsselbund (Keychain),
/// nie in UserDefaults, Logs oder im Code.
public enum CoachCredentials {
    static let service = "de.vitalcockpit.app.anthropic"
    static let account = "apiKey"

    public static var apiKey: String? {
        guard let data = Keychain.load(service: service, account: account),
              let key = String(data: data, encoding: .utf8), !key.isEmpty else { return nil }
        return key
    }

    public static var hasKey: Bool { apiKey != nil }

    @discardableResult
    public static func save(_ key: String) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else { return false }
        return Keychain.save(data, service: service, account: account)
    }

    public static func clear() {
        Keychain.delete(service: service, account: account)
    }
}

// MARK: - Nachrichten

public struct CoachMessage: Codable, Identifiable, Sendable, Hashable {
    public enum Role: String, Codable, Sendable { case user, assistant }
    public var id: UUID
    public var role: Role
    public var text: String
    public var date: Date
    /// Welche Quelle geantwortet hat (nur Assistent): "claude", "apple", "rules".
    public var engine: String?

    public init(id: UUID = UUID(), role: Role, text: String, date: Date = Date(), engine: String? = nil) {
        self.id = id
        self.role = role
        self.text = text
        self.date = date
        self.engine = engine
    }
}

public enum CoachError: LocalizedError, Equatable {
    case missingKey
    case http(Int, String)
    case refused
    case emptyResponse
    case unavailable(String)

    public var errorDescription: String? {
        switch self {
        case .missingKey:
            return "Kein Anthropic-API-Schlüssel hinterlegt (Mehr → KI-Coach)."
        case .http(let code, let message):
            if code == 401 { return "Der API-Schlüssel wurde abgelehnt (401). Prüfe ihn unter Mehr → KI-Coach." }
            if code == 429 { return "Zu viele Anfragen (429). Bitte gleich nochmal versuchen." }
            if code == 529 || code == 503 { return "Der Dienst ist gerade überlastet (\(code)). Bitte später nochmal versuchen." }
            return "API-Fehler \(code): \(message)"
        case .refused:
            return "Das Modell hat diese Anfrage abgelehnt."
        case .emptyResponse:
            return "Das Modell hat eine leere Antwort geliefert."
        case .unavailable(let reason):
            return reason
        }
    }
}

// MARK: - Claude (Anthropic Messages API)

/// Minimaler Client für die Anthropic Messages API (`POST /v1/messages`) über
/// rohes HTTP – für Swift gibt es kein offizielles SDK.
///
/// - Modell: Claude Opus 5.5 (`claude-opus-5-5`), Aufwand „low“ (Chat).
/// - Denken ist bei diesem Modell immer an; ausgewertet werden nur Text-Blöcke.
/// - Server-seitige Ausweichmodelle (`fallbacks: "default"`) sind aktiviert:
///   lehnt ein Sicherheitsfilter ab, antwortet automatisch ein anderes Modell.
/// - Prompt-Caching auf dem System-Prompt (spart Kosten bei Folgefragen).
/// - Verlauf wird nur als Text zurückgeschickt (keine Denk-Blöcke), damit
///   sich der täglich neue Datenkontext nicht mit alten Blöcken beißt.
public final class CoachClient: Sendable {
    public static let defaultModel = "claude-opus-5-5"
    static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    static let apiVersion = "2026-10-21"
    static let fallbackBeta = "server-side-fallback-2026-07-01"

    private let apiKey: String
    public let model: String

    public init(apiKey: String, model: String = CoachClient.defaultModel) {
        self.apiKey = apiKey
        self.model = model
    }

    /// Baut den Request-Body (öffentlich für den Self-Test).
    public static func requestBody(model: String, system: String, messages: [CoachMessage]) -> [String: Any] {
        [
            "model": model,
            "max_tokens": 8000,
            "output_config": ["effort": "low"],
            "fallbacks": "default",
            "system": [
                ["type": "text", "text": system, "cache_control": ["type": "ephemeral"]],
            ],
            "messages": messages.map { ["role": $0.role.rawValue, "content": $0.text] },
        ]
    }

    /// Verlauf für die API: beginnt mit einer Nutzer-Nachricht, Rollen wechseln
    /// sich ab (aufeinanderfolgende gleiche Rollen werden zusammengefasst,
    /// z. B. wenn eine frühere Anfrage fehlschlug).
    public static func alternating(_ messages: [CoachMessage]) -> [CoachMessage] {
        var result: [CoachMessage] = []
        for message in messages {
            if result.isEmpty && message.role != .user { continue }
            if let last = result.last, last.role == message.role {
                result[result.count - 1].text += "\n\n" + message.text
            } else {
                result.append(message)
            }
        }
        return result
    }

    public func chat(system: String, messages: [CoachMessage]) async throws -> String {
        try await send(Self.requestBody(model: model, system: system, messages: messages))
    }

    /// Frage zu einem Foto (JPEG).
    public static func imageBody(model: String, prompt: String, jpeg: Data) -> [String: Any] {
        ["model": model, "max_tokens": 4000, "output_config": ["effort": "low"], "fallbacks": "default",
         "messages": [["role": "user", "content": [
            ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": jpeg.base64EncodedString()]],
            ["type": "text", "text": prompt],
         ] as [[String: Any]]] as [String: Any]]]
    }

    public func look(at jpeg: Data, prompt: String) async throws -> String {
        try await send(Self.imageBody(model: model, prompt: prompt, jpeg: jpeg))
    }

    private func send(_ body: [String: Any]) async throws -> String {
        var request = URLRequest(url: Self.endpoint, timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        request.setValue(Self.fallbackBeta, forHTTPHeaderField: "anthropic-beta")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard (200..<300).contains(status) else {
            let message = ((json["error"] as? [String: Any])?["message"] as? String)
                ?? String(data: data.prefix(200), encoding: .utf8) ?? "unbekannter Fehler"
            throw CoachError.http(status, message)
        }
        return try Self.text(from: json)
    }

    /// Liest den Antworttext; prüft vorher auf Ablehnung.
    public static func text(from json: [String: Any]) throws -> String {
        if (json["stop_reason"] as? String) == "refusal" { throw CoachError.refused }
        let blocks = json["content"] as? [[String: Any]] ?? []
        let text = blocks
            .filter { ($0["type"] as? String) == "text" }
            .compactMap { $0["text"] as? String }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw CoachError.emptyResponse }
        return text
    }
}
