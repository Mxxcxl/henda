import Foundation

/// Welche Engine der Coach nutzt.
enum CoachEngine: String, CaseIterable, Identifiable {
    /// Claude, wenn ein Schlüssel hinterlegt ist – sonst Apple auf dem Gerät –
    /// sonst die Offline-Regeln.
    case automatic
    case claude
    case gemini
    case apple
    case rules

    var id: String { rawValue }

    func label(_ lang: PulseLanguage) -> String {
        let de = lang == .de
        switch self {
        case .automatic: return de ? "Automatisch" : "Automatic"
        case .claude: return "Claude (API)"
        case .gemini: return de ? "Gemini (kostenlos, eigener Schlüssel)" : "Gemini (free, own key)"
        case .apple: return de ? "Apple (auf dem Gerät)" : "Apple (on device)"
        case .rules: return de ? "Offline-Regeln" : "Offline rules"
        }
    }
}

extension AppModel {
    static let geminiModelKey = "coach.geminiModel"
    static let sharePersonalKey = "coach.sharePersonal"

    // MARK: - Fakten für den Coach

    /// Alle Kennzahlen, die der Coach kennen darf – nur echte, berechnete
    /// Werte; fehlende bleiben nil.
    var coachFacts: CoachFacts {
        let today = DayKey.today()
        var f = CoachFacts()
        f.language = language
        f.todayKey = today
        f.age = personAge ?? 0
        f.sex = personSex
        guard isDeviceProfileActive else { return f }

        let record = store.days[today]
        if let rec = recoveryResults[today] {
            f.recovery = rec.score
            f.hrv = rec.hrvValue
            f.hrvBaseline = rec.hrvBaseline?.mean
            f.restingHR = rec.rhrValue
            f.restingHRBaseline = rec.rhrBaseline?.mean
            f.strainTarget = StrainEngine.targetStrain(forRecovery: rec.score)
        } else {
            f.hrv = record?.hrvRmssd
            f.restingHR = record?.restingHR
        }
        f.respiratoryRate = record?.respiratoryRate
        if let sleep = sleepAnalyses[today], sleep.hasData {
            f.sleepMinutes = sleep.sleptMinutes
            f.sleepNeedMinutes = sleep.needMinutes
            f.sleepPerformance = sleep.performance
            f.sleepDebtMinutes = sleep.debtAfterMinutes
            f.deepMinutes = sleep.stageMinutes[.deep]
            f.remMinutes = sleep.stageMinutes[.rem]
        }
        f.strainToday = strainResults[today]?.strain
        f.steps = record?.steps

        if let stress = stressDays[today] {
            f.stressAverage = stress.average
            f.stressCurrent = stress.current?.value
            f.stressHighMinutes = stress.bandMinutes[.high]
            if let period = stress.longestHigh, period.minutes >= 10 {
                f.stressLongestHighStart = Fmt.clock(period.start)
                f.stressLongestHighMinutes = Int(period.minutes.rounded())
            }
        }
        if live.hasSignal {
            f.liveBPM = live.bpm
            f.liveStress = live.stressValue
        }

        let lastKey = store.sortedKeys.last ?? today
        f.vitalAge = ageResults[lastKey]?.pulseAge
        f.paceOfAging = paceOfAging.flatMap { $0.calibrating ? nil : $0.pace }
        f.vo2max = store.chronological(upTo: today, count: 30).compactMap(\.vo2max).last
        f.healthAlert = healthAlert?.message
        f.hrvIsSDNN = record?.hrvIsSDNN == true
        f.insights = coachInsights
        f.personal = coachPersonal

        // Kurzverlauf der letzten 7 Tage (eine Zeile pro Tag).
        f.recentDays = store.chronological(upTo: today, count: 7).map { day in
            var parts: [String] = [day.date]
            if let r = recoveryResults[day.date] { parts.append("Recovery \(r.score) %") }
            if let h = day.hrvRmssd { parts.append(String(format: "HRV %.0f ms", h)) }
            if let rhr = day.restingHR { parts.append(String(format: "Ruhepuls %.0f", rhr)) }
            if let s = sleepAnalyses[day.date], s.hasData { parts.append("Schlaf \(Fmt.hm(s.sleptMinutes)) h") }
            if let st = strainResults[day.date] { parts.append(String(format: "Belastung %.1f", st.strain)) }
            if let sd = stressDays[day.date], let avg = sd.average { parts.append(String(format: "Stress Ø %.1f", avg)) }
            return parts.joined(separator: ", ")
        }
        return f
    }

    // MARK: - Engine

    /// Engine, die bei der nächsten Frage tatsächlich antwortet.
    var effectiveCoachEngine: CoachEngine {
        switch coachEngine {
        case .automatic:
            if CoachCredentials.hasKey { return .claude }
            if GeminiCredentials.hasKey { return .gemini }
            if AppleCoach.isAvailable { return .apple }
            return .rules
        default:
            return coachEngine
        }
    }

    // MARK: - Senden

    func sendCoach(_ text: String) async {
        guard isDeviceProfileActive else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !coachBusy else { return }
        coachError = nil
        coachMessages.append(CoachMessage(role: .user, text: trimmed))
        saveCoachMessages()
        coachBusy = true
        defer { coachBusy = false }

        var facts = coachFacts
        let history = CoachClient.alternating(Array(coachMessages.suffix(16)))
        let engine = effectiveCoachEngine
        // Gene, Blutwerte & Co. gehen nur mit ausdrücklicher Freigabe an eine Cloud-KI.
        if (engine == .claude || engine == .gemini) && !UserDefaults.standard.bool(forKey: Self.sharePersonalKey) {
            facts.personal = []
        }
        var reply: String
        var usedEngine = engine.rawValue

        do {
            switch engine {
            case .claude:
                guard let key = CoachCredentials.apiKey else { throw CoachError.missingKey }
                reply = try await CoachClient(apiKey: key).chat(system: CoachPrompt.system(facts), messages: history)
            case .gemini:
                guard let key = GeminiCredentials.apiKey else { throw CoachError.missingKey }
                let model = UserDefaults.standard.string(forKey: Self.geminiModelKey) ?? GeminiClient.defaultModel
                reply = try await GeminiClient(apiKey: key, model: model).chat(system: CoachPrompt.system(facts), messages: history)
            case .apple:
                reply = try await AppleCoach.respond(system: CoachPrompt.system(facts, compact: true), messages: history)
            case .rules, .automatic:
                reply = CoachRules.answer(trimmed, facts: facts)
                usedEngine = CoachEngine.rules.rawValue
            }
        } catch {
            // Ehrlich anzeigen, warum – dann trotzdem eine Offline-Antwort geben.
            coachError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            reply = CoachRules.answer(trimmed, facts: facts)
            usedEngine = CoachEngine.rules.rawValue
        }
        coachMessages.append(CoachMessage(role: .assistant, text: reply, engine: usedEngine))
        saveCoachMessages()
    }

    func clearCoach() {
        coachMessages = []
        coachError = nil
        try? FileManager.default.removeItem(at: coachURL)
    }

    // MARK: - Speicher

    static func loadCoachMessages(from url: URL) -> [CoachMessage] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([CoachMessage].self, from: data)) ?? []
    }

    private func saveCoachMessages() {
        // Nur die letzten 200 Nachrichten behalten.
        if coachMessages.count > 200 { coachMessages.removeFirst(coachMessages.count - 200) }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(coachMessages) else { return }
        try? data.write(to: coachURL, options: [.atomic, .completeFileProtection])
    }
}
