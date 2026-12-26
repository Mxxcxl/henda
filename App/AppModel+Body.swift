import Foundation
import SwiftUI

/// Rückmeldung nach einem Datei-Import im Körper-Tab.
struct BodyImportFeedback: Equatable {
    let ok: Bool
    let message: String
    var showsSleep = false
}

/// Körper-Tab: Blutwerte, Waage, Gene, Empfehlungen und Arztbericht.
/// Die Nachtwerte (Ruhepuls, HRV, Schlaf) kommen hier aus Google Health –
/// die WHOOP-Importe der Web-App werden nicht gebraucht.
extension AppModel {
    // MARK: - Lesen

    /// Neueste Werte je Marker in Katalog-Einheiten (für Regeln; Befunde in SI-Einheiten werden umgerechnet).
    var latestLabs: [String: LabEntry] {
        bodyPresentation.latestLabs
    }

    var dnaFindings: [DNAFinding] {
        bodyPresentation.dnaFindings
    }

    var latestWeight: Double? {
        bodyFile.body.last { $0.weight != nil }?.weight
    }

    var latestWaist: Double? {
        bodyFile.body.last { $0.waist != nil }?.waist
    }

    var latestBodyFat: Double? {
        bodyFile.body.last { $0.bodyFat != nil }?.bodyFat
    }

    /// Gewicht für Rechnungen: letzte Messung, sonst Profilangabe (der aktiven Person).
    var effectiveWeight: Double {
        personWeight ?? weightKg
    }

    var bmi: Double? {
        BodyMath.bmi(weightKg: personWeight, heightCm: personHeight)
    }

    var weightTrend: WeightTrend? {
        BodyMath.weightTrend(bodyFile.body, today: DayKey.today())
    }

    var energyEstimate: EnergyEstimate? {
        guard let weight = personWeight, let height = personHeight, let years = personAge else { return nil }
        return BodyMath.energy(weightKg: weight, heightCm: height, age: years, sex: personSex, pal: bodyFile.pal)
    }

    /// Jüngstes Vital-Alter-Ergebnis mit VO₂max (für die Fitness-Karte).
    var latestFitness: AgeResult? {
        guard isDeviceProfileActive else { return nil }
        for key in store.sortedKeys.reversed() {
            if let result = ageResults[key], result.vo2max != nil { return result }
        }
        return nil
    }

    /// Akute (7 Tage) zu chronischer (28 Tage) Last aus der Tagesbelastung. nil ohne 3 Wochen Verlauf.
    var trainingLoad: TrainingAnalytics.Load? {
        guard isDeviceProfileActive else { return nil }
        let items: [(date: Date, trimp: Double)] = strainResults.compactMap { key, result in
            guard result.rawLoad > 0, let date = DayKey.date(from: key) else { return nil }
            return (date, result.rawLoad)
        }
        guard !items.isEmpty else { return nil }
        return TrainingAnalytics.load(items, now: Date())
    }

    /// Harte Einheiten (Belastung ≥ 10) mit Ende nach 22 Uhr in den letzten 28 Tagen.
    var lateHardWorkoutCount: Int {
        guard isDeviceProfileActive else { return 0 }
        let start = DayKey.addDays(DayKey.today(), -27)
        let calendar = Calendar.current
        var count = 0
        for (key, record) in store.days where key >= start {
            for workout in record.workouts where (workout.strain ?? 0) >= 10 {
                let hour = calendar.component(.hour, from: workout.end)
                if hour >= 22 || hour < 4 { count += 1 }
            }
        }
        return count
    }

    /// Mittlere Einschlafzeit der letzten 28 Nächte, Minuten relativ zu Mitternacht (23:30 = −30).
    var sleepOnsetMedian: Double? {
        guard isDeviceProfileActive else { return nil }
        let start = DayKey.addDays(DayKey.today(), -27)
        let calendar = Calendar.current
        let values: [Double] = sleepAnalyses.compactMap { key, analysis in
            guard key >= start, analysis.hasData, let bed = analysis.bedTime else { return nil }
            let c = calendar.dateComponents([.hour, .minute], from: bed)
            let minutes = Double((c.hour ?? 0) * 60 + (c.minute ?? 0))
            return minutes >= 18 * 60 ? minutes - 1440 : minutes
        }
        guard values.count >= 3 else { return nil }
        return Stats.percentile(values, 0.5)
    }

    var sleepConsistencyMedian: Double? {
        guard isDeviceProfileActive else { return nil }
        let start = DayKey.addDays(DayKey.today(), -27)
        let values = sleepAnalyses.compactMap { key, analysis in key >= start ? analysis.consistency : nil }
        guard values.count >= 3 else { return nil }
        return Stats.percentile(values, 0.5)
    }

    var bodyInputs: BodyInsightInputs {
        // Uhr-Daten (Schlaf, Last, Frühwarnung) gehören nur zum Profil auf diesem iPhone.
        let device = isDeviceProfileActive
        return BodyInsightInputs(
            labs: latestLabs,
            dna: dnaFindings,
            body: bodyFile.body,
            heightCm: personHeight,
            sleepOnsetMedian: device ? sleepOnsetMedian : nil,
            sleepConsistency: device ? sleepConsistencyMedian : nil,
            loadRatio: device ? trainingLoad?.ratio : nil,
            lateHardWorkouts: device ? lateHardWorkoutCount : 0,
            warningActive: device && healthAlert != nil
        )
    }

    var bodyRecommendations: [Recommendation] {
        BodyInsights.recommendations(bodyInputs)
    }

    var doctorQuestions: [String] {
        BodyInsights.doctorQuestions(bodyInputs)
    }

    var hasBodyData: Bool {
        !bodyFile.labs.isEmpty || !bodyFile.body.isEmpty || bodyFile.dna != nil
    }

    // MARK: - Ändern

    func addLab(_ entry: LabEntry) {
        bodyStore.addLab(entry)
        bodyFile = bodyStore.file
    }

    func deleteLab(id: String) {
        bodyStore.deleteLab(id: id)
        bodyFile = bodyStore.file
    }

    func addBodyEntry(_ entry: BodyEntry) {
        bodyStore.addBody(entry)
        bodyFile = bodyStore.file
    }

    func deleteBodyEntry(id: String) {
        bodyStore.deleteBody(id: id)
        bodyFile = bodyStore.file
    }

    func removeDNA() {
        bodyStore.setDNA(nil)
        bodyFile = bodyStore.file
    }

    func removeOrigin() {
        bodyStore.setOrigin(nil)
        bodyFile = bodyStore.file
    }

    func removeGeneReport() {
        bodyStore.setGeneReport(nil)
        bodyFile = bodyStore.file
    }

    func setDoctorNotes(_ text: String) {
        bodyStore.setNotes(text)
        bodyFile = bodyStore.file
    }

    func setPAL(_ pal: Double) {
        bodyStore.setPAL(pal)
        bodyFile = bodyStore.file
    }

    /// Liest eine Datei aus der Dateien-App: Web-Sicherung (JSON) oder DNA-Rohdaten (Text/ZIP).
    func importBodyFile(at url: URL) async -> BodyImportFeedback {
        if let export = await importHealthExport(at: url) { return export }
        let targetProfileID = activeProfileID
        let access = url.startAccessingSecurityScopedResource()
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            if access { url.stopAccessingSecurityScopedResource() }
            return BodyImportFeedback(ok: false, message: loc("Datei nicht lesbar: \(error.localizedDescription)", "File not readable: \(error.localizedDescription)"))
        }
        if access { url.stopAccessingSecurityScopedResource() }

        let outcome = await Task.detached(priority: .userInitiated) {
            BodyImport.parse(data)
        }.value

        guard activeProfileID == targetProfileID else {
            return BodyImportFeedback(ok: false, message: loc("Profil während des Einlesens gewechselt. Die Datei wurde keiner anderen Person zugeordnet; bitte im gewünschten Profil erneut öffnen.", "The profile changed during import. The file was not assigned to another person; open it again in the intended profile."))
        }

        switch outcome {
        case .backup(let content):
            guard isDeviceProfileActive else {
                return BodyImportFeedback(ok: false, message: loc("Eine Web-Gerätesicherung hat keine eindeutige Personenzuordnung. Für dieses Profil bitte eine Henda-Profil-Datei verwenden.", "A web device backup has no unambiguous person identity. Use a Henda profile file for this person."))
            }
            let summary = bodyStore.merge(content)
            bodyFile = bodyStore.file
            var text = summary.text
            let adopted = adoptProfile(from: content)
            if !adopted.isEmpty {
                text += loc(" Profil übernommen: \(adopted.joined(separator: ", ")).", " Profile adopted: \(adopted.joined(separator: ", ")).")
            }
            if content.whoopDays > 0 {
                text += " Die WHOOP-Nachtwerte (\(content.whoopDays) Tage) bleiben in der Web-App – hier rechnet Henda mit deinen Google-Daten."
            }
            return BodyImportFeedback(ok: true, message: text)
        case .dna(let dna):
            bodyStore.setDNA(dna)
            bodyFile = bodyStore.file
            let known = dna.genotypes.count
            return BodyImportFeedback(ok: true, message: "Gene gelesen (\(dna.format)): \(known) von \(DNAPanel.variants.count) Varianten des Panels gefunden, \(dna.total.formatted()) Zeilen in der Datei. Gespeichert werden nur diese \(known) Varianten.")
        case .profile(let bundle):
            return importProfileBundle(bundle)
        case .labs(let result):
            return importLabCSV(result)
        case .failure(let message):
            return BodyImportFeedback(ok: false, message: message)
        }
    }

    /// Körperdaten im Format der Web-App (dort mit „Sicherung einlesen“ ladbar).
    var bodyExport: ShareJSON {
        ShareJSON(data: WebBackup.export(bodyFile), fileName: "henda-koerperdaten-\(DayKey.today()).json")
    }

    // MARK: - Tagesplan

    /// Empfehlung für heute aus Recovery, Frühwarnung, Lastverhältnis und Schlafschuld.
    var todayPlan: TodayPlan? {
        let today = DayKey.today()
        guard let recovery = recoveryResults[today] ?? store.sortedKeys.last.flatMap({ recoveryResults[$0] }) else { return nil }
        let isToday = recovery.dateKey == today
        let ratio = trainingLoad?.ratio
        let debt = sleepAnalyses[recovery.dateKey]?.debtAfterMinutes ?? 0
        return TodayPlan.make(recovery: recovery, isToday: isToday, warning: healthAlert != nil,
                              loadRatio: ratio, sleepDebtMinutes: debt, bedtime: bedtimeTonight)
    }
}

/// Profil-Daten werden erst beim tatsächlichen Teilen serialisiert.
struct ShareProfile: Transferable {
    let profile: PersonProfile
    let body: BodyFile
    var days: [DayRecord]?
    let fileName: String
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { item in
            ProfileBundle(profile: item.profile, labs: item.body.labs, body: item.body.body,
                          dna: item.body.dna, herkunft: item.body.herkunft, genbericht: item.body.genbericht,
                          findings: item.body.findings.isEmpty ? nil : item.body.findings, links: item.body.links.isEmpty ? nil : item.body.links,
                          scans: item.body.scans.isEmpty ? nil : item.body.scans, days: item.days, notes: item.body.notes.isEmpty ? nil : item.body.notes).encoded()
        }.suggestedFileName { $0.fileName }
    }
}

/// Teilen einer JSON-Datei über das Share-Sheet.
struct ShareJSON: Transferable {
    let data: Data
    let fileName: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { $0.data }
            .suggestedFileName { $0.fileName }
    }
}

/// Teilen einer PDF-Datei über das Share-Sheet.
struct SharePDF: Transferable {
    let data: Data
    let fileName: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { $0.data }
            .suggestedFileName { $0.fileName }
    }
}

/// „Plan für heute“: eine klare Ansage statt vieler Zahlen.
struct TodayPlan: Equatable {
    enum Level: Int, Comparable {
        case rest = 0, easy, moderate, hard

        static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
    }

    let level: Level
    let title: String
    let detail: String
    let reasons: [String]
    let targetStrain: Double?
    let bedtimeText: String?
    let stale: Bool

    static func make(recovery: RecoveryResult, isToday: Bool, warning: Bool, loadRatio: Double?,
                     sleepDebtMinutes: Double, bedtime: BedtimeRecommendation?) -> TodayPlan {
        var reasons: [String] = []
        var level: Level
        switch recovery.zone {
        case .green: level = .hard
        case .yellow: level = .moderate
        case .red: level = .easy
        }
        reasons.append("Recovery \(recovery.score) %")
        if recovery.calibrating {
            level = min(level, .moderate)
            reasons.append("Basiswerte noch in Kalibrierung")
        }
        if warning {
            level = min(level, .easy)
            reasons.append("Frühwarnung aktiv (Nachtwerte auffällig)")
        }
        if recovery.zone == .red && warning {
            level = .rest
        }
        if let ratio = loadRatio, ratio > 1.3 {
            level = min(level, .moderate)
            reasons.append("Last diese Woche hoch (Verhältnis \(BodyFormat.de(ratio, 2)))")
        }
        if sleepDebtMinutes >= 90 {
            level = min(level, .moderate)
            reasons.append("Schlafschuld \(Int((sleepDebtMinutes / 60).rounded())) h")
        }

        let title: String
        let detail: String
        switch level {
        case .hard:
            title = "Gute Basis für hartes Training"
            detail = "Intervalle, schwere Kraft oder ein langer Lauf passen heute. Danach gut essen und früh schlafen."
        case .moderate:
            title = "Moderat trainieren"
            detail = "Locker bis mittel: Grundlagenausdauer, Technik oder Kraft ohne Ausbelastung."
        case .easy:
            title = "Locker bewegen"
            detail = "Spazieren, Mobility, lockeres Radfahren. Keine harten Reize – der Körper braucht Erholung."
        case .rest:
            title = "Pause"
            detail = "Erholung, viel trinken, früh schlafen. Bei Krankheitszeichen ganz pausieren und bei Bedarf ärztlich abklären."
        }

        var bedtimeText: String?
        if let bed = bedtime, let minutes = bed.recommendedBedtimeMinutes {
            bedtimeText = "Heute ins Bett um \(BodyFormat.clock(minutes)) für \(Fmt.hm(bed.projectedNeedMinutes)) Schlaf."
        }

        let target = level == .rest ? nil : StrainEngine.targetStrain(forRecovery: recovery.score)
        return TodayPlan(level: level, title: title, detail: detail, reasons: reasons, targetStrain: target,
                         bedtimeText: bedtimeText, stale: !isToday)
    }
}

// MARK: - Deep-Links (henda://…)

extension AppModel {
    /// henda://heute | live | koerper[/route][#abschnitt] | trends | coach | mehr | herz | training | ernaehrung | wetter | erfolge | dna-plan | schlaf | teilen
    func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "henda" else { return }
        let host = (url.host ?? "").lowercased()
        expandOnOpen = url.fragment?.lowercased() == "gross" && host != "koerper"
        openSpan = ["woche": VitalSpan.week, "monat": .month, "quartal": .quarter, "jahr": .year][url.fragment?.lowercased() ?? ""]
        if url.fragment == nil, let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems {
            // Körperfigur gezielt öffnen: henda://figur?ansicht=muskeln&teil=armL
            openFigureMode = query.first { $0.name == "ansicht" }?.value.flatMap(FigureMode.init(rawValue:))
            openFigureZone = query.first { $0.name == "teil" }?.value
        }
        let parts = url.path.split(separator: "/").map { $0.lowercased() }
        if host == "web-sync" { if let owner = deviceProfile { switchProfile(to:owner.id) }; selectedTab = .more; if webSyncEnabled { Task { if appleHealthEnabled { await syncAppleHealth() } else { await syncHealthToWeb() } } }; return }
        switch host {
        case "heute", "today":
            selectedTab = .today
        case "live":
            selectedTab = .live
        case "koerper", "körper", "body":
            selectedTab = .body
            bodyPath = parts.first.flatMap(BodyRoute.init(slug:)).map { [$0] } ?? []
            bodyScrollTarget = url.fragment?.lowercased()
        case "trends":
            selectedTab = .body
            bodyPath = [.trends]
        case "coach":
            selectedTab = .coach
        case "essen", "food":
            selectedTab = .food
        case "foto":
            selectedTab = .food
            openFoodPhoto = true
        case "nacht":
            selectedTab = .sleep
        case "mehr", "more", "einstellungen":
            selectedTab = .more
        case "profile", "profil":
            selectedTab = .body
            bodyPath = [.profiles]
        case "labor", "laborverlauf":
            selectedTab = .body
            bodyPath = [.labs]
            if let key = parts.first { bodyPath.append(.labMarker(key)) }
        case "verlauf":
            selectedTab = .body
            bodyPath = [.vital(parts.first.flatMap { id in VitalKind.allCases.first { $0.rawValue.lowercased() == id } } ?? .restingHR)]
        default:
            // Kurzform: henda://herz, henda://training, henda://ernaehrung, henda://wetter …
            if let route = BodyRoute(slug: host) {
                selectedTab = .body
                bodyPath = [route]
            }
        }
    }
}
