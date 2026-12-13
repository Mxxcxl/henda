import Foundation

public struct AfibBurdenPoint: Sendable, Hashable {
    public var date: String
    public var value: Double
}

/// Zusammenfassung der Herzdaten (Apple Watch) über ein Zeitfenster.
public struct HeartOverview: Sendable {
    public var days: Int
    public var ecgs: [ECGRecord] = []
    public var events: [HeartEvent] = []
    public var latestAfibBurden: AfibBurdenPoint?
    public var restingHRMedian: Double?
    /// Ruhepuls: Median der letzten 7 Tage minus Median der 7 Tage davor.
    public var restingHRChange: Double?
    public var hrvSdnnMedian: Double?
    public var hrRecoveryMedian: Double?
    public var walkingHRMedian: Double?
    public var breathingDisturbancesMax: Double?

    public init(days: Int) {
        self.days = days
    }

    public var hasAppleHeartData: Bool {
        !ecgs.isEmpty || !events.isEmpty || latestAfibBurden != nil || hrvSdnnMedian != nil
            || hrRecoveryMedian != nil || walkingHRMedian != nil
    }

    public var afibECGCount: Int { ecgs.filter { $0.classification == .atrialFibrillation }.count }
    public var inconclusiveECGCount: Int { ecgs.filter { $0.classification.isInconclusive }.count }
    public var sinusECGCount: Int { ecgs.filter { $0.classification == .sinusRhythm }.count }

    public func eventCount(_ kind: HeartEventKind) -> Int {
        events.filter { $0.kind == kind }.count
    }
}

/// Ein ehrlicher Hinweis zur Herzübersicht. `important` = ärztlich abklären.
public struct HeartNote: Sendable, Hashable {
    public var text: String
    public var important: Bool
}

public enum HeartInsights {
    /// Fasst die letzten `days` Tage bis einschließlich `endKey` zusammen.
    public static func overview(records: [String: DayRecord], endKey: String, days: Int = 30) -> HeartOverview {
        var overview = HeartOverview(days: days)
        let startKey = DayKey.addDays(endKey, -(days - 1))
        let window = records.values
            .filter { $0.date >= startKey && $0.date <= endKey }
            .sorted { $0.date < $1.date }

        overview.ecgs = window.flatMap { $0.ecgs ?? [] }.sorted { $0.date > $1.date }
        overview.events = window.flatMap { $0.heartEvents ?? [] }.sorted { $0.start > $1.start }
        if let last = window.last(where: { $0.afibBurden != nil }), let value = last.afibBurden {
            overview.latestAfibBurden = AfibBurdenPoint(date: last.date, value: value)
        }
        overview.restingHRMedian = Stats.percentile(window.compactMap(\.restingHR), 0.5)
        overview.hrvSdnnMedian = Stats.percentile(window.compactMap(\.hrvSdnn), 0.5)
        overview.hrRecoveryMedian = Stats.percentile(window.compactMap(\.hrRecovery1Min), 0.5)
        overview.walkingHRMedian = Stats.percentile(window.compactMap(\.walkingHR), 0.5)
        overview.breathingDisturbancesMax = window.compactMap(\.breathingDisturbances).max()

        let lastWeekStart = DayKey.addDays(endKey, -6)
        let prevWeekStart = DayKey.addDays(endKey, -13)
        let recent = window.filter { $0.date >= lastWeekStart }.compactMap(\.restingHR)
        let previous = window.filter { $0.date >= prevWeekStart && $0.date < lastWeekStart }.compactMap(\.restingHR)
        if recent.count >= 3, previous.count >= 3,
           let a = Stats.percentile(recent, 0.5), let b = Stats.percentile(previous, 0.5) {
            overview.restingHRChange = a - b
        }
        return overview
    }

    /// Klartext-Hinweise. Keine Diagnosen – nur, was die Daten zeigen, und
    /// wann ein Arztgespräch sinnvoll ist.
    public static func notes(_ o: HeartOverview, language: PulseLanguage) -> [HeartNote] {
        let de = language == .de
        var notes: [HeartNote] = []

        if o.afibECGCount > 0 {
            notes.append(HeartNote(
                text: de
                    ? "\(o.afibECGCount) EKG(s) mit der Einstufung „Vorhofflimmern“ in \(o.days) Tagen. Bitte zeig sie deinem Arzt (PDF aus der Health-App oder der Arztbericht hier)."
                    : "\(o.afibECGCount) ECG(s) classified as atrial fibrillation in \(o.days) days. Please show them to your doctor.",
                important: true
            ))
        }
        let irregular = o.eventCount(.irregularRhythm)
        if irregular > 0 {
            notes.append(HeartNote(
                text: de
                    ? "\(irregular)× Mitteilung „Unregelmäßiger Herzrhythmus“. Das kann auf Vorhofflimmern hindeuten und gehört ärztlich abgeklärt."
                    : "\(irregular)× irregular rhythm notification. This can indicate AFib and should be checked by a doctor.",
                important: true
            ))
        }
        let high = o.eventCount(.highHeartRate)
        let low = o.eventCount(.lowHeartRate)
        if high + low > 0 {
            notes.append(HeartNote(
                text: de
                    ? "Puls-Mitteilungen in Ruhe: \(high)× zu hoch, \(low)× zu niedrig. Einzelne Fälle sind oft harmlos (Kaffee, Stress, sehr fitte Menschen). Häufen sie sich oder hast du Schwindel, Brustschmerz oder Atemnot, geh zum Arzt."
                    : "Resting heart rate notifications: \(high)× high, \(low)× low. Single cases are often harmless; if they pile up or you feel dizzy, have chest pain or shortness of breath, see a doctor.",
                important: high + low >= 3
            ))
        }
        if let burden = o.latestAfibBurden {
            notes.append(HeartNote(
                text: de
                    ? String(format: "Vorhofflimmern-Anteil zuletzt %.0f %% der Tragezeit", burden.value) + " (Woche bis \(burden.date)). Veränderungen mit dem Arzt besprechen."
                    : String(format: "AFib burden last %.0f %% of wear time", burden.value) + " (week to \(burden.date)). Discuss changes with your doctor.",
                important: false
            ))
        }
        if o.inconclusiveECGCount > 0 {
            notes.append(HeartNote(
                text: de
                    ? "\(o.inconclusiveECGCount) EKG(s) waren uneindeutig. Tipp: Arm ruhig auflegen, Finger 30 Sekunden auf der Krone, Uhr eng tragen."
                    : "\(o.inconclusiveECGCount) ECG(s) were inconclusive. Tip: rest your arm, keep your finger on the crown for 30 seconds, wear the watch snugly.",
                important: false
            ))
        }
        if let change = o.restingHRChange, change >= 5 {
            notes.append(HeartNote(
                text: de
                    ? String(format: "Ruhepuls diese Woche %.0f Schläge höher als in der Woche davor. Häufige Gründe: Infekt, Schlafmangel, Alkohol, Übertraining.", change)
                    : String(format: "Resting heart rate this week is %.0f bpm higher than the week before. Common causes: infection, poor sleep, alcohol, overtraining.", change),
                important: false
            ))
        }
        if let recovery = o.hrRecoveryMedian, recovery < 12 {
            notes.append(HeartNote(
                text: de
                    ? String(format: "Erholungspuls nach dem Training im Median nur %.0f Schläge in der ersten Minute. Unter 12 gilt in Studien als ungünstig – sprich das beim nächsten Check-up an.", recovery)
                    : String(format: "Heart rate recovery median only %.0f bpm in the first minute. Below 12 is considered unfavourable in studies – mention it at your next check-up.", recovery),
                important: false
            ))
        }
        if let disturbances = o.breathingDisturbancesMax, disturbances >= 10 {
            notes.append(HeartNote(
                text: de
                    ? String(format: "Atemaussetzer im Schlaf bis %.0f pro Stunde. Erhöhte Werte über längere Zeit können auf Schlafapnoe hindeuten – ärztlich abklären.", disturbances)
                    : String(format: "Breathing disturbances up to %.0f per hour. Elevated values over time can indicate sleep apnea – get it checked.", disturbances),
                important: false
            ))
        }
        return notes
    }

    /// Eine Zeile für den Coach (nil ohne Apple-Herzdaten).
    public static func coachSummary(_ o: HeartOverview) -> String? {
        guard o.hasAppleHeartData else { return nil }
        var parts: [String] = []
        if !o.ecgs.isEmpty {
            parts.append("\(o.ecgs.count) EKGs in \(o.days) Tagen (Sinus \(o.sinusECGCount), Vorhofflimmern \(o.afibECGCount), uneindeutig \(o.inconclusiveECGCount))")
        }
        for kind in HeartEventKind.allCases {
            let count = o.eventCount(kind)
            if count > 0 { parts.append("\(kind.label(.de)): \(count)×") }
        }
        if let burden = o.latestAfibBurden { parts.append(String(format: "AFib-Anteil %.0f %%", burden.value)) }
        if let sdnn = o.hrvSdnnMedian { parts.append(String(format: "HRV-SDNN Median %.0f ms", sdnn)) }
        if let recovery = o.hrRecoveryMedian { parts.append(String(format: "Erholungspuls 1 min Median %.0f", recovery)) }
        if let walking = o.walkingHRMedian { parts.append(String(format: "Gehpuls Median %.0f", walking)) }
        return parts.isEmpty ? nil : parts.joined(separator: "; ")
    }
}
