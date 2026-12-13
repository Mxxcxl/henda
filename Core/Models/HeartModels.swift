import Foundation

// Zusatzdaten der Apple Watch (über Apple Health). Alles optional gespeichert,
// damit Fitbit-/Google-Tage unverändert bleiben.

/// Zeitpunkt + Wert (z. B. HRV-, Atem- oder SpO₂-Messung in der Nacht).
public struct TimedValue: Codable, Hashable, Sendable {
    public var t: Date
    public var v: Double

    public init(t: Date, v: Double) {
        self.t = t
        self.v = v
    }
}

public enum HeartEventKind: String, Codable, Sendable, CaseIterable {
    case irregularRhythm
    case highHeartRate
    case lowHeartRate

    public func label(_ lang: PulseLanguage) -> String {
        switch (self, lang) {
        case (.irregularRhythm, .de): return "Unregelmäßiger Rhythmus"
        case (.irregularRhythm, .en): return "Irregular rhythm"
        case (.highHeartRate, .de): return "Hoher Puls in Ruhe"
        case (.highHeartRate, .en): return "High heart rate"
        case (.lowHeartRate, .de): return "Niedriger Puls"
        case (.lowHeartRate, .en): return "Low heart rate"
        }
    }
}

public struct HeartEvent: Codable, Hashable, Sendable {
    public var kind: HeartEventKind
    public var date: Date

    public init(kind: HeartEventKind, date: Date) {
        self.kind = kind
        self.date = date
    }
}

public enum ECGClass: String, Codable, Sendable, CaseIterable {
    case sinusRhythm
    case atrialFibrillation
    case inconclusiveLowHR
    case inconclusiveHighHR
    case inconclusivePoorReading
    case inconclusiveOther
    case unrecognized

    public var isConcerning: Bool { self == .atrialFibrillation }

    public func label(_ lang: PulseLanguage) -> String {
        let de = lang == .de
        switch self {
        case .sinusRhythm: return de ? "Sinusrhythmus" : "Sinus rhythm"
        case .atrialFibrillation: return de ? "Vorhofflimmern" : "Atrial fibrillation"
        case .inconclusiveLowHR: return de ? "Nicht eindeutig (Puls niedrig)" : "Inconclusive (low HR)"
        case .inconclusiveHighHR: return de ? "Nicht eindeutig (Puls hoch)" : "Inconclusive (high HR)"
        case .inconclusivePoorReading: return de ? "Nicht eindeutig (schlechte Aufnahme)" : "Inconclusive (poor recording)"
        case .inconclusiveOther: return de ? "Nicht eindeutig" : "Inconclusive"
        case .unrecognized: return de ? "Nicht erkannt" : "Unrecognized"
        }
    }
}

public struct ECGRecord: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var date: Date
    public var classification: ECGClass
    public var averageHR: Double?
    public var symptoms: Bool?

    public init(id: String, date: Date, classification: ECGClass, averageHR: Double? = nil, symptoms: Bool? = nil) {
        self.id = id
        self.date = date
        self.classification = classification
        self.averageHR = averageHR
        self.symptoms = symptoms
    }
}

/// Messungen während des Hauptschlafs (Apple Watch misst HRV, Atmung und SpO₂ nachts mehrfach).
public struct NightSeries: Codable, Hashable, Sendable {
    public var hrv: [TimedValue]
    public var respiratory: [TimedValue]
    public var spo2: [TimedValue]

    public init(hrv: [TimedValue] = [], respiratory: [TimedValue] = [], spo2: [TimedValue] = []) {
        self.hrv = hrv
        self.respiratory = respiratory
        self.spo2 = spo2
    }

    public var isEmpty: Bool { hrv.isEmpty && respiratory.isEmpty && spo2.isEmpty }
}

extension DayRecord {
    /// Herzfrequenz-Samples innerhalb eines Zeitfensters (auch über zwei Tage verteilt).
    public static func samples(_ records: [DayRecord?], from start: Date, to end: Date) -> [HRSample] {
        records.compactMap { $0 }
            .flatMap(\.hrSamples)
            .filter { $0.t >= start && $0.t <= end }
            .sorted { $0.t < $1.t }
    }

    /// Führt einen Apple-Health-Tag in einen vorhandenen Tag ein: Felder, die Apple
    /// liefert, ersetzen die alten; alles andere bleibt.
    public func merging(apple other: DayRecord) -> DayRecord {
        var out = self
        if other.hrvRmssd != nil {
            out.hrvRmssd = other.hrvRmssd
            out.hrvIsSDNN = other.hrvIsSDNN
        }
        if let v = other.restingHR { out.restingHR = v }
        if let v = other.respiratoryRate { out.respiratoryRate = v }
        if let v = other.spo2Avg { out.spo2Avg = v }
        if let v = other.spo2Min { out.spo2Min = v }
        if let v = other.bodyTemp { out.bodyTemp = v }
        if let v = other.vo2max { out.vo2max = v }
        if let v = other.steps { out.steps = v }
        if !other.sleepSessions.isEmpty { out.sleepSessions = other.sleepSessions }
        if !other.workouts.isEmpty { out.workouts = other.workouts }
        if !other.hrSamples.isEmpty { out.hrSamples = other.hrSamples }
        if let v = other.walkingHR { out.walkingHR = v }
        if let v = other.hrRecovery1Min { out.hrRecovery1Min = v }
        if let v = other.afibBurden { out.afibBurden = v }
        if let v = other.breathingDisturbances { out.breathingDisturbances = v }
        if let v = other.heartEvents, !v.isEmpty { out.heartEvents = v }
        if let v = other.ecgs, !v.isEmpty { out.ecgs = v }
        if let v = other.night, !v.isEmpty { out.night = v }
        out.source = "apple"
        out.syncedAt = other.syncedAt ?? out.syncedAt
        if other.hrSyncedAt != nil { out.hrSyncedAt = other.hrSyncedAt }
        return out
    }
}
