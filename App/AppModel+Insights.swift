import Foundation

/// Henda 0.5: Schlaf im Detail, Schlafplaner, Henda-Alter, Essensplan und „KI fragen“.
extension AppModel {
    // MARK: - Schlaf im Detail (nur Uhr-Daten dieses iPhones)

    /// Schlaf-Sessions eines Tages, Hauptschlaf zuerst (Nickerchen-Regel aus SleepNight).
    func sleepSessions(for dayKey: String) -> [SleepSession] {
        guard isDeviceProfileActive, let record = store.days[dayKey] else { return [] }
        let classified = SleepNight.classify(record.sleepSessions)
        return (classified.main.map { [$0] } ?? []) + classified.naps
    }

    func nightDetail(for dayKey: String, sessionID: String? = nil) -> NightDetail? {
        guard isDeviceProfileActive, let record = store.days[dayKey] else { return nil }
        let classified = SleepNight.classify(record.sleepSessions)
        let session = sessionID.flatMap { id in record.sleepSessions.first { $0.id == id } } ?? classified.main
        guard let session else { return nil }
        let records = [store.days[DayKey.addDays(dayKey, -1)], record].compactMap { $0 }
        return SleepNight.detail(session: session, records: records, isNap: session.id != classified.main?.id)
    }

    func sleepComparison(days: Int, before dayKey: String) -> SleepComparison? {
        guard isDeviceProfileActive else { return nil }
        return SleepNight.comparison(days: days, before: dayKey, records: store.days)
    }

    var sleepRegularity: Double? {
        guard isDeviceProfileActive else { return nil }
        let end = store.days[DayKey.today()] != nil ? DayKey.today() : (store.sortedKeys.last ?? DayKey.today())
        return SleepNight.regularity(records: store.days, endingAt: end)
    }

    // MARK: - Schlafplaner

    var sleepPlan: SleepPlan? {
        guard isDeviceProfileActive, hasData else { return nil }
        let today = DayKey.today()
        let debt = sleepAnalyses[today]?.debtAfterMinutes
            ?? store.sortedKeys.last.flatMap { sleepAnalyses[$0]?.debtAfterMinutes } ?? 0
        var mains: [SleepSession] = []
        for offset in (0..<14).reversed() {
            let key = DayKey.addDays(today, -offset)
            if let record = store.days[key], let main = SleepNight.classify(record.sleepSessions).main {
                mains.append(main)
            }
        }
        // Nickerchen heute (nach dem Hauptschlaf).
        let naps = store.days[today].map { SleepNight.classify($0.sleepSessions).naps } ?? []
        let napMinutes = naps.reduce(0) { $0 + $1.minutesAsleep }
        let input = SleepPlanInput(baseNeedMinutes: baseSleepNeedMinutes, debtMinutes: debt, strainToday: strainResults[today]?.strain ?? 0,
                                   napMinutesToday: napMinutes, recentMainSleeps: mains, fixedWakeMinutes: plannerWakeMinutes,
                                   regularity: sleepRegularity)
        return SleepPlanner.plan(input, config: sleepConfig)
    }

    /// Erinnerung 30 min vor dem empfohlenen Zubettgehen (nutzt die bestehenden Benachrichtigungen).
    func scheduleSleepPlanReminder() async -> String {
        guard let bed = sleepPlan?.bedMinutes else { return loc("Noch keine Empfehlung – dafür braucht es ein paar Nächte mit Schlafdaten.", "No recommendation yet – needs a few nights of sleep data.") }
        if !notificationsEnabled { await setNotifications(enabled: true) }
        guard notificationsEnabled else { return loc("Mitteilungen sind nicht erlaubt (iOS-Einstellungen → Henda).", "Notifications are not allowed (iOS Settings → Henda).") }
        PulseNotifications.scheduleBedtimeReminder(bedtimeMinutes: bed, language: language)
        return loc("Erinnerung gesetzt: heute \(BodyFormat.clock(bed - 30)) (30 min vor \(BodyFormat.clock(bed))), falls die Zeit heute noch bevorsteht.",
                   "Reminder set: today \(BodyFormat.clock(bed - 30)) (30 min before \(BodyFormat.clock(bed))), if still ahead today.")
    }

    // MARK: - Henda-Alter (aus den Uhr-Daten des Geräteprofils)

    /// Durchschnitte der letzten `days` Tage bis `endKey`.
    func hendaAgeInputs(days: Int, endingAt endKey: String) -> HendaAgeInputs {
        guard isDeviceProfileActive else { return HendaAgeInputs() }
        let records = store.chronological(upTo: endKey, count: days)
        var inputs = HendaAgeInputs()
        guard !records.isEmpty else { return inputs }
        func mean(_ values: [Double]) -> Double? { values.isEmpty ? nil : Stats.mean(values) }

        inputs.regularity = SleepNight.regularity(records: store.days, endingAt: endKey, days: min(days, 90))
        inputs.sleepHours = mean(records.filter { !$0.sleepSessions.isEmpty }.map { $0.totalSleepMinutes / 60 })
        inputs.steps = mean(records.compactMap { $0.steps.map(Double.init) })
        inputs.vo2max = mean(records.compactMap(\.vo2max))
        inputs.restingHR = mean(records.compactMap(\.restingHR))

        // Pulszonen nur aus Tagen mit ≥ 6 h Tagespuls (6–23 Uhr), mindestens 7 solche Tage – wie die Web-App.
        // Reine Nachtwerte würden sonst „0 min Training“ vortäuschen.
        let maxHR = maxHROverride > 0 ? maxHROverride : 208 - 0.7 * Double(age)
        let calendar = Calendar.current
        let daySamples: [(record: DayRecord, samples: [HRSample])] = records.map { record in
            (record, record.hrSamples.filter { (6..<23).contains(calendar.component(.hour, from: $0.t)) })
        }
        let hrDays = daySamples.filter { $0.samples.count >= 360 }
        if hrDays.count >= 7 {
            var z13 = 0.0, z45 = 0.0
            for (record, samples) in hrDays {
                let zones = HendaAge.zoneMinutes(samples: samples, restingHR: record.restingHR ?? 60, maxHR: maxHR)
                z13 += zones.z13
                z45 += zones.z45
            }
            inputs.zone13Minutes = z13 / Double(hrDays.count) * 7
            inputs.zone45Minutes = z45 / Double(hrDays.count) * 7
        }

        // Kraft: Workouts mit Kraft-Namen plus protokollierte Kraft-Einheiten (je 45 min angenommen).
        let workouts = records.flatMap(\.workouts)
        let start = DayKey.date(from: DayKey.addDays(endKey, -(days - 1))) ?? .distantPast
        let logged = trainingFile.sessions.filter { $0.date >= start }
        if !workouts.isEmpty || !logged.isEmpty {
            let watchMinutes = workouts.filter { HendaAge.isStrength($0.name) }.reduce(0) { $0 + $1.durationMinutes }
            let loggedMinutes = Double(logged.count) * 45
            let span = Double(max(7, min(days, records.count)))
            inputs.strengthMinutes = max(watchMinutes, loggedMinutes) / span * 7
        }

        // Magermasse aus dem letzten Körperfett-Wert (Waage) des Geräteprofils, höchstens 1 Jahr alt.
        let deviceBody = isDeviceProfileActive ? bodyFile.body : (deviceProfile.map { profileStore.bodyStore(for: $0).file.body } ?? [])
        let yearAgo = DayKey.addDays(endKey, -365)
        if let fat = deviceBody.last(where: { $0.bodyFat != nil && $0.date >= yearAgo })?.bodyFat {
            inputs.leanPercent = 100 - fat
        }
        return inputs
    }

    var hendaAgeResult: HendaAgeResult? {
        guard isDeviceProfileActive, hasData, let end = store.sortedKeys.last else { return nil }
        let years = deviceProfile?.exactAge(on: DayKey.date(from: end) ?? Date()) ?? Double(age)
        let inputs = hendaAgeInputs(days: 182, endingAt: end)
        let result = HendaAge.compute(chronoAge: years, sex: sex, inputs: inputs)
        return result.availableCount >= 3 ? result : nil
    }

    var hendaPace: Double? {
        guard isDeviceProfileActive, hasData, let end = store.sortedKeys.last else { return nil }
        let years = deviceProfile?.exactAge(on: DayKey.date(from: end) ?? Date()) ?? Double(age)
        let current = hendaAgeInputs(days: 182, endingAt: end)
        let recent = hendaAgeInputs(days: 30, endingAt: end)
        guard HendaAge.compute(chronoAge: years, sex: sex, inputs: recent).availableCount >= 3 else { return nil }
        return HendaAge.pace(chronoAge: years, sex: sex, current: current, recent: recent)
    }

    /// Henda-Alter am Ende der letzten Monate (je 30-Tage-Fenster) für den Verlauf.
    var hendaAgeHistory: [(key: String, age: Double)] {
        guard isDeviceProfileActive, let end = store.sortedKeys.last, let first = store.sortedKeys.first else { return [] }
        var out: [(String, Double)] = []
        for month in (0..<6).reversed() {
            let key = DayKey.addDays(end, -30 * month)
            guard key >= DayKey.addDays(first, 20) else { continue }
            let years = deviceProfile?.exactAge(on: DayKey.date(from: key) ?? Date()) ?? Double(age)
            let result = HendaAge.compute(chronoAge: years, sex: sex, inputs: hendaAgeInputs(days: 30, endingAt: key))
            if result.availableCount >= 3 { out.append((key, result.displayAge)) }
        }
        return out.map { (key: $0.0, age: $0.1) }
    }

    // MARK: - Essensplan (aktive Person)

    var mealContext: MealContext {
        let device = isDeviceProfileActive
        let today = DayKey.today()
        return MealContext(
            profile: activeProfile, labs: latestLabs, genes: GeneProfile.from(dnaFindings),
            weightKg: personWeight, heightCm: personHeight, age: personAge, pal: bodyFile.pal,
            strainToday: device ? strainResults[today]?.strain : nil,
            systolic: BodyEntry.latestBP(bodyFile.body)?.sys,
            weightLossPercent: BodyEntry.lossPercent(bodyFile.body)
        )
    }

    func mealPlan(for dayKey: String) -> MealPlan {
        MealPlanner.plan(mealContext, dayKey: dayKey)
    }

    // MARK: - KI fragen

    var aiContextInput: ProfileContextInput {
        var sleepText: String?
        var ageText: String?
        var extra: [String] = []
        if isDeviceProfileActive, hasData {
            let keys = Array(store.sortedKeys.suffix(30))
            let nights = keys.compactMap { sleepAnalyses[$0] }.filter(\.hasData)
            if !nights.isEmpty {
                let avg = Stats.mean(nights.map(\.sleptMinutes))
                let eff = nights.compactMap(\.efficiency)
                var parts = ["Ø Schlaf \(Fmt.hm(avg)) h in \(nights.count) Nächten (30 Tage)"]
                if !eff.isEmpty { parts.append("Effizienz Ø \(BodyFormat.de(Stats.mean(eff), 0)) %") }
                if let reg = sleepRegularity { parts.append("Regelmäßigkeit \(BodyFormat.de(reg, 0)) %") }
                if let debt = nights.last?.debtAfterMinutes { parts.append("Schlafschuld \(Fmt.hm(debt)) h") }
                sleepText = parts.joined(separator: ", ")
            }
            if let result = hendaAgeResult {
                var t = "Henda-Alter \(BodyFormat.de(result.displayAge, 1)) bei Kalenderalter \(BodyFormat.de(result.chronoAge, 1))"
                if let pace = hendaPace { t += ", Tempo \(BodyFormat.de(pace, 2)) Jahre pro Jahr" }
                let worst = result.factors.filter(\.available).sorted { $0.years > $1.years }.prefix(3)
                t += ". Größte Alterungstreiber: " + worst.map { "\($0.label) \($0.valueText) (+\(BodyFormat.de($0.years, 1)) J.)" }.joined(separator: ", ")
                ageText = t
            }
            let recent = store.chronological(upTo: store.sortedKeys.last ?? DayKey.today(), count: 30)
            let rhr = recent.compactMap(\.restingHR)
            if !rhr.isEmpty { extra.append("Ruhepuls Ø \(BodyFormat.de(Stats.mean(rhr), 0)) bpm (30 Tage)") }
            let hrv = recent.compactMap(\.hrvRmssd)
            if !hrv.isEmpty { extra.append("HRV Ø \(BodyFormat.de(Stats.mean(hrv), 0)) ms (30 Tage)") }
            let steps = recent.compactMap(\.steps)
            if !steps.isEmpty { extra.append("Schritte Ø \(BodyFormat.de(Stats.mean(steps.map(Double.init)), 0)) pro Tag") }
            if let vo2 = recent.compactMap(\.vo2max).last { extra.append("VO₂max \(BodyFormat.de(vo2, 1)) ml/kg/min") }
        }
        var profile = activeProfile
        if profile.isThisDevice {
            profile.ageYears = profile.ageYears ?? age
            if profile.sex == .unspecified { profile.sex = sex }
            profile.heightCm = profile.heightCm ?? heightCm
        }
        let doctorNotes = bodyFile.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !doctorNotes.isEmpty { extra.append("Notizen für den Arzt: \(doctorNotes)") }
        return ProfileContextInput(profile: profile, labs: bodyFile.labs, dna: dnaFindings, body: bodyFile.body,
                                   sleep: sleepText, age: ageText, extra: extra)
    }

    var geminiModelName: String {
        UserDefaults.standard.string(forKey: Self.geminiModelKey) ?? GeminiClient.defaultModel
    }

    func setAISharing(_ allowed: Bool) {
        var p = activeProfile
        p.aiSharing = allowed
        saveProfile(p)
    }

    func askAI(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !askBusy else { return }
        guard activeProfile.aiSharing else {
            askError = loc("Erst zustimmen, dass das Profil an Gemini gesendet wird.", "Please allow sending the profile to Gemini first.")
            return
        }
        guard let key = GeminiCredentials.apiKey else {
            askError = loc("Kein Gemini-Schlüssel. Unter Mehr → KI-Coach eintragen.", "No Gemini key. Add it under More → AI coach.")
            return
        }
        askError = nil
        let targetProfileID = activeProfileID
        let question = CoachMessage(role: .user, text: trimmed)
        askMessages.append(question)
        saveAskMessages()
        askBusy = true
        defer { askBusy = false }
        let system = ProfileContext.systemPrompt(for: aiContextInput)
        let history = CoachClient.alternating(Array(askMessages.suffix(16)))
        do {
            let reply = try await GeminiClient(apiKey: key, model: geminiModelName).chat(system: system, messages: history)
            guard profiles.contains(where: { $0.id == targetProfileID }) else { return }
            var messages = loadAskMessages(for: targetProfileID)
            guard messages.contains(where: { $0.id == question.id }) else { return }
            messages.append(CoachMessage(role: .assistant, text: reply, engine: CoachEngine.gemini.rawValue))
            Self.saveJSON(Array(messages.suffix(60)), to: askURL(for: targetProfileID))
            if activeProfileID == targetProfileID { askMessages = messages }
        } catch {
            if activeProfileID == targetProfileID {
                askError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    func clearAsk() {
        askMessages = []
        try? FileManager.default.removeItem(at: askURL(for: activeProfileID))
    }

    /// „Mit KI abwandeln“: schickt den Plan und die Schwerpunkte (nicht das ganze Profil) an Gemini.
    func varyMealPlanWithAI(_ plan: MealPlan) async {
        guard !mealAIBusy else { return }
        guard activeProfile.aiSharing else {
            mealAIText = loc("Erst unter „KI fragen“ zustimmen, dass Daten dieses Profils an Gemini gehen.", "First allow sending this profile's data to Gemini under “Ask AI”.")
            return
        }
        guard let key = GeminiCredentials.apiKey else {
            mealAIText = loc("Kein Gemini-Schlüssel. Unter Mehr → KI-Coach eintragen.", "No Gemini key. Add it under More → AI coach.")
            return
        }
        mealAIBusy = true
        let targetProfileID = activeProfileID
        defer { mealAIBusy = false }
        let system = "Du bist Ernährungsberater in der App Henda. Antworte auf Deutsch, knapp, mit Mengen. Kein Medizinprodukt; keine Medikamentenänderungen."
        do {
            let reply = try await GeminiClient(apiKey: key, model: geminiModelName)
                .chat(system: system, messages: [CoachMessage(role: .user, text: MealPlanner.aiPrompt(plan, profile: activeProfile))])
            if activeProfileID == targetProfileID { mealAIText = reply }
        } catch {
            if activeProfileID == targetProfileID {
                mealAIText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }
}
