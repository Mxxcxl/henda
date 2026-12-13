import Foundation

// Reine Logik für Apple-Health-Daten (ohne HealthKit, damit sie im Self-Test läuft):
// Schlafphasen zu Nächten bündeln und Nachtwerte dem Aufwachtag zuordnen.

public enum SleepSessionBuilder {
    /// Bündelt Phasen (Watch: Kern/Tief/REM/Wach) zu Schlaf-Sessions. Lücken bis
    /// `maxGapMinutes` gehören zur selben Nacht. Überlappungen werden abgeschnitten.
    /// Pro Aufwachtag wird die längste Session als Hauptschlaf markiert.
    public static func sessions(_ spans: [StageSpan], maxGapMinutes: Double = 60, minAsleepMinutes: Double = 15) -> [SleepSession] {
        let sorted = spans.filter { $0.end > $0.start }.sorted { $0.start < $1.start }
        var groups: [[StageSpan]] = []
        var current: [StageSpan] = []
        var currentEnd: Date?
        for span in sorted {
            var s = span
            if let end = currentEnd {
                if s.start.timeIntervalSince(end) > maxGapMinutes * 60 {
                    groups.append(current)
                    current = []
                    currentEnd = nil
                } else if s.start < end {
                    // Überlappung (z. B. zwei Quellen): nur den neuen Teil nehmen.
                    if s.end <= end { continue }
                    s = StageSpan(stage: s.stage, start: end, end: s.end)
                }
            }
            current.append(s)
            currentEnd = max(currentEnd ?? s.end, s.end)
        }
        if !current.isEmpty { groups.append(current) }

        var sessions: [SleepSession] = []
        for group in groups {
            guard let start = group.first?.start, let end = group.map(\.end).max() else { continue }
            let asleep = group.filter { $0.stage.isAsleep || $0.stage == .unknown }.reduce(0) { $0 + $1.minutes }
            let awake = group.filter { $0.stage == .awake }.reduce(0) { $0 + $1.minutes }
            guard asleep >= minAsleepMinutes else { continue }
            sessions.append(SleepSession(id: "apple-\(Int(start.timeIntervalSince1970))", start: start, end: end,
                                         minutesAsleep: asleep, minutesAwake: awake, stages: group, isMainSleep: false))
        }
        // Hauptschlaf je Aufwachtag = längste Session.
        var byDay: [String: [Int]] = [:]
        for (i, s) in sessions.enumerated() { byDay[DayKey.string(from: s.end), default: []].append(i) }
        for (_, indices) in byDay {
            if let main = indices.max(by: { sessions[$0].minutesAsleep < sessions[$1].minutesAsleep }) {
                sessions[main].isMainSleep = true
            }
        }
        return sessions
    }

    /// Ordnet einen Nacht-Messwert dem Aufwachtag zu: innerhalb einer Schlaf-Session
    /// (±30 min) deren Aufwachtag, sonst nur nachts (20–10 Uhr) per +12-h-Regel.
    /// Messungen am Tag zählen nicht als Nachtwert (nil).
    public static func nightKey(for date: Date, sessions: [SleepSession]) -> String? {
        for s in sessions where s.isMainSleep {
            if date >= s.start.addingTimeInterval(-1800) && date <= s.end.addingTimeInterval(1800) {
                return DayKey.string(from: s.end)
            }
        }
        let hour = Calendar.current.component(.hour, from: date)
        guard hour >= 20 || hour < 10 else { return nil }
        return DayKey.string(from: date.addingTimeInterval(12 * 3600))
    }
}
