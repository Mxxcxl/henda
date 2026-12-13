import Foundation

// Herz-Cockpit: führt Uhr-Werte (Ruhepuls, Gehpuls, Pulserholung, VO₂max,
// nächtlicher Puls-Abfall, EKG, Vorhofflimmern-Last, Meldungen), Blutwerte,
// Blutdruck und Gene zusammen. Bewertet wird gegen Normwerte bzw. deine eigene
// Basis – keine Diagnose.

public enum HeartRating: Int, Sendable, Comparable {
    case concern = 0, fair, good, excellent, unknown

    public static func < (a: HeartRating, b: HeartRating) -> Bool { a.rawValue < b.rawValue }

    public func label(_ lang: PulseLanguage) -> String {
        let de = lang == .de
        switch self {
        case .excellent: return de ? "Sehr gut" : "Excellent"
        case .good: return de ? "Gut" : "Good"
        case .fair: return de ? "Mittel" : "Fair"
        case .concern: return de ? "Auffällig" : "Concerning"
        case .unknown: return de ? "Keine Daten" : "No data"
        }
    }
}

public struct HeartMetric: Sendable, Identifiable {
    public let key: String
    public let title: String
    public let value: Double?
    public let valueText: String
    public let unit: String
    public let rating: HeartRating
    public let detail: String
    /// Verlauf der letzten Wochen (Tag, Wert).
    public let series: [TimedValue]
    public var id: String { key }
}

public struct HeartLever: Sendable, Identifiable {
    public let id: String
    public let title: String
    public let text: String
    public let evidence: DNAEvidence
}

public struct HeartReport: Sendable {
    public let metrics: [HeartMetric]
    public let ecgs: [ECGRecord]
    public let events: [HeartEvent]
    public let latestAfibBurden: Double?
    public let breathingNights: [TimedValue]
    /// Dringende Hinweise (z. B. Vorhofflimmern im EKG) – oben in Rot.
    public let alerts: [String]
    public let levers: [HeartLever]
    public let hasWatchData: Bool
}

public struct HeartInputs: Sendable {
    public var records: [DayRecord]          // chronologisch, z. B. 90 Tage
    public var nightDips: [String: Double]   // Aufwachtag → Puls-Abfall %
    public var age: Int
    public var sex: BiologicalSex
    public var labs: [String: LabEntry]
    public var genes: GeneProfile
    public var latestBP: (sys: Double, dia: Double)?
    public var now: Date

    public init(records: [DayRecord], nightDips: [String: Double] = [:], age: Int, sex: BiologicalSex,
                labs: [String: LabEntry] = [:], genes: GeneProfile = GeneProfile(), latestBP: (sys: Double, dia: Double)? = nil, now: Date = Date()) {
        self.records = records
        self.nightDips = nightDips
        self.age = age
        self.sex = sex
        self.labs = labs
        self.genes = genes
        self.latestBP = latestBP
        self.now = now
    }
}

public enum HeartEngine {
    public static func report(_ x: HeartInputs, language: PulseLanguage = .de) -> HeartReport {
        let de = language == .de
        var metrics: [HeartMetric] = []
        func series(_ value: (DayRecord) -> Double?) -> [TimedValue] {
            x.records.compactMap { r in
                guard let v = value(r), let d = DayKey.date(from: r.date) else { return nil }
                return TimedValue(t: d, v: v)
            }
        }
        func recent(_ s: [TimedValue], days: Int = 7) -> Double? {
            let cutoff = x.now.addingTimeInterval(-Double(days) * 86400)
            let values = s.filter { $0.t >= cutoff }.map(\.v)
            return values.isEmpty ? (s.last?.v) : Stats.mean(values)
        }

        // Ruhepuls
        let rhr = series { $0.restingHR }
        let rhrNow = recent(rhr)
        let rhrBase = rhr.count >= 14 ? Stats.mean(rhr.dropLast(7).suffix(30).map(\.v)) : nil
        var rhrDetail = de ? "Je 10 Schläge/min weniger Ruhepuls sinkt das Sterberisiko in Studien um rund 9 %." : "Each 10 bpm lower resting HR is linked to ~9 % lower mortality in studies."
        if let rhrNow, let rhrBase, abs(rhrNow - rhrBase) >= 3 {
            rhrDetail = (rhrNow > rhrBase
                ? (de ? String(format: "%.0f über deiner Basis – Erholung, Infekt, Alkohol oder Stress? ", rhrNow - rhrBase) : String(format: "%.0f above your baseline – recovery, infection, alcohol or stress? ", rhrNow - rhrBase))
                : (de ? String(format: "%.0f unter deiner Basis – gut. ", rhrBase - rhrNow) : String(format: "%.0f below your baseline – good. ", rhrBase - rhrNow))) + rhrDetail
        }
        metrics.append(HeartMetric(key: "rhr", title: de ? "Ruhepuls" : "Resting HR", value: rhrNow,
                                   valueText: rhrNow.map { String(format: "%.0f", $0) } ?? "–", unit: "S/min",
                                   rating: rhrNow.map { rateLower($0, [55, 65, 75]) } ?? .unknown, detail: rhrDetail, series: rhr))

        // Gehpuls (Apple Watch)
        let walk = series { $0.walkingHR }
        if !walk.isEmpty {
            let w = recent(walk)
            metrics.append(HeartMetric(key: "walk", title: de ? "Gehpuls" : "Walking HR", value: w,
                                       valueText: w.map { String(format: "%.0f", $0) } ?? "–", unit: "S/min",
                                       rating: w.map { rateLower($0, [90, 100, 110]) } ?? .unknown,
                                       detail: de ? "Puls beim normalen Gehen. Sinkt er über Wochen, wird dein Herz effizienter." : "Heart rate while walking. A falling trend means a more efficient heart.", series: walk))
        }

        // Pulserholung
        let hrr = series { $0.hrRecovery1Min }
        if !hrr.isEmpty {
            let h = recent(hrr, days: 30)
            metrics.append(HeartMetric(key: "hrr", title: de ? "Pulserholung (1 min)" : "HR recovery (1 min)", value: h,
                                       valueText: h.map { String(format: "%.0f", $0) } ?? "–", unit: de ? "S/min Abfall" : "bpm drop",
                                       rating: h.map { rateHigher($0, [30, 21, 13]) } ?? .unknown,
                                       detail: de ? "Wie schnell dein Puls 1 Minute nach dem Training fällt. 12 oder weniger gilt in Studien als ungünstig; Ausdauertraining verbessert den Wert." : "How fast your HR falls 1 minute after exercise. 12 or less is unfavourable in studies; endurance training improves it.", series: hrr))
        }

        // VO₂max
        let vo2 = series { $0.vo2max }
        let v = vo2.last?.v
        let norm = AgeNorms.vo2max(age: Double(x.age), sex: x.sex)
        var vo2Detail = de ? String(format: "Norm für dein Alter: %.0f. +3,5 ml/kg/min (1 MET) gehen in großen Studien mit rund 13 %% weniger Sterblichkeit einher.", norm) : String(format: "Norm for your age: %.0f. +3.5 ml/kg/min (1 MET) ≈ 13 %% lower mortality in large studies.", norm)
        if let v {
            vo2Detail = (de ? String(format: "Fitness-Alter %.0f. ", AgeNorms.fitnessAge(vo2max: v, sex: x.sex)) : String(format: "Fitness age %.0f. ", AgeNorms.fitnessAge(vo2max: v, sex: x.sex))) + vo2Detail
        }
        metrics.append(HeartMetric(key: "vo2", title: "VO₂max", value: v, valueText: v.map { String(format: "%.1f", $0) } ?? "–",
                                   unit: "ml/kg/min", rating: v.map { rateHigher($0 / max(norm, 1), [1.15, 1.0, 0.85]) } ?? .unknown,
                                   detail: vo2Detail, series: vo2))

        // Nächtlicher Puls-Abfall
        let dips: [TimedValue] = x.nightDips.compactMap { key, value in
            DayKey.date(from: key).map { TimedValue(t: $0, v: value) }
        }.sorted { $0.t < $1.t }
        if !dips.isEmpty {
            let d = recent(dips)
            metrics.append(HeartMetric(key: "dip", title: de ? "Puls-Abfall nachts" : "Night HR dip", value: d,
                                       valueText: d.map { String(format: "%.0f", $0) } ?? "–", unit: "%",
                                       rating: d.map { rateHigher($0, [15, 10, 5]) } ?? .unknown,
                                       detail: de ? "Gesund fällt der Puls nachts um 10 % oder mehr. Wenig Abfall zeigt oft Alkohol, spätes Essen, spätes Training oder einen Infekt." : "A healthy heart rate drops 10 % or more at night. A small dip often follows alcohol, late meals, late training or infection.", series: dips))
        }

        // HRV
        let hrv = series { $0.hrvRmssd }
        if let h = recent(hrv) {
            let isSDNN = x.records.last { $0.hrvRmssd != nil }?.hrvIsSDNN == true
            let base = hrv.count >= 14 ? Stats.mean(hrv.dropLast(7).suffix(30).map(\.v)) : nil
            let rating: HeartRating = base.map { h >= $0 * 1.05 ? .excellent : (h >= $0 * 0.95 ? .good : (h >= $0 * 0.85 ? .fair : .concern)) } ?? .unknown
            metrics.append(HeartMetric(key: "hrv", title: isSDNN ? "HRV (SDNN)" : "HRV (RMSSD)", value: h,
                                       valueText: String(format: "%.0f", h), unit: "ms", rating: rating,
                                       detail: de ? "Bewertet gegen deine eigene Basis – HRV-Werte zwischen Menschen sind kaum vergleichbar." : "Rated against your own baseline – HRV is hard to compare between people.", series: hrv))
        }

        // Blutdruck (manuell)
        if let bp = x.latestBP {
            let rating: HeartRating = bp.sys < 120 && bp.dia < 80 ? .excellent : (bp.sys < 130 && bp.dia < 85 ? .good : (bp.sys < 140 && bp.dia < 90 ? .fair : .concern))
            metrics.append(HeartMetric(key: "bp", title: de ? "Blutdruck" : "Blood pressure", value: bp.sys,
                                       valueText: String(format: "%.0f/%.0f", bp.sys, bp.dia), unit: "mmHg", rating: rating,
                                       detail: de ? "Unter 120/80 optimal, ab 140/90 Bluthochdruck. Morgens in Ruhe messen." : "Below 120/80 optimal, 140/90 and above is hypertension.", series: []))
        }

        // EKG, Meldungen, VHF-Last
        let ecgs = x.records.flatMap { $0.ecgs ?? [] }.sorted { $0.date > $1.date }
        let events = x.records.flatMap { $0.heartEvents ?? [] }.sorted { $0.date > $1.date }
        let afib = x.records.last { $0.afibBurden != nil }?.afibBurden
        let breathing = series { $0.breathingDisturbances }

        var alerts: [String] = []
        let recentAF = ecgs.filter { $0.classification == .atrialFibrillation && $0.date >= x.now.addingTimeInterval(-90 * 86400) }
        if !recentAF.isEmpty {
            alerts.append(de ? "EKG zeigt Vorhofflimmern (\(recentAF.count)× in 90 Tagen). Bitte ärztlich abklären lassen – auch ohne Beschwerden." : "ECG shows atrial fibrillation (\(recentAF.count)× in 90 days). Please see a doctor – even without symptoms.")
        }
        let irregular = events.filter { $0.kind == .irregularRhythm && $0.date >= x.now.addingTimeInterval(-90 * 86400) }
        if !irregular.isEmpty {
            alerts.append(de ? "\(irregular.count)× Meldung „unregelmäßiger Rhythmus“ in 90 Tagen – mit dem Arzt besprechen." : "\(irregular.count)× irregular rhythm notification in 90 days – talk to a doctor.")
        }
        if let afib, afib >= 1 {
            alerts.append(de ? String(format: "Vorhofflimmern-Last %.0f %% – Verlauf dem Arzt zeigen.", afib) : String(format: "AFib burden %.0f %% – show the trend to your doctor.", afib))
        }
        if let bp = x.latestBP, bp.sys >= 160 || bp.dia >= 100 {
            alerts.append(de ? "Blutdruck deutlich erhöht – zeitnah ärztlich kontrollieren." : "Blood pressure clearly high – get it checked soon.")
        }

        // Hebel – was du beeinflussen kannst, wichtigste zuerst.
        var levers: [HeartLever] = []
        func lever(_ id: String, _ ev: DNAEvidence, _ title: String, _ text: String) {
            levers.append(HeartLever(id: id, title: title, text: text, evidence: ev))
        }
        let lpa = x.labs["lpa"]?.value
        let ldl = x.labs["ldl"]?.value
        if let ldl, ldl >= 116 {
            lever("ldl", .strong, de ? "LDL senken" : "Lower LDL",
                  (lpa.map { $0 >= 50 } ?? false) || (x.genes.lpaVariant ?? false)
                  ? (de ? "Bei erhöhtem Lp(a) ist ein niedriges LDL der wichtigste Hebel. Ziel mit dem Arzt festlegen; weniger gesättigte Fette, mehr Ballaststoffe." : "With high Lp(a), low LDL is the key lever. Agree a target with your doctor.")
                  : (de ? "Weniger gesättigte Fette (Butter, Wurst), mehr Olivenöl, Nüsse, Hafer, Hülsenfrüchte." : "Less saturated fat, more olive oil, nuts, oats, legumes."))
        }
        if let v, v < norm {
            lever("vo2", .strong, de ? "VO₂max steigern" : "Raise VO₂max",
                  de ? "Einmal pro Woche 4×4 Minuten hart (85–95 % Maxpuls) plus 2–3× locker. Nach 8–12 Wochen sind +3–5 ml/kg/min üblich." : "Once a week 4×4 min hard plus 2–3 easy sessions; +3–5 ml/kg/min after 8–12 weeks is common.")
        } else if v == nil {
            lever("vo2", .strong, de ? "VO₂max messen" : "Measure VO₂max",
                  de ? "Die Apple Watch schätzt VO₂max bei Outdoor-Gehen, -Laufen oder -Wandern mit GPS. Ein paar zügige Spaziergänge reichen." : "Apple Watch estimates VO₂max during outdoor walks, runs or hikes with GPS.")
        }
        if let rhrNow, let rhrBase, rhrNow - rhrBase >= 4 {
            lever("rhr", .medium, de ? "Ruhepuls erhöht" : "Resting HR elevated",
                  de ? "Mehrere Tage über deiner Basis: lockerer trainieren, früher schlafen, Alkohol weglassen – oder ein Infekt kündigt sich an." : "Several days above baseline: train easier, sleep earlier, skip alcohol – or an infection is coming.")
        }
        if let d = recent(dips), d < 10 {
            lever("dip", .medium, de ? "Puls-Abfall nachts verbessern" : "Improve night HR dip",
                  de ? "3 Stunden vor dem Schlafen nichts Schweres essen, kein Alkohol, hartes Training früher legen." : "No heavy meals, alcohol or hard training in the 3 hours before bed.")
        }
        if let h = recent(hrr, days: 30), h <= 20 {
            lever("hrr", .medium, de ? "Pulserholung trainieren" : "Train HR recovery",
                  de ? "Mehr lockere Grundlagenausdauer (Zone 2, 2–3× 30–45 min pro Woche) beschleunigt die Erholung zwischen Belastungen." : "More easy Zone-2 endurance speeds up recovery between efforts.")
        }
        if let bp = x.latestBP, bp.sys >= 130 || bp.dia >= 85 {
            lever("bp", .strong, de ? "Blutdruck senken" : "Lower blood pressure",
                  de ? "Weniger Salz, mehr Kalium (Gemüse, Hülsenfrüchte), Ausdauertraining, wenig Alkohol. Mit dem Arzt besprechen." : "Less salt, more potassium, endurance training, little alcohol.")
        } else if x.latestBP == nil {
            lever("bp", .strong, de ? "Blutdruck eintragen" : "Log blood pressure",
                  de ? "Blutdruck ist der größte Einzelfaktor für Herz und Gehirn – die Uhr misst ihn nicht als Zahl. Einmal pro Monat messen und unter Körper → Messung eintragen." : "Blood pressure is the biggest single risk factor; log it monthly.")
        }
        if x.genes.thrombophilia {
            lever("thrombo", .strong, de ? "Thrombose vorbeugen" : "Prevent thrombosis",
                  de ? "Lange Flüge/Fahrten: stündlich bewegen, trinken, Kompressionsstrümpfe mit dem Arzt besprechen." : "Long flights: move hourly, hydrate, discuss compression stockings.")
        }

        let watch = x.records.contains { $0.source == "apple" || $0.walkingHR != nil || $0.ecgs != nil }
        return HeartReport(metrics: metrics, ecgs: ecgs, events: events, latestAfibBurden: afib,
                           breathingNights: breathing, alerts: alerts, levers: levers, hasWatchData: watch)
    }

    static func rateLower(_ v: Double, _ t: [Double]) -> HeartRating {
        if v <= t[0] { return .excellent }
        if v <= t[1] { return .good }
        if v <= t[2] { return .fair }
        return .concern
    }

    static func rateHigher(_ v: Double, _ t: [Double]) -> HeartRating {
        if v >= t[0] { return .excellent }
        if v >= t[1] { return .good }
        if v >= t[2] { return .fair }
        return .concern
    }
}
