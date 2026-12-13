import Foundation
import Observation
import AuthenticationServices

/// Live-Puls über Pulsoid (z. B. von der Apple Watch): Anmeldung per
/// ASWebAuthenticationSession, Token im Schlüsselbund, Empfang per WebSocket.
///
/// Ehrlich: Funktioniert nur mit Internet und solange Henda im Vordergrund
/// ist (iOS hält WebSockets im Hintergrund nicht offen). Kommt die App
/// zurück, verbindet sie sich neu. Keine RR-Abstände, also keine Live-HRV.
@MainActor
@Observable
final class PulsoidLink {
    enum State: Equatable {
        case off
        case connecting
        /// Verbunden, wartet auf den ersten Puls.
        case waiting
        case receiving
        case reconnecting(Int)
        case failed(String)
    }

    private static let keychainService = "de.vitalcockpit.pulsoid"
    private static let keychainAccount = "access_token"
    private static let expiresKey = "pulsoid.expiresAt"
    private static let autoKey = "pulsoid.autoConnect"

    private(set) var state: State = .off
    private(set) var hasToken = false
    private(set) var expiresAt: Date?
    private(set) var lastReadingAt: Date?
    private(set) var signingIn = false
    var lastError: String?
    var autoConnect: Bool {
        didSet { UserDefaults.standard.set(autoConnect, forKey: Self.autoKey) }
    }

    /// Wird bei jedem gültigen Messwert aufgerufen (Hauptthread).
    @ObservationIgnored var onMeasurement: (@MainActor (HeartRateMeasurement, Date) -> Void)?

    @ObservationIgnored private var task: URLSessionWebSocketTask?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var wanted = false
    @ObservationIgnored private var attempt = 0
    @ObservationIgnored private var retryTask: Task<Void, Never>?
    @ObservationIgnored private let session = URLSession(configuration: .default)

    init() {
        autoConnect = (UserDefaults.standard.object(forKey: Self.autoKey) as? Bool) ?? true
        hasToken = token != nil
        let exp = UserDefaults.standard.double(forKey: Self.expiresKey)
        expiresAt = exp > 0 ? Date(timeIntervalSince1970: exp) : nil
    }

    var isActive: Bool {
        switch state {
        case .waiting, .receiving: return true
        default: return false
        }
    }

    var isExpired: Bool {
        guard let expiresAt else { return false }
        return expiresAt < Date()
    }

    private var token: String? {
        guard let data = Keychain.load(service: Self.keychainService, account: Self.keychainAccount),
              let s = String(data: data, encoding: .utf8), !s.isEmpty else { return nil }
        return s
    }

    // MARK: - Anmeldung

    /// Öffnet die Pulsoid-Anmeldung und verbindet danach direkt.
    func signIn() async {
        guard !signingIn else { return }
        let state = Pulsoid.newState()
        guard let url = Pulsoid.authorizeURL(state: state) else {
            lastError = "Anmelde-Adresse konnte nicht erstellt werden."
            return
        }
        signingIn = true
        defer { signingIn = false }
        do {
            let callback = try await WebAuthenticator.shared.authenticate(url: url, callbackScheme: Pulsoid.callbackScheme)
            switch Pulsoid.accept(callback, expectedState: state) {
            case .success(let answer):
                store(token: answer.token, expiresIn: answer.expiresIn)
                lastError = nil
                connect()
            case .failure(let error):
                lastError = error.message
            }
        } catch {
            let ns = error as NSError
            let cancelled = ns.domain == ASWebAuthenticationSessionError.errorDomain
                && ns.code == ASWebAuthenticationSessionError.canceledLogin.rawValue
            if !cancelled { lastError = error.localizedDescription }
        }
    }

    /// Token selbst einfügen (Ausweg, falls die Anmeldung nicht klappt).
    @discardableResult
    func useManualToken(_ raw: String) -> Bool {
        let clean = Pulsoid.cleanToken(raw)
        guard clean.count >= 8 else {
            lastError = "Das sieht nicht nach einem Pulsoid-Token aus."
            return false
        }
        store(token: clean, expiresIn: nil)
        lastError = nil
        connect()
        return true
    }

    private func store(token: String, expiresIn: TimeInterval?) {
        Keychain.save(Data(token.utf8), service: Self.keychainService, account: Self.keychainAccount)
        hasToken = true
        if let expiresIn {
            let date = Date().addingTimeInterval(expiresIn)
            expiresAt = date
            UserDefaults.standard.set(date.timeIntervalSince1970, forKey: Self.expiresKey)
        } else {
            expiresAt = nil
            UserDefaults.standard.removeObject(forKey: Self.expiresKey)
        }
    }

    /// Trennen und Token löschen.
    func signOut() {
        disconnect()
        Keychain.delete(service: Self.keychainService, account: Self.keychainAccount)
        UserDefaults.standard.removeObject(forKey: Self.expiresKey)
        hasToken = false
        expiresAt = nil
        lastError = nil
    }

    // MARK: - Verbindung

    /// Beim App-Start / Zurückkehren: verbinden, falls angemeldet und gewünscht.
    func resumeIfWanted() {
        guard hasToken, autoConnect || wanted, !isExpired else { return }
        switch state {
        case .connecting, .waiting:
            return
        case .receiving:
            // Nach dem Hintergrund kann die Verbindung tot sein, ohne Fehler zu melden.
            if let last = lastReadingAt, Date().timeIntervalSince(last) < 15 { return }
            connect()
        default:
            connect()
        }
    }

    func connect() {
        guard let token, let url = Pulsoid.realtimeURL(token: token) else {
            state = .failed("Nicht bei Pulsoid angemeldet.")
            return
        }
        if isExpired {
            state = .failed("Pulsoid-Zugang abgelaufen – bitte neu anmelden.")
            return
        }
        wanted = true
        retryTask?.cancel()
        retryTask = nil
        task?.cancel(with: .goingAway, reason: nil)
        generation += 1
        let gen = generation
        state = attempt > 0 ? .reconnecting(attempt) : .connecting
        let ws = session.webSocketTask(with: url)
        task = ws
        ws.resume()
        ws.sendPing { [weak self] error in
            Task { @MainActor in
                guard let self, self.generation == gen, error == nil else { return }
                if self.state != .receiving { self.state = .waiting }
                self.attempt = 0
            }
        }
        listen(ws, generation: gen)
    }

    func disconnect() {
        wanted = false
        retryTask?.cancel()
        retryTask = nil
        generation += 1
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        attempt = 0
        state = .off
    }

    private func listen(_ ws: URLSessionWebSocketTask, generation gen: Int) {
        Task { [weak self] in
            while true {
                do {
                    let message = try await ws.receive()
                    guard let self, self.generation == gen else { return }
                    let reading: Pulsoid.Reading?
                    switch message {
                    case .string(let text): reading = Pulsoid.parseMessage(text)
                    case .data(let data): reading = Pulsoid.parseMessage(data)
                    @unknown default: reading = nil
                    }
                    guard let reading else { continue }
                    let now = Date()
                    self.attempt = 0
                    self.state = .receiving
                    self.lastReadingAt = now
                    // Ankunftszeit statt Uhrzeit des Telefons: hält Takt und
                    // Signal-Prüfung gleich, auch bei abweichenden Uhren.
                    self.onMeasurement?(HeartRateMeasurement(bpm: reading.bpm), now)
                } catch {
                    guard let self, self.generation == gen else { return }
                    self.handleFailure(ws)
                    return
                }
            }
        }
    }

    private func handleFailure(_ ws: URLSessionWebSocketTask) {
        let status = (ws.response as? HTTPURLResponse)?.statusCode
        task = nil
        if status == 401 || status == 403 {
            wanted = false
            state = .failed("Pulsoid hat den Zugang abgelehnt – bitte neu anmelden.")
            return
        }
        guard wanted else {
            state = .off
            return
        }
        attempt += 1
        state = .reconnecting(attempt)
        let delay = min(30.0, pow(2.0, Double(min(attempt, 5))))
        retryTask?.cancel()
        retryTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled, let self, self.wanted else { return }
            self.connect()
        }
    }

    func statusText(_ lang: PulseLanguage) -> String {
        let de = lang == .de
        switch state {
        case .off:
            if !hasToken { return de ? "Nicht angemeldet" : "Not signed in" }
            if isExpired { return de ? "Zugang abgelaufen" : "Access expired" }
            return de ? "Getrennt" : "Disconnected"
        case .connecting: return de ? "Verbinde mit Pulsoid…" : "Connecting to Pulsoid…"
        case .waiting: return de ? "Verbunden – warte auf Puls von der Uhr" : "Connected – waiting for heart rate"
        case .receiving: return de ? "Empfange Puls über Pulsoid" : "Receiving heart rate via Pulsoid"
        case .reconnecting(let n): return de ? "Neuer Versuch (\(n))…" : "Retrying (\(n))…"
        case .failed(let m): return m
        }
    }
}
