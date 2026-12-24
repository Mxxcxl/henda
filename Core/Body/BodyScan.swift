import Foundation

// Körperanalysen einer Waage (Bioimpedanz, Schätzwerte): Aufbau aus Wasser, Eiweiß, Fett und Knochen,
// bei Geräten mit Handgriff zusätzlich Muskeln und Fett je Arm, Bein und Rumpf.

public enum BodyZone: String, Codable, CaseIterable, Sendable, Identifiable {
    case armL, armR, rumpf, beinL, beinR

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .armL: return "Linker Arm"
        case .armR: return "Rechter Arm"
        case .rumpf: return "Rumpf"
        case .beinL: return "Linkes Bein"
        case .beinR: return "Rechtes Bein"
        }
    }
}

public enum ZoneRating: String, Codable, Sendable {
    case low, normal, high

    public var label: String {
        switch self {
        case .low: return "Niedrig"
        case .normal: return "Normal"
        case .high: return "Hoch"
        }
    }
}

/// Muskeln und Fett einer Körperzone; Prozent = Anteil am Richtwert der Waage (100 = genau der Richtwert).
public struct ZoneValue: Codable, Sendable, Equatable {
    public var muscleKg: Double?
    public var musclePct: Double?
    public var muscleStd: Double?
    public var muscleRating: ZoneRating?
    public var fatKg: Double?
    public var fatPct: Double?
    public var fatStd: Double?
    public var fatRating: ZoneRating?

    public init(muscleKg: Double? = nil, musclePct: Double? = nil, muscleStd: Double? = nil, muscleRating: ZoneRating? = nil,
                fatKg: Double? = nil, fatPct: Double? = nil, fatStd: Double? = nil, fatRating: ZoneRating? = nil) {
        self.muscleKg = muscleKg
        self.musclePct = musclePct
        self.muscleStd = muscleStd
        self.muscleRating = muscleRating
        self.fatKg = fatKg
        self.fatPct = fatPct
        self.fatStd = fatStd
        self.fatRating = fatRating
    }
}

public struct BodyScan: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var date: String
    public var time: String?
    public var source: String?
    public var weight: Double
    public var fatKg: Double?
    public var fatPct: Double?
    public var muscleKg: Double?
    public var skeletalKg: Double?
    public var leanKg: Double?
    public var waterKg: Double?
    public var proteinKg: Double?
    public var boneKg: Double?
    public var visceralFat: Double?
    public var bmr: Double?
    public var metabolicAge: Double?
    public var score: Double?
    public var segments: [String: ZoneValue]?

    public init(id: String, date: String, time: String? = nil, source: String? = nil, weight: Double, fatKg: Double? = nil,
                fatPct: Double? = nil, muscleKg: Double? = nil, skeletalKg: Double? = nil, leanKg: Double? = nil,
                waterKg: Double? = nil, proteinKg: Double? = nil, boneKg: Double? = nil, visceralFat: Double? = nil,
                bmr: Double? = nil, metabolicAge: Double? = nil, score: Double? = nil, segments: [String: ZoneValue]? = nil) {
        self.id = id
        self.date = date
        self.time = time
        self.source = source
        self.weight = weight
        self.fatKg = fatKg
        self.fatPct = fatPct
        self.muscleKg = muscleKg
        self.skeletalKg = skeletalKg
        self.leanKg = leanKg
        self.waterKg = waterKg
        self.proteinKg = proteinKg
        self.boneKg = boneKg
        self.visceralFat = visceralFat
        self.bmr = bmr
        self.metabolicAge = metabolicAge
        self.score = score
        self.segments = segments
    }

    public func zone(_ zone: BodyZone) -> ZoneValue? { segments?[zone.rawValue] }

    /// Mit Armen, Beinen und Rumpf gemessen (nicht nur über die Füße).
    public var hasZones: Bool { BodyZone.allCases.contains { self.zone($0) != nil } }

    public var isValid: Bool { weight.isFinite && weight > 0 && DayKey.date(from: date) != nil }

    /// Neueste zuerst nach Datum und Uhrzeit sortieren, unbrauchbare Einträge weg.
    public static func sorted(_ scans: [BodyScan]) -> [BodyScan] {
        scans.filter(\.isValid).sorted { ($0.date, $0.time ?? "") < ($1.date, $1.time ?? "") }
    }

    /// Zusammenführen nach ID: neuere Datei gewinnt.
    public static func merged(_ old: [BodyScan], _ new: [BodyScan]) -> [BodyScan] {
        var byID: [String: BodyScan] = [:]
        for scan in old + new { byID[scan.id] = scan }
        return sorted(Array(byID.values))
    }
}

/// Schichten des Körperaufbaus (für die Ansicht „Aufbau“).
public enum BodyLayer: Int, CaseIterable, Sendable, Identifiable {
    case water, protein, fat, bone

    public var id: Int { rawValue }

    public var label: String {
        switch self {
        case .water: return "Wasser"
        case .protein: return "Eiweiß"
        case .fat: return "Fett"
        case .bone: return "Knochen"
        }
    }

    public var hex: String {
        switch self {
        case .water: return "#2f8dff"
        case .protein: return "#ff7a59"
        case .fat: return "#f5c542"
        case .bone: return "#dfe3ea"
        }
    }

    public var text: String {
        switch self {
        case .water: return "Steckt in Blut, Muskeln und Organen. Viel Muskulatur heißt auch viel Wasser."
        case .protein: return "Baustoff von Muskeln, Haut und Organen. Kommt aus dem Essen."
        case .fat: return "Energiespeicher und Schutz für die Organe. Ganz ohne geht es nicht."
        case .bone: return "Mineralien im Skelett. Krafttraining, Calcium und Vitamin D halten sie stabil."
        }
    }

    public func kg(in scan: BodyScan) -> Double? {
        switch self {
        case .water: return scan.waterKg
        case .protein: return scan.proteinKg
        case .fat: return scan.fatKg
        case .bone: return scan.boneKg
        }
    }
}

/// Einordnung mit Quelle – für Skalen mit Normalbereich.
public struct NormalRange: Sendable, Equatable {
    public var lower: Double?
    public var upper: Double?
    /// Woher der Bereich kommt („dein Bereich der letzten 30 Tage“, „Labor“).
    public var source: String

    public init(lower: Double?, upper: Double?, source: String) {
        self.lower = lower
        self.upper = upper
        self.source = source
    }

    public func state(_ value: Double) -> BandState {
        if let lower, value < lower { return .below }
        if let upper, value > upper { return .above }
        return .inRange
    }
}

public enum BodyNorms {
    /// Mittlerer Sauerstoff der Nacht bei Gesunden: 96,5 ± 1,5 %, über 60 Jahre 95,1 ± 2,0 % (Gries und Brooks, Chest 1996, doi 10.1378/chest.110.6.1489).
    /// Fester Wert statt eigener Vorgeschichte: Wer dauerhaft zu niedrig liegt, soll nicht mit sich selbst verglichen „normal“ sein.
    public static func nightOxygen(age: Int?) -> NormalRange {
        (age ?? 40) > 60 ? NormalRange(lower: 92, upper: nil, source: "Gesunde über 60: im Mittel 95 % (Gries 1996)")
                         : NormalRange(lower: 94, upper: nil, source: "Gesunde: im Mittel 96,5 % (Gries 1996)")
    }

    /// Körperfett in Prozent nach Alter und Geschlecht (Gallagher et al., Am J Clin Nutr 2000; Richtwerte Europäer).
    public static func bodyFat(sex: BiologicalSex, age: Int?) -> NormalRange? {
        guard let age, age >= 18 else { return nil }
        let row = age < 40 ? 0 : age < 60 ? 1 : 2
        let table: [(Double, Double)]
        switch sex {
        case .male: table = [(8, 20), (11, 22), (13, 25)]
        case .female: table = [(21, 33), (23, 34), (24, 36)]
        default: return nil
        }
        return NormalRange(lower: table[row].0, upper: table[row].1, source: "Richtwert für Alter und Geschlecht (Gallagher 2000)")
    }

    /// Gewicht, das einem BMI von 18,5 bis 25 entspricht (WHO).
    public static func weight(heightCm: Double?) -> NormalRange? {
        guard let heightCm, heightCm > 100 else { return nil }
        let m = heightCm / 100
        return NormalRange(lower: 18.5 * m * m, upper: 25 * m * m, source: "BMI 18,5 bis 25 (WHO)")
    }

    /// Bauchfett-Stufe der Waage: 1–9 unauffällig, ab 10 erhöht (Herstellerangabe).
    public static let visceral = NormalRange(lower: 1, upper: 9, source: "Skala der Waage")

    /// Schlafdauer in Minuten für Erwachsene (National Sleep Foundation 2015).
    public static func sleep(age: Int?) -> NormalRange {
        let upper: Double = (age ?? 30) >= 65 ? 8 : 9
        return NormalRange(lower: 7 * 60, upper: upper * 60, source: "Empfehlung für Erwachsene: 7 bis \(Int(upper)) Stunden (National Sleep Foundation)")
    }
}
