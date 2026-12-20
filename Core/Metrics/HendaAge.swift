import Foundation

// Henda-Alter (Schätzung): Gompertz-Ansatz mit 9 Lebensstil-Werten.
//
//   Alter = Kalenderalter + Σ wᵢ · 10 · ln(HRᵢ)
//
// HRᵢ = relatives Sterberisiko (Hazard Ratio) des Werts i gegenüber einer Schwelle mit HR = 1.
// 10 · ln(HR) entspricht dem Gompertz-Gesetz (Sterberisiko verdoppelt sich etwa alle 7 Jahre).
// Die Gewichte wᵢ < 1 tragen der Überlappung der Werte Rechnung (wer viel geht, hat meist auch
// mehr VO₂max). Sie sind an vier Kalibrierpunkten geschätzt (siehe `calibration`) – 9 Gewichte aus
// 4 Punkten sind unterbestimmt, deshalb ist das Ergebnis ausdrücklich eine Schätzung.
//
// Effektgrößen – geprüft gegen die Studienlage (Stand der Recherche, keine eigene Studie):
// • Schlafregelmäßigkeit: Windred et al. 2024 (UK Biobank): unterstes vs. mittleres SRI-Quintil HR ≈ 1,5
//   → +1,4 % je Prozentpunkt unter 70; darüber kleiner Bonus (−0,7 %/Punkt bis 90). Henda misst die
//   Regelmäßigkeit nur näherungsweise (Überlappung der Schlafzeiten, kein echter SRI).
// • Schlafdauer: Cappuccio et al. 2010: kurzer Schlaf HR 1,12 → +12 % je Stunde unter 7 h (max. 3 h).
//   Langer Schlaf (> 9 h) zeigt dort HR 1,30, ist aber stark durch Krankheit verzerrt → wie gewünscht neutral.
// • Ausdauer Zonen 1–3 (40–80 % HFR): Arem et al. 2015: HR 0,80 (75–150 min), 0,69 (150–300), 0,63
//   (300–450), 0,61 (450–750) gegenüber 0 min → angenähert als −0,134 · ln((min+20)/(Schwelle+20)),
//   gedeckelt bei 600 min. Schwelle 100 min/Woche, ab 50 Jahren gleitend bis 70 min (ab 65).
// • Zonen 4–5 (80–100 % HFR): Gebel et al. 2015: zusätzlicher Nutzen intensiver Anteile ≈ 9–13 %
//   → −0,10 · ln((min+5)/(Schwelle+5)), gedeckelt bei 60 min. Schwelle 10 min, ab 65 Jahren 7 min.
// • Kraft: Momma et al. 2022: 30–60 min/Woche ≈ 10–20 % geringeres Risiko → 0 min = HR 1,18,
//   ab 40 min HR 1, kein weiterer Bonus (Deckel 120 min; darüber zeigt die Studie eher J-Kurve).
// • Schritte: Paluch et al. 2022: ~3.600 → ~7.800 Schritte HR 0,60 (≈ −11 % je 1.000), Plateau ab
//   8–10 k (ab 60 J. 6–8 k). Banach et al. 2023 nennen −15 % je 1.000. Die Vorgabe „−23 % je 1.000“
//   war zu hoch – Henda nutzt −12 % je 1.000 unter der Schwelle und −8 % gesamt im Plateau (8–10 k).
// • VO₂max: Kodama et al. 2009: −13 % je +1 MET (3,5 ml/kg/min) – übernommen. Begrenzt auf −5…+4 MET.
// • Ruhepuls: Zhang et al. 2016: +9 % je +10 bpm – übernommen; unter dem Ziel kein Bonus.
// • Magermasse: Jayedi et al. 2022: +11 % je +10 Prozentpunkte Körperfett – übernommen. Ziel bei 30 J.
//   20 % Fett (M) / 33 % (F); Annahme Henda: +0,1 Punkte je Jahr über 30 (nicht aus der Vorlage).
//   Bonus höchstens 5 Punkte unter dem Ziel. Fehlt der Wert, zählt er 0.

/// Eingangswerte (Durchschnitte über einen Zeitraum). nil = fehlt (zählt dann mit HR = 1).
public struct HendaAgeInputs: Sendable, Equatable {
    /// Schlafregelmäßigkeit 0–100 %.
    public var regularity: Double?
    /// Schlafdauer in Stunden pro Nacht.
    public var sleepHours: Double?
    /// Minuten pro Woche in 40–80 % der Herzfrequenzreserve.
    public var zone13Minutes: Double?
    /// Minuten pro Woche in 80–100 % der Herzfrequenzreserve.
    public var zone45Minutes: Double?
    /// Krafttraining Minuten pro Woche.
    public var strengthMinutes: Double?
    public var steps: Double?
    public var vo2max: Double?
    public var restingHR: Double?
    /// Magermasse in % (100 − Körperfett).
    public var leanPercent: Double?

    public init(regularity: Double? = nil, sleepHours: Double? = nil, zone13Minutes: Double? = nil, zone45Minutes: Double? = nil,
                strengthMinutes: Double? = nil, steps: Double? = nil, vo2max: Double? = nil, restingHR: Double? = nil,
                leanPercent: Double? = nil) {
        self.regularity = regularity
        self.sleepHours = sleepHours
        self.zone13Minutes = zone13Minutes
        self.zone45Minutes = zone45Minutes
        self.strengthMinutes = strengthMinutes
        self.steps = steps
        self.vo2max = vo2max
        self.restingHR = restingHR
        self.leanPercent = leanPercent
    }
}

public enum HendaAgeFactorKey: String, CaseIterable, Sendable {
    case regularity, sleepDuration, zone13, zone45, strength, steps, vo2max, restingHR, lean
}

public struct HendaAgeFactor: Sendable, Identifiable, Equatable {
    public let key: HendaAgeFactorKey
    public let label: String
    public let valueText: String
    public let targetText: String
    public let hazardRatio: Double
    public let weight: Double
    /// Beitrag in Jahren (wᵢ · 10 · ln HRᵢ); negativ = jünger.
    public let years: Double
    public let available: Bool
    public let tip: String
    public var source: String { HendaAge.source(key) }

    public var id: String { key.rawValue }
}

public struct HendaAgeResult: Sendable, Equatable {
    public let chronoAge: Double
    /// Ungerundetes Ergebnis.
    public let rawAge: Double
    /// Angezeigtes Alter (nie unter 18).
    public let displayAge: Double
    public let factors: [HendaAgeFactor]

    public var deltaYears: Double { rawAge - chronoAge }
    public var availableCount: Int { factors.filter(\.available).count }
    public var missing: [HendaAgeFactor] { factors.filter { !$0.available } }
}

public enum HendaAge {
    public static let displayFloor = 18.0
    public static let gompertzScale = 10.0

    /// Gewichte, an den 4 Kalibrierpunkten angepasst (Abweichung ≤ 0,2 Jahre, siehe Selbsttest).
    public static let weights: [HendaAgeFactorKey: Double] = [
        .regularity: 0.30, .sleepDuration: 0.50, .zone13: 0.70, .zone45: 0.20, .strength: 0.40,
        .steps: 0.95, .vo2max: 0.45, .restingHR: 0.45, .lean: 0.60,
    ]

    /// VO₂max-Referenz (ml/kg/min) mit HR = 1, je Alter: (Frauen, Männer).
    static let vo2Table: [(age: Double, female: Double, male: Double)] = [
        (20, 40, 46), (25, 40, 46), (30, 38, 44), (35, 36, 42), (40, 34, 40), (45, 32, 37), (50, 30, 36), (55, 29, 34),
        (60, 27, 32), (65, 26, 30), (70, 25, 29), (75, 23, 27), (80, 22, 26), (85, 21, 25), (90, 20, 23), (95, 19, 22),
        (100, 18, 21),
    ]

    public static func vo2Reference(age: Double, sex: BiologicalSex) -> Double {
        let a = Stats.clamp(age, 20, 100)
        func value(_ row: (age: Double, female: Double, male: Double)) -> Double {
            switch sex {
            case .male: return row.male
            case .female: return row.female
            case .unspecified: return (row.male + row.female) / 2
            }
        }
        for i in 0..<(vo2Table.count - 1) where a >= vo2Table[i].age && a <= vo2Table[i + 1].age {
            let lo = vo2Table[i], hi = vo2Table[i + 1]
            let t = (a - lo.age) / (hi.age - lo.age)
            return value(lo) + t * (value(hi) - value(lo))
        }
        return value(vo2Table[vo2Table.count - 1])
    }

    /// Gleitender Übergang zwischen jungem und altem Schwellenwert (50 → 65 Jahre).
    static func ageBlend(_ age: Double, young: Double, old: Double) -> Double {
        let t = Stats.clamp((age - 50) / 15, 0, 1)
        return young + t * (old - young)
    }

    public static func zone13Target(age: Double) -> Double { ageBlend(age, young: 100, old: 70) }
    public static func zone45Target(age: Double) -> Double { ageBlend(age, young: 10, old: 7) }
    public static func stepsTarget(age: Double) -> Double { ageBlend(age, young: 8000, old: 5600) }
    public static func restingHRTarget(sex: BiologicalSex) -> Double { sex == .female ? 64 : sex == .male ? 60 : 62 }
    public static func fatTarget(age: Double, sex: BiologicalSex) -> Double {
        let base: Double = sex == .female ? 33 : sex == .male ? 20 : 26.5
        return base + 0.1 * max(0, age - 30)
    }

    /// ln(HR) eines Werts. 0 bei fehlendem Wert.
    public static func lnHR(_ key: HendaAgeFactorKey, inputs: HendaAgeInputs, age: Double, sex: BiologicalSex) -> Double? {
        switch key {
        case .regularity:
            guard let r = inputs.regularity else { return nil }
            if r < 70 { return 0.0142 * (70 - max(r, 30)) }
            return -0.007 * (min(r, 90) - 70)
        case .sleepDuration:
            guard let h = inputs.sleepHours else { return nil }
            return h < 7 ? log(1.12) * min(7 - h, 3) : 0
        case .zone13:
            guard let m = inputs.zone13Minutes else { return nil }
            return -0.134 * log((min(max(m, 0), 600) + 20) / (zone13Target(age: age) + 20))
        case .zone45:
            guard let v = inputs.zone45Minutes else { return nil }
            return -0.10 * log((min(max(v, 0), 60) + 5) / (zone45Target(age: age) + 5))
        case .strength:
            guard let s = inputs.strengthMinutes else { return nil }
            let capped = min(max(s, 0), 120)
            return capped < 40 ? log(1 / 0.85) * (40 - capped) / 40 : 0
        case .steps:
            guard let n = inputs.steps else { return nil }
            let target = stepsTarget(age: age)
            let x = max(n, 2000)
            if x < target { return -log(0.88) * (target - x) / 1000 }
            return log(0.92) * min(x - target, 2000) / 2000
        case .vo2max:
            guard let v = inputs.vo2max else { return nil }
            let mets = Stats.clamp((v - vo2Reference(age: age, sex: sex)) / 3.5, -5, 4)
            return log(0.87) * mets
        case .restingHR:
            guard let r = inputs.restingHR else { return nil }
            let target = restingHRTarget(sex: sex)
            return r > target ? log(1.09) * (r - target) / 10 : 0
        case .lean:
            guard let lean = inputs.leanPercent else { return nil }
            let fat = 100 - lean
            return log(1.11) * max(fat - fatTarget(age: age, sex: sex), -5) / 10
        }
    }

    public static func compute(chronoAge: Double, sex: BiologicalSex, inputs: HendaAgeInputs) -> HendaAgeResult {
        var factors: [HendaAgeFactor] = []
        var sum = 0.0
        for key in HendaAgeFactorKey.allCases {
            let ln = lnHR(key, inputs: inputs, age: chronoAge, sex: sex)
            let w = weights[key] ?? 0
            let years = w * gompertzScale * (ln ?? 0)
            sum += years
            factors.append(HendaAgeFactor(
                key: key, label: label(key), valueText: valueText(key, inputs: inputs),
                targetText: targetText(key, age: chronoAge, sex: sex), hazardRatio: exp(ln ?? 0), weight: w,
                years: years, available: ln != nil, tip: tip(key)
            ))
        }
        let raw = chronoAge + sum
        return HendaAgeResult(chronoAge: chronoAge, rawAge: raw, displayAge: max(displayFloor, raw), factors: factors)
    }

    /// Alterungstempo: Henda-Alter in einem halben Jahr mit den Werten der letzten 30 Tage, verglichen mit heute.
    /// 1,0 = ein Jahr pro Jahr; < 1 langsamer, > 1 schneller. Begrenzt auf −1…3.
    public static func pace(chronoAge: Double, sex: BiologicalSex, current: HendaAgeInputs, recent: HendaAgeInputs) -> Double {
        let now = compute(chronoAge: chronoAge, sex: sex, inputs: current).rawAge
        let projected = compute(chronoAge: chronoAge + 0.5, sex: sex, inputs: recent).rawAge
        return Stats.clamp((projected - now) / 0.5, -1, 3)
    }

    // MARK: - Texte

    public static func label(_ key: HendaAgeFactorKey) -> String {
        switch key {
        case .regularity: return "Schlafregelmäßigkeit"
        case .sleepDuration: return "Schlafdauer"
        case .zone13: return "Ausdauer (Zonen 1–3)"
        case .zone45: return "Intensiv (Zonen 4–5)"
        case .strength: return "Krafttraining"
        case .steps: return "Schritte"
        case .vo2max: return "VO₂max"
        case .restingHR: return "Ruhepuls"
        case .lean: return "Magermasse"
        }
    }

    static func valueText(_ key: HendaAgeFactorKey, inputs: HendaAgeInputs) -> String {
        func f(_ v: Double?, _ digits: Int, _ unit: String) -> String {
            guard let v else { return "fehlt" }
            return "\(BodyFormat.de(v, digits)) \(unit)".trimmingCharacters(in: .whitespaces)
        }
        switch key {
        case .regularity: return f(inputs.regularity, 0, "%")
        case .sleepDuration: return f(inputs.sleepHours, 1, "h")
        case .zone13: return f(inputs.zone13Minutes, 0, "min/Woche")
        case .zone45: return f(inputs.zone45Minutes, 0, "min/Woche")
        case .strength: return f(inputs.strengthMinutes, 0, "min/Woche")
        case .steps: return f(inputs.steps, 0, "pro Tag")
        case .vo2max: return f(inputs.vo2max, 1, "ml/kg/min")
        case .restingHR: return f(inputs.restingHR, 0, "bpm")
        case .lean: return f(inputs.leanPercent, 1, "%")
        }
    }

    static func targetText(_ key: HendaAgeFactorKey, age: Double, sex: BiologicalSex) -> String {
        switch key {
        case .regularity: return "≥ 70 %"
        case .sleepDuration: return "7–9 h"
        case .zone13: return "≥ \(BodyFormat.de(zone13Target(age: age), 0)) min"
        case .zone45: return "≥ \(BodyFormat.de(zone45Target(age: age), 0)) min"
        case .strength: return "≥ 40 min"
        case .steps: return "≥ \(BodyFormat.de(stepsTarget(age: age), 0))"
        case .vo2max: return "≥ \(BodyFormat.de(vo2Reference(age: age, sex: sex), 1))"
        case .restingHR: return "< \(BodyFormat.de(restingHRTarget(sex: sex), 0)) bpm"
        case .lean: return "≥ \(BodyFormat.de(100 - fatTarget(age: age, sex: sex), 0)) %"
        }
    }

    /// Studiengrundlage je Wert (kurz, für die Detailansicht).
    public static func source(_ key: HendaAgeFactorKey) -> String {
        switch key {
        case .regularity: return "Windred et al. 2024 (UK Biobank, ~60.000 Personen): unregelmäßigster vs. mittlerer Schlaf ≈ 1,5-faches Sterberisiko."
        case .sleepDuration: return "Cappuccio et al. 2010 (Meta-Analyse, 1,4 Mio. Personen): kurzer Schlaf ≈ +12 % Risiko."
        case .zone13: return "Arem et al. 2015 (661.000 Personen): 150–300 min/Woche ≈ −31 %, Plateau ab ~450 min."
        case .zone45: return "Gebel et al. 2015: ein Anteil intensiver Bewegung senkt das Risiko zusätzlich um ~9–13 %."
        case .strength: return "Momma et al. 2022 (Meta-Analyse): 30–60 min Kraft/Woche ≈ −10–20 %."
        case .steps: return "Paluch et al. 2022 (Lancet Public Health): Plateau bei 8–10 k (ab 60 J.: 6–8 k); Henda rechnet −12 % je 1.000 darunter."
        case .vo2max: return "Kodama et al. 2009 (JAMA, Meta-Analyse): je +1 MET Fitness −13 % Sterberisiko."
        case .restingHR: return "Zhang et al. 2016 (CMAJ, Meta-Analyse): je +10 Schläge/min +9 %."
        case .lean: return "Jayedi et al. 2022 (Meta-Analyse): je +10 Prozentpunkte Körperfett +11 %."
        }
    }

    static func tip(_ key: HendaAgeFactorKey) -> String {
        switch key {
        case .regularity: return "Jeden Tag zur gleichen Zeit ins Bett und aufstehen – auch am Wochenende (±30 min)."
        case .sleepDuration: return "7–9 Stunden Schlafgelegenheit einplanen; Schlafplaner nutzen."
        case .zone13: return "Zügiges Gehen, lockeres Radfahren oder Joggen, bei dem du noch sprechen kannst."
        case .zone45: return "Ein- bis zweimal pro Woche kurze, harte Intervalle (z. B. 4×4 min)."
        case .strength: return "Zwei Ganzkörper-Einheiten à 20–30 min pro Woche reichen."
        case .steps: return "Wege zu Fuß, Treppe statt Aufzug, kurze Runden nach dem Essen."
        case .vo2max: return "Steigt am stärksten durch Intervalle plus regelmäßige Ausdauer."
        case .restingHR: return "Sinkt mit Ausdauertraining, gutem Schlaf und weniger Alkohol."
        case .lean: return "Krafttraining plus ausreichend Eiweiß; Körperfett per Waage eintragen."
        }
    }

    // MARK: - Kalibrierung

    /// Die vier Kalibrierpunkte (alle 30 Jahre alt) aus der Vorlage des Nutzers.
    public static let calibration: [(name: String, sex: BiologicalSex, inputs: HendaAgeInputs, expected: Double)] = [
        ("Mann, US-Schnitt", .male, HendaAgeInputs(regularity: 65, sleepHours: 6.35, zone13Minutes: 69, zone45Minutes: 0, strengthMinutes: 0,
                                                    steps: 5200, vo2max: 42.4, restingHR: 67, leanPercent: 73.9), 6.0),
        ("Mann, WHOOP-Median", .male, HendaAgeInputs(regularity: 67, sleepHours: 7.0, zone13Minutes: 141, zone45Minutes: 6, strengthMinutes: 46,
                                                      steps: 10900, vo2max: 46.8, restingHR: 58, leanPercent: 81), -1.6),
        ("Frau, US-Schnitt", .female, HendaAgeInputs(regularity: 65, sleepHours: 6.35, zone13Minutes: 46, zone45Minutes: 0, strengthMinutes: 0,
                                                      steps: 5000, vo2max: 30.2, restingHR: 72, leanPercent: 62.2), 7.5),
        ("Frau, WHOOP-Median", .female, HendaAgeInputs(regularity: 68, sleepHours: 7.3, zone13Minutes: 124, zone45Minutes: 7, strengthMinutes: 56,
                                                        steps: 11500, vo2max: 40.0, restingHR: 63, leanPercent: 73), -1.6),
    ]

    // MARK: - Pulszonen aus Minutenwerten

    /// Minuten in 40–80 % und ≥ 80 % der Herzfrequenzreserve (1 Sample = 1 Minute).
    public static func zoneMinutes(samples: [HRSample], restingHR: Double, maxHR: Double) -> (z13: Double, z45: Double) {
        let reserve = maxHR - restingHR
        guard reserve > 20 else { return (0, 0) }
        var z13 = 0.0, z45 = 0.0
        for s in samples {
            let fraction = (s.bpm - restingHR) / reserve
            if fraction >= 0.8 { z45 += 1 } else if fraction >= 0.4 { z13 += 1 }
        }
        return (z13, z45)
    }

    /// Erkennt Krafttraining am Namen eines Workouts.
    public static func isStrength(_ name: String) -> Bool {
        let n = name.lowercased()
        return ["kraft", "strength", "weight", "gewicht", "functional", "hiit", "crossfit", "core", "hantel", "calisthenics"]
            .contains { n.contains($0) }
    }
}
