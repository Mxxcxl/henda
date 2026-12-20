import Foundation

// Körper-Daten, die nicht aus Google Health kommen: Blutwerte (abgetippt),
// Waage/Maßband und kuratierte Gen-Varianten aus DNA-Rohdaten.
// Gleiche Regeln wie in der Web-App (web/js/health.js), damit beide dasselbe sagen.

// MARK: - Zahlenformat

public enum BodyFormat {
    private static let formatters: [Int: NumberFormatter] = {
        var out: [Int: NumberFormatter] = [:]
        for digits in 0...2 {
            let f = NumberFormatter()
            f.locale = Locale(identifier: "de_DE")
            f.numberStyle = .decimal
            f.minimumFractionDigits = digits
            f.maximumFractionDigits = digits
            out[digits] = f
        }
        return out
    }()

    /// Deutsche Zahl mit fester Nachkommastellenzahl (0–2), „–“ ohne Wert.
    public static func de(_ value: Double?, _ digits: Int = 1) -> String {
        guard let value, value.isFinite else { return "–" }
        let d = max(0, min(2, digits))
        return formatters[d]?.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// Zahl mit so wenigen Nachkommastellen wie nötig (höchstens 2).
    public static func compact(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "–" }
        if abs(value - value.rounded()) < 0.005 { return de(value, 0) }
        if abs(value * 10 - (value * 10).rounded()) < 0.05 { return de(value, 1) }
        return de(value, 2)
    }

    /// Minuten relativ zu Mitternacht (auch negativ) → „23:40“.
    public static func clock(_ minutes: Double) -> String {
        let m = ((Int(minutes.rounded()) % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", m / 60, m % 60)
    }

    /// Liest „5,4“ und „5.4“.
    public static func parse(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty, let value = Double(cleaned), value.isFinite else { return nil }
        return value
    }
}

// MARK: - Blutwerte

public enum LabStatus: String, Codable, Sendable {
    case ok, borderline, high, low

    public var label: String {
        switch self {
        case .ok: return "im Rahmen"
        case .borderline: return "grenzwertig"
        case .high: return "hoch"
        case .low: return "niedrig"
        }
    }
}

public struct LabDefinition: Sendable, Identifiable {
    public let key: String
    public let label: String
    public let unit: String
    public let reference: String
    private let rule: @Sendable (Double) -> LabStatus

    public var id: String { key }

    init(_ key: String, _ label: String, _ unit: String, _ reference: String, _ rule: @escaping @Sendable (Double) -> LabStatus) {
        self.key = key
        self.label = label
        self.unit = unit
        self.reference = reference
        self.rule = rule
    }

    public func status(_ value: Double) -> LabStatus { rule(value) }

    public static let all: [LabDefinition] = [
        LabDefinition("lpa", "Lipoprotein(a)", "mg/dl", "< 30") { $0 >= 50 ? .high : $0 >= 30 ? .borderline : .ok },
        LabDefinition("ldl", "LDL-Cholesterin", "mg/dl", "< 116 (Ziel bei niedrigem Risiko)") { $0 >= 160 ? .high : $0 >= 116 ? .borderline : .ok },
        LabDefinition("hdl", "HDL-Cholesterin", "mg/dl", "> 40") { $0 < 40 ? .low : $0 < 45 ? .borderline : .ok },
        LabDefinition("tg", "Triglyceride", "mg/dl", "< 150") { $0 >= 150 ? .high : .ok },
        LabDefinition("apob", "ApoB", "mg/dl", "< 100") { $0 >= 100 ? .high : $0 >= 80 ? .borderline : .ok },
        LabDefinition("glucose", "Nüchternzucker", "mg/dl", "70–99") { $0 >= 100 ? .high : $0 < 70 ? .low : .ok },
        LabDefinition("hba1c", "HbA1c", "%", "< 5,7") { $0 >= 5.7 ? .high : .ok },
        LabDefinition("vitd", "Vitamin D (25-OH)", "ng/ml", "30–80") { v in
            if v > 100 { return .high }
            if v > 80 { return .borderline }
            if v < 20 { return .low }
            if v < 30 { return .borderline }
            return .ok
        },
        LabDefinition("b12", "Vitamin B12", "pg/ml", "> 300") { $0 < 200 ? .low : $0 < 300 ? .borderline : .ok },
        LabDefinition("ferritin", "Ferritin", "ng/ml", "30–300") { $0 < 30 ? .low : $0 > 300 ? .high : .ok },
        LabDefinition("tsh", "TSH", "mIU/l", "0,2–4,25") { $0 > 4.25 ? .high : $0 < 0.2 ? .low : .ok },
        LabDefinition("testo", "Testosteron", "ng/ml", "2,5–9,5 (Mann)") { $0 < 2.5 ? .low : .ok },
        LabDefinition("crp", "hs-CRP", "mg/l", "< 1") { $0 >= 3 ? .high : $0 >= 1 ? .borderline : .ok },
        LabDefinition("homocystein", "Homocystein", "µmol/l", "< 10") { $0 >= 15 ? .high : $0 >= 10 ? .borderline : .ok },
        LabDefinition("folat", "Folsäure (Serum)", "ng/ml", "> 5,4") { $0 < 3 ? .low : $0 < 5.4 ? .borderline : .ok },
        LabDefinition("holotc", "Holo-Transcobalamin (aktives B12)", "pmol/l", "> 50") { $0 < 35 ? .low : $0 < 50 ? .borderline : .ok },
        LabDefinition("tsat", "Transferrinsättigung", "%", "20–45") { v in
            if v > 50 { return .high }
            if v > 45 { return .borderline }
            if v < 16 { return .low }
            if v < 20 { return .borderline }
            return .ok
        },
        LabDefinition("hb", "Hämoglobin", "g/dl", "12–17,5 (je nach Geschlecht)") { $0 < 12 ? .low : $0 > 17.5 ? .high : .ok },
        LabDefinition("insulin", "Nüchtern-Insulin", "µU/ml", "< 10") { $0 >= 15 ? .high : $0 >= 10 ? .borderline : .ok },
        LabDefinition("omega3", "Omega-3-Index", "%", "> 8") { $0 < 4 ? .low : $0 < 8 ? .borderline : .ok },
        LabDefinition("alt", "GPT (ALT)", "U/l", "< 45") { $0 >= 70 ? .high : $0 >= 45 ? .borderline : .ok },
        LabDefinition("harnsaeure", "Harnsäure", "mg/dl", "< 7") { $0 >= 8 ? .high : $0 >= 7 ? .borderline : .ok },
        LabDefinition("magnesium", "Magnesium", "mmol/l", "0,75–1,05") { $0 < 0.7 ? .low : $0 < 0.75 ? .borderline : $0 > 1.05 ? .high : .ok },
    ]

    public static func find(_ key: String) -> LabDefinition? {
        all.first { $0.key == key }
    }
}

public struct LabEntry: Codable, Identifiable, Sendable, Equatable {
    public var id: String
    public var date: String // yyyy-MM-dd
    public var key: String
    public var value: Double

    // Henda 0.5: Felder aus Laborbefunden/CSV (alle optional, ältere Dateien bleiben lesbar).
    /// Anzeigename laut Befund (sonst aus dem Katalog).
    public var name: String?
    /// Gruppe laut Befund (z. B. „Leber“).
    public var group: String?
    public var unit: String?
    /// Referenzbereich des Labors (untere/obere Grenze).
    public var refMin: Double?
    public var refMax: Double?
    /// Referenz als Text („< 5,7“, „70–99“).
    public var refText: String?
    /// Bewertung laut Befund/CSV (z. B. „hoch“, „normal“).
    public var rating: String?
    /// Labor/Praxis.
    public var lab: String?
    public var note: String?
    /// Wert wie im Befund geschrieben (z. B. „< 0,5“).
    public var display: String?

    public init(id: String = UUID().uuidString, date: String, key: String, value: Double,
                name: String? = nil, group: String? = nil, unit: String? = nil,
                refMin: Double? = nil, refMax: Double? = nil, refText: String? = nil,
                rating: String? = nil, lab: String? = nil, note: String? = nil, display: String? = nil) {
        self.id = id
        self.date = date
        self.key = key
        self.value = value
        self.name = name
        self.group = group
        self.unit = unit
        self.refMin = refMin
        self.refMax = refMax
        self.refText = refText
        self.rating = rating
        self.lab = lab
        self.note = note
        self.display = display
    }

    public var definition: LabDefinition? { LabDefinition.find(key) }

    /// Bewertung: zuerst der Referenzbereich des Labors, dann die feste Regel der App,
    /// dann der Bewertungstext aus dem Befund. nil = nicht bewertbar.
    public var status: LabStatus? {
        if refMin != nil || refMax != nil {
            return LabStatus.fromRange(value, min: refMin, max: refMax)
        }
        // Feste Regeln und Katalog rechnen in Katalog-Einheiten (z. B. Vitamin D in ng/ml).
        let canonical = LabUnits.canonicalValue(self)
        if let definition, let v = canonical { return definition.status(v) }
        if let rating { return LabStatus.fromText(rating) }
        if let marker = LabCatalog.marker(for: key), marker.refMin != nil || marker.refMax != nil, let v = canonical {
            return LabStatus.fromRange(v, min: marker.refMin, max: marker.refMax)
        }
        return nil
    }

    /// Anzeigename: Befund, sonst App-Regel, sonst Katalog, sonst Schlüssel.
    public var displayName: String {
        if let name, !name.isEmpty { return name }
        if let definition { return definition.label }
        return LabCatalog.marker(for: key)?.name ?? key
    }

    public var displayUnit: String {
        if let unit, !unit.isEmpty { return unit }
        return definition?.unit ?? LabCatalog.marker(for: key)?.unit ?? ""
    }

    public var displayGroup: String {
        if let group, !group.isEmpty { return group }
        return LabCatalog.marker(for: key)?.group ?? LabCatalog.otherGroup
    }

    /// Wert so, wie er im Befund stand (sonst deutsch formatiert).
    public var valueText: String {
        if let display, !display.isEmpty { return display }
        return BodyFormat.compact(value)
    }

    /// Referenz als Text: Befund, sonst aus Grenzen, sonst App-Regel.
    public var referenceText: String? {
        if let refText, !refText.isEmpty { return refText }
        if let lo = refMin, let hi = refMax { return "\(BodyFormat.compact(lo))–\(BodyFormat.compact(hi))" }
        if let hi = refMax { return "< \(BodyFormat.compact(hi))" }
        if let lo = refMin { return "> \(BodyFormat.compact(lo))" }
        return definition?.reference ?? LabCatalog.marker(for: key)?.referenceText
    }

    /// Wirksamer Referenzbereich (Befund, sonst Katalog).
    public var effectiveRange: (min: Double?, max: Double?) {
        if refMin != nil || refMax != nil { return (refMin, refMax) }
        guard LabUnits.canonicalValue(self) != nil else { return (nil, nil) }
        if let marker = LabCatalog.marker(for: key) { return (marker.refMin, marker.refMax) }
        return (nil, nil)
    }

    /// Neuester Wert je Blutwert.
    public static func latest(_ entries: [LabEntry]) -> [String: LabEntry] {
        var out: [String: LabEntry] = [:]
        for entry in entries.sorted(by: { $0.date < $1.date }) where entry.value.isFinite {
            out[entry.key] = entry
        }
        return out
    }
}

extension LabStatus {
    /// Bewertung aus einem Referenzbereich: darüber hoch, darunter niedrig, sonst im Rahmen.
    /// Das Labor zieht die Grenze – die App rechnet hier nicht strenger.
    public static func fromRange(_ value: Double, min lo: Double?, max hi: Double?) -> LabStatus {
        if let hi, value > hi { return .high }
        if let lo, value < lo { return .low }
        return .ok
    }

    /// Liest Bewertungstexte aus Befunden („hoch“, „erniedrigt“, „normal“, „+“, „H“ …).
    public static func fromText(_ text: String) -> LabStatus? {
        let t = text.trimmingCharacters(in: .whitespaces).lowercased()
        if t.isEmpty { return nil }
        if ["h", "+", "++", "hoch", "erhöht", "erhoeht", "zu hoch", "high", "über", "ueber"].contains(t) || t.hasPrefix("erhöht") || t.hasPrefix("hoch") { return .high }
        if ["l", "-", "--", "niedrig", "erniedrigt", "zu niedrig", "low", "unter"].contains(t) || t.hasPrefix("erniedrigt") || t.hasPrefix("niedrig") { return .low }
        if t.contains("grenz") || t.contains("leicht") || t == "borderline" { return .borderline }
        if ["n", "ok", "normal", "im rahmen", "unauffällig", "unauffaellig", "normwertig", "im normbereich"].contains(t) || t.hasPrefix("normal") || t.hasPrefix("unauff") { return .ok }
        return nil
    }
}

// MARK: - Waage und Maßband

public struct BodyEntry: Codable, Identifiable, Sendable, Equatable {
    public var id: String
    public var date: String
    public var weight: Double?
    public var waist: Double?
    public var bodyFat: Double?
    /// Blutdruck in mmHg (Oberarm-Manschette; die Apple Watch misst keinen Blutdruck).
    public var systolic: Double?
    public var diastolic: Double?
    // Henda 0.5: Körperanalyse-Waage (Bioimpedanz, Schätzwerte).
    public var visceralFat: Double?
    public var muscleKg: Double?
    public var leanKg: Double?
    /// Quelle, z. B. „RENPHO“.
    public var source: String?

    public init(id: String = UUID().uuidString, date: String, weight: Double? = nil, waist: Double? = nil, bodyFat: Double? = nil,
                systolic: Double? = nil, diastolic: Double? = nil, visceralFat: Double? = nil, muscleKg: Double? = nil,
                leanKg: Double? = nil, source: String? = nil) {
        self.id = id
        self.date = date
        self.weight = weight
        self.waist = waist
        self.bodyFat = bodyFat
        self.systolic = systolic
        self.diastolic = diastolic
        self.visceralFat = visceralFat
        self.muscleKg = muscleKg
        self.leanKg = leanKg
        self.source = source
    }

    public var isEmpty: Bool {
        weight == nil && waist == nil && bodyFat == nil && systolic == nil && diastolic == nil
            && visceralFat == nil && muscleKg == nil && leanKg == nil
    }

    /// Neueste Blutdruckmessung.
    public static func latestBP(_ entries: [BodyEntry]) -> (sys: Double, dia: Double, date: String)? {
        guard let e = entries.sorted(by: { $0.date < $1.date }).last(where: { $0.systolic != nil && $0.diastolic != nil }),
              let s = e.systolic, let d = e.diastolic else { return nil }
        return (s, d, e.date)
    }
}

public struct WeightTrend: Sendable {
    /// kg pro Woche (Regressionsgerade).
    public let perWeek: Double
    /// Grobe Energiebilanz: 7700 kcal je kg.
    public let kcalPerDay: Double
    public let count: Int
    public let spanDays: Int
}

public struct EnergyEstimate: Sendable {
    public let bmr: Double
    public let tdee: Double
    public let pal: Double
    public let proteinLow: Double
    public let proteinHigh: Double
    public let fatMin: Double
    public let gain: Double
    public let cut: Double
}

public enum BodyMath {
    public static let palOptions: [(value: Double, label: String)] = [
        (1.4, "Wenig Bewegung (Büro, kaum Sport)"),
        (1.55, "Mäßig (3× Sport/Woche)"),
        (1.7, "Aktiv (5× Sport oder Stehberuf)"),
        (1.9, "Sehr aktiv (täglich hart, körperliche Arbeit)"),
    ]

    public static func bmi(weightKg: Double?, heightCm: Double?) -> Double? {
        guard let w = weightKg, let h = heightCm, w > 0, h > 50 else { return nil }
        let m = h / 100
        return w / (m * m)
    }

    /// Taille/Größe; unter 0,5 gilt als günstig für Herz und Stoffwechsel.
    public static func waistToHeight(waistCm: Double?, heightCm: Double?) -> Double? {
        guard let w = waistCm, let h = heightCm, w > 0, h > 50 else { return nil }
        return w / h
    }

    /// Grundumsatz (Mifflin-St Jeor) × Aktivitätsfaktor; Protein 1,6–2,2 g/kg.
    public static func energy(weightKg: Double, heightCm: Double, age: Int, sex: BiologicalSex, pal: Double) -> EnergyEstimate? {
        guard weightKg > 0, heightCm > 50, age > 0 else { return nil }
        let base = 10 * weightKg + 6.25 * heightCm - 5 * Double(age)
        let bmr: Double
        switch sex {
        case .male: bmr = base + 5
        case .female: bmr = base - 161
        case .unspecified: bmr = base - 78
        }
        let tdee = bmr * pal
        return EnergyEstimate(bmr: bmr, tdee: tdee, pal: pal, proteinLow: 1.6 * weightKg, proteinHigh: 2.2 * weightKg,
                              fatMin: 0.8 * weightKg, gain: tdee + 250, cut: tdee - 400)
    }

    /// Gewichtstrend der letzten `days` Tage (lineare Regression). Braucht ≥ 3 Werte über ≥ 10 Tage.
    public static func weightTrend(_ entries: [BodyEntry], today: String, days: Int = 28) -> WeightTrend? {
        let points: [(x: Double, y: Double)] = entries.compactMap { entry in
            guard let w = entry.weight, entry.date <= today,
                  let back = DayKey.distance(from: entry.date, to: today), back <= days else { return nil }
            return (Double(-back), w)
        }
        guard points.count >= 3, let minX = points.map(\.x).min(), let maxX = points.map(\.x).max() else { return nil }
        let span = maxX - minX
        guard span >= 10 else { return nil }
        let mx = points.map(\.x).reduce(0, +) / Double(points.count)
        let my = points.map(\.y).reduce(0, +) / Double(points.count)
        let sxx = points.reduce(0) { $0 + ($1.x - mx) * ($1.x - mx) }
        guard sxx > 0 else { return nil }
        let slope = points.reduce(0) { $0 + ($1.x - mx) * ($1.y - my) } / sxx
        return WeightTrend(perWeek: slope * 7, kcalPerDay: slope * 7700, count: points.count, spanDays: Int(span))
    }
}

// MARK: - Gene

public enum DNAEvidence: String, Codable, Sendable {
    case strong, medium, weak

    public var label: String {
        switch self {
        case .strong: return "stark"
        case .medium: return "mittel"
        case .weak: return "schwach"
        }
    }
}

public enum DNAKind: String, Codable, Sendable {
    case risk, good, info
}

public enum DNAFlag: String, Sendable {
    case good, neutral, attention, unknown

    public var label: String {
        switch self {
        case .good: return "günstig"
        case .neutral: return "neutral"
        case .attention: return "beachten"
        case .unknown: return "unbekannt"
        }
    }
}

public struct DNAVariant: Sendable, Identifiable {
    public let rs: String
    public let chr: String
    public let pos: Int
    public let gene: String
    public let category: String
    public let ref: String
    public let alt: String
    public let evidence: DNAEvidence
    public let kind: DNAKind
    public let minCopies: Int
    public let texts: [String]

    public var id: String { rs }

    public init(rs: String, chr: String, pos: Int, gene: String, category: String, ref: String, alt: String,
                evidence: DNAEvidence, kind: DNAKind, minCopies: Int, texts: [String]) {
        self.rs = rs
        self.chr = chr
        self.pos = pos
        self.gene = gene
        self.category = category
        self.ref = ref
        self.alt = alt
        self.evidence = evidence
        self.kind = kind
        self.minCopies = minCopies
        self.texts = texts
    }
}

public struct DNAFinding: Sendable, Identifiable {
    public let variant: DNAVariant
    public let genotype: String?
    public let copies: Int?
    public let text: String
    public let flag: DNAFlag

    public var id: String { variant.rs }
}

/// Ergebnis eines DNA-Imports. Gespeichert werden nur die Varianten des Panels.
public struct DNAImport: Codable, Sendable, Equatable {
    public var format: String
    public var total: Int
    public var importedAt: Date
    public var genotypes: [String: String]

    public init(format: String, total: Int, importedAt: Date, genotypes: [String: String]) {
        self.format = format
        self.total = total
        self.importedAt = importedAt
        self.genotypes = genotypes
    }
}

public enum DNAPanel {
    static let complement: [String: String] = ["A": "T", "T": "A", "C": "G", "G": "C"]

    public static var categories: [String] {
        var seen: [String] = []
        for v in variants where !seen.contains(v.category) { seen.append(v.category) }
        return seen
    }

    /// DNA-Rohdaten (AncestryDNA, 23andMe, MyHeritage-CSV) lesen.
    /// Gibt nil zurück, wenn keine einzige Variante erkannt wurde.
    public static func parse(_ data: Data, now: Date = Date()) -> DNAImport? {
        var byRs: [String: DNAVariant] = [:]
        var byPos: [String: DNAVariant] = [:]
        for v in variants {
            byRs[v.rs] = v
            byPos["\(v.chr):\(v.pos)"] = v
        }
        let head = String(decoding: data.prefix(2000), as: UTF8.self)
        var format = "unbekannt"
        if head.range(of: "AncestryDNA", options: .caseInsensitive) != nil {
            format = "AncestryDNA"
        } else if head.range(of: "23andMe", options: .caseInsensitive) != nil {
            format = "23andMe"
        } else if head.range(of: "MyHeritage", options: .caseInsensitive) != nil || head.range(of: "RSID,CHROMOSOME", options: .caseInsensitive) != nil {
            format = "MyHeritage/FTDNA"
        }

        var genotypes: [String: String] = [:]
        var total = 0
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            let bytes = raw.bindMemory(to: UInt8.self)
            let n = bytes.count
            var lineStart = 0
            while lineStart < n {
                let start = lineStart
                var end = start
                while end < n && bytes[end] != 10 { end += 1 }
                lineStart = end + 1
                var lineEnd = end
                if lineEnd > start && bytes[lineEnd - 1] == 13 { lineEnd -= 1 }
                if lineEnd <= start || bytes[start] == 35 { continue } // leer oder „#“

                var hasTab = false
                for i in start..<lineEnd where bytes[i] == 9 {
                    hasTab = true
                    break
                }
                let delimiter: UInt8 = hasTab ? 9 : 44
                var fields: [String] = []
                fields.reserveCapacity(5)
                var fieldStart = start
                var i = start
                while i <= lineEnd && fields.count < 5 {
                    if i == lineEnd || bytes[i] == delimiter {
                        var a = fieldStart
                        var b = i
                        while a < b && (bytes[a] == 34 || bytes[a] == 32) { a += 1 }
                        while b > a && (bytes[b - 1] == 34 || bytes[b - 1] == 32) { b -= 1 }
                        fields.append(String(decoding: bytes[a..<b], as: UTF8.self))
                        fieldStart = i + 1
                    }
                    i += 1
                }
                guard fields.count >= 4, fields[0].lowercased() != "rsid" else { continue }
                total += 1
                guard let hit = byRs[fields[0]] ?? byPos["\(fields[1]):\(fields[2])"] else { continue }
                let gt = (fields.count >= 5 ? fields[3] + fields[4] : fields[3]).uppercased()
                guard gt.count == 2, gt.allSatisfy({ "ACGT".contains($0) }) else { continue }
                genotypes[hit.rs] = gt
            }
        }
        guard !genotypes.isEmpty else { return nil }
        return DNAImport(format: format, total: total, importedAt: now, genotypes: genotypes)
    }

    /// Kopien des gezählten Allels; dreht den Strang, wenn eindeutig nötig. nil = nicht bestimmbar.
    public static func altCopies(_ genotype: String?, _ variant: DNAVariant) -> Int? {
        guard let genotype, genotype.count == 2 else { return nil }
        let allowed: Set<String> = [variant.ref, variant.alt]
        var alleles = genotype.uppercased().map { String($0) }
        let palindromic = complement[variant.ref] == variant.alt
        if !alleles.allSatisfy({ allowed.contains($0) }) {
            if palindromic { return nil }
            alleles = alleles.map { complement[$0] ?? $0 }
            if !alleles.allSatisfy({ allowed.contains($0) }) { return nil }
        }
        return alleles.filter { $0 == variant.alt }.count
    }

    public static func interpret(_ genotypes: [String: String]?) -> [DNAFinding] {
        variants.map { v in
            let gt = genotypes?[v.rs]
            guard let copies = altCopies(gt, v) else {
                return DNAFinding(variant: v, genotype: gt, copies: nil,
                                  text: gt == nil ? "Nicht auf dem Chip." : "Nicht eindeutig lesbar.", flag: .unknown)
            }
            let flag: DNAFlag
            switch v.kind {
            case .good: flag = copies > 0 ? .good : .neutral
            case .risk: flag = copies >= v.minCopies ? .attention : (copies > 0 ? .neutral : .good)
            case .info: flag = .neutral
            }
            return DNAFinding(variant: v, genotype: gt, copies: copies, text: v.texts[min(copies, v.texts.count - 1)], flag: flag)
        }
    }
}
