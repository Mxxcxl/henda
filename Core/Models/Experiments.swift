import Foundation

// Selbst-Experimente: Gene liefern nur Wahrscheinlichkeiten. Ob z. B. später
// Kaffee DEINEN Schlaf stört, zeigen deine eigenen Messwerte. Vergleich der
// Tage mit und ohne Gewohnheit (Welch-Standardfehler wie im Journal).

public enum ExperimentMetric: String, Sendable {
    case recovery, deepSleep, latency, hrDip, restingHR, symptom

    public func label(_ lang: PulseLanguage) -> String {
        let de = lang == .de
        switch self {
        case .recovery: return "Recovery"
        case .deepSleep: return de ? "Tiefschlaf" : "Deep sleep"
        case .latency: return de ? "Einschlafdauer" : "Sleep latency"
        case .hrDip: return de ? "Puls-Abfall nachts" : "Night HR dip"
        case .restingHR: return de ? "Ruhepuls" : "Resting HR"
        case .symptom: return de ? "Beschwerden" : "Symptoms"
        }
    }

    public var unit: String {
        switch self {
        case .recovery, .hrDip: return "%"
        case .deepSleep, .latency: return "min"
        case .restingHR: return "S/min"
        case .symptom: return "%"
        }
    }

    public var higherIsBetter: Bool {
        switch self {
        case .recovery, .deepSleep, .hrDip: return true
        case .latency, .restingHR, .symptom: return false
        }
    }
}

public struct ExperimentDefinition: Sendable, Identifiable {
    public let id: String
    public let title: String
    public let factor: JournalFactor
    public let metric: ExperimentMetric
    /// Für Symptome: welches Symptom gezählt wird.
    public let symptom: JournalFactor?
    public let question: String
    public let howTo: String
    /// Gen-Bezug (wird angezeigt, wenn die Variante passt).
    public let genes: String?
}

public enum ExperimentVerdict: Sendable, Equatable {
    case needMore(withDays: Int, withoutDays: Int)
    case noClearEffect
    case worse
    case better
}

public struct ExperimentResult: Sendable, Identifiable {
    public let definition: ExperimentDefinition
    public let withMean: Double?
    public let withoutMean: Double?
    public let withDays: Int
    public let withoutDays: Int
    public let verdict: ExperimentVerdict
    public var id: String { definition.id }
}

public enum ExperimentEngine {
    public static let minDays = 5

    public static let library: [ExperimentDefinition] = [
        ExperimentDefinition(id: "caffeine", title: "Koffein spät", factor: .lateCaffeine, metric: .deepSleep, symptom: nil,
                             question: "Kostet dich Kaffee am Nachmittag Tiefschlaf?",
                             howTo: "Zwei Wochen lang an manchen Tagen nach 14 Uhr Kaffee trinken, an anderen nicht – im Journal „Koffein spät“ abhaken.",
                             genes: "CYP1A2"),
        ExperimentDefinition(id: "alcohol", title: "Alkohol", factor: .alcohol, metric: .hrDip, symptom: nil,
                             question: "Wie stark dämpft Alkohol deinen nächtlichen Puls-Abfall?",
                             howTo: "Tage mit Alkohol im Journal abhaken. Schon 1–2 Gläser zeigen sich oft am Puls.",
                             genes: "ALDH2"),
        ExperimentDefinition(id: "lateWorkout", title: "Spätes Training", factor: .lateWorkout, metric: .recovery, symptom: nil,
                             question: "Schläfst du nach Training am Abend schlechter?",
                             howTo: "„Spätes Training“ abhaken, wenn die Einheit nach 19 Uhr endet.",
                             genes: nil),
        ExperimentDefinition(id: "lateMeal", title: "Spätes Essen", factor: .lateMeal, metric: .hrDip, symptom: nil,
                             question: "Bleibt dein Puls nach spätem Essen nachts höher?",
                             howTo: "„Spätes Essen“ abhaken, wenn die letzte große Mahlzeit weniger als 3 Stunden vor dem Schlafen war.",
                             genes: nil),
        ExperimentDefinition(id: "morningLight", title: "Morgenlicht", factor: .morningLight, metric: .latency, symptom: nil,
                             question: "Schläfst du schneller ein, wenn du morgens draußen Licht tankst?",
                             howTo: "An manchen Tagen 10–20 Minuten früh draußen sein, „Morgenlicht“ abhaken.",
                             genes: "CLOCK"),
        ExperimentDefinition(id: "screen", title: "Bildschirm im Bett", factor: .screenBeforeBed, metric: .latency, symptom: nil,
                             question: "Verzögert das Handy im Bett dein Einschlafen?",
                             howTo: "„Bildschirm vor dem Schlaf“ abhaken, wenn du in der letzten Stunde am Handy warst.",
                             genes: nil),
        ExperimentDefinition(id: "dairy", title: "Milch", factor: .dairy, metric: .symptom, symptom: .bloating,
                             question: "Bekommst du an Tagen mit Milchprodukten öfter einen Blähbauch?",
                             howTo: "Milchprodukte (oder Einträge in der Ernährung) abhaken und abends „Blähbauch“ ehrlich eintragen.",
                             genes: "LCT"),
        ExperimentDefinition(id: "sauna", title: "Sauna", factor: .sauna, metric: .deepSleep, symptom: nil,
                             question: "Bringt dir Sauna am Abend mehr Tiefschlaf?",
                             howTo: "Sauna-Tage abhaken.",
                             genes: nil),
    ]

    /// `values`: Messwert je Aufwachtag (für Schlaf-Metriken) bzw. je Tag (Symptome).
    /// Gezählt werden nur Tage mit mindestens einem Journal-Eintrag.
    public static func evaluate(_ def: ExperimentDefinition, entries: [String: JournalEntry], values: [String: Double]) -> ExperimentResult {
        var with: [Double] = []
        var without: [Double] = []
        for (day, entry) in entries where !entry.factors.isEmpty {
            let has = entry.factors.contains(def.factor)
            let value: Double?
            if def.metric == .symptom, let symptom = def.symptom {
                value = entry.factors.contains(symptom) ? 100 : 0
            } else {
                value = values[DayKey.addDays(day, 1)]
            }
            guard let value else { continue }
            if has { with.append(value) } else { without.append(value) }
        }
        guard with.count >= minDays, without.count >= minDays else {
            return ExperimentResult(definition: def, withMean: with.isEmpty ? nil : Stats.mean(with),
                                    withoutMean: without.isEmpty ? nil : Stats.mean(without),
                                    withDays: with.count, withoutDays: without.count,
                                    verdict: .needMore(withDays: with.count, withoutDays: without.count))
        }
        let mw = Stats.mean(with), mo = Stats.mean(without)
        let se = sqrt(pow(Stats.standardDeviation(with), 2) / Double(with.count) + pow(Stats.standardDeviation(without), 2) / Double(without.count))
        let diff = mw - mo
        let verdict: ExperimentVerdict
        if abs(diff) <= 2 * max(se, 0.0001) {
            verdict = .noClearEffect
        } else {
            verdict = (diff > 0) == def.metric.higherIsBetter ? .better : .worse
        }
        return ExperimentResult(definition: def, withMean: mw, withoutMean: mo, withDays: with.count, withoutDays: without.count, verdict: verdict)
    }
}
