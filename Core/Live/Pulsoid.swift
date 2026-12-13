import Foundation

/// Pulsoid als Brücke für die Apple Watch (und andere Uhren ohne
/// Bluetooth-Pulsfreigabe): Die kostenlose Pulsoid-App auf der Uhr schickt
/// den Puls an Pulsoids Server, Henda liest ihn dort per WebSocket.
///
/// Anmeldung per OAuth „Implicit Grant“ mit Hendas öffentlicher Client-ID.
/// Ein Client-Secret wird nicht gebraucht und steht nirgends im Code.
/// Weiterleitung: Pulsoid kennt nur die Adresse der Henda-Web-App. Beginnt
/// `state` mit `app.`, reicht die Web-App die Antwort sofort an
/// `henda://pulsoid` weiter – so braucht die iPhone-App keine eigene
/// Weiterleitungsadresse bei Pulsoid.
///
/// Ehrlich: Der Puls läuft über Pulsoids Server, braucht Internet auf Uhr
/// und iPhone und enthält keine RR-Abstände (also keine Live-HRV).
public enum Pulsoid {
    public static let clientID = "4bf9ae53-4fc5-411e-97a9-9fafc4c4e5bc"
    public static let authorizeEndpoint = "https://pulsoid.net/oauth2/authorize"
    public static let scope = "data:heart_rate:read"
    public static let webRedirectURI = "https://mxxcxl.github.io/henda/"
    public static let callbackScheme = "henda"
    public static let realtimeEndpoint = "wss://dev.pulsoid.net/api/v1/data/real_time"
    /// Präfix für `state`, an dem die Web-App erkennt, dass die iPhone-App fragt.
    public static let appStatePrefix = "app."

    /// Neuer Prüfwert gegen untergeschobene Antworten (mit App-Präfix).
    public static func newState() -> String {
        appStatePrefix + UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    }

    /// Adresse der Pulsoid-Anmeldung.
    /// `showToken`: Pulsoid zeigt den Token zum Kopieren an, statt zurückzuspringen
    /// (kostenloser Ausweg; Tokens von pulsoid.net/ui/keys gibt es nur mit BRO-Abo).
    public static func authorizeURL(state: String, redirectURI: String = webRedirectURI, clientID: String = clientID, showToken: Bool = false) -> URL? {
        guard var c = URLComponents(string: authorizeEndpoint) else { return nil }
        var items = [
            URLQueryItem(name: "response_type", value: "token"),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "scope", value: scope),
            URLQueryItem(name: "state", value: state),
        ]
        if showToken { items.append(URLQueryItem(name: "response_mode", value: "web_page")) }
        c.queryItems = items
        // URLComponents lässt „:“ im Wert stehen; für eindeutige Parameter kodieren.
        let encoded = (c.percentEncodedQuery ?? "")
            .replacingOccurrences(of: ":", with: "%3A")
            .replacingOccurrences(of: "+", with: "%2B")
        c.percentEncodedQuery = encoded
        return c.url
    }

    /// WebSocket-Adresse für den Echtzeit-Puls.
    public static func realtimeURL(token: String) -> URL? {
        let clean = cleanToken(token)
        guard !clean.isEmpty else { return nil }
        var c = URLComponents(string: realtimeEndpoint)
        c?.queryItems = [URLQueryItem(name: "access_token", value: clean)]
        return c?.url
    }

    /// Antwort von Pulsoid.
    public enum RedirectResult: Equatable, Sendable {
        case token(String, state: String, expiresIn: TimeInterval?)
        case failure(String, state: String)

        public var state: String {
            switch self {
            case .token(_, let s, _), .failure(_, let s): return s
            }
        }
    }

    /// Antwort aus Fragment oder Abfrage einer Rückleitungs-URL lesen.
    /// nil = keine Pulsoid-Antwort.
    public static func parseRedirect(_ url: URL) -> RedirectResult? {
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        for raw in [comps?.percentEncodedFragment, comps?.percentEncodedQuery] {
            guard let raw, !raw.isEmpty else { continue }
            let items = parseForm(raw)
            let state = items["state"] ?? ""
            if let err = items["error"], !err.isEmpty {
                return .failure(items["error_description"].flatMap { $0.isEmpty ? nil : $0 } ?? err, state: state)
            }
            guard let tok = items["access_token"] else { continue }
            let token = cleanToken(tok)
            guard !token.isEmpty else { continue }
            let exp = items["expires_in"].flatMap(Double.init).flatMap { $0 > 0 && $0.isFinite ? $0 : nil }
            return .token(token, state: state, expiresIn: exp)
        }
        return nil
    }

    /// Prüft die Antwort gegen den erwarteten Prüfwert.
    /// → Token und Ablauf in Sekunden, sonst ein Fehlertext.
    public static func accept(_ url: URL, expectedState: String) -> Result<(token: String, expiresIn: TimeInterval?), PulsoidError> {
        guard let result = parseRedirect(url) else { return .failure(.noAnswer) }
        guard !expectedState.isEmpty, result.state == expectedState else { return .failure(.stateMismatch) }
        switch result {
        case .token(let token, _, let expiresIn): return .success((token, expiresIn))
        case .failure(let message, _): return .failure(.denied(message))
        }
    }

    /// Ein Messwert aus dem Echtzeit-Strom.
    public struct Reading: Equatable, Sendable {
        public var bpm: Int
        public var measuredAt: Date?

        public init(bpm: Int, measuredAt: Date? = nil) {
            self.bpm = bpm
            self.measuredAt = measuredAt
        }
    }

    /// Nachricht `{"measured_at": 1625310655000, "data": {"heart_rate": 72}}` lesen.
    public static func parseMessage(_ data: Data) -> Reading? {
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any],
              let payload = dict["data"] as? [String: Any],
              let hr = payload["heart_rate"] as? NSNumber else { return nil }
        let value = hr.doubleValue
        guard value.isFinite, value >= 25, value <= 250 else { return nil }
        var measured: Date?
        if let ms = dict["measured_at"] as? NSNumber, ms.doubleValue.isFinite, ms.doubleValue > 0 {
            measured = Date(timeIntervalSince1970: ms.doubleValue / 1000)
        }
        return Reading(bpm: Int(value.rounded()), measuredAt: measured)
    }

    public static func parseMessage(_ text: String) -> Reading? {
        parseMessage(Data(text.utf8))
    }

    /// Token aus eingefügtem Text (auch aus einer kopierten URL mit access_token=…).
    public static func cleanToken(_ input: String) -> String {
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = s.range(of: #"access_token=([A-Za-z0-9._-]+)"#, options: .regularExpression) {
            return String(s[range].dropFirst("access_token=".count))
        }
        var out = s
        if out.lowercased().hasPrefix("bearer ") { out = String(out.dropFirst(7)) }
        return out.components(separatedBy: .whitespacesAndNewlines).joined()
    }

    private static func parseForm(_ raw: String) -> [String: String] {
        var out: [String: String] = [:]
        for pair in raw.split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard let key = parts.first else { continue }
            let value = parts.count > 1 ? String(parts[1]) : ""
            let decoded = value.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? value
            out[String(key).removingPercentEncoding ?? String(key)] = decoded
        }
        return out
    }
}

public enum PulsoidError: Error, Equatable, Sendable {
    case noAnswer
    case stateMismatch
    case denied(String)

    public var message: String {
        switch self {
        case .noAnswer: return "Pulsoid hat keinen Zugang zurückgegeben."
        case .stateMismatch: return "Antwort passte nicht zur Anfrage – aus Sicherheitsgründen nicht übernommen."
        case .denied(let m): return "Pulsoid hat abgelehnt: \(m)"
        }
    }
}
