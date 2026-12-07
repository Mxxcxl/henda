import Foundation

/// Ergebnis des Alterungstempos.
public struct PaceOfAgingResult: Sendable, Equatable {
    /// Jahre biologisches Alter pro Kalenderjahr: 1,0 = normal, < 1 langsamer,
    /// > 1 schneller. Auf −1,0 … 3,0 begrenzt.
    public let pace: Double
    /// Anzahl Wochenpunkte, auf denen die Schätzung beruht.
    public let weeks: Int
    /// Veränderung des Vital-Alters über den betrachteten Zeitraum (Jahre).
    public let changeYears: Double
    /// Wochenwerte (Sonntag der Woche → Vital-Alter) für die Anzeige.
    public let weekly: [WeeklyAge]
    /// true, solange weniger als 8 Wochen vorliegen.
    public let calibrating: Bool

    public static let range: ClosedRange<Double> = -1...3
}

public struct WeeklyAge: Sendable, Equatable, Identifiable {
    public let weekEnd: String
    public let age: Double
    public var id: String { weekEnd }
}

/// Alterungstempo: Wie schnell ändert sich dein geschätztes biologisches
/// Alter („Vital-Alter“) im Verhältnis zur Kalenderzeit?
///
/// Methode: Pro Kalenderwoche wird das Vital-Alter des letzten Tags genommen
/// (es beruht schon auf einem 30-Tage-Fenster und ist damit geglättet). Über
/// bis zu 26 Wochen wird eine Regressionsgerade gelegt; deren Steigung in
/// Jahren pro Jahr ist die Veränderung. Tempo = 1 + Steigung, weil das
/// Kalenderalter im Modell konstant bleibt. Bei wenig Daten wird die Steigung
/// zur 1,0 hin geschrumpft (ein paar Wochen Rauschen sind kein Trend).
///
/// Ehrlicher Hinweis: Das ist eine Trendanzeige deiner eigenen Messwerte
/// (VO₂max, HRV, Ruhepuls, Schlaf, Aktivität), kein validierter Biomarker.
public enum PaceOfAgingEngine {
    public static let minimumWeeks = 4
    public static let calibrationWeeks = 8
    public static let maxWeeks = 26

    public static func compute(ages: [String: Double], upTo dateKey: String) -> PaceOfAgingResult? {
        let weekly = weeklyAges(ages, upTo: dateKey)
        guard weekly.count >= minimumWeeks,
              let firstDate = DayKey.date(from: weekly.first!.weekEnd) else { return nil }

        let xs: [Double] = weekly.compactMap { point in
            guard let d = DayKey.date(from: point.weekEnd) else { return nil }
            return d.timeIntervalSince(firstDate) / (365.25 * 86400)
        }
        let ys = weekly.map(\.age)
        guard xs.count == ys.count, let slope = regressionSlope(xs: xs, ys: ys) else { return nil }

        // Schrumpfen: volle Gewichtung erst ab 26 Wochen.
        let reliability = min(1, Double(weekly.count) / Double(maxWeeks))
        let pace = Stats.clamp(1 + slope * reliability, PaceOfAgingResult.range.lowerBound, PaceOfAgingResult.range.upperBound)
        return PaceOfAgingResult(
            pace: pace,
            weeks: weekly.count,
            changeYears: (ys.last ?? 0) - (ys.first ?? 0),
            weekly: weekly,
            calibrating: weekly.count < calibrationWeeks
        )
    }

    /// Letzter verfügbarer Tageswert je Kalenderwoche (Woche endet Sonntag).
    static func weeklyAges(_ ages: [String: Double], upTo dateKey: String) -> [WeeklyAge] {
        let start = DayKey.addDays(dateKey, -(maxWeeks * 7 - 1))
        var lastPerWeek: [String: (key: String, age: Double)] = [:]
        for key in DayKey.keys(from: start, to: dateKey) {
            guard let age = ages[key], let date = DayKey.date(from: key) else { continue }
            let weekday = Calendar.current.component(.weekday, from: date) // 1 = So
            let daysUntilSunday = (8 - weekday) % 7
            let sunday = DayKey.addDays(key, daysUntilSunday)
            if let existing = lastPerWeek[sunday], existing.key > key { continue }
            lastPerWeek[sunday] = (key, age)
        }
        return lastPerWeek.keys.sorted().map { WeeklyAge(weekEnd: $0, age: lastPerWeek[$0]!.age) }
    }

    static func regressionSlope(xs: [Double], ys: [Double]) -> Double? {
        guard xs.count >= 2 else { return nil }
        let mx = Stats.mean(xs)
        let my = Stats.mean(ys)
        var num = 0.0
        var den = 0.0
        for i in xs.indices {
            num += (xs[i] - mx) * (ys[i] - my)
            den += (xs[i] - mx) * (xs[i] - mx)
        }
        guard den > 0 else { return nil }
        return num / den
    }
}
