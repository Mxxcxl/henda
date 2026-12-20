import Foundation

extension AppModel {
    var periodMetrics: [SummaryMetric] {
        var metrics = PeriodSummaries.metrics(profile: activeProfile, body: bodyFile,
            days: Array(store.days.values), sleep: sleepAnalyses,
            recovery: recoveryResults, strain: strainResults)
        do {
            let food = Dictionary(grouping: profileNutritionFile.entries, by: \.date)
            let fields: [(String, String, String, KeyPath<NutritionTotals, Double>)] = [
                ("kcal", "Ernährung: Energie", "kcal", \.kcal), ("protein", "Ernährung: Eiweiß", "g", \.protein),
                ("carbs", "Ernährung: Kohlenhydrate", "g", \.carbs), ("fatIntake", "Ernährung: Fett", "g", \.fat),
                ("fiber", "Ernährung: Ballaststoffe", "g", \.fiber)
            ]
            for (id, label, unit, path) in fields {
                metrics.append(SummaryMetric(id: id, label: label, unit: unit,
                    samples: food.map { SummarySample($0.key, NutritionMath.totals($0.value)[keyPath: path]) }))
            }
        }
        return metrics
    }

    var summaryAnchor: Date {
        let today = DayKey.today()
        let hasToday = periodMetrics.contains { $0.samples.contains { $0.day == today } }
        if hasToday || (isDeviceProfileActive && live.hasSignal) { return Date() }
        let latest = periodMetrics.flatMap(\.samples).map(\.day).filter { $0 <= today }.max()
        return latest.flatMap(DayKey.date(from:)) ?? Date()
    }
}
