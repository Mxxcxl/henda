import Foundation
import HealthKit

/// Liest Apple-Health-Daten (vor allem von der Apple Watch) und baut daraus
/// Tagesdatensätze. Nur lesen – Henda schreibt nichts in Apple Health.
///
/// Wichtig: HealthKit braucht die Berechtigung `com.apple.developer.healthkit`
/// in der signierten App. Mit einer kostenlosen Apple-ID ist nicht sicher, dass
/// das Signieren damit klappt – deshalb gibt es eine eigene IPA dafür, und hier
/// wird ein Fehler verständlich gemeldet statt abzustürzen.
final class HealthKitSource: @unchecked Sendable {
    static let shared = HealthKitSource()
    private let store = HKHealthStore()

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private static let bpm = HKUnit.count().unitDivided(by: .minute())
    private static let ms = HKUnit.secondUnit(with: .milli)

    private func q(_ id: HKQuantityTypeIdentifier) -> HKQuantityType? { HKObjectType.quantityType(forIdentifier: id) }
    private func c(_ id: HKCategoryTypeIdentifier) -> HKCategoryType? { HKObjectType.categoryType(forIdentifier: id) }

    private var quantityIDs: [HKQuantityTypeIdentifier] {
        var ids: [HKQuantityTypeIdentifier] = [
            .heartRate, .restingHeartRate, .walkingHeartRateAverage, .heartRateVariabilitySDNN,
            .heartRateRecoveryOneMinute, .oxygenSaturation, .respiratoryRate, .vo2Max,
            .appleSleepingWristTemperature, .stepCount, .atrialFibrillationBurden,
        ]
        if #available(iOS 18.0, *) { ids.append(.appleSleepingBreathingDisturbances) }
        return ids
    }

    var readTypes: Set<HKObjectType> {
        var set = Set<HKObjectType>(quantityIDs.compactMap { q($0) })
        for id in [HKCategoryTypeIdentifier.sleepAnalysis, .irregularHeartRhythmEvent, .highHeartRateEvent, .lowHeartRateEvent] {
            if let t = c(id) { set.insert(t) }
        }
        set.insert(HKObjectType.electrocardiogramType())
        set.insert(HKObjectType.workoutType())
        return set
    }

    /// Fragt die Leseberechtigung an (zeigt den Systemdialog nur beim ersten Mal).
    func requestAuthorization() async throws {
        guard Self.isAvailable else { throw HealthKitError.unavailable }
        do {
            try await store.requestAuthorization(toShare: [], read: readTypes)
        } catch {
            let text = (error as NSError).localizedDescription
            if text.lowercased().contains("entitlement") { throw HealthKitError.missingEntitlement }
            throw error
        }
    }

    // MARK: - Abfragen

    private func samples(_ type: HKSampleType, from: Date, to: Date) async -> [HKSample] {
        await withCheckedContinuation { cont in
            let predicate = HKQuery.predicateForSamples(withStart: from, end: to, options: [])
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: [sort]) { _, results, _ in
                cont.resume(returning: results ?? [])
            }
            store.execute(query)
        }
    }

    private func quantities(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from: Date, to: Date) async -> [TimedValue] {
        guard let type = q(id) else { return [] }
        return await samples(type, from: from, to: to).compactMap { s in
            guard let qs = s as? HKQuantitySample else { return nil }
            return TimedValue(t: qs.startDate, v: qs.quantity.doubleValue(for: unit))
        }
    }

    /// Tageswerte (Mittel oder Summe) je Kalendertag.
    private func daily(_ id: HKQuantityTypeIdentifier, unit: HKUnit, sum: Bool, from: Date, to: Date) async -> [String: Double] {
        guard let type = q(id) else { return [:] }
        return await withCheckedContinuation { cont in
            let anchor = Calendar.current.startOfDay(for: from)
            let query = HKStatisticsCollectionQuery(
                quantityType: type,
                quantitySamplePredicate: HKQuery.predicateForSamples(withStart: from, end: to, options: []),
                options: sum ? .cumulativeSum : .discreteAverage,
                anchorDate: anchor,
                intervalComponents: DateComponents(day: 1))
            query.initialResultsHandler = { _, collection, _ in
                var out: [String: Double] = [:]
                collection?.enumerateStatistics(from: from, to: to) { stats, _ in
                    if let quantity = sum ? stats.sumQuantity() : stats.averageQuantity() {
                        out[DayKey.string(from: stats.startDate)] = quantity.doubleValue(for: unit)
                    }
                }
                cont.resume(returning: out)
            }
            store.execute(query)
        }
    }

    /// Herzfrequenz auf Minutenbasis (Mittel je Minute).
    private func minuteHeartRate(from: Date, to: Date) async -> [HRSample] {
        guard let type = q(.heartRate) else { return [] }
        return await withCheckedContinuation { cont in
            let query = HKStatisticsCollectionQuery(
                quantityType: type,
                quantitySamplePredicate: HKQuery.predicateForSamples(withStart: from, end: to, options: []),
                options: .discreteAverage,
                anchorDate: Calendar.current.startOfDay(for: from),
                intervalComponents: DateComponents(minute: 1))
            query.initialResultsHandler = { _, collection, _ in
                var out: [HRSample] = []
                collection?.enumerateStatistics(from: from, to: to) { stats, _ in
                    if let avg = stats.averageQuantity() {
                        out.append(HRSample(t: stats.startDate, bpm: avg.doubleValue(for: Self.bpm)))
                    }
                }
                cont.resume(returning: out)
            }
            store.execute(query)
        }
    }

    private func sleepSpans(from: Date, to: Date) async -> [StageSpan] {
        guard let type = c(.sleepAnalysis) else { return [] }
        let raw = await samples(type, from: from, to: to).compactMap { $0 as? HKCategorySample }
        // Nur Uhr-Daten, wenn vorhanden (iPhone-„Im Bett“ würde doppelt zählen).
        let watch = raw.filter { $0.sourceRevision.productType?.hasPrefix("Watch") == true }
        let use = watch.isEmpty ? raw : watch
        return use.compactMap { s in
            guard let value = HKCategoryValueSleepAnalysis(rawValue: s.value) else { return nil }
            let stage: SleepStage
            switch value {
            case .inBed: return nil
            case .awake: stage = .awake
            case .asleepCore: stage = .light
            case .asleepDeep: stage = .deep
            case .asleepREM: stage = .rem
            case .asleepUnspecified: stage = .unknown
            @unknown default: return nil
            }
            return StageSpan(stage: stage, start: s.startDate, end: s.endDate)
        }
    }

    private func workouts(from: Date, to: Date) async -> [Workout] {
        let raw = await samples(HKObjectType.workoutType(), from: from, to: to).compactMap { $0 as? HKWorkout }
        return raw.map { w in
            let avg = w.statistics(for: HKQuantityType(.heartRate))?.averageQuantity()?.doubleValue(for: Self.bpm)
            let kcal = w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie())
            return Workout(id: "apple-" + w.uuid.uuidString, name: Self.workoutName(w.workoutActivityType),
                           start: w.startDate, end: w.endDate, averageHR: avg, calories: kcal)
        }
    }

    private func ecgs(from: Date, to: Date) async -> [ECGRecord] {
        let raw = await samples(HKObjectType.electrocardiogramType(), from: from, to: to).compactMap { $0 as? HKElectrocardiogram }
        return raw.map { e in
            let cls: ECGClass
            switch e.classification {
            case .sinusRhythm: cls = .sinusRhythm
            case .atrialFibrillation: cls = .atrialFibrillation
            case .inconclusiveLowHeartRate: cls = .inconclusiveLowHR
            case .inconclusiveHighHeartRate: cls = .inconclusiveHighHR
            case .inconclusivePoorReading: cls = .inconclusivePoorReading
            case .inconclusiveOther: cls = .inconclusiveOther
            default: cls = .unrecognized
            }
            let symptoms: Bool? = e.symptomsStatus == .present ? true : (e.symptomsStatus == .none ? false : nil)
            return ECGRecord(id: e.uuid.uuidString, date: e.startDate, classification: cls,
                             averageHR: e.averageHeartRate?.doubleValue(for: Self.bpm), symptoms: symptoms)
        }
    }

    private func heartEvents(from: Date, to: Date) async -> [HeartEvent] {
        var out: [HeartEvent] = []
        let kinds: [(HKCategoryTypeIdentifier, HeartEventKind)] = [
            (.irregularHeartRhythmEvent, .irregularRhythm), (.highHeartRateEvent, .highHeartRate), (.lowHeartRateEvent, .lowHeartRate),
        ]
        for (id, kind) in kinds {
            guard let type = c(id) else { continue }
            out += await samples(type, from: from, to: to).map { HeartEvent(kind: kind, date: $0.startDate) }
        }
        return out
    }

    // MARK: - Gesamtabruf

    /// Liest `days` Tage (Tageswerte) und `hrDays` Tage Minutenpuls. Ergebnis: ein
    /// Datensatz je Tag mit allem, was Apple Health dafür hat.
    func fetchDays(days: Int, hrDays: Int, progress: @escaping @Sendable (String, Double) -> Void) async -> [String: DayRecord] {
        let now = Date()
        let cal = Calendar.current
        let from = cal.date(byAdding: .day, value: -days, to: cal.startOfDay(for: now)) ?? now.addingTimeInterval(-Double(days) * 86400)
        // Für Nächte, die vor `from` beginnen, etwas früher anfangen.
        let sleepFrom = from.addingTimeInterval(-12 * 3600)
        var records: [String: DayRecord] = [:]
        func edit(_ key: String, _ change: (inout DayRecord) -> Void) {
            var r = records[key] ?? DayRecord(date: key)
            change(&r)
            records[key] = r
        }

        progress("Schlaf", 0.05)
        let sessions = SleepSessionBuilder.sessions(await sleepSpans(from: sleepFrom, to: now))
        for s in sessions { edit(DayKey.string(from: s.end)) { $0.sleepSessions.append(s) } }

        progress("Tageswerte", 0.2)
        for (key, v) in await daily(.restingHeartRate, unit: Self.bpm, sum: false, from: from, to: now) { edit(key) { $0.restingHR = v } }
        for (key, v) in await daily(.walkingHeartRateAverage, unit: Self.bpm, sum: false, from: from, to: now) { edit(key) { $0.walkingHR = v } }
        for (key, v) in await daily(.stepCount, unit: .count(), sum: true, from: from, to: now) { edit(key) { $0.steps = Int(v.rounded()) } }
        for (key, v) in await daily(.vo2Max, unit: HKUnit(from: "ml/kg*min"), sum: false, from: from, to: now) { edit(key) { $0.vo2max = v } }
        for (key, v) in await daily(.heartRateRecoveryOneMinute, unit: Self.bpm, sum: false, from: from, to: now) { edit(key) { $0.hrRecovery1Min = v } }

        progress("Nachtwerte", 0.4)
        func nightly(_ values: [TimedValue]) -> [String: [TimedValue]] {
            var out: [String: [TimedValue]] = [:]
            for v in values { if let key = SleepSessionBuilder.nightKey(for: v.t, sessions: sessions) { out[key, default: []].append(v) } }
            return out
        }
        let hrv = nightly(await quantities(.heartRateVariabilitySDNN, unit: Self.ms, from: sleepFrom, to: now))
        let resp = nightly(await quantities(.respiratoryRate, unit: Self.bpm, from: sleepFrom, to: now))
        let spo2 = nightly(await quantities(.oxygenSaturation, unit: .percent(), from: sleepFrom, to: now).map { TimedValue(t: $0.t, v: $0.v * 100) })
        let temp = nightly(await quantities(.appleSleepingWristTemperature, unit: .degreeCelsius(), from: sleepFrom, to: now))
        for (key, list) in hrv {
            edit(key) { $0.hrvRmssd = Stats.mean(list.map(\.v)); $0.hrvIsSDNN = true }
        }
        for (key, list) in resp { edit(key) { $0.respiratoryRate = Stats.mean(list.map(\.v)) } }
        for (key, list) in spo2 { edit(key) { $0.spo2Avg = Stats.mean(list.map(\.v)); $0.spo2Min = list.map(\.v).min() } }
        for (key, list) in temp { edit(key) { $0.bodyTemp = Stats.mean(list.map(\.v)) } }
        let nightKeys = Set(hrv.keys).union(resp.keys).union(spo2.keys)
        for key in nightKeys {
            edit(key) { $0.night = NightSeries(hrv: hrv[key] ?? [], respiratory: resp[key] ?? [], spo2: spo2[key] ?? []) }
        }
        if #available(iOS 18.0, *) {
            let disturbances = nightly(await quantities(.appleSleepingBreathingDisturbances, unit: .count(), from: sleepFrom, to: now))
            for (key, list) in disturbances { edit(key) { $0.breathingDisturbances = list.last?.v } }
        }
        for v in await quantities(.atrialFibrillationBurden, unit: .percent(), from: from, to: now) {
            edit(DayKey.string(from: v.t)) { $0.afibBurden = v.v * 100 }
        }

        progress("EKG und Meldungen", 0.55)
        for e in await ecgs(from: from, to: now) { edit(DayKey.string(from: e.date)) { $0.ecgs = ($0.ecgs ?? []) + [e] } }
        for e in await heartEvents(from: from, to: now) { edit(DayKey.string(from: e.date)) { $0.heartEvents = ($0.heartEvents ?? []) + [e] } }

        progress("Trainings", 0.65)
        for w in await workouts(from: from, to: now) { edit(DayKey.string(from: w.start)) { $0.workouts.append(w) } }

        progress("Puls (Minuten)", 0.75)
        let hrFrom = cal.date(byAdding: .day, value: -max(1, hrDays), to: cal.startOfDay(for: now)) ?? from
        let minutes = await minuteHeartRate(from: hrFrom, to: now)
        var byDay: [String: [HRSample]] = [:]
        for m in minutes { byDay[DayKey.string(from: m.t), default: []].append(m) }
        for (key, list) in byDay { edit(key) { $0.hrSamples = list; $0.hrSyncedAt = now } }

        for key in records.keys { edit(key) { $0.source = "apple"; $0.syncedAt = now } }
        progress("Fertig", 1)
        return records
    }

    static func workoutName(_ type: HKWorkoutActivityType) -> String {
        switch type {
        case .running: return "Laufen"
        case .walking: return "Gehen"
        case .hiking: return "Wandern"
        case .cycling: return "Radfahren"
        case .swimming: return "Schwimmen"
        case .rowing: return "Rudern"
        case .elliptical: return "Crosstrainer"
        case .stairClimbing, .stairs: return "Treppen"
        case .traditionalStrengthTraining: return "Krafttraining"
        case .functionalStrengthTraining: return "Funktionelles Krafttraining"
        case .coreTraining: return "Core-Training"
        case .highIntensityIntervalTraining: return "HIIT"
        case .mixedCardio: return "Cardio"
        case .yoga: return "Yoga"
        case .pilates: return "Pilates"
        case .flexibility: return "Beweglichkeit"
        case .soccer: return "Fußball"
        case .tennis: return "Tennis"
        case .basketball: return "Basketball"
        case .boxing, .kickboxing: return "Boxen"
        case .cardioDance, .socialDance: return "Tanzen"
        default: return "Training"
        }
    }
}

enum HealthKitError: LocalizedError {
    case unavailable
    case missingEntitlement

    var errorDescription: String? {
        switch self {
        case .unavailable:
            return "Apple Health ist auf diesem Gerät nicht verfügbar."
        case .missingEntitlement:
            return "Diese Henda-Version darf Apple Health nicht lesen. Installiere „VitalCockpit-AppleHealth.ipa“ (siehe SIDELOADING.md). Mit einer kostenlosen Apple-ID kann es sein, dass Apple das Signieren damit ablehnt – dann geht Apple Health nur mit dem Entwicklerkonto."
        }
    }
}
