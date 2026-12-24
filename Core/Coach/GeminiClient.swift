import Foundation

/// Dein eigener Google-AI-Studio-Schlüssel (Gemini API) – nur im Schlüsselbund.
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

/// Minimaler Client für die Gemini API (`models/{model}:generateContent`) über
/// rohes HTTP. Schlüssel im Header `x-goog-api-key`, nie in der URL oder in Logs.
public final class GeminiClient: Sendable {
    public static let defaultModel = "gemini-3.8-flash"
    static let base = "https://generativelanguage.googleapis.com/v1beta"

    /// Ausweichmodelle, wenn das gewählte gerade überlastet ist (Fehler 503). Jedes Modell hat bei Google eigene Kapazität.
    static let fallbacks = ["gemini-3.6-flash", "gemini-3.5-flash-lite", "gemini-3.1-flash-lite"]

    /// Anfrage → Antwort und Statuscode; für Tests austauschbar.
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, Int)

    private let apiKey: String
    public let model: String
    private let transport: Transport
    /// Wartezeiten in Sekunden vor dem 2. Versuch und vor der letzten Runde.
    private let pauses: [Double]

    public init(apiKey: String, model: String = GeminiClient.defaultModel, pauses: [Double] = [1.2, 3], transport: Transport? = nil) {
        self.apiKey = apiKey
        self.model = model.isEmpty ? Self.defaultModel : model.replacingOccurrences(of: "models/", with: "")
        self.pauses = pauses
        self.transport = transport ?? { request in
            let (data, response) = try await URLSession.shared.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        }
    }

    /// Reihenfolge der Versuche: gewähltes Modell, kurz warten, nochmal, dann die Ausweichmodelle, zuletzt noch einmal das gewählte.
    static func attempts(for model: String, pauses: [Double]) -> [(model: String, wait: Double)] {
        var out: [(model: String, wait: Double)] = [(model: model, wait: 0), (model: model, wait: pauses.first ?? 0)]
        for other in fallbacks where other != model { out.append((model: other, wait: 0)) }
        out.append((model: model, wait: pauses.last ?? 0))
        return out
    }

    /// Fehler auf Googles Seite, bei denen ein neuer Versuch hilft.
    static func isBusy(_ status: Int) -> Bool { [500, 502, 503, 504].contains(status) }

    /// Request-Body (öffentlich für den Self-Test). Rollen: user / model.
    public static func requestBody(system: String, messages: [CoachMessage]) -> [String: Any] {
        [
            "systemInstruction": ["parts": [["text": system]]],
            "contents": messages.map { m in
                ["role": m.role == .user ? "user" : "model", "parts": [["text": m.text]]] as [String: Any]
            },
            "generationConfig": ["temperature": 0.6, "maxOutputTokens": 2048],
        ]
    }

    public func chat(system: String, messages: [CoachMessage]) async throws -> String {
        try await send(Self.requestBody(system: system, messages: messages))
    }

    /// Frage zu einem Foto (JPEG), Antwort als JSON.
    public static func imageBody(prompt: String, jpeg: Data) -> [String: Any] {
        ["contents": [["role": "user", "parts": [
            ["inline_data": ["mime_type": "image/jpeg", "data": jpeg.base64EncodedString()]],
            ["text": prompt],
         ] as [[String: Any]]] as [String: Any]],
         "generationConfig": ["temperature": 0.2, "maxOutputTokens": 4096, "responseMimeType": "application/json"]]
    }

    public func look(at jpeg: Data, prompt: String) async throws -> String {
        try await send(Self.imageBody(prompt: prompt, jpeg: jpeg))
    }

    private func send(_ body: [String: Any]) async throws -> String {
        let payload = try JSONSerialization.data(withJSONObject: body)
        var firstError: Error?
        var gone: Set<String> = []
        for step in Self.attempts(for: model, pauses: pauses) where !gone.contains(step.model) {
            if step.wait > 0 { try await Task.sleep(nanoseconds: UInt64(step.wait * 1_000_000_000)) }
            do {
                return try await once(payload, model: step.model)
            } catch CoachError.http(let status, let message) where Self.isBusy(status) || status == 429 || status == 404 {
                // 429 = Kontingent dieses Modells leer, 404 = Modell gibt es nicht mehr: dieses Modell nicht noch einmal fragen.
                if !Self.isBusy(status) { gone.insert(step.model) }
                if firstError == nil { firstError = CoachError.http(status, message) }
            }
        }
        if case CoachError.http(let status, _)? = firstError {
            if Self.isBusy(status) {
                throw CoachError.unavailable("Google ist gerade überlastet (Fehler \(status)). Es liegt nicht an dir oder deinem Schlüssel. Henda hat es mehrmals und mit anderen Gemini-Modellen versucht. Bitte in ein paar Minuten nochmal.")
            }
            if status == 404 { throw CoachError.unavailable("Das Gemini-Modell „\(model)“ gibt es nicht mehr. Wähle unter Mehr → KI-Coach ein anderes.") }
            throw CoachError.unavailable("Gemini: kostenloses Kontingent gerade erschöpft (429). Später nochmal oder anderes Modell wählen.")
        }
        throw firstError ?? CoachError.emptyResponse
    }

    private func once(_ payload: Data, model: String) async throws -> String {
        guard let url = URL(string: "\(Self.base)/models/\(model):generateContent") else { throw CoachError.unavailable("Ungültiger Modellname.") }
        var request = URLRequest(url: url, timeoutInterval: 90)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = payload
        let (data, status) = try await transport(request)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard (200..<300).contains(status) else {
            let message = ((json["error"] as? [String: Any])?["message"] as? String) ?? "unbekannter Fehler"
            if status == 400 || status == 403, message.lowercased().contains("api key") {
                throw CoachError.unavailable("Gemini hat den Schlüssel abgelehnt. Prüfe ihn unter Mehr → KI-Coach.")
            }
            throw CoachError.http(status, message)
        }
        return try Self.text(from: json)
    }

    public static func text(from json: [String: Any]) throws -> String {
        if let feedback = json["promptFeedback"] as? [String: Any], feedback["blockReason"] != nil { throw CoachError.refused }
        let candidates = json["candidates"] as? [[String: Any]] ?? []
        guard let first = candidates.first else { throw CoachError.emptyResponse }
        if (first["finishReason"] as? String) == "SAFETY" { throw CoachError.refused }
        let parts = ((first["content"] as? [String: Any])?["parts"] as? [[String: Any]]) ?? []
        let text = parts.filter { ($0["thought"] as? Bool) != true }
            .compactMap { $0["text"] as? String }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw CoachError.emptyResponse }
        return text
    }

    /// Verfügbare Modelle, die Text erzeugen können (für die Auswahl).
    public func listModels() async throws -> [String] {
        guard let url = URL(string: "\(Self.base)/models?pageSize=100") else { return [] }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw CoachError.http(status, "Modelle konnten nicht geladen werden") }
        return Self.models(from: data)
    }

    public static func models(from data: Data) -> [String] {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let models = json["models"] as? [[String: Any]] else { return [] }
        return models.compactMap { m -> String? in
            guard let name = m["name"] as? String,
                  let methods = m["supportedGenerationMethods"] as? [String], methods.contains("generateContent"),
                  name.contains("gemini") else { return nil }
            return name.replacingOccurrences(of: "models/", with: "")
        }.sorted()
    }
}
