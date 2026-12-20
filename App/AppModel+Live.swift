import Foundation

/// Live-Puls, Stress-Monitor und Alterungstempo im App-Modell.
extension AppModel {
    // MARK: - Live verdrahten

    func configureLive() {
        live.profileProvider = { [weak self] in
            self?.bodyProfile ?? BodyProfile(age: 30, sex: .unspecified, weightKg: 75, heightCm: 175, restingHR: 60, maxHR: 187)
        }
        live.referenceProvider = { [weak self] in self?.stressReference ?? .population }
        live.languageProvider = { [weak self] in self?.language ?? .de }
        live.onMinuteSamples = { [weak self] samples in self?.ingestLiveMinutes(samples) }
        live.onSessionFinished = { [weak self] session in self?.addLiveSession(session) }
        live.historyProvider = { [weak self] in self?.liveSessions ?? [] }
        live.activateIfDeviceSaved()
    }

    /// Körperprofil für Live-Zonen, Kalorien und Live-Stress: Ruhepuls als
    /// Median der letzten 7 Tage (Google), sonst 60 bpm.
    var bodyProfile: BodyProfile {
        let today = DayKey.today()
        let recent = store.chronological(upTo: today, count: 7).compactMap(\.restingHR)
        let rhr = Stats.percentile(recent, 0.5) ?? 60
        return BodyProfile(age: age, sex: sex, weightKg: weightKg, heightCm: heightCm, restingHR: rhr, maxHR: strainConfig.maxHR)
    }

    // MARK: - Live-Daten

    private func ingestLiveMinutes(_ samples: [HRSample]) {
        liveStore.appendMinutes(samples)
        // Alle 5 Minuten sichern (und bei Sitzungsende).
        if let last = samples.last, Calendar.current.component(.minute, from: last.t) % 5 == 0 {
            liveStore.save()
        }
        refreshStress(for: DayKey.today())
    }

    func addLiveSession(_ session: LiveSession) {
        liveStore.add(session)
        liveStore.save()
        liveSessions = liveStore.sessions
        refreshStress(for: session.dayKey)
    }

    func deleteLiveSession(_ id: UUID) {
        let day = liveSessions.first { $0.id == id }?.dayKey
        liveStore.delete(id)
        liveStore.save()
        liveSessions = liveStore.sessions
        if let day { refreshStress(for: day) }
    }

    func wipeLiveData() {
        live.stopSession(save: false)
        live.stopSimulation()
        liveStore.wipe()
        liveSessions = []
        recomputeStress()
    }

    /// Beim Wechsel in den Hintergrund aufrufen: Minutenwerte sichern.
    func persistLiveData() {
        liveStore.save()
    }

    func liveSessions(for dayKey: String) -> [LiveSession] {
        liveSessions.filter { $0.dayKey == dayKey }
    }

    // MARK: - Stress-Monitor

    func stressDay(for key: String) -> StressDay? {
        isDeviceProfileActive ? stressDays[key] : nil
    }

    /// Typische Minuten je Stressbereich am gleichen Wochentag (1–8 Wochen zurück).
    func typicalStressMinutes(for key: String) -> [StressBand: Double]? {
        StressMonitor.typicalBandMinutes(for: key, in: stressDays)
    }

    /// Berechnet die Stresskurven der letzten 9 Wochen (für den Vergleich mit
    /// dem typischen Wochentag) und die Referenz für den Live-Stress.
    func recomputeStress() {
        let today = DayKey.today()
        let maxHR = strainConfig.maxHR
        stressReference = StressMonitor.reference(
            history: store.history(before: today, days: StressMonitor.referenceDays),
            maxHR: maxHR
        )
        var result: [String: StressDay] = [:]
        let start = DayKey.addDays(today, -62)
        for key in DayKey.keys(from: start, to: today) {
            if let day = analyzeStress(for: key, maxHR: maxHR) {
                result[key] = day
            }
        }
        stressDays = result
    }

    func refreshStress(for key: String) {
        let maxHR = strainConfig.maxHR
        if let day = analyzeStress(for: key, maxHR: maxHR) {
            stressDays[key] = day
        } else {
            stressDays.removeValue(forKey: key)
        }
    }

    private func analyzeStress(for key: String, maxHR: Double) -> StressDay? {
        let liveMinutes = liveStore.minuteSamples(for: key)
        let liveWorkouts = liveStore.sessions(for: key).filter { $0.kind == .workout }.map(\.asWorkout)
        guard store.days[key] != nil || !liveMinutes.isEmpty else { return nil }
        var record = store.days[key] ?? DayRecord(date: key)
        // Live-Workouts zählen wie Workouts (kein Stress inkl. 20 min Nachlauf).
        record.workouts += liveWorkouts.filter { live in !record.workouts.contains { $0.id == live.id } }
        return StressMonitor.analyze(
            record: record,
            liveSamples: liveMinutes,
            history: store.history(before: key, days: StressMonitor.referenceDays),
            maxHR: maxHR
        )
    }

    // MARK: - Alterungstempo

    func recomputePaceOfAging() {
        let ages = ageResults.compactMapValues(\.pulseAge)
        let last = store.sortedKeys.last ?? DayKey.today()
        paceOfAging = PaceOfAgingEngine.compute(ages: ages, upTo: last)
    }
}
