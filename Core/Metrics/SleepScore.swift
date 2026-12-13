import Foundation

// Schlafwert aus sechs Teilen (Dauer, Puls-Abfall, REM, Tiefschlaf, Effizienz,
// Beständigkeit) plus Einschlafdauer und Herzfrequenz im Schlaf.
// Schwellen nach gängigen Normwerten für Erwachsene; Phasen-Schätzungen von
// Wearables sind ungenau – das steht in der App dabei.

public enum SleepRating: Int, Sendable, Comparable {
    case poor = 0, fair, good, excellent

    public static func < (a: SleepRating, b: SleepRating) -> Bool { a.rawValue < b.rawValue }

    public func label(_ lang: PulseLanguage) -> String {
        let de = lang == .de
        switch self {
        case .excellent: return de ? "Ausgezeichnet" : "Excellent"
        case .good: return de ? "Gut" : "Good"
        case .fair: return de ? "Okay" : "Fair"
        case .poor: return de ? "Schwach" : "Poor"
        }
    }
}

public struct SleepScoreComponent: Sendable, Identifiable {
    public let key: String
    public let title: String
    public let rating: SleepRating
    /// 0–1 für den Balken.
    public let fraction: Double
    public let valueText: String
    public let explanation: String
    public var id: String { key }
}

public enum LatencyClass: Sendable {
    case fast, normal, late

    public func label(_ lang: PulseLanguage) -> String {
        let de = lang == .de
        switch self {
        case .fast: return de ? "Schnell" : "Fast"
        case .normal: return "Normal"
        case .late: return de ? "Spät" : "Slow"
        }
    }
}

public struct SleepScore: Sendable {
    /// 0–100.
    public let score: Int
    public let components: [SleepScoreComponent]
    /// Minuten vom Hinlegen bis zum ersten Schlaf (nil ohne Phasen).
    public let latencyMinutes: Double?
    public let latencyClass: LatencyClass?
    /// Abfall des Pulses im Schlaf gegenüber dem Tag, in Prozent.
    public let hrDipPercent: Double?
    public let sleepHRAverage: Double?
    public let sleepHRMin: Double?
    public let sleepHRSamples: [HRSample]
}

public enum SleepScoreEngine {
    static let weights: [String: Double] = [
        "duration": 0.35, "dip": 0.15, "rem": 0.10, "deep": 0.10, "efficiency": 0.15, "consistency": 0.15,
    ]

    /// `nightRecords`: Vortag und Aufwachtag (für die Puls-Samples über Mitternacht).
    public static func compute(analysis: SleepAnalysis, session: SleepSession?, nightRecords: [DayRecord?],
                               language: PulseLanguage = .de) -> SleepScore? {
        guard analysis.hasData else { return nil }
        let de = language == .de
        var parts: [SleepScoreComponent] = []

        // 1. Dauer gegen Bedarf
        let ratio = analysis.needMinutes > 0 ? analysis.sleptMinutes / analysis.needMinutes : 0
        parts.append(SleepScoreComponent(
            key: "duration", title: de ? "Schlafdauer" : "Duration",
            rating: rate(ratio, [0.95, 0.85, 0.70]), fraction: Stats.clamp(ratio, 0, 1),
            valueText: "\(hm(analysis.sleptMinutes)) / \(hm(analysis.needMinutes)) h",
            explanation: de ? "Geschlafen im Verhältnis zu deinem heutigen Bedarf (Basis + Schlafschuld + Belastung)." : "Sleep relative to tonight's need (base + debt + strain)."))

        // 2. Puls im Schlaf und Abfall gegenüber dem Tag
        var sleepSamples: [HRSample] = []
        var dip: Double?
        if let session {
            let asleepStart = session.stages.filter { $0.stage.isAsleep }.map(\.start).min() ?? session.start
            sleepSamples = DayRecord.samples(nightRecords, from: asleepStart, to: session.end)
            let dayStart = session.start.addingTimeInterval(-14 * 3600)
            let dayEnd = session.start.addingTimeInterval(-3600)
            let daySamples = DayRecord.samples(nightRecords, from: dayStart, to: dayEnd).map(\.bpm)
            if sleepSamples.count >= 30, daySamples.count >= 60, let dayMedian = Stats.percentile(daySamples, 0.5), dayMedian > 0 {
                let sleepMean = Stats.mean(sleepSamples.map(\.bpm))
                dip = (dayMedian - sleepMean) / dayMedian * 100
            }
        }
        if let dip {
            parts.append(SleepScoreComponent(
                key: "dip", title: de ? "Herzfrequenzabfall" : "Heart rate dip",
                rating: rate(dip, [15, 10, 5]), fraction: Stats.clamp(dip / 18, 0, 1),
                valueText: String(format: "%.0f %%", dip),
                explanation: de ? "Wie stark dein Puls nachts unter den Tageswert fällt. Unter 10 % gilt als wenig Abfall – oft nach Alkohol, spätem Essen, spätem Training oder Krankheit." : "How far your heart rate drops at night below daytime. Under 10 % is a small dip – often after alcohol, late meals, late training or illness."))
        }

        let asleep = max(1, analysis.sleptMinutes)
        let hasStages = (analysis.stageMinutes[.deep] ?? 0) + (analysis.stageMinutes[.rem] ?? 0) > 0
        if hasStages {
            let remPct = (analysis.stageMinutes[.rem] ?? 0) / asleep * 100
            parts.append(SleepScoreComponent(
                key: "rem", title: "REM-Schlaf",
                rating: rate(remPct, [21, 17, 12]), fraction: Stats.clamp(remPct / 24, 0, 1),
                valueText: String(format: "%.0f %% · %@ h", remPct, hm(analysis.stageMinutes[.rem] ?? 0)),
                explanation: de ? "Üblich sind etwa 20–25 % der Schlafzeit. REM häuft sich in der zweiten Nachthälfte – zu frühes Aufstehen kostet REM." : "Typical: 20–25 % of sleep. REM clusters late in the night – cutting sleep short costs REM."))
            let deepPct = (analysis.stageMinutes[.deep] ?? 0) / asleep * 100
            parts.append(SleepScoreComponent(
                key: "deep", title: de ? "Tiefschlaf" : "Deep sleep",
                rating: rate(deepPct, [16, 12, 8]), fraction: Stats.clamp(deepPct / 20, 0, 1),
                valueText: String(format: "%.0f %% · %@ h", deepPct, hm(analysis.stageMinutes[.deep] ?? 0)),
                explanation: de ? "Üblich sind etwa 13–23 %. Tiefschlaf liegt vor allem in der ersten Nachthälfte; Alkohol und spätes Training drücken ihn. Uhren schätzen Phasen nur grob." : "Typical: 13–23 %. Mostly early in the night; alcohol and late training reduce it. Watches only estimate stages roughly."))
        }

        if let eff = analysis.efficiency {
            parts.append(SleepScoreComponent(
                key: "efficiency", title: de ? "Effizienz" : "Efficiency",
                rating: rate(eff, [90, 85, 80]), fraction: Stats.clamp((eff - 65) / 30, 0, 1),
                valueText: String(format: "%.0f %%", eff),
                explanation: de ? "Anteil der Zeit im Bett, in der du geschlafen hast. Ab 85 % gilt Schlaf als effizient." : "Share of time in bed spent asleep. 85 % and above counts as efficient."))
        }
        if let cons = analysis.consistency {
            parts.append(SleepScoreComponent(
                key: "consistency", title: de ? "Beständigkeit" : "Consistency",
                rating: rate(cons, [85, 75, 60]), fraction: Stats.clamp(cons / 95, 0, 1),
                valueText: String(format: "%.0f %%", cons),
                explanation: de ? "Wie gleich deine Zubett- und Aufstehzeiten sind. Ein fester Rhythmus verbessert HRV und Erholung oft mehr als eine Stunde extra am Wochenende." : "How regular your bed and wake times are. A steady rhythm often helps HRV and recovery more than an extra hour on weekends."))
        }

        var weighted = 0.0
        var total = 0.0
        for part in parts {
            let w = weights[part.key] ?? 0.1
            weighted += w * part.fraction
            total += w
        }
        let score = total > 0 ? Int((weighted / total * 100).rounded()) : Int(analysis.performance.rounded())

        var latency: Double?
        if let session, let firstAsleep = session.stages.filter({ $0.stage.isAsleep }).map(\.start).min() {
            latency = max(0, firstAsleep.timeIntervalSince(session.start) / 60)
        }
        let latencyClass: LatencyClass? = latency.map { $0 <= 10 ? .fast : ($0 <= 20 ? .normal : .late) }
        let hrs = sleepSamples.map(\.bpm)

        return SleepScore(
            score: max(1, min(100, score)), components: parts,
            latencyMinutes: latency, latencyClass: latencyClass,
            hrDipPercent: dip,
            sleepHRAverage: hrs.isEmpty ? nil : Stats.mean(hrs),
            sleepHRMin: hrs.min(),
            sleepHRSamples: sleepSamples)
    }

    static func rate(_ value: Double, _ thresholds: [Double]) -> SleepRating {
        if value >= thresholds[0] { return .excellent }
        if value >= thresholds[1] { return .good }
        if value >= thresholds[2] { return .fair }
        return .poor
    }

    static func hm(_ minutes: Double) -> String {
        let m = Int(minutes.rounded())
        return String(format: "%d:%02d", m / 60, m % 60)
    }
}
