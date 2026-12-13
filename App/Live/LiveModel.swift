import Foundation
import Observation
import ActivityKit
import UIKit
import UserNotifications

/// Live-Zentrale: nimmt jede Pulsmessung vom Sensor (oder vom Simulator) an,
/// berechnet Zone, Live-Stress, HRV (nur mit RR-Intervallen), zeichnet
/// Sitzungen auf, steuert die Live-Aktivität und die Live-Hinweise.
@MainActor
@Observable
final class LiveModel {
    // MARK: Abhängigkeiten (vom AppModel gesetzt)

    @ObservationIgnored var profileProvider: @MainActor () -> BodyProfile = {
        BodyProfile(age: 30, sex: .unspecified, weightKg: 75, heightCm: 175, restingHR: 60, maxHR: 187)
    }
    @ObservationIgnored var referenceProvider: @MainActor () -> StressReference = { .population }
    @ObservationIgnored var languageProvider: @MainActor () -> PulseLanguage = { .de }
    /// Minutenmittel des Live-Pulses (für Stress-Monitor/Speicher).
    @ObservationIgnored var onMinuteSamples: @MainActor ([HRSample]) -> Void = { _ in }
    @ObservationIgnored var onSessionFinished: @MainActor (LiveSession) -> Void = { _ in }
    /// Gespeicherte Sitzungen (für den Form-Check gegen frühere Läufe).
    @ObservationIgnored var historyProvider: @MainActor () -> [LiveSession] = { [] }

    let monitor = HeartRateMonitor()
    /// Zweiter Weg: Puls über Pulsoid (Apple Watch u. a.), per WebSocket.
    let pulsoid = PulsoidLink()
    let motion = MotionContext()

    // MARK: Einstellungen

    private enum Keys {
        static let autoConnect = "live.autoConnect"
        static let liveActivity = "live.liveActivity"
        static let highHRAlert = "live.highHRAlert"
        static let highHRThreshold = "live.highHRThreshold"
        static let stressAlert = "live.stressAlert"
        static let useMotion = "live.useMotion"
        static let treadmillSpeed = "live.treadmillSpeed"
        static let treadmillIncline = "live.treadmillIncline"
    }

    var autoConnect: Bool { didSet { defaults.set(autoConnect, forKey: Keys.autoConnect) } }
    /// Puls auf dem Sperrbildschirm / in der Dynamic Island, solange verbunden.
    var liveActivityEnabled: Bool {
        didSet {
            defaults.set(liveActivityEnabled, forKey: Keys.liveActivity)
            if !liveActivityEnabled && activeKind == nil { endLiveActivity() }
        }
    }
    var highHRAlertEnabled: Bool { didSet { defaults.set(highHRAlertEnabled, forKey: Keys.highHRAlert) } }
    var highHRThreshold: Int { didSet { defaults.set(highHRThreshold, forKey: Keys.highHRThreshold) } }
    var stressAlertEnabled: Bool { didSet { defaults.set(stressAlertEnabled, forKey: Keys.stressAlert) } }
    var useMotion: Bool {
        didSet {
            defaults.set(useMotion, forKey: Keys.useMotion)
            if useMotion { motion.start() } else { motion.stop() }
        }
    }

    // MARK: Laufzeit

    private(set) var bpm: Int?
    private(set) var lastSampleAt: Date?
    /// Letzte 60 Minuten (1 Hz).
    private(set) var recent: [TimedBPM] = []
    /// RMSSD über die letzten 60 s (nur mit RR-Intervallen).
    private(set) var liveRMSSD: Double?
    private(set) var stressReading: LiveStressEstimator.Reading = .measuring(secondsLeft: 60)
    private(set) var simulating = false
    /// Tickt jede Sekunde (für „vor X s“ und Timer in der Oberfläche).
    private(set) var now = Date()

    // Sitzung
    private(set) var activeKind: LiveSessionKind?
    private(set) var activeTitle = ""
    private(set) var sessionStart: Date?
    private(set) var accumulator = LiveAccumulator()
    private(set) var rmssdAtStart: Double?
    private(set) var breathingPattern: BreathingPattern = .resonance
    /// Zuletzt beendete Sitzung (für die Zusammenfassung).
    private(set) var lastFinished: LiveSession?
    /// Live-Ticker, neueste zuerst (höchstens 60 Einträge, nur im Speicher).
    private(set) var events: [LiveEvent] = []

    // Laufband und Erholungsmessung
    /// true, wenn das laufende Workout ein Laufband-Lauf ist.
    private(set) var treadmill = false
    /// Aktuelles bzw. zuletzt gewähltes Laufband-Tempo (km/h) und Steigung (%).
    private(set) var speedKmh: Double
    private(set) var incline: Double
    private(set) var speedSegments: [SpeedSegment] = []
    /// Ende der Belastung; danach misst die App den Erholungspuls.
    private(set) var workEnd: Date?
    private(set) var recoveryUntil: Date?
    /// Puls am Belastungsende (Mittel der letzten 15 s).
    private(set) var peakAtWorkEnd: Double?
    /// Live-Auswertung des laufenden Workouts (alle 5 s neu).
    private(set) var liveReport: TrainingAnalytics.Report?

    private let defaults = UserDefaults.standard
    @ObservationIgnored private var estimator = LiveStressEstimator()
    @ObservationIgnored private var rrBuffer: [TimedRR] = []
    @ObservationIgnored private var lastRR: Double?
    @ObservationIgnored private var sessionSamples: [TimedBPM] = []
    @ObservationIgnored private var minuteBuffer: [Double] = []
    @ObservationIgnored private var currentMinute: Int?
    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored private var simTimer: Timer?
    @ObservationIgnored private var simBPM = 66.0
    @ObservationIgnored private var activity: Activity<LiveHeartAttributes>?
    @ObservationIgnored private var lastActivityUpdate = Date.distantPast
    @ObservationIgnored private var lastActivityBPM = 0
    @ObservationIgnored private var highHRSince: Date?
    @ObservationIgnored private var highStressSince: Date?
    @ObservationIgnored private var lastAlertAt: [String: Date] = [:]
    @ObservationIgnored private var activated = false
    @ObservationIgnored private var signalLost = true
    /// Letzter Bluetooth-Wert: solange der kommt, wird Pulsoid nicht doppelt gezählt.
    @ObservationIgnored private var lastBluetoothAt = Date.distantPast
    @ObservationIgnored private var pulsoidWired = false
    @ObservationIgnored private var loggedZone = -2
    @ObservationIgnored private var pendingZone: (zone: Int, since: Date)?
    @ObservationIgnored private var loggedBand: StressBand?
    @ObservationIgnored private var pendingBand: (band: StressBand, since: Date)?
    @ObservationIgnored private var loggedMotion: MotionContext.Activity = .unknown
    @ObservationIgnored private var lastReportAt = Date.distantPast

    struct TimedRR {
        let t: Date
        let rr: Double
    }

    /// Eintrag im Live-Ticker („Was gerade passiert“).
    struct LiveEvent: Identifiable, Equatable {
        enum Kind { case connection, zone, stress, motion, session, alert }
        let id = UUID()
        let t: Date
        let kind: Kind
        let text: String

        var symbol: String {
            switch kind {
            case .connection: return "dot.radiowaves.left.and.right"
            case .zone: return "heart.fill"
            case .stress: return "waveform.path.ecg"
            case .motion: return "figure.walk"
            case .session: return "stopwatch"
            case .alert: return "exclamationmark.triangle.fill"
            }
        }
    }

    init() {
        let d = UserDefaults.standard
        autoConnect = (d.object(forKey: Keys.autoConnect) as? Bool) ?? true
        liveActivityEnabled = (d.object(forKey: Keys.liveActivity) as? Bool) ?? true
        highHRAlertEnabled = (d.object(forKey: Keys.highHRAlert) as? Bool) ?? false
        highHRThreshold = (d.object(forKey: Keys.highHRThreshold) as? Int) ?? 120
        stressAlertEnabled = (d.object(forKey: Keys.stressAlert) as? Bool) ?? false
        useMotion = (d.object(forKey: Keys.useMotion) as? Bool) ?? true
        speedKmh = (d.object(forKey: Keys.treadmillSpeed) as? Double) ?? 8
        incline = (d.object(forKey: Keys.treadmillIncline) as? Double) ?? 1
    }

    // MARK: - Start

    /// Startet Bluetooth (verbindet das gespeicherte Gerät) und den Sekundentakt.
    func activate() {
        if !activated {
            activated = true
            monitor.onMeasurement = { [weak self] measurement, time in
                self?.lastBluetoothAt = time
                self?.ingest(measurement, at: time, simulated: false, source: nil)
            }
        }
        wirePulsoid()
        ensureTicker()
        monitor.activate(autoConnect: autoConnect)
        if useMotion { motion.start() }
    }

    /// Pulsoid-Werte in denselben Weg wie Bluetooth leiten (ohne Bluetooth zu starten).
    private func wirePulsoid() {
        guard !pulsoidWired else { return }
        pulsoidWired = true
        pulsoid.onMeasurement = { [weak self] measurement, time in
            guard let self else { return }
            // Liefert gerade ein Bluetooth-Sensor, hat der Vorrang (mit RR).
            if time.timeIntervalSince(self.lastBluetoothAt) < 5 { return }
            self.ingest(measurement, at: time, simulated: false, source: "Pulsoid")
        }
    }

    /// Pulsoid verbinden (nach Anmeldung oder auf Knopfdruck).
    func startPulsoid() {
        wirePulsoid()
        ensureTicker()
        if useMotion { motion.start() }
        pulsoid.connect()
    }

    func stopPulsoid() {
        pulsoid.disconnect()
    }

    /// Sekundentakt (auch während gescrollt wird: RunLoop-Modus .common).
    private func ensureTicker() {
        guard ticker == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    /// Nur Bluetooth wiederherstellen, wenn schon ein Gerät gespeichert ist
    /// (beim App-Start – fragt sonst nicht ungefragt nach Bluetooth).
    func activateIfDeviceSaved() {
        if monitor.hasSavedDevice && autoConnect { activate() }
        if pulsoid.hasToken {
            wirePulsoid()
            if pulsoid.autoConnect { ensureTicker() }
            pulsoid.resumeIfWanted()
        }
    }

    /// Irgendein Live-Weg verbunden (Bluetooth oder Pulsoid)?
    var anySourceConnected: Bool {
        monitor.isConnected || pulsoid.isActive
    }

    var language: PulseLanguage { languageProvider() }

    var profile: BodyProfile { profileProvider() }

    var hasSignal: Bool {
        guard let lastSampleAt else { return false }
        return now.timeIntervalSince(lastSampleAt) < 10
    }

    var secondsSinceLastSample: Int? {
        lastSampleAt.map { max(0, Int(now.timeIntervalSince($0))) }
    }

    var zone: Int? {
        guard let bpm else { return nil }
        return HeartZones.zone(bpm: Double(bpm), profile: profile)
    }

    var stressValue: Double? {
        if case .value(let v) = stressReading { return v }
        return nil
    }

    var sessionElapsed: TimeInterval {
        guard let sessionStart else { return 0 }
        return max(0, now.timeIntervalSince(sessionStart))
    }

    /// Ausschnitt der letzten `minutes` Minuten.
    func recentWindow(minutes: Double) -> [TimedBPM] {
        let cutoff = now.addingTimeInterval(-minutes * 60)
        return recent.filter { $0.t >= cutoff }
    }

    // MARK: - Messwerte

    private func ingest(_ m: HeartRateMeasurement, at t: Date, simulated: Bool, source: String? = nil) {
        // Echte Messung beendet die Simulation.
        if !simulated && simulating { stopSimulation() }
        if signalLost {
            signalLost = false
            let name = simulated ? "Simulation" : (source ?? monitor.connectedName ?? "Sensor")
            log(.connection, language == .de ? "Puls-Signal von \(name)" : "Heart-rate signal from \(name)")
        }
        let value = Double(m.bpm)
        bpm = m.bpm
        lastSampleAt = t
        now = t

        recent.append(TimedBPM(t: t, bpm: value))
        if let first = recent.first, t.timeIntervalSince(first.t) > 3600 {
            recent.removeAll { t.timeIntervalSince($0.t) > 3600 }
        }

        // RR → HRV (nur Geräte mit RR, z. B. Brustgurte)
        if !m.rrIntervalsMs.isEmpty {
            let cleaned = HRVMath.clean(m.rrIntervalsMs, previous: lastRR)
            if let last = cleaned.last { lastRR = last }
            rrBuffer.append(contentsOf: cleaned.map { TimedRR(t: t, rr: $0) })
            rrBuffer.removeAll { t.timeIntervalSince($0.t) > 60 }
            let window = rrBuffer.map(\.rr)
            liveRMSSD = window.count >= 30 ? HRVMath.rmssd(window) : nil
        }

        estimator.add(bpm: value, at: t)
        let profile = self.profile
        stressReading = estimator.reading(now: t, profile: profile, reference: referenceProvider(), moving: useMotion && motion.isMoving)

        if activeKind != nil {
            // Während der Erholungsmessung zählt nichts mehr zur Belastung.
            if recoveryUntil == nil { accumulator.add(bpm: value, at: t, profile: profile) }
            sessionSamples.append(TimedBPM(t: t, bpm: value))
            if rmssdAtStart == nil, sessionElapsed >= 60 { rmssdAtStart = liveRMSSD }
        }

        aggregateMinute(value, at: t)
        trackChanges(at: t)
        checkAlerts(at: t)
        updateLiveActivityIfNeeded(force: false)
    }

    private func aggregateMinute(_ value: Double, at t: Date) {
        let minute = Int(t.timeIntervalSince1970 / 60)
        if let current = currentMinute, current != minute, !minuteBuffer.isEmpty {
            let sample = HRSample(t: Date(timeIntervalSince1970: Double(current) * 60), bpm: Stats.mean(minuteBuffer))
            minuteBuffer.removeAll()
            onMinuteSamples([sample])
        }
        currentMinute = minute
        minuteBuffer.append(value)
    }

    private func tick() {
        now = Date()
        if let until = recoveryUntil, now >= until {
            stopSession(save: true)
        } else if activeKind == .workout, now.timeIntervalSince(lastReportAt) >= 5 {
            refreshReport()
        }
        if !signalLost, let lastSampleAt, now.timeIntervalSince(lastSampleAt) > 15 {
            signalLost = true
            log(.connection, language == .de ? "Signal verloren" : "Signal lost")
        }
        if useMotion, motion.running, motion.activity != loggedMotion, motion.activity != .unknown {
            loggedMotion = motion.activity
            log(.motion, (language == .de ? "Bewegung: " : "Movement: ") + motion.activity.label(language))
        }
        // Verbindung weg? Live-Aktivität als getrennt markieren, ohne
        // laufende Sitzung nach 2 Minuten ganz beenden.
        if let lastSampleAt, activity != nil {
            let gap = now.timeIntervalSince(lastSampleAt)
            if gap > 120 && activeKind == nil {
                endLiveActivity()
            } else if gap > 15 {
                updateLiveActivityIfNeeded(force: gap < 20)
            }
        }
    }

    // MARK: - Live-Ticker

    private func log(_ kind: LiveEvent.Kind, _ text: String, at t: Date = Date()) {
        events.insert(LiveEvent(t: t, kind: kind, text: text), at: 0)
        if events.count > 60 { events.removeLast(events.count - 60) }
    }

    /// Zonen- und Stresswechsel erst melden, wenn sie 20 bzw. 60 s stabil sind.
    private func trackChanges(at t: Date) {
        let de = language == .de
        let zoneKey = zone ?? -1
        if zoneKey == loggedZone {
            pendingZone = nil
        } else if let pending = pendingZone, pending.zone == zoneKey {
            if t.timeIntervalSince(pending.since) >= 20 {
                loggedZone = zoneKey
                pendingZone = nil
                let label = HeartZones.label(zone: zone, language)
                log(.zone, de ? "Zone \(label) · \(bpm ?? 0) bpm" : "Zone \(label) · \(bpm ?? 0) bpm", at: t)
            }
        } else {
            pendingZone = (zoneKey, t)
        }

        guard let stress = stressValue else { return }
        let band = StressBand.band(for: stress)
        if band == loggedBand {
            pendingBand = nil
        } else if let pending = pendingBand, pending.band == band {
            if t.timeIntervalSince(pending.since) >= 60 {
                loggedBand = band
                pendingBand = nil
                let value = String(format: "%.1f", stress).replacingOccurrences(of: ".", with: de ? "," : ".")
                log(.stress, de ? "Stress jetzt \(band.label(language).lowercased()) (\(value))" : "Stress now \(band.label(language).lowercased()) (\(value))", at: t)
            }
        } else {
            pendingBand = (band, t)
        }
    }

    // MARK: - Sitzungen

    func startSession(_ kind: LiveSessionKind, title: String? = nil, pattern: BreathingPattern? = nil, treadmill: Bool = false) {
        if activeKind != nil { stopSession(save: true) }
        activeKind = kind
        activeTitle = title ?? kind.label(language)
        if let pattern { breathingPattern = pattern }
        let start = Date()
        sessionStart = start
        now = start
        accumulator = LiveAccumulator()
        sessionSamples = []
        rmssdAtStart = nil
        lastFinished = nil
        self.treadmill = kind == .workout && treadmill
        speedSegments = self.treadmill ? [SpeedSegment(start: start, kmh: speedKmh, incline: incline)] : []
        workEnd = nil
        recoveryUntil = nil
        peakAtWorkEnd = nil
        liveReport = nil
        if kind == .workout {
            // Für die Auswertung am Ende (kommt auch bei gesperrtem iPhone).
            Task { _ = await PulseNotifications.requestAuthorization() }
        }
        log(.session, (language == .de ? "Gestartet: " : "Started: ") + activeTitle)
        // Titel und Startzeit einer Live-Aktivität sind fest → neu starten.
        endLiveActivity()
        startLiveActivity()
    }

    /// Beendet die Sitzung; `save` legt sie im Verlauf ab (unter 30 s wird verworfen).
    @discardableResult
    func stopSession(save: Bool) -> LiveSession? {
        guard let kind = activeKind, let start = sessionStart else { return nil }
        let end = Date()
        var session: LiveSession?
        if save && end.timeIntervalSince(start) >= 30 && !sessionSamples.isEmpty {
            let s = LiveSession(
                kind: kind,
                title: activeTitle,
                start: start,
                end: end,
                samples: SampleCompactor.compact(sessionSamples),
                stats: accumulator,
                rmssdStart: rmssdAtStart,
                rmssdEnd: liveRMSSD,
                deviceName: simulating ? "Simulation" : (monitor.connectedName ?? (pulsoid.isActive ? "Pulsoid" : nil)),
                speeds: treadmill ? speedSegments : nil,
                workEnd: workEnd
            )
            session = s
            lastFinished = s
            onSessionFinished(s)
            if kind == .workout { notifyWorkoutSummary(s) }
        }
        let minutes = Int((end.timeIntervalSince(start) / 60).rounded())
        log(.session, language == .de ? "Beendet: \(activeTitle) · \(minutes) min" : "Finished: \(activeTitle) · \(minutes) min")
        activeKind = nil
        sessionStart = nil
        sessionSamples = []
        treadmill = false
        speedSegments = []
        workEnd = nil
        recoveryUntil = nil
        peakAtWorkEnd = nil
        liveReport = nil
        endLiveActivity()
        if liveActivityEnabled && hasSignal {
            startLiveActivity()
        }
        return session
    }

    func clearLastFinished() {
        lastFinished = nil
    }

    // MARK: - Laufband

    /// Neues Tempo/neue Steigung. Wechsel innerhalb von 8 s gelten als ein
    /// Wechsel (mehrmals auf + tippen), damit die Anlaufzeit ab dem ersten Tippen zählt.
    func setTreadmill(kmh: Double, incline newIncline: Double) {
        let k = Stats.clamp((kmh * 10).rounded() / 10, 0, 25)
        let inc = Stats.clamp((newIncline * 10).rounded() / 10, 0, 15)
        speedKmh = k
        incline = inc
        defaults.set(k, forKey: Keys.treadmillSpeed)
        defaults.set(inc, forKey: Keys.treadmillIncline)
        guard activeKind == .workout, treadmill, recoveryUntil == nil else { return }
        let t = Date()
        if let last = speedSegments.last {
            if last.kmh == k && last.incline == inc { return }
            if t.timeIntervalSince(last.start) < 8 {
                speedSegments[speedSegments.count - 1] = SpeedSegment(start: last.start, kmh: k, incline: inc)
                if speedSegments.count >= 2 {
                    let before = speedSegments[speedSegments.count - 2]
                    if before.kmh == k && before.incline == inc { speedSegments.removeLast() }
                }
                refreshReport()
                return
            }
        }
        speedSegments.append(SpeedSegment(start: t, kmh: k, incline: inc))
        log(.session, language == .de ? "Tempo \(decimal(k)) km/h · Steigung \(decimal(inc)) %" : "Speed \(decimal(k)) km/h · incline \(decimal(inc)) %", at: t)
        refreshReport()
    }

    /// Beendet die Belastung eines Workouts und misst 2 Minuten den
    /// Erholungspuls; danach wird automatisch gesichert.
    func finishWorkout() {
        guard activeKind == .workout, recoveryUntil == nil, hasSignal else {
            stopSession(save: true)
            return
        }
        let t = Date()
        let lastValues = sessionSamples.filter { t.timeIntervalSince($0.t) <= 15 }.map(\.bpm)
        peakAtWorkEnd = lastValues.isEmpty ? nil : Stats.mean(lastValues)
        workEnd = t
        recoveryUntil = t.addingTimeInterval(120)
        if treadmill { speedSegments.append(SpeedSegment(start: t, kmh: 0, incline: incline)) }
        log(.session, language == .de ? "Belastung beendet – Erholungspuls wird 2 min gemessen" : "Effort finished – measuring recovery for 2 min", at: t)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        refreshReport()
    }

    /// Erholungsmessung abbrechen und sofort sichern.
    func skipRecovery() {
        stopSession(save: true)
    }

    var isRecovering: Bool { recoveryUntil != nil }

    var recoverySecondsLeft: Int? {
        recoveryUntil.map { max(0, Int($0.timeIntervalSince(now).rounded(.up))) }
    }

    var recoveryElapsed: Double? {
        workEnd.map { max(0, now.timeIntervalSince($0)) }
    }

    /// Wie weit der Puls seit Belastungsende gefallen ist.
    var currentRecoveryDrop: Int? {
        guard let peak = peakAtWorkEnd, let bpm, hasSignal else { return nil }
        return Int((peak - Double(bpm)).rounded())
    }

    /// Strecke seit Start (nur Laufband).
    var distanceKm: Double {
        TrainingAnalytics.distanceKm(speedSegments, end: workEnd ?? now)
    }

    /// Aktueller Tempo-Abschnitt (für Drift-Countdown und Anlaufzeit).
    var currentSegment: SpeedSegment? {
        speedSegments.last
    }

    private func refreshReport() {
        guard activeKind == .workout else {
            liveReport = nil
            return
        }
        lastReportAt = Date()
        liveReport = TrainingAnalytics.report(
            samples: SampleCompactor.compact(sessionSamples),
            segments: speedSegments,
            workEnd: workEnd,
            end: now
        )
    }

    /// Kurze Auswertung als Mitteilung (erscheint auch bei gesperrtem iPhone).
    private func notifyWorkoutSummary(_ s: LiveSession) {
        let de = language == .de
        let r = TrainingAnalytics.report(s)
        var parts: [String] = []
        if r.distanceKm > 0.05 {
            parts.append(String(format: "%.2f km", r.distanceKm).replacingOccurrences(of: ".", with: de ? "," : "."))
        }
        if let rec = r.recovery, let drop = rec.drop60, let rating = rec.rating {
            parts.append(de ? "Erholungspuls −\(Int(drop.rounded())) in 60 s (\(rating.label(language)))" : "Recovery −\(Int(drop.rounded())) in 60 s (\(rating.label(language)))")
        }
        if let d = r.drift {
            parts.append(de ? "Herz-Drift \(decimal(d.percent)) % (\(d.rating.label(language)))" : "Cardiac drift \(decimal(d.percent)) % (\(d.rating.label(language)))")
        }
        if let tau = r.meanTau {
            parts.append(de ? "Anlaufzeit \(Int(tau.rounded())) s" : "Response time \(Int(tau.rounded())) s")
        }
        if let form = TrainingAnalytics.formCheck(s, history: historyProvider()), form.delta != nil {
            parts.append(form.verdict(language))
        }
        guard !parts.isEmpty else { return }
        let content = UNMutableNotificationContent()
        content.title = de ? "\(s.title) gesichert" : "\(s.title) saved"
        content.body = parts.joined(separator: " · ")
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "workout.\(s.id.uuidString)", content: content, trigger: nil))
    }

    // MARK: - Simulator (Demo ohne Gerät)

    /// Erzeugt realistische Pulswerte inkl. RR-Intervallen – zum Ausprobieren
    /// ohne Sensor. Wird deutlich als „Simulation“ gekennzeichnet.
    func startSimulation() {
        guard !simulating else { return }
        simulating = true
        simBPM = Double(profile.restingHR) + 12
        estimator.reset()
        ensureTicker()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.simulateTick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        simTimer = timer
    }

    func stopSimulation() {
        simTimer?.invalidate()
        simTimer = nil
        simulating = false
        if activeKind == nil { endLiveActivity() }
    }

    private func simulateTick() {
        let rest = profile.restingHR
        var target = rest + 12
        var rsa = 2.0
        var rate = 0.12
        switch activeKind {
        case .workout where recoveryUntil != nil:
            // Erholung im Stehen: Puls fällt mit τ ≈ 40 s.
            target = rest + 28
            rate = 1.0 / 40
            rsa = 1
        case .workout where treadmill:
            // Puls folgt dem Laufband-Tempo mit τ ≈ 28 s und driftet leicht.
            let seg = speedSegments.last
            let v = seg.map { TrainingAnalytics.flatEquivalentKmh(kmh: $0.kmh, incline: $0.incline) } ?? 0
            target = v < 1 ? rest + 25 : rest + 20 + (v - 5) * 10 + sessionElapsed / 60 * 0.25
            rate = 1.0 / 28
            rsa = 0.5
        case .workout:
            let minutes = sessionElapsed / 60
            // Aufwärmen, dann Intervalle (3 min hart / 2 min locker).
            let warm = min(1, minutes / 4)
            let inInterval = minutes > 4 && Int((minutes - 4) / 5 * 10) % 10 < 6
            target = rest + 40 * warm + (inInterval ? 55 : 30) * warm
            rsa = 0.5
        case .breathing:
            let state = BreathingPacer.state(pattern: breathingPattern, elapsed: sessionElapsed)
            // Langsames Atmen senkt den Puls etwas und verstärkt die
            // atemabhängige Schwankung (respiratorische Sinusarrhythmie).
            let calming = min(1, sessionElapsed / 180)
            target = rest + 10 - 6 * calming + 9 * state.fill
            rsa = 5
        default:
            // Gelegentliche Stressphase im Demo-Verlauf.
            let minuteOfHour = Calendar.current.component(.minute, from: Date())
            if (20..<26).contains(minuteOfHour) { target = rest + 34 }
        }
        simBPM += (target - simBPM) * rate + Double.random(in: -1.2...1.2)
        simBPM = Stats.clamp(simBPM, 40, 200)
        let beatMs = 60000 / simBPM
        let rr = (0..<max(1, Int(simBPM / 60))).map { _ in beatMs + Double.random(in: -rsa * 4...rsa * 4) }
        let m = HeartRateMeasurement(bpm: Int(simBPM.rounded()), rrIntervalsMs: rr)
        ingest(m, at: Date(), simulated: true)
    }

    // MARK: - Hinweise

    private func checkAlerts(at t: Date) {
        let lang = language
        let de = lang == .de
        let moving = useMotion && motion.isMoving

        if highHRAlertEnabled, let bpm, activeKind != .workout, !moving, bpm >= highHRThreshold {
            if highHRSince == nil { highHRSince = t }
            if let since = highHRSince, t.timeIntervalSince(since) >= 180 {
                postAlert(
                    id: "highHR",
                    title: de ? "Hoher Puls in Ruhe" : "High heart rate at rest",
                    body: de
                        ? "Seit 3 Minuten über \(highHRThreshold) bpm (aktuell \(bpm)), ohne erkannte Bewegung. Fühlst du dich unwohl, hol dir ärztlichen Rat."
                        : "Above \(highHRThreshold) bpm for 3 minutes (now \(bpm)) without detected movement. If you feel unwell, seek medical advice."
                )
                highHRSince = nil
            }
        } else {
            highHRSince = nil
        }

        if stressAlertEnabled, let stress = stressValue, stress >= 2.3, activeKind == nil {
            if highStressSince == nil { highStressSince = t }
            if let since = highStressSince, t.timeIntervalSince(since) >= 600 {
                postAlert(
                    id: "stress",
                    title: de ? "Hoher Stress seit 10 Minuten" : "High stress for 10 minutes",
                    body: de
                        ? String(format: "Live-Stress %.1f von 3. Drei Minuten Resonanzatmung im Live-Tab können helfen.", stress)
                        : String(format: "Live stress %.1f of 3. Three minutes of resonance breathing in the Live tab may help.", stress)
                )
                highStressSince = nil
            }
        } else if stressValue != nil {
            highStressSince = nil
        }
    }

    private func postAlert(id: String, title: String, body: String) {
        let t = Date()
        if let last = lastAlertAt[id], t.timeIntervalSince(last) < 1800 { return }
        lastAlertAt[id] = t
        log(.alert, title, at: t)
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "live.\(id)", content: content, trigger: nil))
    }

    // MARK: - Live-Aktivität (Sperrbildschirm + Dynamic Island)

    private func contentState(connected: Bool) -> LiveHeartAttributes.ContentState {
        let z = zone
        return LiveHeartAttributes.ContentState(
            bpm: bpm ?? 0,
            zone: z ?? -1,
            zoneLabel: HeartZones.label(zone: z, language),
            stress: stressValue,
            kcal: Int(accumulator.kcal.rounded()),
            strain: accumulator.strain,
            updatedAt: lastSampleAt ?? Date(),
            connected: connected
        )
    }

    func startLiveActivity() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        guard liveActivityEnabled || activeKind != nil else { return }
        if activity != nil {
            updateLiveActivityIfNeeded(force: true)
            return
        }
        let generic = simulating ? "Simulation" : (language == .de ? "Live-Puls" : "Live heart rate")
        let title = activeKind == nil ? generic : activeTitle
        let attributes = LiveHeartAttributes(title: title, startedAt: sessionStart ?? Date(), language: language.rawValue)
        let content = ActivityContent(state: contentState(connected: hasSignal), staleDate: Date().addingTimeInterval(120))
        activity = try? Activity.request(attributes: attributes, content: content, pushType: nil)
        lastActivityUpdate = Date()
    }

    private func updateLiveActivityIfNeeded(force: Bool) {
        if activity == nil {
            // Automatisch starten, sobald Werte vom Sensor kommen.
            if liveActivityEnabled && hasSignal { startLiveActivity() }
            return
        }
        guard let activity else { return }
        let t = Date()
        let bpmNow = bpm ?? 0
        let elapsed = t.timeIntervalSince(lastActivityUpdate)
        // Drosseln: höchstens alle 5 s, sofort bei größeren Sprüngen.
        guard force || elapsed >= 5 || (abs(bpmNow - lastActivityBPM) >= 5 && elapsed >= 1) else { return }
        lastActivityUpdate = t
        lastActivityBPM = bpmNow
        let content = ActivityContent(state: contentState(connected: hasSignal), staleDate: t.addingTimeInterval(120))
        Task { await activity.update(content) }
    }

    func endLiveActivity() {
        guard let activity else { return }
        let content = ActivityContent(state: contentState(connected: false), staleDate: nil)
        self.activity = nil
        Task { await activity.end(content, dismissalPolicy: .immediate) }
    }
}
