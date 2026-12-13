import Foundation

/// Woher die gemeinsamen Tageswerte (Schlaf, Ruhepuls, Schritte …) kommen.
/// Herz-Werte, die nur die Apple Watch liefert (EKG, Herz-Mitteilungen, SDNN,
/// AFib-Anteil …), werden unabhängig davon immer übernommen, sobald Apple
/// Health aktiv ist.
public enum HealthSourceMode: String, Codable, CaseIterable, Sendable {
    /// Nur Google Health (Fitbit). Apple Health liefert nur die Herz-Extras.
    case google
    /// Apple Watch hat Vorrang; Google füllt nur noch, was Apple nicht hat.
    case appleHealth
    /// Fitbit hat Vorrang; Apple füllt nur Lücken.
    case combined

    public func label(_ language: PulseLanguage) -> String {
        let de = language == .de
        switch self {
        case .google: return de ? "Fitbit (Google Health)" : "Fitbit (Google Health)"
        case .appleHealth: return de ? "Apple Watch zuerst" : "Apple Watch first"
        case .combined: return de ? "Fitbit zuerst, Apple füllt Lücken" : "Fitbit first, Apple fills gaps"
        }
    }
}

/// Ein Schlaf-Abschnitt aus Apple Health (HKCategoryValueSleepAnalysis).
public struct AppleSleepSegment: Sendable, Hashable {
    public enum Value: Sendable, Hashable {
        case inBed
        case asleepUnspecified
        case awake
        case core
        case deep
        case rem
    }

    public var value: Value
    public var start: Date
    public var end: Date

    public init(value: Value, start: Date, end: Date) {
        self.value = value
        self.start = start
        self.end = end
    }
}

/// Ein Messwert mit Zeitpunkt (z. B. SDNN, Atemfrequenz, SpO₂).
public struct TimedValue: Sendable, Hashable {
    public var start: Date
    public var end: Date
    public var value: Double

    public init(start: Date, end: Date? = nil, value: Double) {
        self.start = start
        self.end = end ?? start
        self.value = value
    }
}

/// Alles, was Apple Health für einen Kalendertag liefert – bereits umgerechnet.
public struct AppleHealthDay: Sendable {
    public var date: String
    public var restingHR: Double?
    public var walkingHR: Double?
    public var hrvSdnn: Double?
    public var respiratoryRate: Double?
    public var spo2Avg: Double?
    public var spo2Min: Double?
    public var wristTemp: Double?
    public var vo2max: Double?
    public var steps: Int?
    public var hrRecovery1Min: Double?
    public var afibBurden: Double?
    public var breathingDisturbances: Double?
    public var sleepSessions: [SleepSession] = []
    public var workouts: [Workout] = []
    public var hrSamples: [HRSample] = []
    public var heartEvents: [HeartEvent] = []
    public var ecgs: [ECGRecord] = []

    public init(date: String) {
        self.date = date
    }

    public var isEmpty: Bool {
        restingHR == nil && walkingHR == nil && hrvSdnn == nil && respiratoryRate == nil
            && spo2Avg == nil && wristTemp == nil && vo2max == nil && steps == nil
            && hrRecovery1Min == nil && afibBurden == nil && breathingDisturbances == nil
            && sleepSessions.isEmpty && workouts.isEmpty && hrSamples.isEmpty
            && heartEvents.isEmpty && ecgs.isEmpty
    }
}

public enum AppleHealthMerge {
    // MARK: - Zusammenführen

    /// Schreibt die Apple-Werte eines Tages in den DayRecord.
    /// - Apple-exklusive Herz-Werte: immer, sobald Apple einen Wert hat.
    /// - Gemeinsame Werte: je nach `mode` überschreiben, Lücken füllen oder gar nicht.
    public static func merge(_ day: AppleHealthDay, into record: inout DayRecord, mode: HealthSourceMode) {
        // Nur von der Apple Watch
        if let v = day.hrvSdnn { record.hrvSdnn = v }
        if let v = day.walkingHR { record.walkingHR = v }
        if let v = day.hrRecovery1Min { record.hrRecovery1Min = v }
        if let v = day.afibBurden { record.afibBurden = v }
        if let v = day.wristTemp { record.wristTemp = v }
        if let v = day.breathingDisturbances { record.breathingDisturbances = v }
        if !day.heartEvents.isEmpty { record.heartEvents = day.heartEvents }
        if !day.ecgs.isEmpty { record.ecgs = day.ecgs }

        switch mode {
        case .google:
            return
        case .appleHealth:
            if let v = day.restingHR { record.restingHR = v }
            if let v = day.respiratoryRate { record.respiratoryRate = v }
            if let v = day.spo2Avg { record.spo2Avg = v; record.spo2Min = day.spo2Min ?? v }
            // Handgelenkstemperatur ersetzt dann die Fitbit-Hauttemperatur.
            // Die Baseline lernt neu, weil beide Geräte anders messen.
            if let v = day.wristTemp { record.bodyTemp = v }
            if let v = day.vo2max { record.vo2max = v }
            if let v = day.steps { record.steps = v }
            if !day.sleepSessions.isEmpty { record.sleepSessions = day.sleepSessions }
            if !day.workouts.isEmpty { record.workouts = day.workouts }
            if !day.hrSamples.isEmpty { record.hrSamples = day.hrSamples }
        case .combined:
            if record.restingHR == nil { record.restingHR = day.restingHR }
            if record.respiratoryRate == nil { record.respiratoryRate = day.respiratoryRate }
            if record.spo2Avg == nil, let v = day.spo2Avg { record.spo2Avg = v; record.spo2Min = day.spo2Min ?? v }
            // bodyTemp bleibt bewusst Fitbit: Gerätewechsel mitten in der
            // Baseline würde falsche Warnungen auslösen.
            if record.vo2max == nil { record.vo2max = day.vo2max }
            if record.steps == nil { record.steps = day.steps }
            if record.sleepSessions.isEmpty { record.sleepSessions = day.sleepSessions }
            if record.workouts.isEmpty { record.workouts = day.workouts }
            if record.hrSamples.isEmpty { record.hrSamples = day.hrSamples }
        }
    }

    // MARK: - Schlaf

    /// Baut Schlaf-Sessions aus Apple-Schlafabschnitten. Abschnitte mit weniger
    /// als `maxGap` Abstand gehören zur selben Session. „Im Bett“-Abschnitte
    /// (iPhone-Schlafenszeit) werden ignoriert, weil sie keinen Schlaf belegen.
    public static func sleepSessions(from segments: [AppleSleepSegment], maxGap: TimeInterval = 60 * 60) -> [SleepSession] {
        let usable = segments
            .filter { $0.value != .inBed && $0.end > $0.start }
            .sorted { $0.start < $1.start }
        guard !usable.isEmpty else { return [] }

        var groups: [[AppleSleepSegment]] = []
        var current: [AppleSleepSegment] = []
        var currentEnd = Date.distantPast
        for segment in usable {
            if current.isEmpty || segment.start.timeIntervalSince(currentEnd) <= maxGap {
                current.append(segment)
                currentEnd = max(currentEnd, segment.end)
            } else {
                groups.append(current)
                current = [segment]
                currentEnd = segment.end
            }
        }
        if !current.isEmpty { groups.append(current) }

        var sessions: [SleepSession] = groups.compactMap { group -> SleepSession? in
            guard let start = group.map(\.start).min(), let end = group.map(\.end).max() else { return nil }
            var spans: [StageSpan] = []
            var asleep = 0.0
            var awake = 0.0
            for segment in group {
                let minutes = segment.end.timeIntervalSince(segment.start) / 60
                let stage: SleepStage
                switch segment.value {
                case .awake: stage = .awake; awake += minutes
                case .core: stage = .light; asleep += minutes
                case .deep: stage = .deep; asleep += minutes
                case .rem: stage = .rem; asleep += minutes
                case .asleepUnspecified: stage = .unknown; asleep += minutes
                case .inBed: continue
                }
                spans.append(StageSpan(stage: stage, start: segment.start, end: segment.end))
            }
            // Kurze Nickerchen unter 15 Minuten Schlaf ignorieren.
            guard asleep >= 15 else { return nil }
            let id = "hk-\(Int(start.timeIntervalSince1970))"
            return SleepSession(
                id: id,
                start: start,
                end: end,
                minutesAsleep: asleep,
                minutesAwake: awake,
                stages: spans,
                isMainSleep: false
            )
        }
        if let longest = sessions.indices.max(by: { sessions[$0].minutesAsleep < sessions[$1].minutesAsleep }) {
            sessions[longest].isMainSleep = true
        }
        return sessions
    }

    /// Ordnet Sessions dem Tag zu, an dem sie enden (wie beim Google-Sync).
    /// Pro Tag ist die längste Session der Hauptschlaf.
    public static func sessionsByWakeDay(_ sessions: [SleepSession]) -> [String: [SleepSession]] {
        var result: [String: [SleepSession]] = [:]
        for session in sessions {
            result[DayKey.string(from: session.end), default: []].append(session)
        }
        for (key, list) in result {
            var sorted = list.sorted { $0.start < $1.start }
            for i in sorted.indices { sorted[i].isMainSleep = false }
            if let longest = sorted.indices.max(by: { sorted[$0].minutesAsleep < sorted[$1].minutesAsleep }) {
                sorted[longest].isMainSleep = true
            }
            result[key] = sorted
        }
        return result
    }

    // MARK: - Nachtwerte

    /// Nachtfenster eines Tages: Vortag 18 Uhr bis Tag 12 Uhr.
    public static func nightWindow(for dayKey: String, calendar: Calendar = .current) -> DateInterval? {
        guard let dayStart = DayKey.date(from: dayKey),
              let from = calendar.date(byAdding: .hour, value: -6, to: dayStart),
              let to = calendar.date(byAdding: .hour, value: 12, to: dayStart) else { return nil }
        return DateInterval(start: from, end: to)
    }

    /// Mittelwert der Messungen während des Hauptschlafs (± 30 min). Ohne
    /// Schlafdaten: alle Messungen im Nachtfenster. nil, wenn nichts passt.
    public static func nightlyMean(_ values: [TimedValue], dayKey: String, mainSleep: SleepSession?) -> Double? {
        let window: DateInterval?
        if let sleep = mainSleep, sleep.end > sleep.start {
            window = DateInterval(start: sleep.start.addingTimeInterval(-30 * 60), end: sleep.end.addingTimeInterval(30 * 60))
        } else {
            window = nightWindow(for: dayKey)
        }
        guard let window else { return nil }
        let inside = values.filter { $0.start >= window.start && $0.start <= window.end }.map(\.value)
        guard !inside.isEmpty else { return nil }
        return Stats.mean(inside)
    }

    /// Kleinster Wert im selben Fenster wie `nightlyMean`.
    public static func nightlyMin(_ values: [TimedValue], dayKey: String, mainSleep: SleepSession?) -> Double? {
        let window: DateInterval?
        if let sleep = mainSleep, sleep.end > sleep.start {
            window = DateInterval(start: sleep.start.addingTimeInterval(-30 * 60), end: sleep.end.addingTimeInterval(30 * 60))
        } else {
            window = nightWindow(for: dayKey)
        }
        guard let window else { return nil }
        return values.filter { $0.start >= window.start && $0.start <= window.end }.map(\.value).min()
    }

    /// Gruppiert Messwerte nach dem Kalendertag ihres Endes.
    public static func byDay(_ values: [TimedValue]) -> [String: [TimedValue]] {
        Dictionary(grouping: values) { DayKey.string(from: $0.end) }
    }
}
