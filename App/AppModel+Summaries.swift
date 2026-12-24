import Foundation

extension AppModel {
    var periodMetrics: [SummaryMetric] {
        _ = bodyFile
        _ = profileArchiveRevision
        let device = isDeviceProfileActive
        let guest = guestDays
        let key = AppPerformanceCache.MetricsKey(source: ObjectIdentifier(bodyStore),
            bodyRevision: bodyStore.revision, deviceRevision: device ? store.revision : (guest?.revision ?? 0),
            calculationRevision: device ? summaryCalculationRevision : 0,
            nutritionRevision: device ? nutritionRevision : performanceCache.nutritionRevisions[activeProfileID, default: 0])
        if let cached = performanceCache.metrics[activeProfileID], cached.key == key { return cached.values }
        performanceCache.metricBuildCount += 1
        var metrics = PeriodSummaries.metrics(profile: activeProfile, body: bodyFile,
            days: Array((shownStore?.days ?? [:]).values), ownDays: guest != nil, sleep: shownSleep,
            recovery: device ? recoveryResults : [:], strain: device ? strainResults : [:])
        do {
            let food = Dictionary(grouping: profileNutritionFile.entries, by: \.date)
            let totals = food.mapValues { NutritionMath.totals($0) }
            let fields: [(String, String, String, KeyPath<NutritionTotals, Double>)] = [
                ("kcal", "Ernährung: Energie", "kcal", \.kcal), ("protein", "Ernährung: Eiweiß", "g", \.protein),
                ("carbs", "Ernährung: Kohlenhydrate", "g", \.carbs), ("fatIntake", "Ernährung: Fett", "g", \.fat),
                ("fiber", "Ernährung: Ballaststoffe", "g", \.fiber)
            ]
            for (id, label, unit, path) in fields {
                if !totals.isEmpty {
                    metrics.append(SummaryMetric(id: id, label: label, unit: unit,
                        samples: totals.map { SummarySample($0.key, $0.value[keyPath: path]) }))
                }
            }
        }
        performanceCache.metrics[activeProfileID] = AppPerformanceCache.Metrics(key: key, source: bodyStore, values: metrics)
        return metrics
    }

    var summaryAnchor: Date {
        let today = DayKey.today()
        let metrics = periodMetrics
        let hasToday = metrics.contains { $0.samples.contains { $0.day == today } }
        if hasToday || (isDeviceProfileActive && live.hasSignal) { return Date() }
        let latest = metrics.flatMap(\.samples).map(\.day).filter { $0 <= today }.max()
        return latest.flatMap(DayKey.date(from:)) ?? Date()
    }
}
