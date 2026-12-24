import Foundation

// Körperfigur: Jede Region sammelt Laborwerte, Messungen, Diagnosen, Gen-Hinweise und eigene Befunde
// und zeigt den dringendsten Stand als Farbe. Regionen und Regeln wie in web/js/koerperkarte.js – beide gleich halten.

public enum BodyRegion: String, Codable, CaseIterable, Sendable, Identifiable {
    case gene, lunge, leber, blut, nieren, hormone, knochen, kopf, hals, herz, magen, stoffwechsel, muskeln

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .gene: return "Gene & Familie"
        case .lunge: return "Lunge"
        case .leber: return "Leber & Medikamente"
        case .blut: return "Blut & Eisen"
        case .nieren: return "Nieren & Blase"
        case .hormone: return "Hormone"
        case .knochen: return "Knochen & Gelenke"
        case .kopf: return "Kopf & Schlaf"
        case .hals: return "Schilddrüse"
        case .herz: return "Herz & Kreislauf"
        case .magen: return "Magen & Darm"
        case .stoffwechsel: return "Zucker & Stoffwechsel"
        case .muskeln: return "Gewicht & Muskeln"
        }
    }

    static func of(labKey: String, group: String?) -> BodyRegion {
        if labKey == "vitd" { return .knochen }
        return byGroup(group) ?? byGroup(LabCatalog.marker(for: labKey)?.group) ?? .blut
    }

    private static func byGroup(_ group: String?) -> BodyRegion? {
        switch group {
        case "Zucker", "Stoffwechsel": return .stoffwechsel
        case "Fette", "Herz & Muskel": return .herz
        case "Leber": return .leber
        case "Niere": return .nieren
        case "Blutbild", "Eisen", "Vitamine", "Entzündung", "Gerinnung": return .blut
        case "Mineralstoffe": return .knochen
        case "Schilddrüse": return .hals
        case "Hormone": return .hormone
        default: return nil
        }
    }

    static func of(_ condition: HealthCondition) -> BodyRegion {
        switch condition {
        case .reflux, .gastritis, .diverticulosis: return .magen
        case .fattyLiver: return .leber
        case .sleepApnea: return .kopf
        case .atrialFibrillation, .hypertension, .hypercholesterolemia: return .herz
        case .gout: return .knochen
        case .kidneyDisease: return .nieren
        case .diabetes: return .stoffwechsel
        }
    }
}

public enum FindingStatus: String, Codable, Sendable, CaseIterable {
    case none, ok, watch, open, alert

    public var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }

    public var label: String {
        switch self {
        case .alert: return "Handeln"
        case .open: return "Offen"
        case .watch: return "Beobachten"
        case .ok: return "Gut"
        case .none: return "Keine Daten"
        }
    }

    public var hex: String {
        switch self {
        case .alert: return "#ef5350"
        case .open: return "#4a9dff"
        case .watch: return "#f5c542"
        case .ok: return "#2fd673"
        case .none: return "#6f6f78"
        }
    }
}

/// Ein Punkt an der Körperfigur: aus der Profil-Datei oder automatisch aus Labor, Messung und Diagnose.
public struct BodyFinding: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var region: BodyRegion
    public var title: String
    public var status: FindingStatus
    public var kind: String?
    public var value: String?
    public var text: String?
    /// Was zu tun ist.
    public var todo: String?
    public var date: String?
    public var source: String?
    /// Laborwert, der dazugehört (öffnet den Verlauf).
    public var lab: String?
    /// Automatisch erzeugt (nicht gespeichert).
    public var auto: Bool?

    public init(id: String, region: BodyRegion, title: String, status: FindingStatus, kind: String? = nil, value: String? = nil,
                text: String? = nil, todo: String? = nil, date: String? = nil, source: String? = nil, lab: String? = nil, auto: Bool? = nil) {
        self.id = id
        self.region = region
        self.title = title
        self.status = status
        self.kind = kind
        self.value = value
        self.text = text
        self.todo = todo
        self.date = date
        self.source = source
        self.lab = lab
        self.auto = auto
    }
}

/// Zusammenhang zwischen zwei Regionen.
public struct BodyLink: Codable, Sendable, Equatable {
    public var from: BodyRegion
    public var to: BodyRegion
    public var text: String

    public init(from: BodyRegion, to: BodyRegion, text: String) {
        self.from = from
        self.to = to
        self.text = text
    }
}

/// Liste, die unbekannte Einträge überspringt, statt die ganze Datei abzulehnen.
public struct LossyList<Element: Codable>: Codable {
    public var elements: [Element]

    private struct Skip: Codable {}

    public init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        var out: [Element] = []
        while !c.isAtEnd {
            if let item = try? c.decode(Element.self) { out.append(item) } else { _ = try c.decode(Skip.self) }
        }
        elements = out
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        for e in elements { try c.encode(e) }
    }
}

public struct BodyMap: Sendable {
    public struct Region: Sendable, Identifiable {
        public let region: BodyRegion
        public let findings: [BodyFinding]
        public var id: String { region.rawValue }
        public var status: FindingStatus { findings.first?.status ?? .none }
    }

    public let regions: [Region]
    public let links: [BodyLink]

    public func region(_ id: BodyRegion) -> Region? { regions.first { $0.region == id } }

    public func neighbours(of id: BodyRegion) -> [(region: BodyRegion, text: String)] {
        links.compactMap { l in l.from == id ? (l.to, l.text) : l.to == id ? (l.from, l.text) : nil }
    }

    /// Die dringendsten Punkte über alle Regionen.
    public func top(_ n: Int = 4) -> [BodyFinding] {
        let all = regions.flatMap(\.findings).enumerated().filter { $0.element.status.rank >= FindingStatus.open.rank }
        return all.sorted { a, b in
            a.element.status.rank == b.element.status.rank ? a.offset < b.offset : a.element.status.rank > b.element.status.rank
        }.prefix(n).map(\.element)
    }

    public static func build(profile: PersonProfile, file: BodyFile, heightCm: Double?, systolic: Double? = nil, geneHints: [String] = []) -> BodyMap {
        var by: [BodyRegion: [BodyFinding]] = [:]
        let own = file.findings
        let covered = Set(own.compactMap(\.lab))
        for f in own { by[f.region, default: []].append(f) }

        for e in LabEntry.latest(file.labs).values.sorted(by: { $0.key < $1.key }) where !covered.contains(e.key) {
            let region = BodyRegion.of(labKey: e.key, group: e.group)
            let status: FindingStatus
            var text = ""
            switch e.status {
            case .ok?: status = .ok
            case .borderline?, .high?, .low?: status = .watch
            default: status = .none
            }
            if let s = e.status {
                text = s.label
                if let reference = e.referenceText { text += " (Referenz \(reference))" }
            }
            by[region, default: []].append(BodyFinding(id: "lab-\(e.key)", region: region, title: e.displayName, status: status, kind: "labor",
                                                       value: "\(e.valueText) \(e.displayUnit)".trimmingCharacters(in: .whitespaces),
                                                       text: text, date: e.date, lab: e.key, auto: true))
        }

        func has(_ region: BodyRegion, _ kind: String) -> Bool { own.contains { $0.region == region && $0.kind == kind } }
        let weights = file.body.filter { $0.weight != nil }.sorted { $0.date < $1.date }
        if let last = weights.last, let w = last.weight, !has(.muskeln, "messung") {
            let bmi = BodyMath.bmi(weightKg: w, heightCm: heightCm)
            let status: FindingStatus = bmi.map { $0 < 18.5 || $0 >= 30 ? .alert : $0 < 20 || $0 >= 25 ? .watch : .ok } ?? .none
            by[.muskeln, default: []].append(BodyFinding(id: "auto-weight", region: .muskeln, title: "Gewicht", status: status, kind: "messung",
                                                         value: "\(BodyFormat.de(w, 1)) kg",
                                                         text: bmi.map { "BMI \(BodyFormat.de($0, 1))" } ?? "Für den BMI fehlt die Größe im Profil.",
                                                         date: last.date, auto: true))
        }
        if let bp = file.body.filter({ $0.systolic != nil && $0.diastolic != nil }).max(by: { $0.date < $1.date }),
           let sys = bp.systolic, let dia = bp.diastolic, !has(.herz, "messung") {
            let status: FindingStatus = sys >= 140 || dia >= 90 ? .alert : sys >= 130 || dia >= 85 || sys < 90 ? .watch : .ok
            by[.herz, default: []].append(BodyFinding(id: "auto-bp", region: .herz, title: "Blutdruck", status: status, kind: "messung",
                                                      value: "\(BodyFormat.de(sys, 0))/\(BodyFormat.de(dia, 0)) mmHg",
                                                      text: "Letzte eingetragene Messung.", date: bp.date, auto: true))
        }
        for c in profile.conditions {
            let region = BodyRegion.of(c)
            by[region, default: []].append(BodyFinding(id: "cond-\(c.rawValue)", region: region, title: c.label, status: .watch, kind: "diagnose",
                                                       text: "Aus dem Profil.", auto: true))
        }
        for r in profile.restrictions {
            by[.knochen, default: []].append(BodyFinding(id: "res-\(r.rawValue)", region: .knochen, title: "\(r.label) schonen", status: .watch,
                                                         kind: "diagnose", text: r.avoidText, auto: true))
        }
        if !geneHints.isEmpty, !has(.gene, "gene") {
            by[.gene, default: []].append(BodyFinding(id: "auto-dna", region: .gene, title: "\(geneHints.count) Gen-Hinweise", status: .watch, kind: "gene",
                                                      text: geneHints.prefix(6).joined(separator: ", ") + ". Veranlagung, keine Diagnose.", auto: true))
        }

        let regions = BodyRegion.allCases.map { region -> Region in
            let list = (by[region] ?? []).enumerated().sorted { a, b in
                if a.element.status.rank != b.element.status.rank { return a.element.status.rank > b.element.status.rank }
                if (a.element.auto == true) != (b.element.auto == true) { return a.element.auto != true }
                return a.offset < b.offset
            }
            return Region(region: region, findings: list.map(\.element))
        }
        return BodyMap(regions: regions, links: file.links)
    }
}

/// Ansicht der 3D-Figur.
public enum FigureMode: String, CaseIterable, Sendable, Identifiable {
    case befunde, muskeln, fett, aufbau

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .befunde: return "Befunde"
        case .muskeln: return "Muskeln"
        case .fett: return "Fett"
        case .aufbau: return "Aufbau"
        }
    }

    public var needsZones: Bool { self == .muskeln || self == .fett }
}

/// Zustand für den 3D-Betrachter (web/js/koerper3d.js) als JSON.
public enum FigureState {
    static func blend(_ a: (Double, Double, Double), _ b: (Double, Double, Double), _ t: Double) -> String {
        let k = Stats.clamp(t, 0, 1)
        func c(_ x: Double, _ y: Double) -> Int { Int((x + (y - x) * k).rounded()) }
        return String(format: "#%02x%02x%02x", c(a.0, b.0), c(a.1, b.1), c(a.2, b.2))
    }

    /// Farbe einer Zone nach Prozent vom Richtwert.
    public static func zoneHex(_ mode: FigureMode, _ pct: Double?) -> String {
        let p = pct ?? 100
        return mode == .fett
            ? blend((0x7a, 0x5a, 0x1c), (0xff, 0xc3, 0x3d), (p - 60) / 180)
            : blend((0x7a, 0x2f, 0x2a), (0xff, 0x5a, 0x4c), (p - 70) / 45)
    }

    public static func json(map: BodyMap, scan: BodyScan?, mode wanted: FigureMode, selected: String?, sex: BiologicalSex, pulse: Double?, tags showTags: Bool = true) -> String {
        let usable = wanted == .befunde || (wanted == .aufbau ? scan != nil : scan?.hasZones == true)
        let mode = usable ? wanted : .befunde
        var organs: [String: Any] = [:]
        for r in map.regions {
            organs[r.id] = ["color": r.status.hex, "on": r.status != .none, "glow": r.status == .alert ? 1 : 0] as [String: Any]
        }
        let own = BodyRegion(rawValue: selected ?? "")
        var segments: [String: Any] = [:]
        var tags: [[String: Any]] = []
        if mode == .befunde, own == nil, showTags {
            for r in map.regions.filter({ $0.status == .alert }).prefix(3) {
                tags.append(["id": r.id, "text": r.region.label, "sub": FindingStatus.alert.label, "color": FindingStatus.alert.hex])
            }
        } else if mode.needsZones, let scan {
            for zone in BodyZone.allCases {
                guard let z = scan.zone(zone) else { continue }
                let fat = mode == .fett
                let pct = fat ? z.fatPct : z.musclePct, kg = fat ? z.fatKg : z.muscleKg, rating = fat ? z.fatRating : z.muscleRating
                segments[zone.rawValue] = ["color": zoneHex(mode, pct)]
                guard showTags, let kg else { continue }
                tags.append(["id": zone.rawValue, "text": "\(BodyFormat.de(kg, 2)) kg", "sub": pct.map { "\(BodyFormat.de($0, 0)) %" } ?? "",
                             "color": rating == .normal ? FindingStatus.ok.hex : rating == nil ? "#c9c9ce" : FindingStatus.watch.hex])
            }
        }
        let layers: [[String: Any]] = BodyLayer.allCases.map { layer in
            let share = scan.flatMap { s in layer.kg(in: s).map { $0 / s.weight } } ?? 0.25
            return ["color": layer.hex, "share": share]
        }
        let choice: Any
        if mode == .befunde { choice = own?.rawValue ?? NSNull() as Any }
        else if mode == .aufbau { choice = selected.flatMap { Int($0) } ?? NSNull() as Any }
        else { choice = selected.flatMap { BodyZone(rawValue: $0)?.rawValue } ?? NSNull() as Any }
        let beat = pulse.flatMap { $0 > 30 && $0 < 200 ? $0 : nil } ?? 62
        let state: [String: Any] = [
            "mode": mode.rawValue, "sex": sex == .female ? "female" : "male", "organs": organs, "segments": segments, "tags": tags,
            "pulse": beat, "selected": choice, "layers": layers,
            "links": mode == .befunde ? (own.map { map.neighbours(of: $0).map(\.region.rawValue) } ?? []) : [],
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: state, options: [.sortedKeys]) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
}
