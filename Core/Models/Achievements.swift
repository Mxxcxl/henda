import Foundation

// Serien und Abzeichen – kleine Belohnungen für Gewohnheiten, die wirklich
// etwas bringen (Schlafrhythmus, Bewegung, Journal, Training).

public struct Streak: Sendable, Identifiable {
    public let id: String
    public let title: String
    public let symbol: String
    public let current: Int
    public let best: Int
    public let unit: String
}

public struct Badge: Sendable, Identifiable {
    public let id: String
    public let title: String
    public let detail: String
    public let symbol: String
    public let unlocked: Bool
    public let progress: Double // 0–1
}

public struct AchievementInputs: Sendable {
    public var today: String
    public var sleepPerformanceByDay: [String: Double]
    public var stepsByDay: [String: Int]
    public var journalDays: Set<String>
    public var strengthSessions: Int
    public var cardioSessions: Int
    public var intervalSessions: Int
    public var nutritionDays: Set<String>
    public var labCount: Int
    public var hasDNA: Bool
    public var ecgCount: Int
    public var recoveryGreenDays: Int

    public init(today: String, sleepPerformanceByDay: [String: Double] = [:], stepsByDay: [String: Int] = [:], journalDays: Set<String> = [],
                strengthSessions: Int = 0, cardioSessions: Int = 0, intervalSessions: Int = 0, nutritionDays: Set<String> = [],
                labCount: Int = 0, hasDNA: Bool = false, ecgCount: Int = 0, recoveryGreenDays: Int = 0) {
        self.today = today
        self.sleepPerformanceByDay = sleepPerformanceByDay
        self.stepsByDay = stepsByDay
        self.journalDays = journalDays
        self.strengthSessions = strengthSessions
        self.cardioSessions = cardioSessions
        self.intervalSessions = intervalSessions
        self.nutritionDays = nutritionDays
        self.labCount = labCount
        self.hasDNA = hasDNA
        self.ecgCount = ecgCount
        self.recoveryGreenDays = recoveryGreenDays
    }
}

public enum Achievements {
    /// Aktuelle Serie (bis heute bzw. gestern, falls heute noch offen) und beste Serie.
    public static func streak(_ days: Set<String>, today: String) -> (current: Int, best: Int) {
        guard !days.isEmpty else { return (0, 0) }
        var current = 0
        var cursor = days.contains(today) ? today : DayKey.addDays(today, -1)
        while days.contains(cursor) {
            current += 1
            cursor = DayKey.addDays(cursor, -1)
        }
        var best = 0
        var run = 0
        var previous: String?
        for day in days.sorted() {
            if let previous, DayKey.addDays(previous, 1) == day { run += 1 } else { run = 1 }
            best = max(best, run)
            previous = day
        }
        return (current, max(best, current))
    }

    public static func streaks(_ x: AchievementInputs, language: PulseLanguage = .de) -> [Streak] {
        let de = language == .de
        let sleepDays = Set(x.sleepPerformanceByDay.filter { $0.value >= 85 }.keys)
        let stepDays = Set(x.stepsByDay.filter { $0.value >= 8000 }.keys)
        let s = streak(sleepDays, today: x.today)
        let st = streak(stepDays, today: x.today)
        let j = streak(x.journalDays, today: x.today)
        let n = streak(x.nutritionDays, today: x.today)
        return [
            Streak(id: "sleep", title: de ? "Schlaf ≥ 85 %" : "Sleep ≥ 85 %", symbol: "moon.stars.fill", current: s.current, best: s.best, unit: de ? "Nächte" : "nights"),
            Streak(id: "steps", title: de ? "8000 Schritte" : "8,000 steps", symbol: "figure.walk", current: st.current, best: st.best, unit: de ? "Tage" : "days"),
            Streak(id: "journal", title: "Journal", symbol: "book.closed.fill", current: j.current, best: j.best, unit: de ? "Tage" : "days"),
            Streak(id: "food", title: de ? "Ernährung" : "Nutrition", symbol: "fork.knife", current: n.current, best: n.best, unit: de ? "Tage" : "days"),
        ]
    }

    public static func badges(_ x: AchievementInputs, language: PulseLanguage = .de) -> [Badge] {
        let de = language == .de
        let sleepBest = streak(Set(x.sleepPerformanceByDay.filter { $0.value >= 85 }.keys), today: x.today).best
        let journalBest = streak(x.journalDays, today: x.today).best
        func b(_ id: String, _ t: String, _ d: String, _ sym: String, _ value: Double, _ goal: Double) -> Badge {
            Badge(id: id, title: t, detail: d, symbol: sym, unlocked: value >= goal, progress: Stats.clamp(value / goal, 0, 1))
        }
        return [
            b("sleep7", de ? "Schlafrhythmus" : "Sleep rhythm", de ? "7 Nächte in Folge ≥ 85 %" : "7 nights in a row ≥ 85 %", "moon.zzz.fill", Double(sleepBest), 7),
            b("journal14", de ? "Selbstbeobachter" : "Self-observer", de ? "14 Tage Journal am Stück" : "14-day journal streak", "book.closed.fill", Double(journalBest), 14),
            b("vo2", de ? "VO₂max-Jäger" : "VO₂max hunter", de ? "8 Intervall-Einheiten" : "8 interval sessions", "bolt.heart.fill", Double(x.intervalSessions), 8),
            b("cardio20", de ? "Herz-Motor" : "Heart engine", de ? "20 geführte Cardio-Einheiten" : "20 guided cardio sessions", "heart.circle.fill", Double(x.cardioSessions), 20),
            b("strength12", de ? "Eisen" : "Iron", de ? "12 Krafteinheiten" : "12 strength sessions", "dumbbell.fill", Double(x.strengthSessions), 12),
            b("green10", de ? "Grüne Welle" : "Green wave", de ? "10 Tage Recovery grün" : "10 green recovery days", "leaf.fill", Double(x.recoveryGreenDays), 10),
            b("food7", de ? "Teller-Profi" : "Plate pro", de ? "7 Tage Ernährung eingetragen" : "7 days of nutrition logged", "fork.knife", Double(x.nutritionDays.count), 7),
            b("labs", de ? "Laborwissen" : "Lab insight", de ? "5 Blutwerte eingetragen" : "5 lab values logged", "drop.fill", Double(x.labCount), 5),
            b("dna", "DNA", de ? "Gen-Datei eingelesen" : "DNA file imported", "allergens", x.hasDNA ? 1 : 0, 1),
            b("ecg", de ? "Herz-Check" : "Heart check", de ? "Ein EKG mit der Apple Watch" : "One Apple Watch ECG", "waveform.path.ecg", Double(x.ecgCount), 1),
        ]
    }
}
