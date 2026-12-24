import Foundation

/// Speichert die Personen (profiles.json). Die Körper-Daten jeder Person liegen in einer eigenen Datei:
/// das Profil „auf diesem iPhone“ behält `body.json` (so gehen bei der Migration keine Daten verloren),
/// alle anderen bekommen `body-<id>.json`.
public final class ProfileStore {
    public private(set) var file = ProfilesFile()
    public let directory: URL
    public let fileURL: URL
    private let writeQueue = DispatchQueue(label: "de.vitalcockpit.profiles.persistence", qos: .utility)
    private var bodyStores: [String: BodyStore] = [:]
    private var dayStores: [String: MetricsStore] = [:]

    public init(directory: URL, filename: String = "profiles.json") {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        self.directory = directory
        fileURL = directory.appendingPathComponent(filename)
        load()
    }

    public var exists: Bool { FileManager.default.fileExists(atPath: fileURL.path) }

    public func load() {
        bodyStores.removeAll()
        dayStores.removeAll()
        guard let data = writeQueue.sync(execute: { try? Data(contentsOf: fileURL) }) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode(ProfilesFile.self, from: data) {
            file = decoded
        }
    }

    @discardableResult
    public func save() -> Bool {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        guard let data = try? encoder.encode(file) else { return false }
        return writeQueue.sync { (try? data.write(to: fileURL, options: .atomic)) != nil }
    }

    /// Auswahl darf die Oberfläche nicht auf eine synchrone Dateischreiboperation warten lassen.
    /// Alle Schreibwege benutzen dieselbe Queue: ein späteres Profil-Edit bleibt immer neuer.
    private func saveDeferred() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        guard let data = try? encoder.encode(file) else { return }
        let url = fileURL
        writeQueue.async { try? data.write(to: url, options: .atomic) }
    }

    public func flushPendingSaves() { writeQueue.sync {} }

    public static func bodyFileName(for profile: PersonProfile) -> String {
        if profile.isThisDevice { return "body.json" }
        let safe = profile.id.addingPercentEncoding(withAllowedCharacters: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-"))) ?? profile.id
        return "body-\(safe.isEmpty ? "profil" : safe).json"
    }

    /// Nächte und Tageswerte einer anderen Person (`days-<id>.json`), z. B. aus ihrem Apple-Health-Export.
    /// Das Profil auf diesem iPhone hat keine solche Datei: Seine Uhr-Daten liegen in `days.json`.
    public func dayStore(for profile: PersonProfile) -> MetricsStore? {
        guard !profile.isThisDevice else { return nil }
        let filename = "days" + Self.bodyFileName(for: profile).dropFirst("body".count)
        if let cached = dayStores[filename] { return cached }
        let store = MetricsStore(directory: directory, filename: filename)
        store.hrRetentionDays = 36_500 // nur Nachtwerte, bleiben erhalten
        dayStores[filename] = store
        return store
    }

    /// Neue Tage dazu. Gibt es einen Tag schon, gewinnt der Export mit dem späteren Stand.
    /// Gibt die Zahl der neuen Nächte zurück.
    @discardableResult
    public func addDays(_ days: [DayRecord], to profile: PersonProfile) -> Int {
        guard !days.isEmpty, let store = dayStore(for: profile) else { return 0 }
        var added = 0
        var fresh: [DayRecord] = []
        for day in days where DayKey.date(from: day.date) != nil {
            let old = store.days[day.date]
            if let old, (day.syncedAt ?? .distantPast) < (old.syncedAt ?? .distantPast) { continue }
            if !day.sleepSessions.isEmpty, old?.sleepSessions.isEmpty != false { added += 1 }
            fresh.append(day)
        }
        store.merge(fresh)
        store.save()
        return added
    }

    public var profiles: [PersonProfile] { file.profiles }

    public var deviceProfile: PersonProfile? { file.profiles.first { $0.isThisDevice } }

    public var active: PersonProfile? {
        if let id = file.activeID, let p = file.profiles.first(where: { $0.id == id }) { return p }
        return deviceProfile ?? file.profiles.first
    }

    /// Legt beim ersten Start von 0.5 das Profil „auf diesem iPhone“ aus den bisherigen Einstellungen an.
    /// Gibt true zurück, wenn migriert wurde. Bestehende body.json bleibt unverändert und gehört dann zu diesem Profil.
    @discardableResult
    public func migrateIfNeeded(device: @autoclosure () -> PersonProfile) -> Bool {
        if file.profiles.contains(where: { $0.isThisDevice }) { return false }
        var profile = device()
        profile.isThisDevice = true
        file.profiles.insert(profile, at: 0)
        if file.activeID == nil { file.activeID = profile.id }
        save()
        return true
    }

    public func upsert(_ profile: PersonProfile) {
        var p = profile
        // Es gibt genau ein Profil „auf diesem iPhone“.
        if p.isThisDevice, let other = deviceProfile, other.id != p.id { p.isThisDevice = false }
        if let index = file.profiles.firstIndex(where: { $0.id == p.id }) {
            // Das Geräteprofil bleibt Geräteprofil.
            if file.profiles[index].isThisDevice { p.isThisDevice = true }
            file.profiles[index] = p
        } else {
            file.profiles.append(p)
        }
        save()
    }

    /// Löscht ein Profil samt Körper-Datei. Das Profil „auf diesem iPhone“ kann nicht gelöscht werden.
    @discardableResult
    public func delete(id: String) -> Bool {
        guard let profile = file.profiles.first(where: { $0.id == id }), !profile.isThisDevice else { return false }
        bodyStores.removeValue(forKey: Self.bodyFileName(for: profile))
        file.profiles.removeAll { $0.id == id }
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(Self.bodyFileName(for: profile)))
        dayStore(for: profile)?.wipe()
        dayStores.removeValue(forKey: "days" + Self.bodyFileName(for: profile).dropFirst("body".count))
        if file.activeID == id { file.activeID = deviceProfile?.id ?? file.profiles.first?.id }
        save()
        return true
    }

    public func setActive(id: String, persistImmediately: Bool = true) {
        guard file.profiles.contains(where: { $0.id == id }) else { return }
        file.activeID = id
        if persistImmediately { save() } else { saveDeferred() }
    }

    public func bodyStore(for profile: PersonProfile) -> BodyStore {
        let filename = Self.bodyFileName(for: profile)
        if let cached = bodyStores[filename] { return cached }
        let store = BodyStore(directory: directory, filename: filename)
        bodyStores[filename] = store
        return store
    }

    /// Profil zu einem importierten Bündel finden: gleiche ID, sonst gleicher Name, sonst gleiches Geburtsdatum und Geschlecht.
    /// So entsteht kein zweites Profil, wenn jemand ein Profil in der App umbenannt oder selbst angelegt hat.
    public func match(for incoming: PersonProfile) -> PersonProfile? {
        if let p = file.profiles.first(where: { $0.id == incoming.id }) { return p }
        let name = incoming.name.trimmingCharacters(in: .whitespaces).lowercased()
        let candidates = file.profiles.filter { !$0.isThisDevice && $0.name.trimmingCharacters(in: .whitespaces).lowercased() == name }
        if candidates.count == 1 { return candidates[0] }
        guard candidates.isEmpty, let birthday = incoming.birthday, !birthday.isEmpty, incoming.sex != .unspecified else { return nil }
        let same = file.profiles.filter { !$0.isThisDevice && $0.birthday == birthday && $0.sex == incoming.sex }
        return same.count == 1 ? same[0] : nil
    }

    /// Doppeltes Profil derselben Person auflösen: erst alle Daten übernehmen, dann das doppelte löschen.
    private func absorb(_ id: String, into target: PersonProfile) -> Bool {
        guard id != target.id, let double = file.profiles.first(where: { $0.id == id }), !double.isThisDevice else { return false }
        let from = bodyStore(for: double).file
        let body = bodyStore(for: target)
        _ = body.upsertLabs(from.labs.filter { lab in !body.file.labs.contains { $0.key == lab.key && $0.date == lab.date } })
        for entry in from.body where !body.file.body.contains(where: { $0.id == entry.id }) { body.addBody(entry) }
        body.addScans(from.scans.filter { scan in !body.file.scans.contains { $0.id == scan.id } })
        if body.file.findings.isEmpty { body.setFindings(from.findings, links: from.links) }
        if body.file.dna == nil, let dna = from.dna { body.setDNA(dna) }
        if body.file.herkunft == nil, let origin = from.herkunft { body.setOrigin(origin) }
        if body.file.genbericht == nil, let report = from.genbericht { body.setGeneReport(report) }
        if let days = dayStore(for: double)?.days.values { addDays(Array(days), to: target) }
        if !from.notes.isEmpty, !body.file.notes.contains(from.notes) {
            body.setNotes(body.file.notes.isEmpty ? from.notes : body.file.notes + "\n\n" + from.notes)
        }
        return delete(id: id)
    }

    /// Übernimmt ein Profil-Bündel: vorhandenes Profil aktualisieren (Laborwerte zusammenführen) oder neu anlegen.
    @discardableResult
    public func importBundle(_ bundle: ProfileBundle) -> ProfileImportSummary {
        var summary = ProfileImportSummary()
        var target: PersonProfile
        if let existing = match(for: bundle.profile) {
            target = existing
            target.merge(from: bundle.profile)
            summary.createdProfile = false
        } else {
            target = bundle.profile
            target.isThisDevice = false
            if file.profiles.contains(where: { $0.id == target.id }) { target.id = UUID().uuidString }
            summary.createdProfile = true
        }
        upsert(target)
        summary.profileID = target.id
        summary.profileName = target.name
        let body = bodyStore(for: target)
        let labResult = body.upsertLabs(bundle.labs)
        summary.labsAdded = labResult.added
        summary.labsUpdated = labResult.updated
        for entry in bundle.body where !body.file.body.contains(where: { $0.id == entry.id }) {
            body.addBody(entry)
            summary.bodyAdded += 1
        }
        if let dna = bundle.dna {
            body.setDNA(dna)
            summary.dnaImported = true
        }
        if let origin = bundle.herkunft, !origin.isEmpty {
            body.setOrigin(origin)
            summary.originImported = true
        }
        if let report = bundle.genbericht, !report.isEmpty {
            body.setGeneReport(report)
            summary.geneReportImported = true
        }
        body.setFindings(bundle.findings ?? [], links: bundle.links ?? [])
        summary.findings = bundle.findings?.count ?? 0
        summary.scans = body.addScans(bundle.scans ?? [])
        summary.nights = addDays(bundle.days ?? [], to: target)
        if let notes = bundle.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty, !body.file.notes.contains(notes) {
            body.setNotes(body.file.notes.isEmpty ? notes : body.file.notes + "\n\n" + notes)
        }
        summary.replaced = (bundle.replaces ?? []).filter { absorb($0, into: target) }
        return summary
    }
}

extension PersonProfile {
    /// Übernimmt Angaben aus einem importierten Profil, ohne vorhandene durch leere zu überschreiben.
    public mutating func merge(from other: PersonProfile) {
        if !other.name.isEmpty { name = other.name }
        if let b = other.birthday { birthday = b }
        if let a = other.ageYears { ageYears = a }
        if other.sex != .unspecified { sex = other.sex }
        if let h = other.heightCm { heightCm = h }
        if let w = other.weightKg { weightKg = w }
        if !other.goals.isEmpty { goals = other.goals }
        func pick(_ mine: String, _ theirs: String) -> String {
            theirs.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? mine : theirs
        }
        goalNote = pick(goalNote, other.goalNote)
        diagnoses = pick(diagnoses, other.diagnoses)
        medications = pick(medications, other.medications)
        allergiesNote = pick(allergiesNote, other.allergiesNote)
        foodLikes = pick(foodLikes, other.foodLikes)
        foodDislikes = pick(foodDislikes, other.foodDislikes)
        notes = pick(notes, other.notes)
        if !other.avoid.isEmpty { avoid = other.avoid }
        if !other.conditions.isEmpty { conditions = other.conditions }
        if !other.restrictions.isEmpty { restrictions = other.restrictions }
        if !other.medicationList.isEmpty { medicationList = other.medicationList }
        if other.diet != .omnivore { diet = other.diet }
    }
}

public struct ProfileImportSummary: Sendable, Equatable {
    public var profileID = ""
    public var profileName = ""
    public var createdProfile = false
    public var labsAdded = 0
    public var labsUpdated = 0
    public var bodyAdded = 0
    public var dnaImported = false
    public var originImported = false
    public var geneReportImported = false
    public var findings = 0
    public var scans = 0
    public var nights = 0
    /// Kennungen doppelter Profile, die in diesem aufgegangen sind.
    public var replaced: [String] = []

    public init() {}

    public var text: String {
        var parts: [String] = []
        parts.append(createdProfile ? "Profil „\(profileName)“ angelegt" : "Profil „\(profileName)“ aktualisiert")
        if labsAdded > 0 { parts.append("\(labsAdded) Laborwerte neu") }
        if labsUpdated > 0 { parts.append("\(labsUpdated) aktualisiert") }
        if bodyAdded > 0 { parts.append("\(bodyAdded) Messungen") }
        if dnaImported { parts.append("Gen-Varianten") }
        if originImported { parts.append("Herkunft") }
        if geneReportImported { parts.append("DNA-Übersicht") }
        if findings > 0 { parts.append("\(findings) Punkte für die Körperfigur") }
        if scans > 0 { parts.append(scans == 1 ? "1 Körperanalyse" : "\(scans) Körperanalysen") }
        if nights > 0 { parts.append(nights == 1 ? "1 Nacht" : "\(nights) Nächte") }
        if !replaced.isEmpty { parts.append("doppeltes Profil zusammengeführt") }
        return parts.joined(separator: ", ") + "."
    }
}

extension BodyStore {
    /// Laborwerte übernehmen: dieselbe Messungs-ID wird aktualisiert; verschiedene Messungen am selben Tag bleiben erhalten.
    @discardableResult
    public func upsertLabs(_ entries: [LabEntry]) -> (added: Int, updated: Int) {
        var labs = file.labs
        var added = 0
        var updated = 0
        for entry in entries where entry.value.isFinite {
            var replacement = entry
            if labs.contains(where: { $0.id == entry.id && ($0.key != entry.key || $0.date != entry.date) }) {
                replacement.id = entry.id + "@" + entry.date + "@" + entry.key
            }
            if let index = labs.firstIndex(where: { $0.id == replacement.id && $0.key == entry.key && $0.date == entry.date }) {
                if labs[index] != replacement { labs[index] = replacement; updated += 1 }
            } else {
                labs.append(replacement)
                added += 1
            }
        }
        replaceLabs(labs)
        return (added, updated)
    }
}

// MARK: - Profil-Datei (Export/Import)

/// Austauschformat für eine Person: `{"format":"henda-profil","version":1,…}`.
/// Enthält Gesundheitsdaten – nur bewusst teilen.
public struct ProfileBundle: Codable, Sendable {
    public static let formatName = "henda-profil"
    public static let currentVersion = 1

    public var format: String
    public var version: Int
    public var exportedAt: Date
    public var app: String?
    public var profile: PersonProfile
    public var labs: [LabEntry]
    public var body: [BodyEntry]
    public var dna: DNAImport?
    public var herkunft: OriginData?
    public var genbericht: GeneReport?
    public var findings: [BodyFinding]?
    public var links: [BodyLink]?
    public var scans: [BodyScan]?
    /// Nächte und Tageswerte einer Person ohne eigene Verbindung auf diesem iPhone.
    public var days: [DayRecord]?
    public var notes: String?
    /// Kennungen doppelter Profile derselben Person: Daten übernehmen, dann löschen.
    public var replaces: [String]?

    public init(profile: PersonProfile, labs: [LabEntry], body: [BodyEntry] = [], dna: DNAImport? = nil,
                herkunft: OriginData? = nil, genbericht: GeneReport? = nil, findings: [BodyFinding]? = nil, links: [BodyLink]? = nil,
                scans: [BodyScan]? = nil, days: [DayRecord]? = nil, notes: String? = nil, exportedAt: Date = Date()) {
        format = Self.formatName
        version = Self.currentVersion
        self.exportedAt = exportedAt
        app = "Henda"
        self.profile = profile
        self.labs = labs
        self.body = body
        self.dna = dna
        self.herkunft = herkunft
        self.genbericht = genbericht
        self.findings = findings
        self.links = links
        self.scans = scans
        self.days = days
        self.notes = notes
    }

    enum CodingKeys: String, CodingKey { case format, version, exportedAt, app, profile, labs, body, dna, herkunft, genbericht, findings, links, scans, days, notes, replaces }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decode(String.self, forKey: .format)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        exportedAt = (try? c.decodeIfPresent(Date.self, forKey: .exportedAt)) ?? Date()
        app = try c.decodeIfPresent(String.self, forKey: .app)
        profile = try c.decode(PersonProfile.self, forKey: .profile)
        labs = try c.decodeIfPresent([LabEntry].self, forKey: .labs) ?? []
        body = try c.decodeIfPresent([BodyEntry].self, forKey: .body) ?? []
        dna = try c.decodeIfPresent(DNAImport.self, forKey: .dna)
        herkunft = try? c.decodeIfPresent(OriginData.self, forKey: .herkunft)
        genbericht = try? c.decodeIfPresent(GeneReport.self, forKey: .genbericht)
        findings = ((try? c.decodeIfPresent(LossyList<BodyFinding>.self, forKey: .findings)) ?? nil)?.elements
        links = ((try? c.decodeIfPresent(LossyList<BodyLink>.self, forKey: .links)) ?? nil)?.elements
        scans = ((try? c.decodeIfPresent(LossyList<BodyScan>.self, forKey: .scans)) ?? nil)?.elements
        days = ((try? c.decodeIfPresent(LossyList<DayRecord>.self, forKey: .days)) ?? nil)?.elements
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        replaces = try? c.decodeIfPresent([String].self, forKey: .replaces)
    }

    public func encoded() -> Data {
        var copy = self
        copy.profile.isThisDevice = false
        copy.profile.aiSharing = false
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return (try? encoder.encode(copy)) ?? Data()
    }

    /// Liest nur die Formatkennung. Die Reihenfolge und Größe der übrigen Felder sind beliebig.
    public static func looksLikeBundle(_ data: Data) -> Bool {
        struct Header: Decodable { let format: String? }
        return (try? JSONDecoder().decode(Header.self, from: data))?.format == formatName
    }

    public static func decode(_ data: Data) throws -> ProfileBundle {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let bundle: ProfileBundle
        do {
            bundle = try decoder.decode(ProfileBundle.self, from: data)
        } catch {
            throw ProfileBundleError.unreadable
        }
        guard bundle.format == formatName else { throw ProfileBundleError.wrongFormat }
        guard bundle.version <= currentVersion else { throw ProfileBundleError.tooNew(bundle.version) }
        return bundle
    }
}

public enum ProfileBundleError: LocalizedError, Equatable {
    case unreadable, wrongFormat, tooNew(Int)

    public var errorDescription: String? {
        switch self {
        case .unreadable: return "Die Profil-Datei ist beschädigt oder unvollständig."
        case .wrongFormat: return "Das ist keine Henda-Profil-Datei."
        case .tooNew(let v): return "Die Profil-Datei hat Version \(v) – bitte Henda aktualisieren."
        }
    }
}
