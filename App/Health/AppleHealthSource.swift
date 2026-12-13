import Foundation
import HealthKit

/// Liest Apple-Watch-Daten aus Apple Health (HealthKit) – nur lesend.
///
/// Ehrliche Grenzen:
/// - Ob Henda Lesezugriff hat, verrät iOS aus Datenschutzgründen nicht. Ohne
///   Freigabe liefern die Abfragen einfach keine Daten.
/// - Fehlt der App die HealthKit-Berechtigung (Entitlement), etwa weil das
///   Installationstool sie beim Signieren entfernt, scheitert schon die Anfrage.
/// - Apple Health ist bei gesperrtem iPhone verschlüsselt; der Hintergrund-Sync
///   kann dann nichts lesen.
final class AppleHealthSource: @unchecked Sendable {
    let store = HKHealthStore()

    static var isAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    // MARK: - Berechtigung

    static var readTypes: Set<HKObjectType> {
        var types: Set<HKObjectType> = []
        let quantities: [HKQuantityTypeIdentifier] = [
            .heartRate, .restingHeartRate, .walkingHeartRateAverage,
            .heartRateVariabilitySDNN, .heartRateRecoveryOneMinute, .atrialFibrillationBurden,
            .oxygenSaturation, .respiratoryRate, .appleSleepingWristTemperature,
            .vo2Max, .stepCount, .activeEnergyBurned,
        ]
        for id in quantities {
            types.insert(HKQuantityType(id))
        }
        if #available(iOS 18.0, *) {
            types.insert(HKQuantityType(.appleSleepingBreathingDisturbances))
        }
        let categories: [HKCategoryTypeIdentifier] = [
            .sleepAnalysis, .highHeartRateEvent, .lowHeartRateEvent,
            .irregularHeartRhythmEvent, .lowCardioFitnessEvent,
        ]
        for id in categories {
            types.insert(HKCategoryType(id))
        }
        types.insert(HKObjectType.electrocardiogramType())
        types.insert(HKObjectType.workoutType())
        return types
    }

    /// Fragt die Leseberechtigung an. Wirft, wenn HealthKit fehlt oder das
    /// Entitlement nicht in der installierten App steckt.
    func requestAuthorization() async throws {
        guard Self.isAvailable else { throw AppleHealthError.notAvailable }
        do {
            try await store.requestAuthorization(toShare: [], read: Self.readTypes)
        } catch {
            throw AppleHealthError.from(error)
        }
    }

    // MARK: - Sync

    struct Progress: Sendable {
        let message: String
        let fraction: Double
    }

    /// Lädt `daysBack` Tage (Minutenpuls nur `hrDaysBack` Tage) und liefert sie
    /// pro Kalendertag. Teilfehler landen im Log, der Rest läuft weiter.
    func fetchDays(
        daysBack: Int,
        hrDaysBack: Int,
        progress: (@Sendable (Progress) -> Void)? = nil
    ) async -> (days: [String: AppleHealthDay], log: [SyncLogEntry]) {
        var log: [SyncLogEntry] = []
        var days: [String: AppleHealthDay] = [:]

        let todayKey = DayKey.today()
        let startKey = DayKey.addDays(todayKey, -(max(1, daysBack) - 1))
        guard let windowStart = DayKey.date(from: startKey) else {
            return ([:], [SyncLogEntry(metric: "Apple Health", detail: "Ungültiges Zeitfenster", isError: true)])
        }
        // Schlaf und Nachtwerte der ersten Nacht beginnen am Vorabend.
        let fetchStart = windowStart.addingTimeInterval(-12 * 3600)
        let now = Date()

        func day(_ key: String, _ mutate: (inout AppleHealthDay) -> Void) {
            guard key >= startKey, key <= todayKey else { return }
            var value = days[key] ?? AppleHealthDay(date: key)
            mutate(&value)
            days[key] = value
        }
        func note(_ metric: String, _ detail: String, error: Bool = false) {
            log.append(SyncLogEntry(metric: "Apple · \(metric)", detail: detail, isError: error))
        }
        let totalSteps = 12.0
        var step = 0.0
        func report(_ message: String) {
            progress?(Progress(message: message, fraction: min(1, step / totalSteps)))
            step += 1
        }

        // 1. Schlaf
        report("Apple Health: Schlaf…")
        var mainSleepByDay: [String: SleepSession] = [:]
        do {
            let samples = try await categorySamples(.sleepAnalysis, from: fetchStart, to: now)
            let segments = Self.sleepSegments(samples)
            let sessions = AppleHealthMerge.sleepSessions(from: segments)
            let byDay = AppleHealthMerge.sessionsByWakeDay(sessions)
            for (key, list) in byDay {
                day(key) { $0.sleepSessions = list }
                mainSleepByDay[key] = list.first(where: { $0.isMainSleep })
            }
            note("Schlaf", "\(sessions.count) Sessions")
        } catch {
            note("Schlaf", Self.describe(error), error: true)
        }

        // 2. Nachtwerte (SDNN, Atemfrequenz, SpO₂)
        report("Apple Health: HRV und Atmung…")
        let nightIDs: [(HKQuantityTypeIdentifier, String)] = [
            (.heartRateVariabilitySDNN, "HRV (SDNN)"),
            (.respiratoryRate, "Atemfrequenz"),
            (.oxygenSaturation, "SpO₂"),
        ]
        for (id, label) in nightIDs {
            do {
                let values = try await quantityValues(id, unit: Self.unit(for: id), from: fetchStart, to: now)
                var filled = 0
                // Jeder Tag prüft die Werte rund um seinen Hauptschlaf.
                for key in DayKey.keys(from: startKey, to: todayKey) {
                    let sleep = mainSleepByDay[key]
                    guard let mean = AppleHealthMerge.nightlyMean(values, dayKey: key, mainSleep: sleep) else { continue }
                    filled += 1
                    switch id {
                    case .heartRateVariabilitySDNN:
                        day(key) { $0.hrvSdnn = mean }
                    case .respiratoryRate:
                        day(key) { $0.respiratoryRate = mean }
                    default:
                        let minimum = AppleHealthMerge.nightlyMin(values, dayKey: key, mainSleep: sleep)
                        day(key) {
                            $0.spo2Avg = mean * 100
                            $0.spo2Min = minimum.map { $0 * 100 }
                        }
                    }
                }
                note(label, "\(filled) Nächte")
            } catch {
                note(label, Self.describe(error), error: true)
            }
        }

        // 3. Werte, die Apple einmal pro Tag/Nacht speichert
        report("Apple Health: Ruhepuls, Temperatur…")
        var dailyIDs: [(HKQuantityTypeIdentifier, String)] = [
            (.restingHeartRate, "Ruhepuls"),
            (.walkingHeartRateAverage, "Gehpuls"),
            (.appleSleepingWristTemperature, "Handgelenkstemperatur"),
            (.vo2Max, "VO₂max"),
            (.heartRateRecoveryOneMinute, "Erholungspuls"),
            (.atrialFibrillationBurden, "Vorhofflimmern-Anteil"),
        ]
        if #available(iOS 18.0, *) {
            dailyIDs.append((.appleSleepingBreathingDisturbances, "Atemaussetzer"))
        }
        for (id, label) in dailyIDs {
            do {
                let values = try await quantityValues(id, unit: Self.unit(for: id), from: fetchStart, to: now)
                let grouped = AppleHealthMerge.byDay(values)
                for (key, list) in grouped {
                    let mean = Stats.mean(list.map(\.value))
                    let last = list.max(by: { $0.end < $1.end })?.value
                    day(key) { d in
                        switch id {
                        case .restingHeartRate: d.restingHR = mean
                        case .walkingHeartRateAverage: d.walkingHR = mean
                        case .appleSleepingWristTemperature: d.wristTemp = mean
                        case .vo2Max: d.vo2max = last
                        case .heartRateRecoveryOneMinute: d.hrRecovery1Min = mean
                        case .atrialFibrillationBurden: d.afibBurden = last.map { $0 * 100 }
                        default: d.breathingDisturbances = mean
                        }
                    }
                }
                note(label, "\(grouped.count) Tage")
            } catch {
                note(label, Self.describe(error), error: true)
            }
        }

        // 4. Schritte (Tagessumme, Apple entfernt Doppelzählung Uhr/iPhone)
        report("Apple Health: Schritte…")
        do {
            let sums = try await dailySums(.stepCount, unit: .count(), from: windowStart, to: now)
            for (key, value) in sums where value > 0 {
                day(key) { $0.steps = Int(value.rounded()) }
            }
            note("Schritte", "\(sums.count) Tage")
        } catch {
            note("Schritte", Self.describe(error), error: true)
        }

        // 5. Workouts
        report("Apple Health: Workouts…")
        do {
            let fetched = try await fetchWorkouts(from: windowStart, to: now)
            for workout in fetched {
                day(DayKey.string(from: workout.start)) { $0.workouts.append(workout) }
            }
            note("Workouts", "\(fetched.count)")
        } catch {
            note("Workouts", Self.describe(error), error: true)
        }

        // 6. Herz-Mitteilungen
        report("Apple Health: Herz-Mitteilungen…")
        let eventTypes: [(HKCategoryTypeIdentifier, HeartEventKind)] = [
            (.irregularHeartRhythmEvent, .irregularRhythm),
            (.highHeartRateEvent, .highHeartRate),
            (.lowHeartRateEvent, .lowHeartRate),
            (.lowCardioFitnessEvent, .lowCardioFitness),
        ]
        var eventCount = 0
        var eventError = false
        for (id, kind) in eventTypes {
            do {
                let samples = try await categorySamples(id, from: windowStart, to: now)
                for sample in samples {
                    let threshold = (sample.metadata?[HKMetadataKeyHeartRateEventThreshold] as? HKQuantity)?
                        .doubleValue(for: Self.bpm)
                    let event = HeartEvent(id: sample.uuid.uuidString, kind: kind, start: sample.startDate, end: sample.endDate, threshold: threshold)
                    day(DayKey.string(from: sample.startDate)) { $0.heartEvents.append(event) }
                    eventCount += 1
                }
            } catch {
                eventError = true
                note(kind.label(.de), Self.describe(error), error: true)
            }
        }
        if !eventError { note("Herz-Mitteilungen", "\(eventCount)") }

        // 7. EKG
        report("Apple Health: EKG…")
        do {
            let ecgs = try await electrocardiograms(from: windowStart, to: now)
            for ecg in ecgs {
                day(DayKey.string(from: ecg.date)) { $0.ecgs.append(ecg) }
            }
            note("EKG", "\(ecgs.count)")
        } catch {
            note("EKG", Self.describe(error), error: true)
        }

        // 8. Minutenpuls (nur die letzten hrDaysBack Tage – viele Daten)
        report("Apple Health: Puls-Tagesverlauf…")
        let hrStartKey = DayKey.addDays(todayKey, -(max(1, min(hrDaysBack, daysBack)) - 1))
        if let hrStart = DayKey.date(from: hrStartKey) {
            do {
                let minutes = try await minuteHeartRate(from: hrStart, to: now)
                let grouped = Dictionary(grouping: minutes) { DayKey.string(from: $0.t) }
                for (key, samples) in grouped {
                    day(key) { $0.hrSamples = SyncEngine.removeSpikes(samples.sorted { $0.t < $1.t }) }
                }
                note("Puls-Verlauf", "\(minutes.count) Minuten")
            } catch {
                note("Puls-Verlauf", Self.describe(error), error: true)
            }
        }
        report("Apple Health: fertig")
        return (days, log)
    }

    // MARK: - EKG-Kurve

    /// Lädt die Spannungswerte eines EKGs (Ableitung ähnlich Brustwand-Ableitung I)
    /// in Mikrovolt. `stride` dünnt für die Anzeige aus.
    func ecgVoltages(id: String, stride: Int = 4) async throws -> (samplingFrequency: Double, microvolts: [Double]) {
        guard let uuid = UUID(uuidString: id) else { throw AppleHealthError.notFound }
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.electrocardiogram(HKQuery.predicateForObject(with: uuid))],
            sortDescriptors: []
        )
        guard let ecg = try await descriptor.result(for: store).first else { throw AppleHealthError.notFound }
        let frequency = ecg.samplingFrequency?.doubleValue(for: .hertz()) ?? 512
        let step = max(1, stride)

        return try await withCheckedThrowingContinuation { continuation in
            var values: [Double] = []
            var index = 0
            var finished = false
            let query = HKElectrocardiogramQuery(electrocardiogram: ecg) { _, measurement, done, error in
                guard !finished else { return }
                if let error {
                    finished = true
                    continuation.resume(throwing: AppleHealthError.from(error))
                    return
                }
                if let measurement {
                    if index % step == 0,
                       let quantity = measurement.quantity(for: .appleWatchSimilarToLeadI) {
                        values.append(quantity.doubleValue(for: .voltUnit(with: .micro)))
                    }
                    index += 1
                }
                if done {
                    finished = true
                    continuation.resume(returning: (frequency / Double(step), values))
                }
            }
            store.execute(query)
        }
    }

    // MARK: - Abfragen

    private static let bpm = HKUnit.count().unitDivided(by: .minute())

    static func unit(for id: HKQuantityTypeIdentifier) -> HKUnit {
        switch id {
        case .heartRate, .restingHeartRate, .walkingHeartRateAverage, .heartRateRecoveryOneMinute, .respiratoryRate:
            return bpm
        case .heartRateVariabilitySDNN:
            return .secondUnit(with: .milli)
        case .oxygenSaturation, .atrialFibrillationBurden:
            return .percent() // 0–1
        case .appleSleepingWristTemperature:
            return .degreeCelsius()
        case .vo2Max:
            return HKUnit(from: "ml/kg*min")
        default:
            // Atemaussetzer: Apple speichert die Rate als einfache Zahl (pro Stunde).
            return .count()
        }
    }

    private func quantityValues(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from: Date, to: Date) async throws -> [TimedValue] {
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(id), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        let samples = try await descriptor.result(for: store)
        return samples.map { TimedValue(start: $0.startDate, end: $0.endDate, value: $0.quantity.doubleValue(for: unit)) }
    }

    private func categorySamples(_ id: HKCategoryTypeIdentifier, from: Date, to: Date) async throws -> [HKCategorySample] {
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(id), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        return try await descriptor.result(for: store)
    }

    private func dailySums(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from: Date, to: Date) async throws -> [String: Double] {
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(id), predicate: predicate),
            options: .cumulativeSum,
            anchorDate: Calendar.current.startOfDay(for: from),
            intervalComponents: DateComponents(day: 1)
        )
        let collection = try await descriptor.result(for: store)
        var result: [String: Double] = [:]
        collection.enumerateStatistics(from: from, to: to) { statistics, _ in
            if let sum = statistics.sumQuantity() {
                result[DayKey.string(from: statistics.startDate)] = sum.doubleValue(for: unit)
            }
        }
        return result
    }

    /// Durchschnittspuls je Minute (nur Minuten mit Messung).
    private func minuteHeartRate(from: Date, to: Date) async throws -> [HRSample] {
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.heartRate), predicate: predicate),
            options: .discreteAverage,
            anchorDate: Calendar.current.startOfDay(for: from),
            intervalComponents: DateComponents(minute: 1)
        )
        let collection = try await descriptor.result(for: store)
        var result: [HRSample] = []
        collection.enumerateStatistics(from: from, to: to) { statistics, _ in
            if let average = statistics.averageQuantity() {
                result.append(HRSample(t: statistics.startDate, bpm: average.doubleValue(for: Self.bpm)))
            }
        }
        return result
    }

    private func fetchWorkouts(from: Date, to: Date) async throws -> [Workout] {
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        let samples = try await descriptor.result(for: store)
        return samples.map { workout in
            let avgHR = workout.statistics(for: HKQuantityType(.heartRate))?.averageQuantity()?.doubleValue(for: Self.bpm)
            let calories = workout.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie())
            return Workout(
                id: "hk-\(workout.uuid.uuidString)",
                name: Self.workoutName(workout.workoutActivityType),
                start: workout.startDate,
                end: workout.endDate,
                averageHR: avgHR,
                calories: calories
            )
        }
    }

    private func electrocardiograms(from: Date, to: Date) async throws -> [ECGRecord] {
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.electrocardiogram(predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        let samples = try await descriptor.result(for: store)
        return samples.map { ecg in
            ECGRecord(
                id: ecg.uuid.uuidString,
                date: ecg.startDate,
                classification: Self.classification(ecg.classification),
                averageHR: ecg.averageHeartRate?.doubleValue(for: Self.bpm),
                symptomsReported: ecg.symptomsStatus == .present
            )
        }
    }

    // MARK: - Umrechnung

    /// Bevorzugt Schlafphasen der Apple Watch; ohne Uhr alle Quellen.
    static func sleepSegments(_ samples: [HKCategorySample]) -> [AppleSleepSegment] {
        let fromWatch = samples.filter { ($0.sourceRevision.productType ?? "").hasPrefix("Watch") }
        let chosen = fromWatch.isEmpty ? samples : fromWatch
        return chosen.compactMap { sample in
            guard let value = HKCategoryValueSleepAnalysis(rawValue: sample.value) else { return nil }
            let mapped: AppleSleepSegment.Value
            switch value {
            case .inBed: mapped = .inBed
            case .awake: mapped = .awake
            case .asleepCore: mapped = .core
            case .asleepDeep: mapped = .deep
            case .asleepREM: mapped = .rem
            case .asleepUnspecified: mapped = .asleepUnspecified
            @unknown default: mapped = .asleepUnspecified
            }
            return AppleSleepSegment(value: mapped, start: sample.startDate, end: sample.endDate)
        }
    }

    static func classification(_ value: HKElectrocardiogram.Classification) -> ECGClassification {
        switch value {
        case .sinusRhythm: return .sinusRhythm
        case .atrialFibrillation: return .atrialFibrillation
        case .inconclusiveLowHeartRate: return .inconclusiveLowHeartRate
        case .inconclusiveHighHeartRate: return .inconclusiveHighHeartRate
        case .inconclusivePoorReading: return .inconclusivePoorReading
        case .inconclusiveOther: return .inconclusiveOther
        case .unrecognized: return .unrecognized
        case .notSet: return .notSet
        @unknown default: return .unrecognized
        }
    }

    static func workoutName(_ type: HKWorkoutActivityType) -> String {
        switch type {
        case .running: return "Laufen"
        case .walking: return "Gehen"
        case .hiking: return "Wandern"
        case .cycling: return "Radfahren"
        case .swimming: return "Schwimmen"
        case .traditionalStrengthTraining, .functionalStrengthTraining: return "Krafttraining"
        case .highIntensityIntervalTraining: return "HIIT"
        case .yoga: return "Yoga"
        case .rowing: return "Rudern"
        case .elliptical: return "Crosstrainer"
        case .stairClimbing, .stairs: return "Treppensteigen"
        case .soccer: return "Fußball"
        case .tennis: return "Tennis"
        case .cardioDance, .socialDance: return "Tanzen"
        case .coreTraining: return "Core-Training"
        case .pilates: return "Pilates"
        case .mixedCardio: return "Cardio"
        case .boxing, .kickboxing, .martialArts: return "Kampfsport"
        default: return "Training"
        }
    }

    static func describe(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}

enum AppleHealthError: LocalizedError {
    case notAvailable
    case missingEntitlement
    case notFound
    case other(String)

    static func from(_ error: Error) -> AppleHealthError {
        if let own = error as? AppleHealthError { return own }
        let text = error.localizedDescription
        if text.localizedCaseInsensitiveContains("entitlement") {
            return .missingEntitlement
        }
        return .other(text)
    }

    var errorDescription: String? {
        switch self {
        case .notAvailable:
            return "Apple Health ist auf diesem Gerät nicht verfügbar."
        case .missingEntitlement:
            return "Der installierten App fehlt die HealthKit-Berechtigung. Das passiert, wenn das Installationstool (z. B. SideStore) sie beim Signieren entfernt. Abhilfe: Installation über Xcode am Mac oder mit einem bezahlten Apple-Entwicklerkonto."
        case .notFound:
            return "Der Eintrag wurde in Apple Health nicht gefunden."
        case .other(let text):
            return text
        }
    }
}
