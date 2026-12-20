import Foundation

/// Ein Aufwachen mitten in der Nacht (Wachphase zwischen zwei Schlafphasen).
public struct WakeEvent: Sendable, Identifiable, Equatable {
    public let start: Date
    public let end: Date
    public var id: Date { start }
    public var minutes: Double { max(0, end.timeIntervalSince(start) / 60) }
}

/// Alles, was eine einzelne Nacht (oder ein Nickerchen) im Detail ausmacht.
public struct NightDetail: Sendable {
    public let session: SleepSession
    public let isNap: Bool
    /// Phasen lückenlos und zeitlich sortiert (Lücken = unbekannt).
    public let hypnogram: [StageSpan]
    public let hasStages: Bool
    public let inBedMinutes: Double
    public let asleepMinutes: Double
    /// Einschlafdauer: Beginn der Aufzeichnung bis zur ersten Schlafphase (nil ohne Phasen).
    public let latencyMinutes: Double?
    public let efficiency: Double?
    /// Wachphasen ≥ `WakeEvent`-Schwelle zwischen Einschlafen und letztem Schlaf.
    public let wakeEvents: [WakeEvent]
    /// Minuten wach nach dem Einschlafen (WASO).
    public let wasoMinutes: Double?
    public let stageMinutes: [SleepStage: Double]
    /// Anteile an der Schlafzeit (ohne Wach), 0–1.
    public let stageShares: [SleepStage: Double]
    public let heartRate: [HRSample]
    public let hrv: [TimedValue]
    public let respiratory: [TimedValue]
    public let minHR: Double?
    public let avgHR: Double?
    public let avgHRV: Double?

    public var firstAsleep: Date? { hypnogram.first { $0.stage.isAsleep }?.start }
    public var lastAsleep: Date? { hypnogram.last { $0.stage.isAsleep }?.end }
}

/// Vergleichswerte einer Nacht mit dem Durchschnitt der Vortage.
public struct SleepComparison: Sendable, Equatable {
    public let days: Int
    public let nights: Int
    public let asleepMinutes: Double?
    public let efficiency: Double?
    public let deepShare: Double?
    public let remShare: Double?
    public let latencyMinutes: Double?
    public let wakeEvents: Double?
    public let avgHR: Double?
}

public enum SleepNight {
    /// Ab so vielen Minuten zählt eine Wachphase als „Aufwachen“.
    public static let wakeThresholdMinutes = 3.0

    /// Nickerchen-Regel: unter 60 Minuten immer Nickerchen. Ab 60 Minuten Hauptschlaf, wenn die
    /// Mitte der Session zwischen 20 und 10 Uhr liegt (Nacht/Schichtschlaf), sonst Nickerchen.
    /// Gibt es mehrere Nacht-Kandidaten, ist der längste der Hauptschlaf.
    public static func classify(_ sessions: [SleepSession], calendar: Calendar = .current) -> (main: SleepSession?, naps: [SleepSession]) {
        guard !sessions.isEmpty else { return (nil, []) }
        func isNightCandidate(_ s: SleepSession) -> Bool {
            guard s.minutesInBed >= 60 else { return false }
            let mid = s.start.addingTimeInterval(s.end.timeIntervalSince(s.start) / 2)
            let hour = calendar.component(.hour, from: mid)
            return hour >= 20 || hour < 10
        }
        let candidates = sessions.filter(isNightCandidate)
        let main = (candidates.isEmpty ? sessions.filter { $0.minutesInBed >= 60 } : candidates)
            .max { $0.minutesAsleep < $1.minutesAsleep }
        let naps = sessions.filter { $0.id != main?.id }.sorted { $0.start < $1.start }
        return (main, naps)
    }

    public static func isNap(_ session: SleepSession, among sessions: [SleepSession]) -> Bool {
        classify(sessions).main?.id != session.id
    }

    /// Detail einer Session. `records` = Tage, aus denen Herzfrequenz/HRV gelesen werden (Vortag + Aufwachtag).
    public static func detail(session: SleepSession, records: [DayRecord], isNap: Bool = false) -> NightDetail {
        let spans = session.stages.filter { $0.end > $0.start }.sorted { $0.start < $1.start }
        var hypnogram: [StageSpan] = []
        var cursor = session.start
        for span in spans {
            let start = max(span.start, cursor)
            guard span.end > start else { continue }
            if start.timeIntervalSince(cursor) >= 60 {
                hypnogram.append(StageSpan(stage: .unknown, start: cursor, end: start))
            }
            // Gleiche Phase direkt hintereinander zusammenfassen.
            if let last = hypnogram.last, last.stage == span.stage, abs(last.end.timeIntervalSince(start)) < 1 {
                hypnogram[hypnogram.count - 1].end = span.end
            } else {
                hypnogram.append(StageSpan(stage: span.stage, start: start, end: span.end))
            }
            cursor = max(cursor, span.end)
        }
        let hasStages = hypnogram.contains { $0.stage == .deep || $0.stage == .rem || $0.stage == .light }
        if hypnogram.isEmpty {
            hypnogram = [StageSpan(stage: .light, start: session.start, end: session.end)]
        }

        var stageMinutes: [SleepStage: Double] = [:]
        for span in hypnogram { stageMinutes[span.stage, default: 0] += span.minutes }
        let asleepFromStages = (stageMinutes[.light] ?? 0) + (stageMinutes[.deep] ?? 0) + (stageMinutes[.rem] ?? 0)
        let asleep = hasStages ? asleepFromStages : session.minutesAsleep
        var shares: [SleepStage: Double] = [:]
        if asleep > 0, hasStages {
            for stage in [SleepStage.light, .deep, .rem] { shares[stage] = (stageMinutes[stage] ?? 0) / asleep }
        }

        let firstAsleep = hypnogram.first { $0.stage.isAsleep }?.start
        let lastAsleep = hypnogram.last { $0.stage.isAsleep }?.end
        let latency: Double? = hasStages ? firstAsleep.map { max(0, $0.timeIntervalSince(session.start) / 60) } : nil

        var wakeEvents: [WakeEvent] = []
        var waso: Double?
        if hasStages, let firstAsleep, let lastAsleep {
            var total = 0.0
            for span in hypnogram where span.stage == .awake && span.start >= firstAsleep && span.end <= lastAsleep {
                total += span.minutes
                if span.minutes >= wakeThresholdMinutes { wakeEvents.append(WakeEvent(start: span.start, end: span.end)) }
            }
            waso = total
        }

        let inBed = session.minutesInBed
        let efficiency = inBed > 0 ? min(100, asleep / inBed * 100) : nil
        let hr = DayRecord.samples(records, from: session.start, to: session.end)
        let night = records.compactMap { $0.night }
        let hrv = night.flatMap(\.hrv).filter { $0.t >= session.start && $0.t <= session.end }.sorted { $0.t < $1.t }
        let resp = night.flatMap(\.respiratory).filter { $0.t >= session.start && $0.t <= session.end }.sorted { $0.t < $1.t }
        let bpm = hr.map(\.bpm)

        return NightDetail(
            session: session, isNap: isNap, hypnogram: hypnogram, hasStages: hasStages,
            inBedMinutes: inBed, asleepMinutes: asleep, latencyMinutes: latency, efficiency: efficiency,
            wakeEvents: wakeEvents, wasoMinutes: waso, stageMinutes: stageMinutes, stageShares: shares,
            heartRate: hr, hrv: hrv, respiratory: resp,
            minHR: lowestSustainedHR(hr), avgHR: bpm.isEmpty ? nil : Stats.mean(bpm),
            avgHRV: hrv.isEmpty ? nil : Stats.mean(hrv.map(\.v))
        )
    }

    /// Niedrigster Puls als gleitender 5-Minuten-Mittelwert (einzelne Ausreißer zählen nicht).
    static func lowestSustainedHR(_ samples: [HRSample]) -> Double? {
        guard samples.count >= 5 else { return samples.map(\.bpm).min() }
        var best = Double.infinity
        for i in 0...(samples.count - 5) {
            let window = samples[i..<(i + 5)].map(\.bpm)
            best = min(best, Stats.mean(window))
        }
        return best.isFinite ? best : nil
    }

    /// Durchschnitt der Hauptschlaf-Nächte in den `days` Tagen VOR `dayKey`.
    public static func comparison(days: Int, before dayKey: String, records: [String: DayRecord]) -> SleepComparison? {
        var details: [NightDetail] = []
        for offset in 1...days {
            let key = DayKey.addDays(dayKey, -offset)
            guard let record = records[key], let main = classify(record.sleepSessions).main else { continue }
            let previous = records[DayKey.addDays(key, -1)]
            details.append(detail(session: main, records: [previous, record].compactMap { $0 }))
        }
        guard !details.isEmpty else { return nil }
        func avg(_ values: [Double?]) -> Double? {
            let v = values.compactMap { $0 }
            return v.isEmpty ? nil : Stats.mean(v)
        }
        return SleepComparison(
            days: days, nights: details.count,
            asleepMinutes: avg(details.map { Optional($0.asleepMinutes) }),
            efficiency: avg(details.map(\.efficiency)),
            deepShare: avg(details.map { $0.stageShares[.deep] }),
            remShare: avg(details.map { $0.stageShares[.rem] }),
            latencyMinutes: avg(details.map(\.latencyMinutes)),
            wakeEvents: avg(details.map { $0.hasStages ? Double($0.wakeEvents.count) : nil }),
            avgHR: avg(details.map(\.avgHR))
        )
    }

    // MARK: - Schlafregelmäßigkeit

    /// Schlafregelmäßigkeit 0–100: mittlere Überlappung (Schnitt/Vereinigung) der Schlafzeiten
    /// aufeinanderfolgender Tage auf der 24-h-Uhr, in 15-Minuten-Schritten. 100 = jeden Tag exakt
    /// gleiche Schlafzeiten. Näherung an den Sleep Regularity Index (der echte SRI braucht
    /// minutengenaue Schlaf/Wach-Daten und reicht von −100 bis 100). nil bei weniger als 3 Tagespaaren.
    public static func regularity(records: [String: DayRecord], endingAt dayKey: String, days: Int = 14) -> Double? {
        let keys = (0..<days).map { DayKey.addDays(dayKey, -(days - 1 - $0)) }
        var slotsByDay: [String: Set<Int>] = [:]
        for key in keys {
            guard let record = records[key], !record.sleepSessions.isEmpty else { continue }
            slotsByDay[key] = asleepSlots(record.sleepSessions)
        }
        var scores: [Double] = []
        for i in 1..<keys.count {
            guard let a = slotsByDay[keys[i - 1]], let b = slotsByDay[keys[i]] else { continue }
            let union = a.union(b).count
            guard union > 0 else { continue }
            scores.append(Double(a.intersection(b).count) / Double(union) * 100)
        }
        guard scores.count >= 3 else { return nil }
        return Stats.mean(scores)
    }

    /// 96 Viertelstunden-Slots (ab 12:00 gezählt), in denen geschlafen wurde.
    static func asleepSlots(_ sessions: [SleepSession], calendar: Calendar = .current) -> Set<Int> {
        var slots = Set<Int>()
        for session in sessions {
            let spans = session.stages.filter { $0.stage.isAsleep }
            let ranges: [(Date, Date)] = spans.isEmpty ? [(session.start, session.end)] : spans.map { ($0.start, $0.end) }
            for (start, end) in ranges {
                var t = start
                while t < end {
                    let c = calendar.dateComponents([.hour, .minute], from: t)
                    let minutes = ((c.hour ?? 0) * 60 + (c.minute ?? 0) + 720) % 1440
                    slots.insert(minutes / 15)
                    t = t.addingTimeInterval(15 * 60)
                }
            }
        }
        return slots
    }
}
