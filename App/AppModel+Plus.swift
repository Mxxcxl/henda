import Foundation
import CoreLocation

// Henda 0.4: Schlafwert, Herz-Cockpit, Gene, Training, Experimente, Ernährung,
// Wetter und Erfolge – alles aus den vorhandenen Daten berechnet.

extension AppModel {
    // MARK: - Dateien

    static func loadJSON<T: Decodable>(_ url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(T.self, from: data)
    }

    @discardableResult
    static func saveJSON<T: Encodable>(_ value: T, to url: URL) -> Bool {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(value) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }

    private var dataDirectory: URL { store.fileURL.deletingLastPathComponent() }

    func saveTraining() {
        Self.saveJSON(trainingFile, to: dataDirectory.appendingPathComponent("training.json"))
    }

    func saveNutrition() {
        Self.saveJSON(nutritionFile, to: dataDirectory.appendingPathComponent("nutrition.json"))
    }

    // MARK: - Gene

    var geneProfile: GeneProfile { GeneProfile.from(dnaFindings) }

    var geneActions: [GeneAction] { DNAPlan.actions(geneProfile) }

    var geneLabChecks: [GeneLabCheck] { GeneLabMatch.checks(geneProfile, labs: latestLabs) }

    /// Uhrzeit (Minuten nach Mitternacht), ab der kein Koffein mehr – aus Zubettgehzeit und CYP1A2.
    var caffeineCutoffMinutes: Double? {
        let bed = bedtimeTonight?.recommendedBedtimeMinutes ?? 23 * 60
        let cutoff = bed - geneProfile.caffeineHoursBeforeBed * 60
        return ((cutoff.truncatingRemainder(dividingBy: 1440)) + 1440).truncatingRemainder(dividingBy: 1440)
    }

    // MARK: - Schlafwert

    func sleepScore(for key: String) -> SleepScore? {
        guard let own = shownStore, let analysis = shownSleep[key], analysis.hasData else { return nil }
        let record = own.days[key]
        return SleepScoreEngine.compute(analysis: analysis, session: record?.mainSleep,
                                        nightRecords: [own.days[DayKey.addDays(key, -1)], record],
                                        language: language)
    }

    /// Nächtlicher Puls-Abfall der letzten `days` Nächte (nur wo genug Puls-Samples da sind).
    func nightDips(days: Int = 30) -> [String: Double] {
        guard isDeviceProfileActive else { return [:] }
        var out: [String: Double] = [:]
        for record in store.chronological(upTo: DayKey.today(), count: days) {
            if let dip = sleepScore(for: record.date)?.hrDipPercent { out[record.date] = dip }
        }
        return out
    }

    // MARK: - Herz

    var latestBloodPressure: (sys: Double, dia: Double, date: String)? {
        BodyEntry.latestBP(bodyFile.body)
    }

    func heartReport() -> HeartReport {
        let bp = latestBloodPressure
        return HeartEngine.report(HeartInputs(
            records: isDeviceProfileActive ? store.chronological(upTo: DayKey.today(), count: 90) : [],
            nightDips: nightDips(),
            age: personAge ?? 0, sex: personSex, labs: latestLabs, genes: geneProfile,
            latestBP: bp.map { (sys: $0.sys, dia: $0.dia) }, now: Date()),
            language: language)
    }

    // MARK: - Training

    var maxHR: Double { strainConfig.maxHR }

    var trainingWeek: [PlanDay] {
        guard isDeviceProfileActive else { return [] }
        let today = DayKey.today()
        let vo2 = store.chronological(upTo: today, count: 60).compactMap(\.vo2max).last
        return TrainingPlanner.week(PlanInputs(
            goal: trainingFile.goal, daysPerWeek: trainingFile.daysPerWeek, todayKey: today,
            recoveryScore: recoveryResults[today]?.score, loadRatio: trainingLoad?.ratio,
            vo2maxRatio: vo2.map { $0 / max(1, AgeNorms.vo2max(age: Double(age), sex: sex)) },
            bmi: bmi, maxHR: maxHR, genes: geneProfile), language: language)
    }

    var todaysSession: PlanDay? { trainingWeek.first { $0.dateKey == DayKey.today() } }

    func setTrainingGoal(_ goal: TrainingGoal) {
        profileTrainingFile.goal = goal
    }

    func setTrainingDays(_ days: Int) {
        profileTrainingFile.daysPerWeek = max(2, min(6, days))
    }

    func logCardio(_ log: CardioLog) {
        profileTrainingFile.cardio.append(log)
        if !store.days.isEmpty {
            journalMark(.exercised, on: DayKey.string(from: log.date))
            // Experiment „Spätes Training“: Ende nach 19 Uhr automatisch abhaken.
            let end = log.date.addingTimeInterval(Double(log.seconds))
            if Calendar.current.component(.hour, from: end) >= 19 { journalMark(.lateWorkout, on: DayKey.string(from: end)) }
        }
        checkNewBadges()
    }

    func logStrength(_ session: StrengthSession) {
        profileTrainingFile.sessions.append(session)
        journalMark(.exercised, on: DayKey.string(from: session.date))
        if Calendar.current.component(.hour, from: session.date) >= 19 { journalMark(.lateWorkout, on: DayKey.string(from: session.date)) }
        checkNewBadges()
    }

    func deleteStrength(id: String) {
        profileTrainingFile.sessions.removeAll { $0.id == id }
    }

    func updateRoutine(_ routine: StrengthRoutine) {
        if let i = profileTrainingFile.routines.firstIndex(where: { $0.id == routine.id }) {
            profileTrainingFile.routines[i] = routine
        } else {
            profileTrainingFile.routines.append(routine)
        }
    }

    // MARK: - Journal-Helfer

    /// Setzt einen Faktor (ohne ihn umzuschalten, falls er schon gesetzt ist).
    func journalMark(_ factor: JournalFactor, on key: String) {
        guard isDeviceProfileActive else { return }
        guard !journalEntry(for: key).factors.contains(factor) else { return }
        toggleJournal(factor, on: key)
    }

    // MARK: - Experimente

    /// Messwert je Tag für eine Experiment-Metrik.
    func experimentValues(_ metric: ExperimentMetric) -> [String: Double] {
        var out: [String: Double] = [:]
        switch metric {
        case .recovery:
            for (k, r) in recoveryResults { out[k] = Double(r.score) }
        case .deepSleep:
            for (k, a) in sleepAnalyses where a.hasData {
                if let deep = a.stageMinutes[.deep], deep > 0 { out[k] = deep }
            }
        case .latency:
            for (k, r) in store.days {
                guard let s = r.mainSleep, let first = s.stages.filter({ $0.stage.isAsleep }).map(\.start).min() else { continue }
                out[k] = max(0, first.timeIntervalSince(s.start) / 60)
            }
        case .hrDip:
            out = nightDips(days: 90)
        case .restingHR:
            for (k, r) in store.days { if let v = r.restingHR { out[k] = v } }
        case .symptom:
            break
        }
        return out
    }

    var experimentResults: [ExperimentResult] {
        guard isDeviceProfileActive else { return [] }
        return ExperimentEngine.library.map { def in
            ExperimentEngine.evaluate(def, entries: journalEntries, values: experimentValues(def.metric))
        }
    }

    // MARK: - Ernährung

    func foodEntries(on key: String) -> [FoodEntry] {
        return profileNutritionFile.entries.filter { $0.date == key }.sorted { $0.time < $1.time }
    }

    var nutritionTargets: NutritionTargets? {
        energyEstimate.map { NutritionMath.targets(energy: $0, bmi: bmi) }
    }

    /// Fügt einen Eintrag hinzu und gibt Gen-Hinweise zurück. Setzt passende Journal-Faktoren.
    @discardableResult
    func addFood(_ entry: FoodEntry) -> [String] {
        profileNutritionFile.entries.append(entry)
        let profile = geneProfile
        let hints = complaintHints(for: entry) + GeneFoodHints.hints(for: entry, profile: profile, caffeineCutoff: caffeineCutoffMinutes,
                                        fishThisWeek: NutritionMath.fishMeals(profileNutritionFile.entries, today: entry.date))
        if entry.tags.contains(.alcohol) { journalMark(.alcohol, on: entry.date) }
        if entry.tags.contains(.dairy) { journalMark(.dairy, on: entry.date) }
        if entry.tags.contains(.fish) { journalMark(.fish, on: entry.date) }
        if entry.tags.contains(.caffeine), let cutoff = caffeineCutoffMinutes {
            let c = Calendar.current.dateComponents([.hour, .minute], from: entry.time)
            if Double((c.hour ?? 0) * 60 + (c.minute ?? 0)) > cutoff { journalMark(.lateCaffeine, on: entry.date) }
        }
        let hour = Calendar.current.component(.hour, from: entry.time)
        if hour >= 21, entry.kcal >= 300 { journalMark(.lateMeal, on: entry.date) }
        checkNewBadges()
        return hints
    }

    func deleteFood(id: String) {
        profileNutritionFile.entries.removeAll { $0.id == id }
    }

    // MARK: - Wetter

    func setWeatherPlace(_ place: WeatherPlace) {
        weatherPlace = place
        if let data = try? JSONEncoder().encode(place) { UserDefaults.standard.set(data, forKey: "weather.place") }
        Task { await refreshWeather(force: true) }
    }

    func refreshWeather(force: Bool = false) async {
        guard let place = weatherPlace, !weatherLoading else { return }
        if !force, let w = weather, Date().timeIntervalSince(w.fetchedAt) < 1800, w.place == place { return }
        weatherLoading = true
        weatherError = nil
        defer { weatherLoading = false }
        do {
            guard let url = OpenMeteo.forecastURL(place) else { return }
            let (data, _) = try await URLSession.shared.data(from: url)
            guard var report = OpenMeteo.parseForecast(data, place: place) else {
                weatherError = loc("Wetterdaten nicht lesbar.", "Could not read weather data.")
                return
            }
            if let airURL = OpenMeteo.airURL(place), let air = try? await URLSession.shared.data(from: airURL) {
                report.air = OpenMeteo.parseAir(air.0)
            }
            weather = report
        } catch {
            weatherError = loc("Wetter gerade nicht erreichbar.", "Weather unavailable right now.")
        }
    }

    func searchPlaces(_ query: String) async -> [WeatherPlace] {
        guard query.trimmingCharacters(in: .whitespaces).count >= 2, let url = OpenMeteo.geocodeURL(query),
              let result = try? await URLSession.shared.data(from: url) else { return [] }
        return OpenMeteo.parseGeocode(result.0)
    }

    /// Einmaliger, ungefährer Standort (nur nach Zustimmung) → Wetterort.
    func useCurrentLocation() async {
        weatherError = nil
        guard let location = await LocationOnce.shared.request() else {
            weatherError = loc("Kein Standort – Ort lieber per Suche wählen.", "No location – search for a place instead.")
            return
        }
        let lat = (location.coordinate.latitude * 100).rounded() / 100
        let lon = (location.coordinate.longitude * 100).rounded() / 100
        setWeatherPlace(WeatherPlace(name: loc("Mein Standort", "My location"), latitude: lat, longitude: lon))
    }

    var weatherAdvice: [WeatherAdvice] {
        guard let weather else { return [] }
        let vitDLow = latestLabs["vitd"].map { $0.value < 30 } ?? false
        let vitDGene = (geneProfile.vitDLowCopies ?? 0) >= 1
        return WeatherCoach.advice(weather, vitDLow: vitDLow, vitDGene: vitDGene,
                                   plannedHard: todaysSession?.kind.isHard ?? false, language: language)
    }

    // MARK: - Erfolge

    var achievementInputs: AchievementInputs {
        let today = DayKey.today()
        return AchievementInputs(
            today: today,
            sleepPerformanceByDay: isDeviceProfileActive ? sleepAnalyses.filter { $0.value.hasData }.mapValues(\.performance) : [:],
            stepsByDay: isDeviceProfileActive ? store.days.compactMapValues(\.steps) : [:],
            journalDays: isDeviceProfileActive ? Set(journalEntries.filter { !$0.value.factors.isEmpty }.keys) : [],
            strengthSessions: profileTrainingFile.sessions.count,
            cardioSessions: profileTrainingFile.cardio.count,
            intervalSessions: profileTrainingFile.cardio.filter { CardioRoutine.find($0.routineID)?.workCount ?? 0 >= 3 }.count,
            nutritionDays: Set(profileNutritionFile.entries.map(\.date)),
            labCount: Set(bodyFile.labs.map(\.key)).count,
            hasDNA: bodyFile.dna != nil,
            ecgCount: isDeviceProfileActive ? store.days.values.reduce(0) { $0 + ($1.ecgs?.count ?? 0) } : 0,
            recoveryGreenDays: isDeviceProfileActive ? recoveryResults.values.filter { $0.zone == .green }.count : 0)
    }

    var streaks: [Streak] { Achievements.streaks(achievementInputs, language: language) }
    var badges: [Badge] { Achievements.badges(achievementInputs, language: language) }

    /// Vergleicht freigeschaltete Abzeichen mit dem letzten Stand → Konfetti bei neuen.
    func checkNewBadges() {
        guard isDeviceProfileActive else { return }
        let unlocked = Set(badges.filter(\.unlocked).map(\.id))
        let key = "achievements.unlocked"
        let before = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
        if !unlocked.subtracting(before).isEmpty, UserDefaults.standard.object(forKey: key) != nil {
            celebration += 1
        }
        UserDefaults.standard.set(Array(unlocked), forKey: key)
    }

    // MARK: - Für den Coach

    /// Weitere Auswertungen, die der Coach kennen soll (nur aus Wearable-Daten und App-Logik).
    var coachInsights: [String] {
        var out: [String] = []
        let today = DayKey.today()
        if let score = sleepScore(for: today) {
            var line = "Schlafwert letzte Nacht \(score.score) %: " + score.components.map { "\($0.title) \($0.valueText) (\($0.rating.label(.de)))" }.joined(separator: ", ")
            if let latency = score.latencyMinutes { line += String(format: ", Einschlafzeit %.0f min", latency) }
            out.append(line)
        }
        let heart = heartReport()
        let heartLine = heart.metrics.filter { $0.key != "bp" && $0.value != nil }.map { "\($0.title) \($0.valueText) \($0.unit) (\($0.rating.label(.de)))" }
        if !heartLine.isEmpty { out.append("Herz: " + heartLine.joined(separator: ", ")) }
        out += heart.alerts.map { "Herz-Hinweis: " + $0 }
        if let e = heart.ecgs.first { out.append("Letztes EKG \(DayKey.string(from: e.date)): \(e.classification.label(.de))") }
        if let session = todaysSession {
            out.append("Trainingsplan heute: \(session.kind.title(.de))\(session.minutes > 0 ? ", \(session.minutes) min" : "")\(session.hrRange.map { ", Puls \($0.lowerBound)–\($0.upperBound)" } ?? "")\(session.adjusted ? " (wegen Recovery angepasst)" : "")")
        }
        if let load = trainingLoad, let ratio = load.ratio { out.append(String(format: "Belastungsverhältnis akut/chronisch %.2f", ratio)) }
        for r in experimentResults {
            switch r.verdict {
            case .better, .worse:
                out.append("Experiment „\(r.definition.title)“: \(r.verdict == .better ? "besser" : "schlechter") (\(BodyFormat.compact(r.withMean)) vs. \(BodyFormat.compact(r.withoutMean)) \(r.definition.metric.unit), \(r.withDays)/\(r.withoutDays) Tage)")
            case .noClearEffect:
                out.append("Experiment „\(r.definition.title)“: kein klarer Effekt (\(r.withDays)/\(r.withoutDays) Tage)")
            default: break
            }
        }
        for insight in journalInsights.prefix(4) where insight.confidence == .solid {
            out.append(String(format: "Journal: %@ → Recovery am Folgetag %+.0f Punkte (%d Tage mit, %d ohne)", insight.factor.label(.de), insight.delta, insight.daysWith, insight.daysWithout))
        }
        let food = foodEntries(on: today)
        if !food.isEmpty {
            let t = NutritionMath.totals(food)
            var line = String(format: "Ernährung heute: %.0f kcal, %.0f g Protein, %.0f g Ballaststoffe", t.kcal, t.protein, t.fiber)
            if let target = nutritionTargets { line += String(format: " (Ziel %.0f kcal, %.0f–%.0f g Protein)", target.kcal, target.proteinLow, target.proteinHigh) }
            out.append(line)
        }
        if let w = weather {
            out.append(String(format: "Wetter %@: %.0f °C, %@", w.place.name, w.temperature, WeatherCode.text(w.code, .de)) + (w.days.first?.uvMax.map { String(format: ", UV max %.0f", $0) } ?? ""))
        }
        return out
    }

    /// Gene, Blutwerte, Blutdruck, Körpermaße – private Angaben, gehen nur mit Freigabe an eine Cloud-KI.
    var coachPersonal: [String] {
        var out: [String] = []
        for entry in latestLabs.values.sorted(by: { $0.key < $1.key }) {
            guard let def = entry.definition else { continue }
            out.append("\(def.label): \(BodyFormat.compact(entry.value)) \(def.unit) (\(entry.status?.label ?? "–"), \(entry.date))")
        }
        if let bp = latestBloodPressure { out.append("Blutdruck \(Int(bp.sys))/\(Int(bp.dia)) mmHg (\(bp.date))") }
        if let bmi { out.append(String(format: "BMI %.1f", bmi)) }
        for a in geneActions { out.append("Gen \(a.genes): \(a.title) – \(a.text)") }
        for c in geneLabChecks where c.worthMeasuring { out.append("Messen lohnt: \(c.labLabel) (\(c.genes))") }
        return out
    }
}

// MARK: - Standort (einmalig, nur im Vordergrund)

@MainActor
final class LocationOnce: NSObject, CLLocationManagerDelegate {
    static let shared = LocationOnce()
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation?, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func request() async -> CLLocation? {
        if continuation != nil { return nil }
        return await withCheckedContinuation { cont in
            continuation = cont
            switch manager.authorizationStatus {
            case .notDetermined:
                manager.requestWhenInUseAuthorization()
            case .authorizedWhenInUse, .authorizedAlways:
                manager.requestLocation()
            default:
                finish(nil)
            }
        }
    }

    private func finish(_ location: CLLocation?) {
        continuation?.resume(returning: location)
        continuation = nil
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            guard self.continuation != nil else { return }
            switch manager.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
            case .notDetermined: break
            default: self.finish(nil)
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let last = locations.last
        Task { @MainActor in self.finish(last) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(nil) }
    }
}
