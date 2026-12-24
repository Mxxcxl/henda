import Foundation

/// Inhalt von body.json: alles, was der Nutzer selbst einträgt oder importiert.
public struct BodyFile: Codable, Sendable, Equatable {
    public var labs: [LabEntry] = []
    public var body: [BodyEntry] = []
    public var dna: DNAImport?
    /// Herkunft aus der DNA (fertiges Ergebnis aus einer Profil-Datei).
    public var herkunft: OriginData?
    /// DNA-Übersicht (fertiges Ergebnis aus einer Profil-Datei).
    public var genbericht: GeneReport?
    /// Punkte, Zusammenhänge und Körperanalysen für die Körperfigur (aus Profil-Dateien).
    public var findings: [BodyFinding] = []
    public var links: [BodyLink] = []
    public var scans: [BodyScan] = []
    public var notes: String = ""
    /// Aktivitätsfaktor für den Energiebedarf.
    public var pal: Double = 1.55

    public init() {}

    enum CodingKeys: String, CodingKey { case labs, body, dna, herkunft, genbericht, findings, links, scans, notes, pal }

    // Tolerant laden: fehlende Felder (ältere Dateien) bekommen Standardwerte.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        labs = try c.decodeIfPresent([LabEntry].self, forKey: .labs) ?? []
        body = try c.decodeIfPresent([BodyEntry].self, forKey: .body) ?? []
        dna = try c.decodeIfPresent(DNAImport.self, forKey: .dna)
        herkunft = try? c.decodeIfPresent(OriginData.self, forKey: .herkunft)
        genbericht = try? c.decodeIfPresent(GeneReport.self, forKey: .genbericht)
        findings = ((try? c.decodeIfPresent(LossyList<BodyFinding>.self, forKey: .findings)) ?? nil)?.elements ?? []
        links = ((try? c.decodeIfPresent(LossyList<BodyLink>.self, forKey: .links)) ?? nil)?.elements ?? []
        scans = BodyScan.sorted(((try? c.decodeIfPresent(LossyList<BodyScan>.self, forKey: .scans)) ?? nil)?.elements ?? [])
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        pal = try c.decodeIfPresent(Double.self, forKey: .pal) ?? 1.55
    }
}

/// Was beim Einlesen einer Web-App-Sicherung übernommen wurde.
public struct BodyMergeSummary: Sendable, Equatable {
    public var labsAdded = 0
    public var bodyAdded = 0
    public var dnaImported = false
    public var notesImported = false

    public init() {}

    public var isEmpty: Bool { labsAdded == 0 && bodyAdded == 0 && !dnaImported && !notesImported }

    public var text: String {
        var parts: [String] = []
        if labsAdded > 0 { parts.append("\(labsAdded) Blutwerte") }
        if bodyAdded > 0 { parts.append("\(bodyAdded) Körpermessungen") }
        if dnaImported { parts.append("Gen-Varianten") }
        if notesImported { parts.append("Notizen") }
        return parts.isEmpty ? "Nichts Neues – alles war schon da." : "Übernommen: " + parts.joined(separator: ", ") + "."
    }
}

/// JSON-Speicher für Körper-Daten (Application Support/…/body.json).
public final class BodyStore {
    public private(set) var file = BodyFile() { didSet { revision &+= 1 } }
    public private(set) var revision: UInt64 = 0
    public let fileURL: URL

    public init(directory: URL, filename: String = "body.json") {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent(filename)
        load()
    }

    public func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode(BodyFile.self, from: data) {
            file = decoded
        }
    }

    @discardableResult
    public func save() -> Bool {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(file) else { return false }
        do {
            try data.write(to: fileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    public func addLab(_ entry: LabEntry) {
        file.labs.removeAll { $0.key == entry.key && $0.date == entry.date }
        file.labs.append(entry)
        file.labs.sort { $0.date < $1.date }
        save()
    }

    /// Ersetzt alle Laborwerte (sortiert nach Datum) und speichert.
    public func replaceLabs(_ labs: [LabEntry]) {
        file.labs = labs.sorted { $0.date < $1.date }
        save()
    }

    public func deleteLab(id: String) {
        file.labs.removeAll { $0.id == id }
        save()
    }

    public func addBody(_ entry: BodyEntry) {
        guard !entry.isEmpty else { return }
        file.body.append(entry)
        file.body.sort { $0.date < $1.date }
        save()
    }

    public func deleteBody(id: String) {
        file.body.removeAll { $0.id == id }
        save()
    }

    public func setDNA(_ dna: DNAImport?) {
        file.dna = dna
        save()
    }

    public func setOrigin(_ origin: OriginData?) {
        file.herkunft = origin.flatMap { $0.isEmpty ? nil : $0 }
        save()
    }

    public func setGeneReport(_ report: GeneReport?) {
        file.genbericht = report.flatMap { $0.isEmpty ? nil : $0 }
        save()
    }

    /// Befunde und Zusammenhänge kommen immer als ganzer Stand; leere Listen ändern nichts.
    public func setFindings(_ findings: [BodyFinding], links: [BodyLink]) {
        guard !findings.isEmpty || !links.isEmpty else { return }
        file.findings = findings
        file.links = links
        save()
    }

    /// Neue Körperanalysen dazu; gleiche ID wird ersetzt. Gibt die Zahl der neuen zurück.
    @discardableResult
    public func addScans(_ scans: [BodyScan]) -> Int {
        let known = Set(file.scans.map(\.id))
        let usable = scans.filter(\.isValid)
        guard !usable.isEmpty else { return 0 }
        file.scans = BodyScan.merged(file.scans, usable)
        for scan in usable { syncBody(with: scan) }
        save()
        return Set(usable.map(\.id)).subtracting(known).count
    }

    /// Die Messung in der Gewichtsliste an die Körperanalyse anpassen: Der Bericht der Waage zählt.
    /// Gewicht und Fett kommen nur dazu, wenn sie für den Tag noch fehlen (z. B. schon aus Apple Health da).
    private func syncBody(with scan: BodyScan) {
        if let i = file.body.firstIndex(where: { $0.id == scan.id }) {
            if file.body[i].weight != nil { file.body[i].weight = scan.weight }
            if file.body[i].bodyFat != nil, let v = scan.fatPct { file.body[i].bodyFat = v }
            if let v = scan.muscleKg { file.body[i].muscleKg = v }
            if let v = scan.leanKg { file.body[i].leanKg = v }
            if let v = scan.visceralFat { file.body[i].visceralFat = v }
            return
        }
        let same = file.body.filter { $0.date == scan.date }
        file.body.append(BodyEntry(id: scan.id, date: scan.date, weight: same.contains { $0.weight != nil } ? nil : scan.weight,
                                   bodyFat: same.contains { $0.bodyFat != nil } ? nil : scan.fatPct,
                                   visceralFat: scan.visceralFat, muscleKg: scan.muscleKg, leanKg: scan.leanKg, source: scan.source))
        file.body.sort { $0.date < $1.date }
    }

    public func setNotes(_ text: String) {
        file.notes = String(text.prefix(4000))
        save()
    }

    public func setPAL(_ pal: Double) {
        file.pal = pal
        save()
    }

    public func reset() {
        file = BodyFile()
        save()
    }

    /// Führt eine Web-App-Sicherung idempotent zusammen (gleiche Einträge werden nicht doppelt angelegt).
    @discardableResult
    public func merge(_ content: WebBackupContent) -> BodyMergeSummary {
        var summary = BodyMergeSummary()
        for lab in content.labs {
            let duplicate = file.labs.contains { $0.id == lab.id || ($0.key == lab.key && $0.date == lab.date && abs($0.value - lab.value) < 1e-9) }
            if !duplicate {
                file.labs.append(lab)
                summary.labsAdded += 1
            }
        }
        for entry in content.body {
            let duplicate = file.body.contains { $0.id == entry.id || ($0.date == entry.date && $0.weight == entry.weight && $0.waist == entry.waist && $0.bodyFat == entry.bodyFat) }
            if !duplicate {
                file.body.append(entry)
                summary.bodyAdded += 1
            }
        }
        if let dna = content.dna, file.dna == nil || (file.dna?.genotypes != dna.genotypes) {
            if file.dna == nil || dna.importedAt >= (file.dna?.importedAt ?? .distantPast) {
                file.dna = dna
                summary.dnaImported = true
            }
        }
        if let notes = content.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty, !file.notes.contains(notes) {
            file.notes = file.notes.isEmpty ? notes : file.notes + "\n\n" + notes
            file.notes = String(file.notes.prefix(4000))
            summary.notesImported = true
        }
        if let pal = content.pal { file.pal = pal }
        file.labs.sort { $0.date < $1.date }
        file.body.sort { $0.date < $1.date }
        save()
        return summary
    }
}

// MARK: - Austausch mit der Web-App

public struct WebBackupContent: Sendable {
    public var labs: [LabEntry] = []
    public var body: [BodyEntry] = []
    public var dna: DNAImport?
    public var notes: String?
    public var pal: Double?
    public var age: Int?
    public var sex: BiologicalSex?
    public var heightCm: Double?
    public var weightKg: Double?
    /// Nur zur Info: Tage mit WHOOP-Nachtwerten in der Sicherung (werden nicht übernommen).
    public var whoopDays: Int = 0

    public init() {}
}

public enum WebBackupError: LocalizedError, Equatable {
    case notJSON
    case noAppData

    public var errorDescription: String? {
        switch self {
        case .notJSON: return "Die Datei ist keine lesbare Sicherung (kein JSON)."
        case .noAppData: return "In der Datei stehen keine Daten der Henda-Web-App."
        }
    }
}

public enum WebBackup {
    static func number(_ any: Any?) -> Double? {
        if let n = any as? NSNumber { return n.doubleValue.isFinite ? n.doubleValue : nil }
        if let s = any as? String { return BodyFormat.parse(s) }
        return nil
    }

    static func dayString(_ any: Any?) -> String? {
        guard let s = any as? String, s.count >= 10 else { return nil }
        let key = String(s.prefix(10))
        return DayKey.date(from: key) == nil ? nil : key
    }

    /// Liest die mit „Als Datei sichern“ erzeugte JSON-Datei der Web-App (auch ältere von „Vital Cockpit“).
    public static func parse(_ data: Data) throws -> WebBackupContent {
        let body = data.starts(with: [0xEF, 0xBB, 0xBF]) ? data.dropFirst(3) : data
        guard let object = try? JSONSerialization.jsonObject(with: Data(body)),
              let root = object as? [String: Any] else {
            throw WebBackupError.notJSON
        }
        guard root.keys.contains(where: { $0.hasPrefix("vc.") }) else { throw WebBackupError.noAppData }

        var content = WebBackupContent()
        if let labs = root["vc.health.labs"] as? [[String: Any]] {
            content.labs = labs.compactMap { raw in
                guard let date = dayString(raw["date"]), let key = raw["key"] as? String,
                      LabDefinition.find(key) != nil, let value = number(raw["value"]) else { return nil }
                return LabEntry(id: (raw["id"] as? String) ?? UUID().uuidString, date: date, key: key, value: value)
            }
        }
        if let body = root["vc.health.body"] as? [[String: Any]] {
            content.body = body.compactMap { raw in
                guard let date = dayString(raw["date"]) else { return nil }
                let entry = BodyEntry(id: (raw["id"] as? String) ?? UUID().uuidString, date: date,
                                      weight: number(raw["weight"]), waist: number(raw["waist"]), bodyFat: number(raw["bodyFat"]))
                return entry.isEmpty ? nil : entry
            }
        }
        if let dna = root["vc.health.dna"] as? [String: Any], let raw = dna["genotypes"] as? [String: Any] {
            var genotypes: [String: String] = [:]
            for (rs, gt) in raw {
                if let gt = gt as? String, gt.count == 2 { genotypes[rs] = gt.uppercased() }
            }
            if !genotypes.isEmpty {
                let ms = number(dna["importedAt"]) ?? 0
                content.dna = DNAImport(format: (dna["format"] as? String) ?? "unbekannt",
                                        total: Int(number(dna["total"]) ?? 0),
                                        importedAt: ms > 0 ? Date(timeIntervalSince1970: ms / 1000) : Date(),
                                        genotypes: genotypes)
            }
        }
        if let notes = root["vc.notes"] as? String { content.notes = notes }
        if let settings = root["vc.settings"] as? [String: Any] {
            content.pal = number(settings["pal"]).flatMap { (1.2...2.5).contains($0) ? $0 : nil }
            content.age = number(settings["age"]).flatMap { (10...110).contains($0) ? Int($0) : nil }
            content.heightCm = number(settings["heightCm"]).flatMap { (100...250).contains($0) ? $0 : nil }
            content.weightKg = number(settings["weightKg"]).flatMap { (25...300).contains($0) ? $0 : nil }
            if let sex = settings["sex"] as? String { content.sex = BiologicalSex(rawValue: sex) }
        }
        if let health = root["vc.health.data"] as? [String: Any], let days = health["days"] as? [String: Any] {
            content.whoopDays = days.count
        }
        return content
    }

    /// Erzeugt eine Datei im Format der Web-App (dort mit „Sicherung einlesen“ ladbar).
    public static func export(_ file: BodyFile, now: Date = Date()) -> Data {
        var root: [String: Any] = ["_app": "Henda iPhone", "_exported": ISO8601DateFormatter().string(from: now)]
        root["vc.health.labs"] = file.labs.map { ["id": $0.id, "date": $0.date, "key": $0.key, "value": $0.value] as [String: Any] }
        root["vc.health.body"] = file.body.map { entry -> [String: Any] in
            var out: [String: Any] = ["id": entry.id, "date": entry.date]
            if let w = entry.weight { out["weight"] = w }
            if let w = entry.waist { out["waist"] = w }
            if let f = entry.bodyFat { out["bodyFat"] = f }
            return out
        }
        if let dna = file.dna {
            root["vc.health.dna"] = ["format": dna.format, "total": dna.total,
                                     "importedAt": (dna.importedAt.timeIntervalSince1970 * 1000).rounded(),
                                     "genotypes": dna.genotypes] as [String: Any]
        }
        if !file.notes.isEmpty { root["vc.notes"] = file.notes }
        return (try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])) ?? Data()
    }
}
