import Foundation

public enum SummaryPeriod: String, CaseIterable, Sendable {
    case week, month
}

public struct SummaryWindow: Sendable {
    public let period: SummaryPeriod
    public let start: Date
    public let end: Date // exklusiv
    public let calendar: Calendar
    public let firstKey: String
    public let lastKey: String
    public let days: Int
    public init(period: SummaryPeriod, anchor: Date, calendar: Calendar = .current) {
        var cal = calendar
        cal.firstWeekday = 2
        cal.minimumDaysInFirstWeek = 4
        let interval = cal.dateInterval(of: period == .week ? .weekOfYear : .month, for: anchor)!
        self.period = period
        self.start = interval.start
        self.end = interval.end
        self.calendar = cal
        func key(_ date: Date) -> String {
            let parts = cal.dateComponents([.year, .month, .day], from: date)
            return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
        }
        firstKey = key(interval.start)
        lastKey = key(interval.end.addingTimeInterval(-1))
        days = cal.dateComponents([.day], from: interval.start, to: interval.end).day ?? 0
    }
    public var previous: SummaryWindow {
        SummaryWindow(period: period, anchor: start.addingTimeInterval(-1), calendar: calendar)
    }
    public func shifted(_ offset: Int) -> SummaryWindow {
        let date = calendar.date(byAdding: period == .week ? .weekOfYear : .month, value: offset, to: start)!
        return SummaryWindow(period: period, anchor: date, calendar: calendar)
    }
    public func contains(_ key: String) -> Bool { key >= firstKey && key <= lastKey }
}

public struct SummarySample: Sendable {
    public let day: String
    public let value: Double
    public let lower: Double?
    public let upper: Double?
    public init(_ day: String, _ value: Double, lower: Double? = nil, upper: Double? = nil) {
        self.day = day; self.value = value; self.lower = lower; self.upper = upper
    }
}

public struct SummaryMetric: Sendable, Identifiable {
    public let id: String
    public let label: String
    public let unit: String
    public let samples: [SummarySample]
    public var personalBaseline: Bool
    public init(id: String, label: String, unit: String, samples: [SummarySample], personalBaseline: Bool = false) {
        self.id = id; self.label = label; self.unit = unit
        self.samples = samples.filter { $0.value.isFinite && DayKey.date(from: $0.day) != nil }
        self.personalBaseline = personalBaseline
    }
}

public struct PeriodMetricSummary: Sendable, Identifiable {
    public let metric: SummaryMetric
    public let samples: [SummarySample]
    public let previousMean: Double?
    public let baseline: ClosedRange<Double>?
    public var id: String { metric.id }
    public var mean: Double? { samples.isEmpty ? nil : Stats.mean(samples.map(\.value)) }
    public var total: Double? { samples.isEmpty ? nil : samples.reduce(0) { $0 + $1.value } }
    public var min: Double? { samples.map(\.value).min() }
    public var max: Double? { samples.map(\.value).max() }
    public var measuredDays: Int { Set(samples.map(\.day)).count }
    public var delta: Double? { guard let mean, let previousMean else { return nil }; return mean - previousMean }
}

public enum PeriodSummaries {
    public static func summarize(_ metric: SummaryMetric, in window: SummaryWindow) -> PeriodMetricSummary {
        let current = metric.samples.filter { window.contains($0.day) }.sorted { $0.day < $1.day }
        let previousWindow = window.previous
        let previous = metric.samples.filter { previousWindow.contains($0.day) }.map(\.value)
        // Die Vergleichsbasis endet VOR dem Berichtszeitraum; fehlende Tage sind keine Nullwerte.
        let baselineStart = DayKey.addDays(window.firstKey, -30)
        let historical = metric.samples.filter { $0.day >= baselineStart && $0.day < window.firstKey }.map(\.value)
        let logarithmic = metric.id == "hrvSDNN" || metric.id == "hrvRMSSD"
        let input = logarithmic ? historical.filter { $0 > 0 }.map { log($0) } : historical
        var range: ClosedRange<Double>?
        if metric.personalBaseline, let baseline = Stats.baseline(input), baseline.isReliable {
            let lo = baseline.mean - baseline.sd, hi = baseline.mean + baseline.sd
            range = logarithmic ? exp(lo)...exp(hi) : lo...hi
        }
        return PeriodMetricSummary(metric: metric, samples: current,
                                   previousMean: previous.isEmpty ? nil : Stats.mean(previous), baseline: range)
    }

    /// Einziger Einstieg für Profil-Rückblicke: fremde Uhrdaten werden schon hier ausgeschlossen.
    /// `ownDays`: Die Tage gehören sicher dieser Person (eigene Datei aus ihrem Export), auch ohne Verbindung auf diesem iPhone.
    public static func metrics(profile: PersonProfile, body: BodyFile, days: [DayRecord], ownDays: Bool = false,
                               sleep: [String: SleepAnalysis] = [:], recovery: [String: RecoveryResult] = [:],
                               strain: [String: StrainResult] = [:]) -> [SummaryMetric] {
        var out: [SummaryMetric] = []
        func add(_ id: String, _ label: String, _ unit: String, _ values: [SummarySample], baseline: Bool = false) {
            guard !values.isEmpty else { return }
            out.append(SummaryMetric(id: id, label: label, unit: unit, samples: values, personalBaseline: baseline))
        }
        if profile.isThisDevice || ownDays {
            func dayMetric(_ id: String, _ label: String, _ unit: String, baseline: Bool = false, value: (DayRecord) -> Double?) {
                add(id, label, unit, days.compactMap { d in value(d).map { SummarySample(d.date, $0) } }, baseline: baseline)
            }
            add("sleep", "Schlafdauer", "min", sleep.values.filter(\.hasData).map { SummarySample($0.dateKey, $0.sleptMinutes, lower: $0.needMinutes) })
            add("sleepNeed", "Schlafbedarf", "min", sleep.values.filter(\.hasData).map { SummarySample($0.dateKey, $0.needMinutes) })
            add("sleepPerformance", "Schlafbedarf erfüllt", "%", sleep.values.filter(\.hasData).map { SummarySample($0.dateKey, $0.performance) })
            add("sleepDebt", "Schlafschuld", "min", sleep.values.filter(\.hasData).map { SummarySample($0.dateKey, $0.debtAfterMinutes) })
            add("sleepEfficiency", "Schlafeffizienz", "%", sleep.values.filter(\.hasData).compactMap { s in s.efficiency.map { SummarySample(s.dateKey, $0) } })
            for (id, label, stage) in [("deep", "Tiefschlaf", SleepStage.deep), ("rem", "REM-Schlaf", .rem)] {
                add(id, label, "min", sleep.values.filter(\.hasData).compactMap { s in s.stageMinutes[stage].map { SummarySample(s.dateKey, $0) } })
            }
            add("recovery", "Recovery", "%", recovery.values.map { SummarySample($0.dateKey, Double($0.score), lower: 67, upper: 100) })
            add("strain", "Belastung", "/ 21", strain.map { SummarySample($0.key, $0.value.strain) })
            dayMetric("rhr", "Ruhepuls", "bpm", baseline: true) { $0.restingHR }
            dayMetric("hrvSDNN", "HRV (Apple SDNN)", "ms", baseline: true) { $0.hrvIsSDNN == true ? $0.hrvRmssd : nil }
            dayMetric("hrvRMSSD", "HRV (Fitbit RMSSD)", "ms", baseline: true) { $0.hrvIsSDNN != true ? $0.hrvRmssd : nil }
            dayMetric("respiration", "Atemfrequenz", "/ min", baseline: true) { $0.respiratoryRate }
            dayMetric("spo2", "Sauerstoffsättigung", "%") { $0.spo2Avg }
            dayMetric("breathing", "Atemstörungen", "", baseline: true) { $0.breathingDisturbances }
            dayMetric("temperature", "Temperatur", "°C", baseline: true) { $0.bodyTemp }
            dayMetric("vo2max", "VO₂max", "ml/kg/min") { $0.vo2max }
            dayMetric("walkingHR", "Gehpuls", "bpm", baseline: true) { $0.walkingHR }
            dayMetric("hrRecovery", "Pulserholung (1 min)", "bpm") { $0.hrRecovery1Min }
            dayMetric("steps", "Schritte", "Schritte") { $0.steps.map(Double.init) }
            dayMetric("training", "Trainingsdauer", "min") { $0.workouts.isEmpty ? nil : $0.workouts.reduce(0) { $0 + $1.durationMinutes } }
        }
        let bodyFields: [(String, String, String, KeyPath<BodyEntry, Double?>)] = [
            ("weight", "Gewicht", "kg", \.weight), ("waist", "Taillenumfang", "cm", \.waist),
            ("fat", "Körperfett", "%", \.bodyFat), ("muscle", "Muskelmasse", "kg", \.muscleKg),
            ("lean", "Magermasse", "kg", \.leanKg), ("visceral", "Viszeralfett (Waagenindex)", "", \.visceralFat),
            ("systolic", "Blutdruck systolisch", "mmHg", \.systolic), ("diastolic", "Blutdruck diastolisch", "mmHg", \.diastolic)
        ]
        for (id, label, unit, path) in bodyFields {
            add(id, label, unit, body.body.compactMap { entry in entry[keyPath: path].map { SummarySample(entry.date, $0) } })
        }
        // SI-Werte und Referenzen gemeinsam umrechnen; unbekannte Einheiten getrennt halten.
        let canonical = body.labs.map { entry -> LabEntry in
            guard var normalized = LabUnits.canonical(entry), let marker = LabCatalog.marker(for: entry.key) else { return entry }
            normalized.unit = marker.unit
            return normalized
        }
        let groups = Dictionary(grouping: canonical) { $0.key + "/" + $0.displayUnit }
        for key in groups.keys.sorted() {
            let entries = groups[key]!.sorted { $0.date < $1.date }
            guard let last = entries.last else { continue }
            add("lab/" + key, last.displayName, last.displayUnit, entries.map { entry in
                let marker = LabUnits.canonicalValue(entry) == nil ? nil : LabCatalog.marker(for: entry.key)
                return SummarySample(entry.date, entry.value, lower: entry.refMin ?? marker?.refMin, upper: entry.refMax ?? marker?.refMax)
            })
        }
        return out
    }
}
