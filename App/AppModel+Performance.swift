import Foundation

/// Nur im Arbeitsspeicher. Schlüssel enthalten immer Profil und Datenstand.
/// Änderungen an den Stores machen abgeleitete Werte automatisch ungültig.
final class AppPerformanceCache {
    struct BodyPresentation {
        let source: BodyStore
        let revision: UInt64
        let latestLabs: [String: LabEntry]
        let series: [LabSeries]
        let dnaFindings: [DNAFinding]
    }
    struct MetricsKey: Equatable {
        let source: ObjectIdentifier
        let bodyRevision: UInt64
        let deviceRevision: UInt64
        let calculationRevision: UInt64
        let nutritionRevision: UInt64
    }
    struct Metrics {
        let key: MetricsKey
        let source: BodyStore
        let values: [SummaryMetric]
    }
    var bodyBuildCount = 0
    var metricBuildCount = 0
    var bodies: [String: BodyPresentation] = [:]
    var metrics: [String: Metrics] = [:]
    var training: [String: TrainingFile] = [:]
    var nutrition: [String: NutritionFile] = [:]
    var nutritionRevisions: [String: UInt64] = [:]
    var documents: [String: [ProfileDocument]] = [:]
    var guests: [String: GuestDays] = [:]
    var complaints: [String: ComplaintFile] = [:]
    var complaintAnalysis: (key: String, value: ComplaintAnalysis)?

    func removeProfile(_ id: String) {
        bodies.removeValue(forKey: id)
        metrics.removeValue(forKey: id)
        training.removeValue(forKey: id)
        nutrition.removeValue(forKey: id)
        nutritionRevisions.removeValue(forKey: id)
        documents.removeValue(forKey: id)
        guests.removeValue(forKey: id)
        complaints.removeValue(forKey: id)
    }
}

extension AppModel {
    var bodyPresentation: AppPerformanceCache.BodyPresentation {
        // Observable Abhängigkeit auch bei einem Cache-Treffer beibehalten.
        _ = bodyFile
        if let cached = performanceCache.bodies[activeProfileID],
           cached.source === bodyStore, cached.revision == bodyStore.revision { return cached }
        performanceCache.bodyBuildCount += 1
        let value = AppPerformanceCache.BodyPresentation(
            source: bodyStore, revision: bodyStore.revision,
            latestLabs: LabUnits.latestCanonical(bodyFile.labs),
            series: LabTrends.series(bodyFile.labs),
            dnaFindings: bodyFile.dna.map { DNAPanel.interpret($0.genotypes) } ?? [])
        performanceCache.bodies[activeProfileID] = value
        return value
    }
}
