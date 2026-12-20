import Foundation

/// Ein Messpunkt im Laborverlauf.
public struct LabPoint: Sendable, Identifiable, Equatable {
    public let id: String
    public let date: String
    public let day: Date
    public let value: Double
    public let valueText: String
    public let status: LabStatus?
    public let lab: String?
    public let note: String?
    public let refMin: Double?
    public let refMax: Double?
}

/// Richtung einer Veränderung, bewertet nach Gesundheit (nicht nach Zahl).
public enum LabChangeKind: String, Sendable {
    case improved, worsened, stable, unclear

    public var label: String {
        switch self {
        case .improved: return "besser"
        case .worsened: return "schlechter"
        case .stable: return "gleich"
        case .unclear: return "–"
        }
    }
}

public struct LabChange: Sendable, Equatable {
    public let fromDate: String
    public let fromValue: Double
    public let toValue: Double
    public let kind: LabChangeKind

    public var delta: Double { toValue - fromValue }
    public var percent: Double? { fromValue != 0 ? (toValue - fromValue) / abs(fromValue) * 100 : nil }
}

/// Alle Messungen eines Laborwerts mit Vergleichen.
public struct LabSeries: Sendable, Identifiable {
    public let key: String
    public let name: String
    public let group: String
    public let unit: String
    public let better: LabBetter
    public let points: [LabPoint]
    /// Referenzbereich des letzten Werts (für das Band im Diagramm).
    public let refMin: Double?
    public let refMax: Double?
    public let referenceText: String?

    public var id: String { key }
    public var latest: LabPoint? { points.last }
    public var previous: LabPoint? { points.count >= 2 ? points[points.count - 2] : nil }

    public var changeVsPrevious: LabChange? {
        guard let latest, let previous else { return nil }
        return LabTrends.change(from: previous, to: latest, series: self)
    }

    /// Vergleich mit dem Wert, der am nächsten an „vor `years` Jahren“ liegt (±9 Monate).
    public func changeVsYearsAgo(_ years: Int) -> LabChange? {
        guard let latest, let target = Calendar.current.date(byAdding: .year, value: -years, to: latest.day) else { return nil }
        let tolerance: TimeInterval = 274 * 86400
        let candidates = points.dropLast().filter { abs($0.day.timeIntervalSince(target)) <= tolerance }
        guard let best = candidates.min(by: { abs($0.day.timeIntervalSince(target)) < abs($1.day.timeIntervalSince(target)) }) else { return nil }
        return LabTrends.change(from: best, to: latest, series: self)
    }

    public var min: Double? { points.map(\.value).min() }
    public var max: Double? { points.map(\.value).max() }
}

/// Zusammenfassung einer Gruppe (z. B. „Leber“).
public struct LabGroupSummary: Sendable, Identifiable {
    public let group: String
    public let series: [LabSeries]
    public var id: String { group }

    public var outOfRange: Int { series.filter { $0.latest?.status == .high || $0.latest?.status == .low }.count }
    public var improved: Int { series.filter { $0.changeVsPrevious?.kind == .improved }.count }
    public var worsened: Int { series.filter { $0.changeVsPrevious?.kind == .worsened }.count }
}

public enum LabTrends {
    /// Unter dieser relativen Änderung (bezogen auf die Breite des Referenzbereichs bzw. den Wert) gilt „gleich“.
    public static let stableThreshold = 0.05

    public static func series(_ entries: [LabEntry]) -> [LabSeries] {
        var byKey: [String: [LabEntry]] = [:]
        for entry in entries where entry.value.isFinite {
            if var normalized = LabUnits.canonical(entry) {
                if let marker = LabCatalog.marker(for: entry.key) { normalized.unit = marker.unit }
                if normalized.value != entry.value || normalized.displayUnit != entry.displayUnit {
                    let original = "Befund: " + entry.valueText + " " + entry.displayUnit
                    normalized.note = [entry.note, original].compactMap { $0 }.joined(separator: " · ")
                    let text = (entry.display ?? "").lowercased()
                    if text.hasPrefix("<") || text.hasPrefix("unter") { normalized.display = "< " + BodyFormat.compact(normalized.value) }
                    if text.hasPrefix(">") || text.hasPrefix("über") { normalized.display = "> " + BodyFormat.compact(normalized.value) }
                    normalized.refText = nil
                }
                byKey[entry.key, default: []].append(normalized)
            } else {
                // Unbekannte Einheiten werden nicht in einen anderen Verlauf gemischt.
                let key = entry.key + "@" + LabUnits.norm(entry.displayUnit)
                byKey[key, default: []].append(entry)
            }
        }
        var out: [LabSeries] = []
        for (key, list) in byKey {
            // Mehrere Befunde am selben Tag sind eigenständige Beobachtungen.
            let sorted = list.enumerated().sorted {
                $0.element.date == $1.element.date ? $0.offset < $1.offset : $0.element.date < $1.element.date
            }.map(\.element)
            guard let last = sorted.last else { continue }
            let marker = LabCatalog.marker(for: key)
            // Einheitliche Nachkommastellen je Verlauf (6,0 neben 6,2 statt 6 neben 6,2).
            let digits = sorted.map { decimals($0.value) }.max() ?? 0
            let points: [LabPoint] = sorted.compactMap { e in
                guard let day = DayKey.date(from: e.date) else { return nil }
                let range = e.effectiveRange
                let text = (e.display?.isEmpty == false) ? e.valueText : BodyFormat.de(e.value, digits)
                return LabPoint(id: e.id, date: e.date, day: day, value: e.value, valueText: text, status: e.status,
                                lab: e.lab, note: e.note, refMin: range.min, refMax: range.max)
            }
            guard !points.isEmpty else { continue }
            let range = last.effectiveRange
            out.append(LabSeries(key: key, name: last.displayName, group: last.displayGroup, unit: last.displayUnit,
                                 better: marker?.better ?? betterFromRange(range.min, range.max),
                                 points: points, refMin: range.min, refMax: range.max, referenceText: last.referenceText))
        }
        return out.sorted {
            let a = LabCatalog.groupRank($0.group), b = LabCatalog.groupRank($1.group)
            if a != b { return a < b }
            if $0.group != $1.group { return $0.group < $1.group }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    /// Benötigte Nachkommastellen (0–2) einer Zahl.
    static func decimals(_ v: Double) -> Int {
        if abs(v - v.rounded()) < 0.005 { return 0 }
        if abs(v * 10 - (v * 10).rounded()) < 0.05 { return 1 }
        return 2
    }

    public static func groups(_ series: [LabSeries]) -> [LabGroupSummary] {
        var order: [String] = []
        var byGroup: [String: [LabSeries]] = [:]
        for s in series {
            if byGroup[s.group] == nil { order.append(s.group) }
            byGroup[s.group, default: []].append(s)
        }
        return order.map { LabGroupSummary(group: $0, series: byGroup[$0] ?? []) }
    }

    static func betterFromRange(_ lo: Double?, _ hi: Double?) -> LabBetter {
        switch (lo, hi) {
        case (nil, .some): return .lower
        case (.some, nil): return .higher
        default: return .range
        }
    }

    /// Abstand zum Referenzbereich in „Bereichsbreiten“ (0 = drin). nil ohne Grenzen.
    static func distanceOutside(_ v: Double, _ lo: Double?, _ hi: Double?) -> Double? {
        guard lo != nil || hi != nil else { return nil }
        let width: Double = {
            if let lo, let hi, hi > lo { return hi - lo }
            return Swift.max(abs(hi ?? lo ?? 1), 1e-6)
        }()
        if let hi, v > hi { return (v - hi) / width }
        if let lo, v < lo { return (lo - v) / width }
        return 0
    }

    /// Bewertet eine Veränderung: zuerst, ob der Wert in den Referenzbereich hinein oder heraus wandert,
    /// sonst nach der Richtung des Werts (z. B. LDL: kleiner = besser).
    public static func change(from a: LabPoint, to b: LabPoint, series: LabSeries) -> LabChange {
        let lo = b.refMin ?? series.refMin
        let hi = b.refMax ?? series.refMax
        let scale: Double = {
            if let lo, let hi, hi > lo { return hi - lo }
            return Swift.max(abs(a.value), abs(b.value), 1e-6)
        }()
        // Liegt mindestens ein Wert außerhalb des Referenzbereichs, zählt der Abstand zur Grenze
        // (HbA1c 6,0 → 6,2 bei Grenze 5,6 ist „schlechter“, auch wenn die Zahl nur um 3 % steigt).
        if let da = distanceOutside(a.value, lo, hi), let db = distanceOutside(b.value, lo, hi), da > 0 || db > 0,
           abs(db - da) >= 0.02 {
            return LabChange(fromDate: a.date, fromValue: a.value, toValue: b.value, kind: db < da ? .improved : .worsened)
        }
        let relative = abs(b.value - a.value) / scale
        if relative < stableThreshold {
            return LabChange(fromDate: a.date, fromValue: a.value, toValue: b.value, kind: .stable)
        }
        var kind: LabChangeKind = .unclear
        do {
            switch series.better {
            case .lower: kind = b.value < a.value ? .improved : .worsened
            case .higher: kind = b.value > a.value ? .improved : .worsened
            case .range:
                // Beide im Bereich: näher an der Mitte ist besser.
                if let lo, let hi {
                    let mid = (lo + hi) / 2
                    kind = abs(b.value - mid) < abs(a.value - mid) ? .improved : .worsened
                } else {
                    kind = .unclear
                }
            }
        }
        return LabChange(fromDate: a.date, fromValue: a.value, toValue: b.value, kind: kind)
    }

    /// Kurze Sätze „Was hat sich verändert“ für die Übersicht (neueste Abnahme gegen die vorherige).
    public static func headline(_ series: [LabSeries]) -> (improved: [LabSeries], worsened: [LabSeries], outOfRange: [LabSeries]) {
        let improved = series.filter { $0.changeVsPrevious?.kind == .improved }
        let worsened = series.filter { $0.changeVsPrevious?.kind == .worsened }
        let out = series.filter { $0.latest?.status == .high || $0.latest?.status == .low }
        return (improved, worsened, out)
    }

    /// Abnahmetage (neueste zuerst).
    public static func drawDays(_ entries: [LabEntry]) -> [String] {
        Array(Set(entries.map(\.date))).sorted(by: >)
    }
}
