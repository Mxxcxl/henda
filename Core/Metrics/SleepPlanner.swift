import Foundation

/// Schlafbedarf heute Nacht und empfohlene Zeiten.
public struct SleepPlan: Sendable, Equatable {
    /// Bestandteile des Bedarfs in Minuten.
    public let baseMinutes: Double
    public let debtMinutes: Double
    public let debtAddMinutes: Double
    public let strainAddMinutes: Double
    public let napCreditMinutes: Double
    public let needMinutes: Double
    /// Angenommene Einschlafdauer (aus den letzten Nächten, sonst 15 min).
    public let latencyMinutes: Double
    /// Aufwachzeit (Minuten seit Mitternacht): gewohnt oder vom Nutzer festgelegt.
    public let wakeMinutes: Double?
    public let wakeIsFixed: Bool
    /// Empfohlenes Zubettgehen (Minuten seit Mitternacht, kann > 1440 oder < 0 sein → mit `clock` formatieren).
    public let bedMinutes: Double?
    /// Fenster ±`windowMinutes`.
    public let windowMinutes: Double
    /// Schlafregelmäßigkeit 0–100 (14 Tage), nil ohne genug Daten.
    public let regularity: Double?
    /// Streuung der Zubettgeh- und Aufwachzeiten (Standardabweichung, Minuten).
    public let bedSpreadMinutes: Double?
    public let wakeSpreadMinutes: Double?
    public let nightsUsed: Int

    public var bedWindow: (from: Double, to: Double)? {
        bedMinutes.map { ($0 - windowMinutes, $0 + windowMinutes) }
    }

    public var wakeWindow: (from: Double, to: Double)? {
        wakeMinutes.map { ($0 - windowMinutes, $0 + windowMinutes) }
    }

    public static func == (a: SleepPlan, b: SleepPlan) -> Bool {
        a.needMinutes == b.needMinutes && a.bedMinutes == b.bedMinutes && a.wakeMinutes == b.wakeMinutes && a.regularity == b.regularity
    }
}

public struct SleepPlanInput: Sendable {
    public var baseNeedMinutes: Double
    public var debtMinutes: Double
    /// Tagesbelastung heute (0–21).
    public var strainToday: Double
    /// Heute schon geschlafene Nickerchen (Minuten).
    public var napMinutesToday: Double
    /// Hauptschlaf der letzten Nächte (neueste zuletzt).
    public var recentMainSleeps: [SleepSession]
    /// Feste Aufwachzeit in Minuten seit Mitternacht (Wecker), nil = gewohnte Zeit.
    public var fixedWakeMinutes: Double?
    public var regularity: Double?

    public init(baseNeedMinutes: Double, debtMinutes: Double, strainToday: Double, napMinutesToday: Double,
                recentMainSleeps: [SleepSession], fixedWakeMinutes: Double? = nil, regularity: Double? = nil) {
        self.baseNeedMinutes = baseNeedMinutes
        self.debtMinutes = debtMinutes
        self.strainToday = strainToday
        self.napMinutesToday = napMinutesToday
        self.recentMainSleeps = recentMainSleeps
        self.fixedWakeMinutes = fixedWakeMinutes
        self.regularity = regularity
    }
}

/// Schlafplaner: Bedarf = Basis + Anteil Schlafschuld + Aufschlag für die Belastung − Nickerchen.
/// Gleiche Regeln wie die SleepEngine (30 % der Schuld pro Nacht, bis +45 min für hohe Belastung).
/// Nickerchen werden zu 100 % abgezogen, höchstens 90 Minuten – vereinfachte Annahme, keine Studie.
public enum SleepPlanner {
    public static let maxNapCredit = 90.0
    public static let defaultLatency = 15.0

    public static func plan(_ input: SleepPlanInput, config: SleepEngineConfig = SleepEngineConfig(),
                            calendar: Calendar = .current) -> SleepPlan {
        let base = input.baseNeedMinutes
        let debtAdd = max(0, input.debtMinutes) * config.debtRepayFraction
        let strainAdd = Stats.clamp((input.strainToday - 8) / 13, 0, 1) * config.strainNeedBoostMaxMinutes
        let napCredit = min(max(0, input.napMinutesToday), maxNapCredit)
        let need = Stats.clamp(base + debtAdd + strainAdd - napCredit, base - 60, base + 150)

        let recent = Array(input.recentMainSleeps.suffix(14))
        let wakes = recent.map { clockMinutes($0.end, calendar: calendar) }
        // Zubettgehen um Mitternacht herum linear halten: Zeiten nach 12 Uhr mittags als negativ (vor Mitternacht).
        let beds = recent.map { session -> Double in
            let m = clockMinutes(session.start, calendar: calendar)
            return m >= 720 ? m - 1440 : m
        }
        let latencies = recent.compactMap { session -> Double? in
            guard let first = session.stages.filter({ $0.stage.isAsleep }).map(\.start).min() else { return nil }
            let value = first.timeIntervalSince(session.start) / 60
            return (0...120).contains(value) ? value : nil
        }
        let latency = latencies.count >= 3 ? Stats.clamp(Stats.percentile(latencies, 0.5) ?? defaultLatency, 5, 45) : defaultLatency

        let wake: Double? = input.fixedWakeMinutes ?? (wakes.count >= 3 ? Stats.percentile(wakes, 0.5) : nil)
        let bed = wake.map { $0 - need - latency }
        return SleepPlan(
            baseMinutes: base, debtMinutes: input.debtMinutes, debtAddMinutes: debtAdd, strainAddMinutes: strainAdd,
            napCreditMinutes: napCredit, needMinutes: need, latencyMinutes: latency,
            wakeMinutes: wake, wakeIsFixed: input.fixedWakeMinutes != nil, bedMinutes: bed, windowMinutes: 15,
            regularity: input.regularity,
            bedSpreadMinutes: beds.count >= 3 ? Stats.standardDeviation(beds) : nil,
            wakeSpreadMinutes: wakes.count >= 3 ? Stats.standardDeviation(wakes) : nil,
            nightsUsed: recent.count
        )
    }

    static func clockMinutes(_ date: Date, calendar: Calendar) -> Double {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return Double((c.hour ?? 0) * 60 + (c.minute ?? 0))
    }

    /// Einordnung der Regelmäßigkeit (Schwelle 70 wie beim Henda-Alter).
    public static func regularityLabel(_ value: Double) -> String {
        if value >= 80 { return "sehr regelmäßig" }
        if value >= 70 { return "regelmäßig" }
        if value >= 55 { return "eher unregelmäßig" }
        return "unregelmäßig"
    }
}
