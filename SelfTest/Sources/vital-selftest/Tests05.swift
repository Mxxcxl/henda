import Foundation
import VitalCore

// Selbsttests für Henda 0.5 – ausschließlich synthetische Daten.

private func near(_ a: Double?, _ b: Double, _ tol: Double) -> Bool {
    guard let a else { return false }
    return abs(a - b) <= tol
}

private func tempDir(_ name: String) -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("henda-selftest-\(name)-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func at(_ day: String, _ hour: Int, _ minute: Int = 0) -> Date {
    let base = DayKey.date(from: day)!
    return base.addingTimeInterval(Double(hour * 3600 + minute * 60))
}

func runTests05() {
    // MARK: Laborkatalog
    section("0.5 Laborkatalog")
    check(LabCatalog.match(key: nil, name: "GPT (ALT)")?.key == "alt", "„GPT (ALT)“ → alt")
    check(LabCatalog.match(key: "HbA1c", name: nil)?.key == "hba1c", "HbA1c erkannt")
    check(LabCatalog.match(key: nil, name: "LDL-Cholesterin")?.key == "ldl", "LDL-Cholesterin erkannt")
    check(LabCatalog.match(key: nil, name: "Gamma-GT")?.key == "ggt", "Gamma-GT erkannt")
    check(LabCatalog.match(key: nil, name: "Harnsäure")?.key == "harnsaeure", "Harnsäure (Umlaut) erkannt")
    check(LabCatalog.match(key: "K", name: nil, unit: "mmol/l")?.key == "kalium", "Kürzel K mit passender Einheit → Kalium")
    check(LabCatalog.match(key: "K", name: nil, unit: "mg/dl") == nil, "Kürzel K mit falscher Einheit → nicht geraten")
    check(LabCatalog.match(key: nil, name: "Fantasiewert XY") == nil, "Unbekannter Wert bleibt unbekannt")
    check(Set(LabCatalog.markers.map(\.key)).count == LabCatalog.markers.count, "Katalog-Schlüssel eindeutig")
    check(LabDefinition.all.allSatisfy { LabCatalog.marker(for: $0.key) != nil }, "Alle alten Blutwert-Schlüssel stehen im Katalog")

    // MARK: CSV
    section("0.5 Labor-CSV")
    check(LabCSV.parseNumber("5,4") == 5.4 && LabCSV.parseNumber("< 0,5") == 0.5 && LabCSV.parseNumber("1.234,5") == 1234.5, "Zahlen: Komma, Kleiner-Zeichen, Tausenderpunkt")
    check(LabCSV.parseNumber("negativ") == nil, "Text ist keine Zahl")
    check(LabCSV.parseNumber("unter 5") == 5 && LabCSV.parseNumber("über 90") == 90, "„unter 5“ und „über 90“ als Grenzwert lesen")
    check(LabCSV.parseDate("15.03.2024") == "2024-03-15" && LabCSV.parseDate("2024-03-15") == "2024-03-15" && LabCSV.parseDate("1.2.19") == "2019-02-01", "Datumsformate")
    let ref = LabCSV.parseReference("70 - 99")
    check(ref.min == 70 && ref.max == 99, "Referenz „70 - 99“")
    check(LabCSV.parseReference("< 5,7").max == 5.7 && LabCSV.parseReference("> 40").min == 40, "Referenz < und >")
    let csv = """
    id,datum,key,name,gruppe,wert,anzeige,einheit,ref_min,ref_max,referenz,bewertung,labor,hinweis
    t1,2021-04-01,hba1c,HbA1c,Zucker,"5,6",,%,,"5,6","< 5,7",normal,Testlabor A,
    t2,2023-04-03,hba1c,HbA1c,Zucker,6.1,,%,,5.6,,hoch,Testlabor A,"Hinweis, mit Komma"
    t3,2023-04-03,ldl,LDL-Cholesterin,Fette,162,,mg/dl,,116,,hoch,Testlabor A,
    t4,03.04.2023,crp,CRP,Entzündung,0.5,< 0.5,mg/l,,5,,normal,Testlabor A,
    t5,2023-04-03,xyz,Spezialwert,Sonstige,12,,U/l,10,20,,,Testlabor A,
    t6,kaputt,ldl,LDL,Fette,100,,mg/dl,,,,,,
    """
    do {
        let result = try LabCSV.parse(Data(csv.utf8))
        check(result.entries.count == 5, "5 von 6 Zeilen gelesen (ist \(result.entries.count))")
        check(result.skipped.count == 1 && result.skipped.first?.line == 7, "Zeile mit kaputtem Datum übersprungen")
        let a1c = result.entries.first { $0.key == "hba1c" && $0.date == "2023-04-03" }
        check(a1c?.value == 6.1 && a1c?.refMax == 5.6 && a1c?.status == .high, "HbA1c 6,1 über Referenz → hoch")
        check(a1c?.note == "Hinweis, mit Komma", "Anführungszeichen mit Komma im Feld")
        check(result.entries.first { $0.key == "hba1c" && $0.date == "2021-04-01" }?.value == 5.6, "Deutsche Dezimalzahl in Anführungszeichen")
        let crp = result.entries.first { $0.key == "crp" }
        check(crp?.date == "2023-04-03" && crp?.valueText == "< 0.5", "Datum 03.04.2023 und Anzeige „< 0.5“ bleiben erhalten")
        let custom = result.entries.first { $0.key == "xyz" }
        check(custom?.displayName == "Spezialwert" && custom?.status == .ok && custom?.displayGroup == "Sonstige", "Unbekannter Marker mit eigenem Referenzbereich")
        check(result.markerCount == 4 && result.dayCount == 2, "4 Marker an 2 Tagen")
        let round = try LabCSV.parse(Data(LabCSV.export(result.entries).utf8))
        check(round.entries.count == 5 && round.entries.map(\.value) == result.entries.map(\.value), "Export → Import ergibt dieselben Werte")
    } catch {
        check(false, "CSV lesbar (\(error))")
    }
    let semicolon = "Datum;Name;Wert;Einheit;Referenz\n01.02.2022;Kreatinin;1,4;mg/dl;0,7-1,2\n"
    if let r = try? LabCSV.parse(Data(semicolon.utf8)), let e = r.entries.first {
        check(e.key == "krea" && e.value == 1.4 && e.refMax == 1.2 && e.status == .high, "Semikolon-CSV mit Referenztext")
    } else {
        check(false, "Semikolon-CSV lesbar")
    }
    check((try? LabCSV.parse(Data("a,b\n1,2".utf8))) == nil, "CSV ohne Pflichtspalten wird abgelehnt")
    switch BodyImport.parse(Data(csv.utf8)) {
    case .labs(let r): check(r.entries.count == 5, "Datei-Import erkennt Labor-CSV")
    default: check(false, "Datei-Import erkennt Labor-CSV")
    }

    // Einheiten (SI-Befunde)
    let vitdSI = LabEntry(date: "2026-01-01", key: "vitd", value: 62, unit: "nmol/l")
    check(near(LabUnits.canonicalValue(vitdSI), 24.8, 0.1), "Vitamin D 62 nmol/l ≈ 24,8 ng/ml")
    check(vitdSI.status == .borderline, "Vitamin D 62 nmol/l ohne Referenz → grenzwertig (nicht „im Rahmen“)")
    check(LabUnits.latestCanonical([vitdSI])["vitd"]?.unit == "ng/ml", "Regel-Werte in Katalog-Einheit")
    check(LabUnits.canonicalValue(LabEntry(date: "2026-01-01", key: "ferritin", value: 80, unit: "µg/l")) == 80, "µg/l = ng/ml")
    check(near(LabUnits.canonicalValue(LabEntry(date: "2026-01-01", key: "apob", value: 1.01, unit: "g/l")), 101, 0.01), "ApoB g/l → mg/dl")
    check(LabUnits.canonicalValue(LabEntry(date: "2026-01-01", key: "vitd", value: 62, unit: "Furlong")) == nil, "Unbekannte Einheit wird nicht geraten")
    let siCtx = MealContext(profile: PersonProfile(name: "SI-Test", sex: .female), labs: LabUnits.latestCanonical([vitdSI]))
    check(MealPlanner.focus(siCtx).contains { $0.kind == .vitaminD }, "Essensplan erkennt niedriges Vitamin D auch in nmol/l")

    // MARK: Verlauf
    section("0.5 Laborverlauf")
    let labs: [LabEntry] = [
        LabEntry(date: "2019-05-01", key: "ldl", value: 170, refMax: 116),
        LabEntry(date: "2022-05-01", key: "ldl", value: 150, refMax: 116),
        LabEntry(date: "2023-05-01", key: "ldl", value: 140, refMax: 116),
        LabEntry(date: "2024-05-01", key: "ldl", value: 110, refMax: 116),
        LabEntry(date: "2023-05-01", key: "hdl", value: 48, refMin: 40),
        LabEntry(date: "2024-05-01", key: "hdl", value: 38, refMin: 40),
        LabEntry(date: "2023-05-01", key: "hb", value: 14.0, refMin: 13.5, refMax: 17.5),
        LabEntry(date: "2024-05-01", key: "hb", value: 14.1, refMin: 13.5, refMax: 17.5),
    ]
    let series = LabTrends.series(labs)
    let ldlS = series.first { $0.key == "ldl" }
    check(ldlS?.points.count == 4 && ldlS?.group == "Fette", "LDL-Verlauf mit 4 Punkten, Gruppe Fette")
    check(ldlS?.changeVsPrevious?.kind == .improved, "LDL 140 → 110 (in den Bereich) = besser")
    check(ldlS?.changeVsYearsAgo(1)?.fromValue == 140, "Vergleich vor 1 Jahr nimmt den Wert von 2023")
    check(ldlS?.changeVsYearsAgo(5)?.fromValue == 170, "Vergleich vor 5 Jahren nimmt 2019")
    check(ldlS?.changeVsYearsAgo(3) == nil, "Kein Wert um 2021 → kein 3-Jahres-Vergleich")
    check(series.first { $0.key == "hdl" }?.changeVsPrevious?.kind == .worsened, "HDL 48 → 38 (unter 40) = schlechter")
    check(series.first { $0.key == "hb" }?.changeVsPrevious?.kind == .stable, "Hb 14,0 → 14,1 = gleich")
    let a1cSeries = LabTrends.series([LabEntry(date: "2024-01-01", key: "hba1c", value: 6.0, refMax: 5.6),
                                      LabEntry(date: "2025-01-01", key: "hba1c", value: 6.2, refMax: 5.6)])
    check(a1cSeries.first?.points.map(\.valueText) == ["6,0", "6,2"], "Einheitliche Nachkommastellen im Verlauf (6,0 und 6,2)")
    check(a1cSeries.first?.changeVsPrevious?.kind == .worsened, "HbA1c 6,0 → 6,2 über der Grenze = schlechter (nicht „gleich“)")
    check(series.map(\.group).first == "Fette", "Gruppen in fester Reihenfolge (Fette vor Blutbild)")
    let headline = LabTrends.headline(series)
    check(headline.improved.count == 1 && headline.worsened.count == 1 && headline.outOfRange.count == 1, "Übersicht: 1 besser, 1 schlechter, 1 außerhalb")

    // MARK: Profile
    section("0.5 Profile & Migration")
    let dir = tempDir("profiles")
    let oldBody = BodyStore(directory: dir)
    oldBody.addLab(LabEntry(id: "alt-1", date: "2024-01-01", key: "ldl", value: 120))
    let store = ProfileStore(directory: dir)
    check(!store.exists, "Vor 0.5 gibt es keine profiles.json")
    let migrated = store.migrateIfNeeded(device: PersonProfile(name: "Ich", ageYears: 35, sex: .male))
    check(migrated && store.profiles.count == 1 && store.deviceProfile?.ageYears == 35, "Migration legt Profil „auf diesem iPhone“ an")
    check(!store.migrateIfNeeded(device: PersonProfile(name: "Nochmal")), "Migration läuft nur einmal")
    if let me = store.deviceProfile {
        check(store.bodyStore(for: me).file.labs.first?.id == "alt-1", "Bisherige Blutwerte gehören ohne Verlust zum ersten Profil")
    }
    let parent = PersonProfile(name: "Testperson B", birthday: "1960-06-15", sex: .male, goals: [.bloodSugar], avoid: [.nuts])
    store.upsert(parent)
    check(store.profiles.count == 2 && ProfileStore.bodyFileName(for: parent) != "body.json", "Zweites Profil mit eigener Datei")
    store.setActive(id: parent.id)
    check(ProfileStore(directory: dir).active?.id == parent.id, "Aktives Profil bleibt gespeichert")
    var fakeDevice = parent
    fakeDevice.isThisDevice = true
    store.upsert(fakeDevice)
    check(store.profiles.filter(\.isThisDevice).count == 1, "Es bleibt genau ein Profil „auf diesem iPhone“")
    check(parent.age(on: DayKey.date(from: "2025-06-14")!) == 64 && parent.age(on: DayKey.date(from: "2025-06-15")!) == 65, "Alter aus Geburtsdatum")

    let bundle = ProfileBundle(profile: PersonProfile(name: "Testperson B", sex: .male, medications: "Testmittel 1×"), labs: labs)
    let encoded = bundle.encoded()
    check(ProfileBundle.looksLikeBundle(encoded), "Profil-Datei wird erkannt")
    if let decoded = try? ProfileBundle.decode(encoded) {
        check(decoded.labs.count == labs.count && decoded.version == 1 && !decoded.profile.isThisDevice, "Profil-Datei: Export/Import verlustfrei, nie Geräteprofil")
    } else {
        check(false, "Profil-Datei lesbar")
    }
    let summary = store.importBundle(bundle)
    check(!summary.createdProfile && summary.profileID == parent.id, "Import findet vorhandenes Profil über den Namen")
    check(summary.labsAdded == labs.count, "Import übernimmt alle Laborwerte (\(summary.labsAdded))")
    check(store.profiles.first { $0.id == parent.id }?.medications == "Testmittel 1×" && store.profiles.first { $0.id == parent.id }?.avoid == [.nuts],
          "Import ergänzt Medikamente, behält Allergene")
    let again = store.importBundle(bundle)
    check(again.labsAdded == 0 && again.labsUpdated == 0, "Zweiter Import ändert nichts (idempotent)")
    var changed = labs
    changed[3].value = 105
    let upd = store.importBundle(ProfileBundle(profile: bundle.profile, labs: changed))
    check(upd.labsUpdated == 1 && upd.labsAdded == 0, "Geänderter Wert desselben Tages wird aktualisiert")
    switch BodyImport.parse(encoded) {
    case .profile(let b): check(b.profile.name == "Testperson B", "Datei-Import erkennt Profil-Datei")
    default: check(false, "Datei-Import erkennt Profil-Datei")
    }
    let measurements = (0..<100).map { i in
        BodyEntry(id: "synthetic-\(i)", date: DayKey.addDays("2025-01-01", i), weight: 70 + Double(i) / 100)
    }
    let largeBundle = ProfileBundle(profile: PersonProfile(id: "synthetic-large", name: "Testperson L"), labs: [], body: measurements)
    switch BodyImport.parse(largeBundle.encoded()) {
    case .profile(let b): check(b.body == measurements, "Große Profil-Datei mit Körperverlauf vor der Formatkennung vollständig importiert")
    default: check(false, "Große Profil-Datei mit Körperverlauf vor der Formatkennung vollständig importiert")
    }
    check(!ProfileBundle.looksLikeBundle(Data("{\"notes\":\"henda-profil\"}".utf8)), "Formatname in Notizen macht keine Profil-Datei")
    check(!ProfileBundle.looksLikeBundle(Data("{\"nested\":{\"format\":\"henda-profil\"}}".utf8)), "Formatkennung muss zur ganzen Datei gehören")
    check(store.delete(id: parent.id) && store.profiles.count == 1, "Profil löschen")
    if let me = store.deviceProfile { check(!store.delete(id: me.id), "Profil „auf diesem iPhone“ ist nicht löschbar") }
    let tooNew = String(decoding: encoded, as: UTF8.self).replacingOccurrences(of: "\"version\" : 1", with: "\"version\" : 99")
    check((try? ProfileBundle.decode(Data(tooNew.utf8))) == nil, "Zu neue Profil-Version wird abgelehnt")
    try? FileManager.default.removeItem(at: dir)

    // MARK: Schlaf im Detail
    section("0.5 Schlaf-Details")
    let night = "2026-03-02"
    let start = at("2026-03-01", 23, 0)
    let stages: [StageSpan] = [
        StageSpan(stage: .awake, start: start, end: start.addingTimeInterval(12 * 60)),
        StageSpan(stage: .light, start: start.addingTimeInterval(12 * 60), end: start.addingTimeInterval(72 * 60)),
        StageSpan(stage: .deep, start: start.addingTimeInterval(72 * 60), end: start.addingTimeInterval(162 * 60)),
        StageSpan(stage: .awake, start: start.addingTimeInterval(162 * 60), end: start.addingTimeInterval(170 * 60)),
        StageSpan(stage: .light, start: start.addingTimeInterval(170 * 60), end: start.addingTimeInterval(290 * 60)),
        StageSpan(stage: .awake, start: start.addingTimeInterval(290 * 60), end: start.addingTimeInterval(292 * 60)),
        StageSpan(stage: .rem, start: start.addingTimeInterval(292 * 60), end: start.addingTimeInterval(420 * 60)),
        StageSpan(stage: .awake, start: start.addingTimeInterval(420 * 60), end: start.addingTimeInterval(450 * 60)),
    ]
    let session = SleepSession(id: "n1", start: start, end: start.addingTimeInterval(450 * 60), minutesAsleep: 398, minutesAwake: 52, stages: stages)
    var rec = DayRecord(date: night)
    rec.sleepSessions = [session]
    rec.hrSamples = (0..<450).map { HRSample(t: start.addingTimeInterval(Double($0) * 60), bpm: 60 - Double($0 % 60) / 10) }
    let detail = SleepNight.detail(session: session, records: [rec])
    check(near(detail.latencyMinutes, 12, 0.01), "Einschlafdauer 12 min")
    check(detail.wakeEvents.count == 1 && near(detail.wakeEvents.first?.minutes, 8, 0.01), "Ein Aufwachen ≥ 3 min (8 min), 2-min-Pause zählt nicht")
    check(near(detail.wasoMinutes, 10, 0.01), "Wach nach dem Einschlafen 10 min (8 + 2)")
    check(near(detail.asleepMinutes, 398, 0.01), "Schlafzeit 398 min aus den Phasen")
    check(near(detail.efficiency, 398.0 / 450 * 100, 0.01), "Effizienz = Schlaf / Zeit im Bett")
    check(near(detail.stageShares[.deep], 90.0 / 398, 0.001), "Tiefschlaf-Anteil")
    check(detail.heartRate.count == 450 && near(detail.minHR, 54.3, 0.3), "Herzfrequenz der Nacht, niedrigster 5-min-Wert")
    check(detail.hypnogram.first?.stage == .awake && detail.hypnogram.count == 8, "Hypnogramm lückenlos")
    let napEarly = SleepSession(id: "nap", start: at(night, 14, 0), end: at(night, 14, 40), minutesAsleep: 38, minutesAwake: 2)
    let napLong = SleepSession(id: "nap2", start: at(night, 13, 0), end: at(night, 14, 30), minutesAsleep: 85, minutesAwake: 5)
    let classified = SleepNight.classify([napEarly, session, napLong])
    check(classified.main?.id == "n1" && classified.naps.count == 2, "Nachtschlaf = Hauptschlaf, Nachmittag = Nickerchen (auch ≥ 1 h)")
    let shift = SleepSession(id: "shift", start: at(night, 8, 0), end: at(night, 14, 0), minutesAsleep: 340, minutesAwake: 20)
    check(SleepNight.classify([shift, napEarly]).main?.id == "shift", "Ohne Nachtschlaf zählt der längste ≥ 1 h als Hauptschlaf")

    // Regelmäßigkeit
    var regular: [String: DayRecord] = [:]
    var irregular: [String: DayRecord] = [:]
    for i in 0..<14 {
        let day = DayKey.addDays("2026-03-14", -i)
        let prev = DayKey.addDays(day, -1)
        var r1 = DayRecord(date: day)
        r1.sleepSessions = [SleepSession(id: "r\(i)", start: at(prev, 23), end: at(day, 7), minutesAsleep: 470, minutesAwake: 10)]
        regular[day] = r1
        var r2 = DayRecord(date: day)
        // Abwechselnd 22–6 Uhr und 1–9 Uhr.
        let late = i % 2 == 1
        r2.sleepSessions = [SleepSession(id: "i\(i)", start: late ? at(day, 1) : at(prev, 22), end: at(day, late ? 9 : 6),
                                         minutesAsleep: 470, minutesAwake: 10)]
        irregular[day] = r2
    }
    let regScore = SleepNight.regularity(records: regular, endingAt: "2026-03-14")
    let irrScore = SleepNight.regularity(records: irregular, endingAt: "2026-03-14")
    check(near(regScore, 100, 0.01), "Gleiche Schlafzeiten → Regelmäßigkeit 100")
    check((irrScore ?? 100) < 70, "Wechsel um 3 h → unregelmäßig (\(BodyFormat.de(irrScore, 0)))")
    check(SleepNight.regularity(records: [:], endingAt: "2026-03-14") == nil, "Ohne Daten keine Regelmäßigkeit")

    // MARK: Schlafplaner
    section("0.5 Schlafplaner")
    let mains = (1...7).map { i -> SleepSession in
        let day = DayKey.addDays("2026-03-14", -i)
        return SleepSession(id: "m\(i)", start: at(DayKey.addDays(day, -1), 23), end: at(day, 7), minutesAsleep: 460, minutesAwake: 20,
                            stages: [StageSpan(stage: .awake, start: at(DayKey.addDays(day, -1), 23), end: at(DayKey.addDays(day, -1), 23, 20)),
                                     StageSpan(stage: .light, start: at(DayKey.addDays(day, -1), 23, 20), end: at(day, 7))])
    }
    let plan = SleepPlanner.plan(SleepPlanInput(baseNeedMinutes: 450, debtMinutes: 100, strainToday: 8, napMinutesToday: 0, recentMainSleeps: mains))
    check(near(plan.needMinutes, 480, 0.01), "Bedarf = 450 + 30 % von 100 min Schuld")
    check(near(plan.latencyMinutes, 20, 0.01), "Einschlafdauer aus den letzten Nächten (20 min)")
    check(near(plan.wakeMinutes, 420, 0.01) && near(plan.bedMinutes, 420 - 480 - 20, 0.01), "Aufstehen 7:00 → ins Bett 22:40")
    check(BodyFormat.clock(plan.bedMinutes ?? 0) == "22:40", "Uhrzeit-Format über Mitternacht")
    let napPlan = SleepPlanner.plan(SleepPlanInput(baseNeedMinutes: 450, debtMinutes: 0, strainToday: 21, napMinutesToday: 120, recentMainSleeps: mains, fixedWakeMinutes: 360))
    check(near(napPlan.needMinutes, 450 + 45 - 90, 0.01), "Belastung +45, Nickerchen höchstens −90")
    check(napPlan.wakeIsFixed && near(napPlan.wakeMinutes, 360, 0.01), "Feste Weckzeit hat Vorrang")
    check(near(plan.wakeSpreadMinutes, 0, 0.01), "Gleiche Aufwachzeit → Streuung 0")

    // MARK: Henda-Alter
    section("0.5 Henda-Alter (Kalibrierung, Toleranz ±0,3 Jahre)")
    for point in HendaAge.calibration {
        let result = HendaAge.compute(chronoAge: 30, sex: point.sex, inputs: point.inputs)
        check(near(result.deltaYears, point.expected, 0.3), "\(point.name): \(BodyFormat.de(result.deltaYears, 2)) (Ziel \(BodyFormat.de(point.expected, 1)))")
    }
    check(HendaAge.vo2Reference(age: 32.5, sex: .male) == 43 && HendaAge.vo2Reference(age: 30, sex: .female) == 38, "VO₂max-Tabelle linear interpoliert")
    let empty = HendaAge.compute(chronoAge: 45, sex: .female, inputs: HendaAgeInputs())
    check(empty.rawAge == 45 && empty.availableCount == 0, "Ohne Werte = Kalenderalter (fehlende Werte zählen 0)")
    let young = HendaAge.compute(chronoAge: 19, sex: .male, inputs: HendaAge.calibration[1].inputs)
    check(young.displayAge == 18 && young.rawAge < 18, "Anzeige nie unter 18")
    let ideal = HendaAgeInputs(regularity: 70, sleepHours: 8, zone13Minutes: 100, zone45Minutes: 10, strengthMinutes: 40, steps: 8000,
                               vo2max: 44, restingHR: 55, leanPercent: 80)
    check(near(HendaAge.compute(chronoAge: 30, sex: .male, inputs: ideal).deltaYears, 0, 0.01), "Alle Werte genau auf der Schwelle → Alter = Kalenderalter")
    let olderSteps = HendaAge.compute(chronoAge: 65, sex: .male, inputs: HendaAgeInputs(steps: 5600))
    check(near(olderSteps.deltaYears, 0, 0.01), "Ab 65: 5.600 Schritte sind die Schwelle")
    let sameP = HendaAge.pace(chronoAge: 40, sex: .male, current: HendaAge.calibration[0].inputs, recent: HendaAge.calibration[0].inputs)
    check(near(sameP, 1, 0.2), "Gleiche Werte → Tempo ≈ 1 (\(BodyFormat.de(sameP, 2)))")
    let betterP = HendaAge.pace(chronoAge: 40, sex: .male, current: HendaAge.calibration[0].inputs, recent: HendaAge.calibration[1].inputs)
    check(betterP == -1, "Deutlich bessere 30-Tage-Werte → Tempo am unteren Rand (−1)")
    let worseP = HendaAge.pace(chronoAge: 40, sex: .male, current: HendaAge.calibration[1].inputs, recent: HendaAge.calibration[0].inputs)
    check(worseP == 3, "Deutlich schlechtere Werte → Tempo am oberen Rand (3)")
    let z = HendaAge.zoneMinutes(samples: [HRSample(t: Date(), bpm: 60), HRSample(t: Date(), bpm: 110), HRSample(t: Date(), bpm: 170)], restingHR: 60, maxHR: 180)
    check(z.z13 == 1 && z.z45 == 1, "Pulszonen 40–80 % / ≥ 80 % der Reserve")
    check(HendaAge.isStrength("Krafttraining") && HendaAge.isStrength("Traditional Strength Training") && !HendaAge.isStrength("Laufen"), "Krafttraining am Namen erkannt")

    // MARK: Essensplan
    section("0.5 Essensplan")
    check(RecipeBook.all.count >= 60, "Mindestens 60 Rezepte (\(RecipeBook.all.count))")
    check(Set(RecipeBook.all.map(\.id)).count == RecipeBook.all.count, "Rezept-IDs eindeutig")
    check(MealSlot.allCases.allSatisfy { slot in RecipeBook.all.filter { $0.slots.contains(slot) && $0.source == .vegan }.count >= 3 }, "Für jede Mahlzeit ≥ 3 vegane Gerichte")
    check(RecipeBook.all.allSatisfy { r in
        let calc = 4 * r.protein + 4 * r.carbs + 9 * r.fat + 2 * r.fiber
        return abs(calc - r.kcal) / r.kcal <= 0.12 && r.satFat <= r.fat && r.sugar <= r.carbs
    }, "Nährwerte jedes Rezepts in sich stimmig (Atwater ±12 %)")
    let dad = PersonProfile(name: "Testperson B", birthday: "1958-01-01", sex: .male, heightCm: 176, weightKg: 88, avoid: [.nuts])
    let dadLabs: [String: LabEntry] = [
        "hba1c": LabEntry(date: "2026-01-10", key: "hba1c", value: 6.1, refMax: 5.6),
        "ldl": LabEntry(date: "2026-01-10", key: "ldl", value: 158, refMax: 116),
        "harnsaeure": LabEntry(date: "2026-01-10", key: "harnsaeure", value: 7.8, refMax: 7),
        "vitd": LabEntry(date: "2026-01-10", key: "vitd", value: 18, refMin: 30, refMax: 100),
    ]
    let ctx = MealContext(profile: dad, labs: dadLabs, weightKg: 88, heightCm: 176, age: 68)
    let kinds = Set(MealPlanner.focus(ctx).map(\.kind))
    check(kinds.isSuperset(of: [.sugar, .ldl, .uricAcid, .vitaminD, .weightLoss]), "Schwerpunkte aus Laborwerten und BMI erkannt")
    check(MealPlanner.focus(ctx).first { $0.kind == .sugar }?.doctorHint != nil, "Prädiabetes → Hinweis auf Arzt")
    let mealPlan = MealPlanner.plan(ctx, dayKey: "2026-03-14")
    check(mealPlan.meals.count == 4, "Frühstück, Mittag, Abend und Snack geplant")
    check(mealPlan.meals.allSatisfy { !$0.recipe.tags.contains(.highPurine) }, "Harnsäure hoch → keine purinreichen Gerichte")
    check(mealPlan.meals.allSatisfy { !$0.recipe.allergens.contains(.nuts) }, "Nuss-Allergie wird beachtet")
    check(mealPlan.meals.allSatisfy { !$0.reasons.isEmpty }, "Jede Empfehlung hat eine Begründung")
    check(mealPlan.meals.contains { $0.reasons.contains { $0.contains("HbA1c") } }, "Begründung nennt den Laborwert („weil HbA1c …“)")
    check(Set(mealPlan.meals.map(\.recipe.id)).count == 4, "Kein Gericht doppelt am Tag")
    check(near(mealPlan.totalKcal, mealPlan.targetKcal, mealPlan.targetKcal * 0.25), "Kalorien ≈ Ziel (±25 %): \(BodyFormat.de(mealPlan.totalKcal, 0)) von \(BodyFormat.de(mealPlan.targetKcal, 0))")
    let nextDay = MealPlanner.plan(ctx, dayKey: "2026-03-15")
    check(nextDay.meals.map(\.recipe.id) != mealPlan.meals.map(\.recipe.id), "Am nächsten Tag andere Gerichte")
    var veganProfile = dad
    veganProfile.diet = .vegan
    let veganPlan = MealPlanner.plan(MealContext(profile: veganProfile, labs: [:]), dayKey: "2026-03-14")
    check(veganPlan.meals.count == 4 && veganPlan.meals.allSatisfy { $0.recipe.source == .vegan }, "Vegan: nur vegane Gerichte")
    var picky = dad
    picky.foodDislikes = "Linsen, Fisch"
    let pickyPlan = MealPlanner.plan(MealContext(profile: picky, labs: dadLabs), dayKey: "2026-03-14")
    check(pickyPlan.meals.allSatisfy { !$0.recipe.searchText.contains("linsen") && !$0.recipe.searchText.contains("fisch") }, "Abneigungen werden beachtet")
    let prompt = MealPlanner.aiPrompt(mealPlan, profile: dad)
    check(prompt.contains("Keine Medikamentenänderungen") && prompt.contains("HbA1c"), "KI-Abwandlung: Schwerpunkte und Medikamenten-Regel im Text")

    let jsonURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../docs/rezepte.json")
    if let data = try? Data(contentsOf: jsonURL),
       let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
       let list = root["recipes"] as? [[String: Any]] {
        let same = list.count == RecipeBook.all.count && zip(list, RecipeBook.all).allSatisfy { json, recipe in
            (json["id"] as? String) == recipe.id && (json["kcal"] as? Double) == recipe.kcal && (json["protein"] as? Double) == recipe.protein
        }
        check(same, "docs/rezepte.json entspricht RecipeBook (für die Web-App)")
    } else {
        check(false, "docs/rezepte.json lesbar")
    }

    // Erkrankungen als feste Felder
    var refluxProfile = PersonProfile(name: "Testperson R", birthday: "1965-01-01", sex: .male, heightCm: 175, weightKg: 75,
                                      conditions: [.reflux, .diverticulosis, .gout, .sleepApnea], restrictions: [.shoulder],
                                      medicationList: [MedicationEntry(name: "Testmittel", dose: "40 mg", schedule: "1-0-0", since: "2026-10-26", source: "Testbrief")])
    let refluxCtx = MealContext(profile: refluxProfile, labs: [:], weightKg: 75, heightCm: 175, age: 61)
    let refluxKinds = Set(MealPlanner.focus(refluxCtx).map(\.kind))
    check(refluxKinds.isSuperset(of: [.reflux, .diverticulosis, .uricAcid, .sleepApnea]), "Erkrankungen → Schwerpunkte (Reflux, Divertikulose, Gicht, Apnoe)")
    for day in ["2026-03-14", "2026-03-15", "2026-03-16"] {
        let rp = MealPlanner.plan(refluxCtx, dayKey: day)
        if let dinner = rp.meals.first(where: { $0.slot == .dinner }) {
            let text = dinner.recipe.searchText
            check(!["chili", "curry", "scharf"].contains { text.contains($0) } && dinner.recipe.fat <= 25,
                  "Reflux \(day): Abendessen mild und eher fettarm (\(dinner.recipe.name))")
            check(dinner.kcal < rp.meals.first(where: { $0.slot == .lunch })!.kcal, "Reflux \(day): Abendessen kleiner als Mittagessen")
        }
        check(rp.meals.allSatisfy { !$0.recipe.tags.contains(.highPurine) }, "Gicht \(day): keine purinreichen Gerichte")
    }
    let cholProfile = PersonProfile(name: "Testperson C", conditions: [.hypercholesterolemia])
    check(MealPlanner.focus(MealContext(profile: cholProfile, labs: ["ldl": LabEntry(date: "2026-01-01", key: "ldl", value: 90, refMax: 116)]))
            .contains { $0.kind == .ldl }, "Erhöhtes Cholesterin als Erkrankung → Fett-Schwerpunkt auch bei gutem LDL unter Medikament")
    refluxProfile.medications = "Freitext-Hinweis"
    check(refluxProfile.medicationsText.contains("Testmittel 40 mg 1-0-0 (seit 2026-10-26, Testbrief)") && refluxProfile.medicationsText.contains("Freitext-Hinweis"),
          "Medikamentenliste mit Datum und Quelle als Text")
    let enc = JSONEncoder()
    enc.dateEncodingStrategy = .iso8601
    let dec = JSONDecoder()
    dec.dateDecodingStrategy = .iso8601
    if let data = try? enc.encode(refluxProfile), let back = try? dec.decode(PersonProfile.self, from: data) {
        check(back.conditions == refluxProfile.conditions && back.restrictions == [.shoulder] && back.medicationList.first?.source == "Testbrief",
              "Neue Profilfelder überstehen Speichern/Laden")
    } else {
        check(false, "Profil mit neuen Feldern kodierbar")
    }
    let oldJSON = #"{"id":"x","name":"Alt","conditions":["reflux","unbekannt"]}"#
    let old = try? dec.decode(PersonProfile.self, from: Data(oldJSON.utf8))
    check(old?.conditions == [.reflux] && old?.medicationList.isEmpty == true, "Unbekannte Erkrankung wird übersprungen, fehlende Felder leer")
    let bodyJSON = #"{"id":"b","date":"2026-08-21","weight":70,"bodyFat":24.6,"visceralFat":6,"muscleKg":50.2,"source":"Waage"}"#
    check((try? dec.decode(BodyEntry.self, from: Data(bodyJSON.utf8)))?.visceralFat == 6, "Körperanalyse mit Viszeralfett lesbar")

    // MARK: KI-Kontext
    section("0.5 KI-Kontext")
    var ctxProfile = dad
    ctxProfile.medications = "Testmittel A"
    let input = ProfileContextInput(profile: ctxProfile, labs: labs, sleep: "Ø 7:10 h", age: "Henda-Alter 62", today: "2026-03-14")
    let sections = ProfileContext.sections(input)
    check(sections.contains { $0.title.hasPrefix("Laborverlauf") && $0.text.contains("2019-05-01") }, "Laborverlauf mit Datum im Kontext")
    check(sections.contains { $0.text.contains("Testmittel A") }, "Medikamente im Kontext")
    check(ProfileContext.systemPrompt(for: input).contains("niemals, Medikamente"), "Systemanweisung verbietet Medikamentenänderungen")
    check(!ProfileContext.text(ProfileContextInput(profile: PersonProfile(name: "Leer"), labs: [])).contains("Laborverlauf"), "Ohne Laborwerte kein Laborabschnitt")
}
