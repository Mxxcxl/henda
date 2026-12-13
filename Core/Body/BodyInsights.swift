import Foundation

// Priorisierte Empfehlungen und Fragen für den Arzttermin – gleiche Regeln wie
// web/js/health.js (recommendations) und web/js/heute.js (doctorQuestions).

public enum RecommendationKind: String, Sendable {
    case finding, genes, guess

    /// Befund = gemessen, Gene = Veranlagung, Vermutung = Hinweis ohne Beleg.
    public var label: String {
        switch self {
        case .finding: return "Befund"
        case .genes: return "Gene"
        case .guess: return "Vermutung"
        }
    }

    var order: Int {
        switch self {
        case .finding: return 0
        case .genes: return 1
        case .guess: return 2
        }
    }
}

public struct Recommendation: Sendable, Identifiable {
    public let priority: Int
    public let kind: RecommendationKind
    public let evidence: DNAEvidence
    public let title: String
    public let text: String

    public var id: String { title }
}

public struct BodyInsightInputs: Sendable {
    public var labs: [String: LabEntry]
    public var dna: [DNAFinding]
    public var body: [BodyEntry]
    public var heightCm: Double?
    /// Mittlere Einschlafzeit in Minuten relativ zu Mitternacht (23:30 = −30, 01:30 = 90).
    public var sleepOnsetMedian: Double?
    /// Schlaf-Beständigkeit 0–100.
    public var sleepConsistency: Double?
    /// Akute (7 Tage) zu chronischer (28 Tage) Last.
    public var loadRatio: Double?
    /// Harte Einheiten mit Ende nach 22 Uhr in den letzten 28 Tagen.
    public var lateHardWorkouts: Int
    /// Frühwarnung aus den Nachtwerten aktiv.
    public var warningActive: Bool

    public init(labs: [String: LabEntry] = [:], dna: [DNAFinding] = [], body: [BodyEntry] = [], heightCm: Double? = nil,
                sleepOnsetMedian: Double? = nil, sleepConsistency: Double? = nil, loadRatio: Double? = nil,
                lateHardWorkouts: Int = 0, warningActive: Bool = false) {
        self.labs = labs
        self.dna = dna
        self.body = body
        self.heightCm = heightCm
        self.sleepOnsetMedian = sleepOnsetMedian
        self.sleepConsistency = sleepConsistency
        self.loadRatio = loadRatio
        self.lateHardWorkouts = lateHardWorkouts
        self.warningActive = warningActive
    }

    func lab(_ key: String) -> Double? { labs[key]?.value }

    func copies(_ rs: String) -> Int? { dna.first { $0.variant.rs == rs }?.copies }

    var sortedWeights: [BodyEntry] {
        body.filter { $0.weight != nil }.sorted { $0.date < $1.date }
    }

    var lastWeight: Double? { sortedWeights.last?.weight }

    var lastBodyFat: Double? {
        body.filter { $0.bodyFat != nil }.sorted { $0.date < $1.date }.last?.bodyFat
    }

    var bmi: Double? { BodyMath.bmi(weightKg: lastWeight, heightCm: heightCm) }
}

public enum BodyInsights {
    static let missingCheck = ["apob", "hba1c", "b12", "ferritin", "crp"]

    public static func recommendations(_ x: BodyInsightInputs) -> [Recommendation] {
        var out: [Recommendation] = []
        func add(_ prio: Int, _ kind: RecommendationKind, _ ev: DNAEvidence, _ title: String, _ text: String) {
            out.append(Recommendation(priority: prio, kind: kind, evidence: ev, title: title, text: text))
        }
        let de = BodyFormat.compact

        if let lpa = x.lab("lpa") {
            if lpa >= 50 {
                add(1, .finding, .strong, "Lp(a) erhöht (\(de(lpa)) mg/dl)", "Angeborener Risikofaktor für Herz und Gefäße. Mit Hausarzt/Lipidambulanz besprechen: LDL niedriger halten, Blutdruck kontrollieren, nicht rauchen. Eltern und Geschwister sollten Lp(a) einmal messen lassen. Kein Supplement senkt Lp(a) sinnvoll.")
            } else if lpa >= 30 {
                add(2, .finding, .medium, "Lp(a) grenzwertig (\(de(lpa)) mg/dl)", "Leicht erhöht. Andere Risikofaktoren (LDL, Blutdruck, Rauchen) niedrig halten.")
            }
        }
        let lpaHigh = (x.lab("lpa") ?? 0) >= 50
        if let ldl = x.lab("ldl"), ldl >= 116 {
            add(lpaHigh ? 1 : 2, .finding, .strong, "LDL \(de(ldl)) mg/dl", (lpaHigh ? "Bei hohem Lp(a) ist niedrigeres LDL besser. " : "") + "Weniger gesättigte Fette (Butter, Wurst, fettes Fleisch, Kokosfett), mehr Olivenöl, Nüsse, Hülsenfrüchte, Hafer, Fisch.")
        }
        if let hdl = x.lab("hdl"), hdl > 0, hdl < 45 {
            add(3, .finding, .weak, "HDL eher niedrig (\(de(hdl)) mg/dl)", "Ausdauer- und Krafttraining heben HDL etwas. HDL selbst ist kein Behandlungsziel.")
        }
        if let vitd = x.lab("vitd"), vitd > 0 {
            if vitd > 80 {
                add(2, .finding, .strong, "Vitamin D hoch genug (\(de(vitd)) ng/ml)", "Nicht weiter erhöhen; Ergänzung im Sommer pausieren. Über 100 ng/ml wird es riskant.")
            } else if vitd < 30 {
                add(2, .finding, .strong, "Vitamin D niedrig (\(de(vitd)) ng/ml)", "Mit dem Arzt eine Ergänzung besprechen (oft 1000–2000 IE/Tag) und nach 3 Monaten nachmessen.")
            }
        }
        if let ferritin = x.lab("ferritin"), ferritin > 0, ferritin < 30 {
            add(2, .finding, .strong, "Ferritin niedrig (\(de(ferritin)) ng/ml)", "Eisenspeicher leer – mit Arzt besprechen; schlechte Ausdauer und Müdigkeit möglich.")
        }
        if let b12 = x.lab("b12"), b12 > 0, b12 < 300 {
            add(2, .finding, .medium, "B12 eher niedrig (\(de(b12)) pg/ml)", "Holo-TC nachmessen, B12-reich essen (Fisch, Fleisch, Eier, Milch) oder ergänzen.")
        }

        // Körper
        let bmi = x.bmi
        if (bmi.map { $0 < 20 } ?? false) || (x.lastBodyFat.map { $0 < 11 } ?? false) {
            add(1, .finding, .strong, "Nicht weiter abnehmen" + (bmi.map { " (BMI \(BodyFormat.de($0, 1)))" } ?? ""), "Gezielt Bauchfett verlieren geht nicht. Bei so wenig Körperfett kostet ein Defizit vor allem Muskeln, Hormone, Laune und Schlaf. Kalorien auf Erhaltung oder leicht darüber, Krafttraining 3×/Woche, Protein 1,6–2,2 g/kg, Kohlenhydrate rund ums Training. Taillenumfang statt Körperfett-Prozent verfolgen.")
        }
        let weights = x.sortedWeights
        if weights.count >= 2, let last = weights.last, let lastW = last.weight {
            let reference = weights.first { (DayKey.distance(from: $0.date, to: last.date) ?? 999) <= 35 } ?? weights[0]
            if let refW = reference.weight, let days = DayKey.distance(from: reference.date, to: last.date) {
                let weeks = Double(days) / 7
                if weeks >= 2, (lastW - refW) / weeks < -0.5, let bmi, bmi < 22 {
                    add(1, .finding, .medium, "Du nimmst schnell ab", "\(BodyFormat.de((refW - lastW) / weeks, 1)) kg pro Woche bei schon niedrigem Gewicht. Das ist zu schnell – mehr essen.")
                }
            }
        }

        // Schlaf und Training
        if let onset = x.sleepOnsetMedian, onset > 90 || (x.sleepConsistency.map { $0 < 70 } ?? false) {
            let consistency = x.sleepConsistency.map { ", Beständigkeit \(Int($0.rounded())) %" } ?? ""
            add(onset > 120 ? 1 : 2, .finding, .strong, "Schlafrhythmus: Einschlafen ~\(BodyFormat.clock(onset))\(consistency)", "Jeden Tag 15–30 min früher ins Bett, gleiche Aufstehzeit auch am Wochenende, morgens 10–20 min Tageslicht. Wirkt auf Laune, Hunger, HRV und Erholung.")
        }
        if x.lateHardWorkouts > 0 {
            add(2, .finding, .medium, "\(x.lateHardWorkouts) harte Einheiten spät abends (28 Tage)", "Hartes Training mindestens 3 Stunden vor dem Schlafen beenden; spät nur locker.")
        }
        if let ratio = x.loadRatio, ratio > 1.3 {
            add(1, .finding, .medium, "Belastung steigt schnell (Verhältnis \(BodyFormat.de(ratio, 2)))", "Diese Woche deutlich mehr als dein Schnitt der letzten 4 Wochen. Verletzungsrisiko steigt – 1–2 lockere Tage einbauen.")
        }

        // Gene
        if x.copies("rs174537") == 2 {
            add(2, .genes, .medium, "Omega-3 direkt aufnehmen (FADS1)", "Pflanzen-Omega-3 wird schlechter umgewandelt: 2× pro Woche fetter Fisch oder Fisch-/Algenöl (250–500 mg EPA+DHA).")
        }
        if (x.copies("rs4149056") ?? 0) >= 1 {
            add(2, .genes, .strong, "Statin-Hinweis für den Arzt (SLCO1B1)", "Mit Simvastatin mehr Muskelbeschwerden. Falls je ein Statin kommt: dem Arzt sagen (max. 20 mg Simvastatin oder ein anderes Statin).")
        }
        if (x.copies("rs7903146") ?? 0) >= 1 {
            add(3, .genes, .medium, "Diabetes-Veranlagung (TCF7L2)", "Muskeln und Bewegung schützen. HbA1c bei Blutabnahmen ab und zu mitmessen.")
        }
        if x.copies("rs10757274") == 2 && lpaHigh {
            add(2, .genes, .medium, "Zweites Herz-Risikogen (9p21)", "Zusammen mit dem hohen Lp(a) ein Grund mehr, LDL, Blutdruck und Fitness gut zu halten.")
        }
        if (x.copies("rs762551") ?? 0) >= 1 {
            add(3, .genes, .weak, "Koffein nur bis mittags (CYP1A2)", "Du baust Koffein eher langsamer ab.")
        }
        if x.copies("rs1815739") == 2 {
            add(3, .genes, .weak, "Ausdauer-Typ (ACTN3 XX)", "Muskelaufbau klappt trotzdem. Nach Bergab-Läufen oder langsamen Negativ-Wiederholungen etwas mehr Erholung einplanen.")
        }
        if x.copies("rs17782313") == 2 {
            add(3, .genes, .weak, "Appetit-Variante (MC4R)", "Feste Mahlzeiten mit viel Protein und Ballaststoffen helfen gegen Snacken.")
        }
        if x.copies("rs4988235") == 0 {
            add(3, .guess, .medium, "Laktose testen", "Wenn der Bauch nach Milch bläht: eine Woche laktosefrei ausprobieren.")
        }

        // Fehlende Messungen
        let missing = missingCheck.filter { x.labs[$0] == nil }
        if !missing.isEmpty && !x.labs.isEmpty {
            let names = LabDefinition.all.filter { missing.contains($0.key) }.map(\.label).joined(separator: ", ")
            add(3, .guess, .medium, "Beim nächsten Bluttest mitmessen", names + ".")
        }

        let evidenceOrder: [DNAEvidence: Int] = [.strong: 0, .medium: 1, .weak: 2]
        return out.sorted { a, b in
            if a.priority != b.priority { return a.priority < b.priority }
            if a.kind.order != b.kind.order { return a.kind.order < b.kind.order }
            return (evidenceOrder[a.evidence] ?? 3) < (evidenceOrder[b.evidence] ?? 3)
        }
    }

    /// Fragen für den Arzttermin.
    public static func doctorQuestions(_ x: BodyInsightInputs) -> [String] {
        var q: [String] = []
        if let lpa = x.lab("lpa"), lpa >= 50 {
            q.append("Lp(a) \(BodyFormat.de(lpa, 1)) mg/dl: Welches LDL-Ziel ist für mich sinnvoll? Sollte ApoB gemessen werden? Sollten Eltern/Geschwister Lp(a) bestimmen lassen?")
        }
        if let ldl = x.lab("ldl"), ldl >= 116 {
            q.append("LDL \(BodyFormat.compact(ldl)) mg/dl: Reicht eine Ernährungsumstellung, und wann kontrollieren wir erneut?")
        }
        if let vitd = x.lab("vitd"), vitd > 80 {
            q.append("Vitamin D \(BodyFormat.de(vitd, 1)) ng/ml: Ergänzung reduzieren oder pausieren?")
        }
        if let tsh = x.lab("tsh"), tsh > 2.5, tsh <= 4.25 {
            q.append("TSH \(BodyFormat.de(tsh, 2)) im oberen Normbereich: Kontrolle sinnvoll?")
        }
        let bmi = x.bmi
        let fat = x.lastBodyFat
        if (bmi.map { $0 < 20 } ?? false) || (fat.map { $0 < 11 } ?? false) {
            let fatText = fat.map { " / Körperfett \(BodyFormat.de($0, 1)) % (Waage)" } ?? ""
            q.append("Nach starker Gewichtsabnahme jetzt BMI \(BodyFormat.de(bmi, 1))\(fatText): Blutbild, Hormone, Ernährungsberatung sinnvoll?")
        }
        if (x.copies("rs4149056") ?? 0) >= 1 {
            q.append("Gentest (Verbraucherchip) zeigt SLCO1B1*5: Falls je ein Statin nötig wird – Simvastatin meiden bzw. niedrig dosieren?")
        }
        if (x.copies("rs6025") ?? 0) >= 1 || (x.copies("rs1799963") ?? 0) >= 1 {
            q.append("Gentest zeigt eine Thrombose-Variante (F5/F2): klinisch bestätigen lassen?")
        }
        if (x.copies("rs1800562") ?? 0) >= 2 {
            q.append("Gentest zeigt HFE C282Y doppelt: Eisenstatus (Ferritin, Transferrinsättigung) prüfen?")
        }
        if (x.copies("rs4244285") ?? 0) >= 1 {
            q.append("Gentest zeigt CYP2C19*2: relevant bei Clopidogrel und einigen Antidepressiva.")
        }
        if x.warningActive {
            q.append("Der Tracker zeigt seit mehreren Nächten erhöhten Ruhepuls bzw. niedrige HRV.")
        }
        let missing = missingCheck.filter { x.labs[$0] == nil }
        if !missing.isEmpty {
            let names = LabDefinition.all.filter { missing.contains($0.key) }.map(\.label).joined(separator: ", ")
            q.append("Beim nächsten Bluttest mitbestimmen: \(names)?")
        }
        return q
    }
}
