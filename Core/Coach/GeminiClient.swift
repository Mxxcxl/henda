import Foundation

// MARK: - Zugangsdaten

/// Dein eigener Google-AI-Studio-Schlüssel (Gemini API) – nur im
/// Schlüsselbund (Keychain), nie in UserDefaults, Logs, Backups oder im Code.
public enum GeminiCredentials {
    static let service = "de.vitalcockpit.app.gemini"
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

// MARK: - Gemini (Google Generative Language API)

/// Minimaler Client für `models/{model}:generateContent` über rohes HTTP.
///
/// - Standardmodell `gemini-3.8-flash`: laut Googles Preisliste (Stand
///   13.12.2026) in der kostenlosen Stufe. Google benennt Modelle oft um oder
///   schaltet sie ab, deshalb ist das Modell in den Einstellungen änderbar.
/// - Der Schlüssel geht im Header `x-goog-api-key`, nicht in der URL – so
///   landet er nicht in URL-Logs.
/// - Kein `thinkingConfig`: Das Modell entscheidet selbst; Denk-Teile
///   (`thought: true`) werden verworfen.
public final class GeminiClient: Sendable {
    public static let defaultModel = "gemini-3.8-flash"
    static let base = "https://generativelanguage.googleapis.com/v1beta/models/"

    private let apiKey: String
    public let model: String

    public init(apiKey: String, model: String = GeminiClient.defaultModel) {
        self.apiKey = apiKey
        let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
        self.model = trimmed.isEmpty ? Self.defaultModel : trimmed
    }

    /// Endpunkt für ein Modell; nur erlaubte Zeichen, damit niemand über das
    /// Modellfeld eine andere URL baut.
    public static func endpoint(model: String) -> URL? {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789.-_")
        guard !model.isEmpty, model.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        return URL(string: base + model + ":generateContent")
    }

    /// Baut den Request-Body (öffentlich für den Self-Test).
    public static func requestBody(system: String, messages: [CoachMessage]) -> [String: Any] {
        [
            "systemInstruction": ["parts": [["text": system]]],
            "contents": messages.map { message in
                [
                    "role": message.role == .user ? "user" : "model",
                    "parts": [["text": message.text]],
                ] as [String: Any]
            },
            "generationConfig": ["maxOutputTokens": 8192],
        ]
    }

    public func chat(system: String, messages: [CoachMessage]) async throws -> String {
        guard let url = Self.endpoint(model: model) else {
            throw CoachError.unavailable("Ungültiger Gemini-Modellname „\(model)“. Erlaubt sind Kleinbuchstaben, Ziffern, Punkt, Binde- und Unterstrich.")
        }
        var request = URLRequest(url: url, timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try JSONSerialization.data(withJSONObject: Self.requestBody(system: system, messages: messages))

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard (200..<300).contains(status) else {
            let error = json["error"] as? [String: Any]
            let message = (error?["message"] as? String)
                ?? String(data: data.prefix(200), encoding: .utf8) ?? "unbekannter Fehler"
            throw Self.httpError(status: status, apiStatus: error?["status"] as? String, message: message, model: model)
        }
        return try Self.text(from: json)
    }

    /// Übersetzt Fehler in ehrliche, verständliche Hinweise.
    public static func httpError(status: Int, apiStatus: String?, message: String, model: String) -> CoachError {
        let lower = message.lowercased()
        if status == 429 || apiStatus == "RESOURCE_EXHAUSTED" {
            if lower.contains("limit: 0") {
                return .unavailable("Gemini (429): Für „\(model)“ gibt es mit deinem Schlüssel keine Gratis-Kontingente (Limit 0). Versuch ein anderes Modell unter Mehr → Coach oder prüfe aistudio.google.com/rate-limit.")
            }
            return .unavailable("Gemini (429): Gratis-Limit erreicht. Pro Minute nochmal in einer Minute versuchen; das Tageslimit setzt sich um Mitternacht US-Westküstenzeit zurück (meist 9 Uhr deutscher Zeit).")
        }
        if lower.contains("api key not valid") || lower.contains("api_key_invalid") || status == 401 {
            return .unavailable("Gemini: Der Schlüssel wurde abgelehnt. Prüfe ihn unter Mehr → Coach.")
        }
        if lower.contains("location is not supported") {
            return .unavailable("Gemini ist laut Google in deinem Land nicht verfügbar.")
        }
        if status == 404 {
            return .unavailable("Gemini: Das Modell „\(model)“ gibt es nicht (mehr). Trag unter Mehr → Coach ein aktuelles Modell ein.")
        }
        if status == 403 {
            return .unavailable("Gemini (403): Zugriff verweigert. Ist die Gemini API für das Projekt deines Schlüssels aktiviert? \(message)")
        }
        if status == 503 || status == 500 {
            return .unavailable("Gemini ist gerade überlastet (\(status)). Bitte später nochmal versuchen.")
        }
        return .http(status, message)
    }

    /// Liest den Antworttext; prüft vorher auf Blockierung.
    public static func text(from json: [String: Any]) throws -> String {
        if let feedback = json["promptFeedback"] as? [String: Any], feedback["blockReason"] != nil {
            throw CoachError.refused
        }
        guard let candidate = (json["candidates"] as? [[String: Any]])?.first else {
            throw CoachError.emptyResponse
        }
        let blocked: Set<String> = ["SAFETY", "PROHIBITED_CONTENT", "BLOCKLIST", "SPII", "RECITATION"]
        let finish = candidate["finishReason"] as? String
        let parts = ((candidate["content"] as? [String: Any])?["parts"] as? [[String: Any]]) ?? []
        let text = parts
            .filter { ($0["thought"] as? Bool) != true }
            .compactMap { $0["text"] as? String }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            if let finish, blocked.contains(finish) { throw CoachError.refused }
            throw CoachError.emptyResponse
        }
        if let finish, blocked.contains(finish) { throw CoachError.refused }
        return text
    }
}
