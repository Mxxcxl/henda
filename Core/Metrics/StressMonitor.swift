import Foundation

// MARK: - Skala

/// Stressbereiche der 0–3-Skala.
public enum StressBand: String, Codable, CaseIterable, Sendable {
    case low
    case medium
    case high

    public static func band(for value: Double) -> StressBand {
        if value < 1 { return .low }
        if value < 2 { return .medium }
        return .high
    }

    public func label(_ lang: PulseLanguage) -> String {
        switch (self, lang) {
        case (.low, .de): return "Niedrig"
        case (.low, .en): return "Low"
        case (.medium, .de): return "Mittel"
        case (.medium, .en): return "Medium"
        case (.high, .de): return "Hoch"
        case (.high, .en): return "High"
        }
    }

    /// Adjektiv für Sätze („im Bereich mit niedrigem Stress“).
    public func adjectiveDative(_ lang: PulseLanguage) -> String {
        switch (self, lang) {
        case (.low, .de): return "niedrigem"
        case (.medium, .de): return "mittlerem"
        case (.high, .de): return "hohem"
        case (.low, .en): return "low"
        case (.medium, .en): return "medium"
        case (.high, .en): return "high"
        }
    }
}

/// Dein typischer Puls-Abstand zum Ruhepuls im ruhigen Wachzustand. Aus der
/// eigenen Historie (≥ 3 Tage Intraday-Puls), sonst ein Bevölkerungs-Startwert.
public struct StressReference: Codable, Sendable, Equatable {
    /// Typische Erhöhung über dem Ruhepuls (bpm).
    public var meanElevation: Double
    /// Streuung (robust, bpm).
    public var sdElevation: Double
    public var dayCount: Int
    public var isPersonal: Bool

    public init(meanElevation: Double, sdElevation: Double, dayCount: Int, isPersonal: Bool) {
        self.meanElevation = meanElevation
        self.sdElevation = sdElevation
        self.dayCount = dayCount
        self.isPersonal = isPersonal
    }

    /// Wach, sitzend liegt der Puls typischerweise 15–20 bpm über dem nächtlichen
    /// Ruhepuls; 8 bpm ≈ eine Standardabweichung.
    public static let population = StressReference(meanElevation: 18, sdElevation: 8, dayCount: 0, isPersonal: false)
}

public enum StressScale {
    public static let maxValue = 3.0
    static let slope = 1.3
    /// So gewählt, dass ein typischer ruhiger Moment (z = 0) bei ≈ 0,9 landet –
    /// knapp unter „Mittel“. z = +1,3 ≈ Schwelle zu „Hoch“.
    static let offset = 0.85

    /// Stress 0–3 aus der Puls-Erhöhung über dem Ruhepuls, relativ zu deiner Referenz.
    public static func value(elevation: Double, reference: StressReference) -> Double {
        let z = (elevation - reference.meanElevation) / max(reference.sdElevation, 4)
        return Stats.clamp(maxValue * Stats.logistic(slope * z - offset), 0, maxValue)
    }
}

// MARK: - Tagesverlauf

public enum StressPointState: String, Sendable {
    /// Wach, in Ruhe → Stresswert gültig.
    case stress
    /// Während des Schlafs (Wert zur Orientierung, zählt nicht zum Tag).
    case sleep
    /// Training/Bewegung → kein Stresswert.
    case activity
}

public struct StressPoint: Sendable, Identifiable, Equatable {
    public let t: Date
    /// 0–3; nil bei Aktivität.
    public let value: Double?
    public let state: StressPointState
    /// Median-Puls des Fensters.
    public let bpm: Double

    public var id: Date { t }

    public init(t: Date, value: Double?, state: StressPointState, bpm: Double) {
        self.t = t
        self.value = value
        self.state = state
        self.bpm = bpm
    }
}

public struct StressPeriod: Sendable, Equatable {
    public let start: Date
    public let end: Date
    public let peak: Double

    public var minutes: Double {
        end.timeIntervalSince(start) / 60
    }
}

public struct StressDay: Sendable {
    public let dateKey: String
    /// 5-Minuten-Fenster, chronologisch.
    public let points: [StressPoint]
    public let reference: StressReference
    /// Minuten je Stressbereich (nur wach & in Ruhe).
    public let bandMinutes: [StressBand: Double]
    public let sleepMinutes: Double
    public let activityMinutes: Double
    public let longestHigh: StressPeriod?

    /// Letztes Fenster mit Stresswert.
    public var current: StressPoint? {
        points.last { $0.state == .stress && $0.value != nil }
    }

    /// Mittelwert über alle wachen Ruhe-Fenster.
    public var average: Double? {
        let values = points.filter { $0.state == .stress }.compactMap(\.value)
        return values.isEmpty ? nil : Stats.mean(values)
    }

    public var awakeRestMinutes: Double {
        bandMinutes.values.reduce(0, +)
    }

    public var dominantBand: StressBand? {
        guard awakeRestMinutes > 0 else { return nil }
        return StressBand.allCases.max { (bandMinutes[$0] ?? 0) < (bandMinutes[$1] ?? 0) }
    }

    /// Kurze, ehrliche Zusammenfassung des Tages.
    public func summary(_ lang: PulseLanguage, clock: (Date) -> String) -> String {
        let de = lang == .de
        guard let dominant = dominantBand, awakeRestMinutes >= 30 else {
            return de
                ? "Noch zu wenig Pulsdaten aus ruhigen Wachphasen für eine Tagesbewertung."
                : "Not enough heart-rate data from calm waking periods for a daily summary yet."
        }
        var parts: [String] = []
        parts.append(de
            ? "Du warst die meiste Zeit im Bereich mit \(dominant.adjectiveDative(lang)) Stress."
            : "You spent most of the time in the \(dominant.adjectiveDative(lang)) stress range.")
        if let period = longestHigh, period.minutes >= 10 {
            let minutes = Int(period.minutes.rounded())
            parts.append(de
                ? "Dein längster Zeitraum mit hohem Stress begann um \(clock(period.start)) und dauerte \(minutes) Minuten."
                : "Your longest high-stress period started at \(clock(period.start)) and lasted \(minutes) minutes.")
        } else {
            parts.append(de
                ? "Es gab keinen längeren Zeitraum mit hohem Stress."
                : "There was no longer period of high stress.")
        }
        if !reference.isPersonal {
            parts.append(de
                ? "Noch ohne persönliche Kalibrierung – dafür braucht die App mindestens 3 Tage Pulsverlauf."
                : "Not personally calibrated yet – the app needs at least 3 days of heart-rate history.")
        }
        return parts.joined(separator: " ")
    }
}

/// Stress-Monitor: wandelt den Pulsverlauf eines Tages in eine 0–3-Stresskurve.
///
/// Grundlage ist der einzige Stress-Indikator, den der Fitbit Air tagsüber
/// liefert: der Puls. Pro 5-Minuten-Fenster wird der Median-Puls mit deinem
/// Ruhepuls verglichen und gegen deine persönliche Referenz (typische ruhige
/// Wachphasen der letzten 14 Tage) skaliert. Schlaf, Workouts (+20 min
/// Nachlauf) und Fenster ab 40 % der Herzfrequenz-Reserve gelten nicht als
/// Stress. Grenzen: Koffein, Hitze, Krankheit oder ein zügiger Spaziergang
/// ohne Workout-Eintrag erhöhen den Puls ebenfalls – das ist eine Schätzung,
/// kein Messwert des Stresshormonspiegels.
public enum StressMonitor {
    public static let windowSeconds: TimeInterval = 5 * 60
    /// Ab diesem Anteil der Herzfrequenz-Reserve gilt ein Fenster als Aktivität.
    public static let activityFraction = 0.40
    public static let workoutCooldown: TimeInterval = 20 * 60
    public static let referenceDays = 14

    public static func isActivity(bpm: Double, profile: BodyProfile) -> Bool {
        HeartZones.fraction(bpm: bpm, profile: profile) >= activityFraction
    }

    /// Ruhepuls des Tages: gemeldeter Wert, sonst 5. Perzentil der Intraday-Werte.
    public static func restingHR(_ record: DayRecord, samples: [HRSample]) -> Double? {
        if let rhr = record.restingHR { return rhr }
        guard samples.count >= 120 else { return nil }
        return Stats.percentile(samples.map(\.bpm), 0.05)
    }

    /// Führt Intraday-Werte aus Google Health mit Live-Werten zusammen
    /// (Live hat Vorrang in derselben Minute).
    public static func merged(_ base: [HRSample], live: [HRSample]) -> [HRSample] {
        guard !live.isEmpty else { return base }
        func minute(_ d: Date) -> Int { Int(d.timeIntervalSince1970 / 60) }
        var byMinute: [Int: HRSample] = [:]
        for s in base { byMinute[minute(s.t)] = s }
        for s in live { byMinute[minute(s.t)] = s }
        return byMinute.values.sorted { $0.t < $1.t }
    }

    struct Window {
        let start: Date
        let median: Double
        let count: Int
    }

    static func windows(_ samples: [HRSample]) -> [Window] {
        var buckets: [Int: [Double]] = [:]
        var starts: [Int: Date] = [:]
        for s in samples {
            let index = Int(floor(s.t.timeIntervalSince1970 / windowSeconds))
            buckets[index, default: []].append(s.bpm)
            if starts[index] == nil {
                starts[index] = Date(timeIntervalSince1970: Double(index) * windowSeconds)
            }
        }
        return buckets.keys.sorted().compactMap { index in
            guard let values = buckets[index], values.count >= 2,
                  let median = Stats.percentile(values, 0.5), let start = starts[index] else { return nil }
            return Window(start: start, median: median, count: values.count)
        }
    }

    static func state(at t: Date, median: Double, record: DayRecord, profile: BodyProfile) -> StressPointState {
        let mid = t.addingTimeInterval(windowSeconds / 2)
        if record.workouts.contains(where: { mid >= $0.start && mid <= $0.end.addingTimeInterval(workoutCooldown) }) {
            return .activity
        }
        if record.sleepSessions.contains(where: { mid >= $0.start && mid <= $0.end }) {
            return .sleep
        }
        if isActivity(bpm: median, profile: profile) {
            return .activity
        }
        return .stress
    }

    /// Persönliche Referenz aus den letzten Tagen mit Intraday-Puls.
    public static func reference(history: [DayRecord], maxHR: Double) -> StressReference {
        var elevations: [Double] = []
        var days = 0
        for record in history.suffix(referenceDays) where record.hrSamples.count >= 120 {
            guard let rhr = restingHR(record, samples: record.hrSamples) else { continue }
            let profile = BodyProfile(age: 30, sex: .unspecified, weightKg: 75, heightCm: 175, restingHR: rhr, maxHR: maxHR)
            var dayCount = 0
            for w in windows(record.hrSamples) where state(at: w.start, median: w.median, record: record, profile: profile) == .stress {
                elevations.append(w.median - rhr)
                dayCount += 1
            }
            if dayCount >= 24 { days += 1 } // ≥ 2 h ruhige Wachzeit
        }
        guard days >= 3, elevations.count >= 100,
              let median = Stats.percentile(elevations, 0.5),
              let q1 = Stats.percentile(elevations, 0.25),
              let q3 = Stats.percentile(elevations, 0.75) else {
            return .population
        }
        let robustSD = max(4, (q3 - q1) / 1.349)
        return StressReference(meanElevation: median, sdElevation: robustSD, dayCount: days, isPersonal: true)
    }

    public static func analyze(
        record: DayRecord,
        liveSamples: [HRSample] = [],
        history: [DayRecord],
        maxHR: Double
    ) -> StressDay? {
        let samples = merged(record.hrSamples, live: liveSamples)
        guard samples.count >= 30, let rhr = restingHR(record, samples: samples) else { return nil }
        let profile = BodyProfile(age: 30, sex: .unspecified, weightKg: 75, heightCm: 175, restingHR: rhr, maxHR: maxHR)
        let reference = reference(history: history, maxHR: maxHR)
        let windowMinutes = windowSeconds / 60

        var points: [StressPoint] = []
        var bandMinutes: [StressBand: Double] = [:]
        var sleepMinutes = 0.0
        var activityMinutes = 0.0

        for w in windows(samples) {
            let st = state(at: w.start, median: w.median, record: record, profile: profile)
            switch st {
            case .activity:
                points.append(StressPoint(t: w.start, value: nil, state: .activity, bpm: w.median))
                activityMinutes += windowMinutes
            case .sleep:
                let v = StressScale.value(elevation: w.median - rhr, reference: reference)
                points.append(StressPoint(t: w.start, value: v, state: .sleep, bpm: w.median))
                sleepMinutes += windowMinutes
            case .stress:
                let v = StressScale.value(elevation: w.median - rhr, reference: reference)
                points.append(StressPoint(t: w.start, value: v, state: .stress, bpm: w.median))
                bandMinutes[StressBand.band(for: v), default: 0] += windowMinutes
            }
        }

        return StressDay(
            dateKey: record.date,
            points: points,
            reference: reference,
            bandMinutes: bandMinutes,
            sleepMinutes: sleepMinutes,
            activityMinutes: activityMinutes,
            longestHigh: longestHighPeriod(points)
        )
    }

    /// Längste zusammenhängende Folge von Fenstern mit hohem Stress (≥ 2,0).
    /// Ein einzelnes fehlendes Fenster (Messlücke) unterbricht die Folge nicht.
    static func longestHighPeriod(_ points: [StressPoint]) -> StressPeriod? {
        var best: StressPeriod?
        var runStart: Date?
        var runEnd: Date?
        var peak = 0.0

        func close() {
            if let s = runStart, let e = runEnd {
                let candidate = StressPeriod(start: s, end: e, peak: peak)
                if best == nil || candidate.minutes > best!.minutes { best = candidate }
            }
            runStart = nil
            runEnd = nil
            peak = 0
        }

        for p in points {
            let isHigh = p.state == .stress && (p.value ?? 0) >= 2.0
            if isHigh {
                if let e = runEnd, p.t.timeIntervalSince(e) > windowSeconds * 1.01 {
                    close()
                }
                if runStart == nil { runStart = p.t }
                runEnd = p.t.addingTimeInterval(windowSeconds)
                peak = max(peak, p.value ?? 0)
            } else {
                close()
            }
        }
        close()
        return best
    }

    /// Typische Minuten je Bereich an früheren gleichen Wochentagen (bis zu 8).
    /// nil, wenn kein vergleichbarer Tag mit mindestens 4 h Ruhe-Wachzeit vorliegt.
    public static func typicalBandMinutes(for dateKey: String, in days: [String: StressDay]) -> [StressBand: Double]? {
        var samples: [[StressBand: Double]] = []
        for weeksBack in 1...8 {
            let key = DayKey.addDays(dateKey, -7 * weeksBack)
            guard let day = days[key], day.awakeRestMinutes >= 240 else { continue }
            samples.append(day.bandMinutes)
        }
        guard !samples.isEmpty else { return nil }
        var result: [StressBand: Double] = [:]
        for band in StressBand.allCases {
            result[band] = Stats.mean(samples.map { $0[band] ?? 0 })
        }
        return result
    }
}
