import Foundation

/// Eingaben für den KI-Kontext einer Person.
public struct ProfileContextInput: Sendable {
    public var profile: PersonProfile
    public var labs: [LabEntry]
    public var dna: [DNAFinding]
    public var body: [BodyEntry]
    /// Nur für das Profil auf diesem iPhone: Schlaf-Zusammenfassung (z. B. 30 Tage).
    public var sleep: String?
    /// Henda-Alter und Tempo als Text.
    public var age: String?
    /// Weitere Zeilen (Training, Ruhepuls …).
    public var extra: [String]
    public var today: String

    public init(profile: PersonProfile, labs: [LabEntry], dna: [DNAFinding] = [], body: [BodyEntry] = [], sleep: String? = nil,
                age: String? = nil, extra: [String] = [], today: String = DayKey.today()) {
        self.profile = profile
        self.labs = labs
        self.dna = dna
        self.body = body
        self.sleep = sleep
        self.age = age
        self.extra = extra
        self.today = today
    }
}

/// Ein Abschnitt dessen, was an die KI geht (für die Anzeige „Was wird gesendet?“).
public struct ProfileContextSection: Sendable, Identifiable {
    public let title: String
    public let text: String
    public var id: String { title }
}

/// Baut aus einem Profil den Text, den „KI fragen“ mitschickt. Der Nutzer sieht vorher genau diese Abschnitte.
public enum ProfileContext {
    public static func sections(_ input: ProfileContextInput) -> [ProfileContextSection] {
        var out: [ProfileContextSection] = []
        let p = input.profile
        var person: [String] = ["Name: \(p.name)"]
        if let age = p.age() { person.append("Alter: \(age) Jahre") }
        if p.sex != .unspecified { person.append("Geschlecht: \(p.sex.label)") }
        if let h = p.heightCm { person.append("Größe: \(BodyFormat.de(h, 0)) cm") }
        let weight = input.body.last(where: { $0.weight != nil })?.weight ?? p.weightKg
        if let w = weight { person.append("Gewicht: \(BodyFormat.de(w, 1)) kg") }
        if let analysis = input.body.last(where: { $0.visceralFat != nil || $0.muscleKg != nil || $0.bodyFat != nil }) {
            var parts: [String] = []
            if let f = analysis.bodyFat { parts.append("Körperfett \(BodyFormat.de(f, 1)) %") }
            if let v = analysis.visceralFat { parts.append("Viszeralfett \(BodyFormat.de(v, 0))") }
            if let m = analysis.muscleKg { parts.append("Muskelmasse \(BodyFormat.de(m, 1)) kg") }
            if let l = analysis.leanKg { parts.append("fettfreie Masse \(BodyFormat.de(l, 1)) kg") }
            person.append("Körperanalyse \(analysis.date)\(analysis.source.map { " (\($0), Schätzung)" } ?? ""): " + parts.joined(separator: ", "))
        }
        if let bp = BodyEntry.latestBP(input.body) { person.append("Blutdruck zuletzt: \(BodyFormat.de(bp.sys, 0))/\(BodyFormat.de(bp.dia, 0)) mmHg (\(bp.date))") }
        if !p.goals.isEmpty { person.append("Ziele: \(p.goals.map(\.label).joined(separator: ", "))") }
        if !p.goalNote.isEmpty { person.append("Ziel-Notiz: \(p.goalNote)") }
        person.append("Ernährungsform: \(p.diet.label)")
        out.append(ProfileContextSection(title: "Person & Ziele", text: person.joined(separator: "\n")))

        var notes: [String] = []
        if !p.conditions.isEmpty { notes.append("Erkrankungen: \(p.conditions.map(\.label).joined(separator: ", "))") }
        if !p.restrictions.isEmpty { notes.append("Einschränkungen Training: " + p.restrictions.map { "\($0.label) (\($0.avoidText))" }.joined(separator: "; ")) }
        if !p.diagnoses.isEmpty { notes.append("Diagnosen: \(p.diagnoses)") }
        if !p.medicationsText.isEmpty { notes.append("Medikamente: \(p.medicationsText)") }
        if !p.avoid.isEmpty { notes.append("Allergene meiden: \(p.avoid.map(\.label).joined(separator: ", "))") }
        if !p.allergiesNote.isEmpty { notes.append("Allergien/Unverträglichkeiten: \(p.allergiesNote)") }
        if !p.foodLikes.isEmpty { notes.append("Isst gern: \(p.foodLikes)") }
        if !p.foodDislikes.isEmpty { notes.append("Isst nicht gern: \(p.foodDislikes)") }
        if !p.notes.isEmpty { notes.append("Notizen: \(p.notes)") }
        if !notes.isEmpty { out.append(ProfileContextSection(title: "Diagnosen, Medikamente, Essen", text: notes.joined(separator: "\n"))) }

        let series = LabTrends.series(input.labs)
        if !series.isEmpty {
            var lines: [String] = ["Format: Wert (Datum) – neueste zuletzt; Referenz laut Labor."]
            for s in series {
                let values = s.points.suffix(12).map { "\($0.valueText) (\($0.date))" }.joined(separator: ", ")
                let ref = s.referenceText.map { ", Ref. \($0)" } ?? ""
                let status = s.latest?.status.map { ", zuletzt \($0.label)" } ?? ""
                lines.append("[\(s.group)] \(s.name) [\(s.unit)]: \(values)\(ref)\(status)")
            }
            out.append(ProfileContextSection(title: "Laborverlauf (\(series.count) Werte)", text: lines.joined(separator: "\n")))
        }

        let relevant = input.dna.filter { $0.flag == .attention || $0.flag == .good }
        if !relevant.isEmpty {
            let lines = relevant.map { "\($0.variant.gene) \($0.variant.rs) \($0.genotype ?? "?"): \($0.flag.label) – \($0.text)" }
            out.append(ProfileContextSection(title: "DNA (Verbrauchertest, \(relevant.count) relevante Varianten)", text: lines.joined(separator: "\n")))
        }
        if let sleep = input.sleep, !sleep.isEmpty { out.append(ProfileContextSection(title: "Schlaf (Uhr auf diesem iPhone)", text: sleep)) }
        if let age = input.age, !age.isEmpty { out.append(ProfileContextSection(title: "Henda-Alter (Schätzung)", text: age)) }
        if !input.extra.isEmpty { out.append(ProfileContextSection(title: "Weitere Werte", text: input.extra.joined(separator: "\n"))) }
        return out
    }

    public static func text(_ input: ProfileContextInput) -> String {
        sections(input).map { "## \($0.title)\n\($0.text)" }.joined(separator: "\n\n")
    }

    /// Systemanweisung für „KI fragen“.
    public static func systemPrompt(for input: ProfileContextInput) -> String {
        """
        Du bist der Gesundheits-Assistent in der App Henda. Antworte auf Deutsch, ehrlich, konkret und verständlich, \
        ohne zu beschönigen. Heute ist \(input.today). Du sprichst über \(input.profile.name). \
        Nutze die Daten unten (Laborverlauf mit Datum, DNA, Schlaf, Ziele). Nenne Werte mit Datum, erkläre Trends. \
        Du bist kein Arzt und stellst keine Diagnosen; bei auffälligen Werten rätst du zur ärztlichen Abklärung. \
        Empfiehl niemals, Medikamente abzusetzen, zu ändern oder neu zu beginnen – verweise dafür an den Arzt. \
        Verbraucher-Gentests sind nicht klinisch validiert. Wenn Daten fehlen, sag das.

        \(text(input))
        """
    }
}
