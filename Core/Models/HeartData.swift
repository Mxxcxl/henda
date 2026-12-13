import Foundation

// MARK: - Herz-Mitteilungen der Apple Watch

public enum HeartEventKind: String, Codable, CaseIterable, Sendable {
    case irregularRhythm
    case highHeartRate
    case lowHeartRate
    case lowCardioFitness

    public func label(_ language: PulseLanguage) -> String {
        let de = language == .de
        switch self {
        case .irregularRhythm: return de ? "Unregelmäßiger Herzrhythmus" : "Irregular rhythm"
        case .highHeartRate: return de ? "Hohe Herzfrequenz" : "High heart rate"
        case .lowHeartRate: return de ? "Niedrige Herzfrequenz" : "Low heart rate"
        case .lowCardioFitness: return de ? "Niedrige Cardiofitness" : "Low cardio fitness"
        }
    }
}

public struct HeartEvent: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var kind: HeartEventKind
    public var start: Date
    public var end: Date
    /// Schwelle der Mitteilung (z. B. 120 S/min), falls die Uhr sie mitliefert.
    public var threshold: Double?

    public init(id: String, kind: HeartEventKind, start: Date, end: Date, threshold: Double? = nil) {
        self.id = id
        self.kind = kind
        self.start = start
        self.end = end
        self.threshold = threshold
    }
}

// MARK: - EKG

/// Einstufung der EKG-App (entspricht HKElectrocardiogram.Classification).
public enum ECGClassification: String, Codable, CaseIterable, Sendable {
    case sinusRhythm
    case atrialFibrillation
    case inconclusiveLowHeartRate
    case inconclusiveHighHeartRate
    case inconclusivePoorReading
    case inconclusiveOther
    case unrecognized
    case notSet

    public var isInconclusive: Bool {
        switch self {
        case .inconclusiveLowHeartRate, .inconclusiveHighHeartRate, .inconclusivePoorReading, .inconclusiveOther, .unrecognized:
            return true
        default:
            return false
        }
    }

    public func label(_ language: PulseLanguage) -> String {
        let de = language == .de
        switch self {
        case .sinusRhythm: return de ? "Sinusrhythmus" : "Sinus rhythm"
        case .atrialFibrillation: return de ? "Vorhofflimmern" : "Atrial fibrillation"
        case .inconclusiveLowHeartRate: return de ? "Uneindeutig (niedriger Puls)" : "Inconclusive (low heart rate)"
        case .inconclusiveHighHeartRate: return de ? "Uneindeutig (hoher Puls)" : "Inconclusive (high heart rate)"
        case .inconclusivePoorReading: return de ? "Uneindeutig (schlechte Aufnahme)" : "Inconclusive (poor recording)"
        case .inconclusiveOther: return de ? "Uneindeutig" : "Inconclusive"
        case .unrecognized: return de ? "Nicht erkannt" : "Unrecognized"
        case .notSet: return de ? "Keine Einstufung" : "Not classified"
        }
    }
}

public struct ECGRecord: Codable, Hashable, Sendable, Identifiable {
    /// UUID des Samples in Apple Health (zum Nachladen der Kurve).
    public var id: String
    public var date: Date
    public var classification: ECGClassification
    public var averageHR: Double?
    public var symptomsReported: Bool

    public init(id: String, date: Date, classification: ECGClassification, averageHR: Double? = nil, symptomsReported: Bool = false) {
        self.id = id
        self.date = date
        self.classification = classification
        self.averageHR = averageHR
        self.symptomsReported = symptomsReported
    }
}

// MARK: - HRV-Art

/// Fitbit/Google liefert RMSSD, Apple SDNN. Beide Werte sind NICHT
/// austauschbar (SDNN ist meist deutlich anders skaliert). Jede Auswertung
/// nutzt deshalb durchgehend eine Art und deren eigene Baseline.
public enum HRVKind: String, Codable, Sendable {
    case rmssd
    case sdnn

    public var label: String {
        switch self {
        case .rmssd: return "RMSSD"
        case .sdnn: return "SDNN"
        }
    }

    public func value(_ record: DayRecord) -> Double? {
        switch self {
        case .rmssd: return record.hrvRmssd
        case .sdnn: return record.hrvSdnn
        }
    }

    /// RMSSD, wenn der Tag einen RMSSD-Wert hat; sonst SDNN, falls vorhanden.
    public static func preferred(for record: DayRecord) -> HRVKind? {
        if record.hrvRmssd != nil { return .rmssd }
        if record.hrvSdnn != nil { return .sdnn }
        return nil
    }

    /// Für Verläufe: RMSSD, sobald irgendein Tag im Fenster RMSSD hat, sonst SDNN.
    public static func preferred(for records: [DayRecord]) -> HRVKind {
        if records.contains(where: { $0.hrvRmssd != nil }) { return .rmssd }
        if records.contains(where: { $0.hrvSdnn != nil }) { return .sdnn }
        return .rmssd
    }
}
