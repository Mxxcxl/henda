import Foundation

// Verlauf eines Werts mit Normalbereich: Woche, Monat, 3 Monate, Jahr – mit Durchschnitt, Tagen im Bereich,
// Trend und Wochentagen. Eine Rechnung für Schlaf, Puls, HRV, Atmung, Temperatur, Gewicht …

public enum VitalSpan: String, CaseIterable, Sendable, Identifiable {
    case day, week, month, quarter, year

    public var id: String { rawValue }

    public func label(_ lang: PulseLanguage) -> String {
        switch self {
        case .day: return lang == .de ? "T" : "D"
        case .week: return "W"
        case .month: return "M"
        case .quarter: return lang == .de ? "3 M" : "3 M"
        case .year: return lang == .de ? "J" : "Y"
        }
    }

    /// Länge in Tagen (gleitendes Fenster bis heute).
    public var days: Int {
        switch self {
        case .day: return 1
        case .week: return 7
        case .month: return 31
        case .quarter: return 91
        case .year: return 365
        }
    }

    /// Tage je Punkt im Diagramm.
    public var bucketDays: Int {
        switch self {
        case .day, .week, .month: return 1
        case .quarter: return 7
        case .year: return 30
        }
    }
}

public struct VitalPoint: Sendable, Equatable, Identifiable {
    /// Letzter Tag des Abschnitts.
    public let day: String
    public let firstDay: String
    public let value: Double
    /// Messungen im Abschnitt.
    public let count: Int
    /// Lage im Fenster, 0 (links) bis 1 (rechts).
    public let x: Double

    public var id: String { day }
}

public struct VitalWindow: Sendable {
    public let span: VitalSpan
    public let firstDay: String
    public let lastDay: String
    public let points: [VitalPoint]
    /// Durchschnitt über alle Messtage (nicht über die Abschnitte).
    public let average: Double?
    public let measuredDays: Int
    /// Messtage innerhalb des Normalbereichs.
    public let daysInRange: Int
    public let minimum: Double?
    public let maximum: Double?
}

public struct VitalTrend: Sendable, Equatable {
    public let days: Int
    public let recent: Double
    public let before: Double
    public var delta: Double { recent - before }
}

public enum VitalHistory {
    /// Fenster, das `offset` Längen vor heute endet (0 = bis heute).
    public static func window(_ samples: [String: Double], span: VitalSpan, offset: Int = 0, today: String = DayKey.today(), range: NormalRange? = nil) -> VitalWindow {
        let last = DayKey.addDays(today, -max(0, offset) * span.days)
        let first = DayKey.addDays(last, -(span.days - 1))
        let inside = samples.filter { $0.key >= first && $0.key <= last && $0.value.isFinite }
        var points: [VitalPoint] = []
        let bucket = span.bucketDays
        let buckets = (span.days + bucket - 1) / bucket
        // Von rechts nach links einteilen, damit der jüngste Abschnitt immer voll ist.
        for index in 0..<buckets {
            let end = DayKey.addDays(last, -index * bucket)
            let start = max(first, DayKey.addDays(end, -(bucket - 1)))
            let values = DayKey.keys(from: start, to: end).compactMap { inside[$0] }
            guard !values.isEmpty else { continue }
            let x = buckets == 1 ? 0.5 : 1 - Double(index) / Double(buckets - 1)
            points.append(VitalPoint(day: end, firstDay: start, value: Stats.mean(values), count: values.count, x: x))
        }
        let all = Array(inside.values)
        return VitalWindow(span: span, firstDay: first, lastDay: last, points: points.reversed(),
                           average: all.isEmpty ? nil : Stats.mean(all), measuredDays: all.count,
                           daysInRange: range.map { r in all.filter { r.state($0) == .inRange }.count } ?? 0,
                           minimum: all.min(), maximum: all.max())
    }

    /// Persönlicher Bereich: Mittel ± 1,65 Standardabweichungen der letzten 30 Messtage vor `day`.
    public static func personalRange(_ samples: [String: Double], before day: String, minimumHalfWidth: Double, onlyLower: Bool = false) -> NormalRange? {
        let start = DayKey.addDays(day, -60)
        let values = samples.filter { $0.key < day && $0.key >= start && $0.value.isFinite }.sorted { $0.key < $1.key }.suffix(30).map(\.value)
        guard let baseline = Stats.baseline(values), baseline.isReliable else { return nil }
        let half = max(1.65 * baseline.sd, minimumHalfWidth)
        return NormalRange(lower: baseline.mean - half, upper: onlyLower ? nil : baseline.mean + half,
                           source: "dein Bereich aus \(values.count) Messtagen")
    }

    /// Mittel der letzten `days` Messtage gegen die `days` Messtage davor.
    public static func trend(_ samples: [String: Double], days: Int, until day: String = DayKey.today()) -> VitalTrend? {
        func mean(_ from: String, _ to: String) -> Double? {
            let v = samples.filter { $0.key >= from && $0.key <= to && $0.value.isFinite }.map(\.value)
            return v.count * 2 >= days ? Stats.mean(v) : nil
        }
        let split = DayKey.addDays(day, -days)
        guard let recent = mean(DayKey.addDays(split, 1), day), let before = mean(DayKey.addDays(split, -days + 1), split) else { return nil }
        return VitalTrend(days: days, recent: recent, before: before)
    }

    /// Durchschnitt je Wochentag (Mo = 0 … So = 6) der letzten 8 Wochen.
    public static func weekdays(_ samples: [String: Double], until day: String = DayKey.today()) -> [Double?] {
        let start = DayKey.addDays(day, -55)
        var sums = [Double](repeating: 0, count: 7), counts = [Int](repeating: 0, count: 7)
        for (key, value) in samples where key >= start && key <= day && value.isFinite {
            guard let date = DayKey.date(from: key) else { continue }
            let index = (Calendar.current.component(.weekday, from: date) + 5) % 7
            sums[index] += value
            counts[index] += 1
        }
        return zip(sums, counts).map { $1 == 0 ? nil : $0 / Double($1) }
    }

    /// Achsenbereich, der Werte und Normalbereich sauber zeigt.
    public static func scale(_ window: VitalWindow, range: NormalRange?, floor: Double? = nil) -> ClosedRange<Double> {
        var values = window.points.map(\.value)
        if let lower = range?.lower { values.append(lower) }
        if let upper = range?.upper { values.append(upper) }
        guard var lo = values.min(), var hi = values.max() else { return 0...1 }
        if hi - lo < 1e-9 { lo -= 1; hi += 1 }
        let pad = (hi - lo) * 0.12
        lo = floor ?? lo - pad
        hi += pad
        return lo...max(hi, lo + 1e-6)
    }

    /// Linie an den Grenzen des Normalbereichs teilen, damit jedes Stück genau eine Farbe hat.
    /// Gibt Anteile 0…1 der Strecke mit „im Bereich“ zurück.
    public static func pieces(from a: Double, to b: Double, range: NormalRange?) -> [(start: Double, end: Double, inside: Bool)] {
        guard let range else { return [(0, 1, true)] }
        var cuts: [Double] = [0, 1]
        if abs(b - a) > 1e-12 {
            for limit in [range.lower, range.upper].compactMap({ $0 }) {
                let t = (limit - a) / (b - a)
                if t > 0 && t < 1 { cuts.append(t) }
            }
        }
        cuts.sort()
        return zip(cuts, cuts.dropFirst()).map { s, e in
            let mid = a + (b - a) * (s + e) / 2
            return (s, e, range.state(mid) == .inRange)
        }
    }
}

/// Sichtbarer Ausschnitt einer Zeitachse, 0…1. Zoomt um den Punkt unter den Fingern und bleibt immer im Rahmen.
public struct ZoomWindow: Sendable, Equatable {
    public private(set) var start: Double
    public private(set) var length: Double
    public let minimumLength: Double

    public init(minimumLength: Double = 0.06) {
        start = 0
        length = 1
        self.minimumLength = minimumLength
    }

    public var isZoomed: Bool { length < 0.999 }
    public var end: Double { start + length }

    /// `factor` > 1 vergrößert; `anchor` 0…1 = Stelle im sichtbaren Ausschnitt, die stehen bleibt.
    public mutating func zoom(by factor: Double, anchor: Double) {
        guard factor.isFinite, factor > 0 else { return }
        let a = Stats.clamp(anchor, 0, 1)
        let fixed = start + length * a
        length = Stats.clamp(length / factor, minimumLength, 1)
        start = Stats.clamp(fixed - length * a, 0, 1 - length)
    }

    /// Verschieben um einen Anteil des sichtbaren Ausschnitts (positiv = später).
    public mutating func pan(by fraction: Double) {
        guard fraction.isFinite else { return }
        start = Stats.clamp(start + fraction * length, 0, 1 - length)
    }

    public mutating func reset() {
        start = 0
        length = 1
    }

    /// Stelle der ganzen Achse (0…1) → Stelle im sichtbaren Ausschnitt (kann außerhalb 0…1 liegen).
    public func visible(_ t: Double) -> Double { (t - start) / length }
    public func position(_ visible: Double) -> Double { start + visible * length }
}
