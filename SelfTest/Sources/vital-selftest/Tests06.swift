import Foundation
import VitalCore

/// Henda 0.6: Körperfigur, Verlauf mit Normalbereich, Zoom, Wochenplan, Essensfoto. Nur erfundene Werte.
func runTests06() {
    section("Verlauf und Normalbereich")
    let today = "2026-03-31"
    var sleep: [String: Double] = [:]
    for (i, key) in DayKey.keys(from: DayKey.addDays(today, -89), to: today).enumerated() { sleep[key] = i % 2 == 0 ? 480 : 360 }
    let goal = BodyNorms.sleep(age: 30)
    let week = VitalHistory.window(sleep, span: .week, today: today, range: goal)
    check(week.points.count == 7 && week.firstDay == "2026-03-25" && week.lastDay == today, "Woche hat sieben Tage bis heute")
    check(week.points.first?.x == 0 && week.points.last?.x == 1, "Punkte liegen von links nach rechts")
    check(week.daysInRange == week.points.filter { $0.value >= 420 }.count, "Tage im Bereich stimmen")
    let quarter = VitalHistory.window(sleep, span: .quarter, today: today, range: goal)
    check(quarter.points.count == 13 && abs((quarter.average ?? 0) - 420) < 1, "3 Monate: Wochenmittel, Durchschnitt über alle Tage")
    check(VitalHistory.window(sleep, span: .week, offset: 1, today: today).lastDay == "2026-03-24", "Zurückblättern um eine Länge")
    check(VitalHistory.window([:], span: .month, today: today).average == nil, "Ohne Daten kein Durchschnitt")
    check(goal.state(300) == .below && goal.state(480) == .inRange && goal.state(600) == .above, "Schlafziel: darunter, drin, darüber")
    let pieces = VitalHistory.pieces(from: 300, to: 480, range: goal)
    check(pieces.count == 2 && !pieces[0].inside && pieces[1].inside && abs(pieces[0].end - 2.0 / 3) < 1e-9, "Linie wechselt genau an der Grenze die Farbe")
    var pulse: [String: Double] = [:]
    for (i, key) in DayKey.keys(from: DayKey.addDays(today, -30), to: DayKey.addDays(today, -1)).enumerated() { pulse[key] = 58 + Double(i % 3) }
    let own = VitalHistory.personalRange(pulse, before: today, minimumHalfWidth: 3)
    check(own?.state(59) == .inRange && own?.state(70) == .above, "Persönlicher Bereich aus der eigenen Vorgeschichte")
    check(VitalHistory.personalRange(["2026-03-30": 60], before: today, minimumHalfWidth: 3) == nil, "Zu wenig Tage: kein Bereich")
    pulse[today] = 70
    check((VitalHistory.trend(pulse, days: 3, until: today)?.delta ?? 0) > 2, "Trend: drei Tage gegen die drei davor")
    check(VitalHistory.weekdays(sleep, until: today).compactMap { $0 }.count == 7, "Alle Wochentage haben Werte")

    section("Zoom")
    var zoom = ZoomWindow()
    zoom.zoom(by: 2, anchor: 0.25)
    check(abs(zoom.length - 0.5) < 1e-9 && abs(zoom.position(0.25) - 0.25) < 1e-9, "Die Stelle unter den Fingern bleibt stehen")
    zoom.pan(by: 10)
    check(abs(zoom.end - 1) < 1e-9, "Verschieben endet am Rand")
    zoom.zoom(by: 1000, anchor: 0.5)
    check(zoom.length >= 0.06 - 1e-9, "Größte Vergrößerung ist begrenzt")
    zoom.zoom(by: 0.00001, anchor: 0.9)
    check(!zoom.isZoomed && zoom.start == 0, "Ganz herauszoomen zeigt alles")
    zoom.zoom(by: .nan, anchor: 0.5)
    check(zoom == ZoomWindow(), "Unsinnige Werte ändern nichts")

    section("Körperfigur")
    let bundle = DemoBody.parentBundle(today: today)
    let scans = bundle.scans ?? []
    check(scans.count == 2 && scans.last?.hasZones == true, "Demo hat Messungen mit Armen und Beinen")
    if let scan = scans.last {
        let sum = BodyLayer.allCases.compactMap { $0.kg(in: scan) }.reduce(0, +)
        check(abs(sum - scan.weight) < 0.01, "Wasser, Eiweiß, Fett und Knochen ergeben das Gewicht")
    }
    var file = BodyFile()
    file.labs = bundle.labs
    file.body = bundle.body
    file.findings = DemoBody.findings(today: today)
    file.links = DemoBody.links
    let map = BodyMap.build(profile: bundle.profile, file: file, heightCm: 174)
    check(map.region(.knochen)?.status == .alert && map.region(.hals)?.status == .open, "Eigene Befunde bestimmen die Farbe")
    check(map.region(.stoffwechsel)?.status == .watch, "Hoher Laborwert: beobachten")
    check(map.top(4).first?.status == .alert, "Das Dringendste steht oben")
    let json = FigureState.json(map: map, scan: scans.last, mode: .muskeln, selected: "armL", sex: .male, pulse: 60)
    check(json.contains("\"mode\":\"muskeln\"") && json.contains("\"selected\":\"armL\"") && json.contains("beinR"), "Zustand für die 3D-Figur")
    check(FigureState.json(map: map, scan: nil, mode: .fett, selected: nil, sex: .female, pulse: nil).contains("\"mode\":\"befunde\""), "Ohne Messung zeigt die Figur Befunde")
    // Hin und zurück durch die Profil-Datei; Unbekanntes wird übersprungen.
    let broken = #"{"format":"henda-profil","version":1,"profile":{"name":"Test"},"scans":[{"id":"a","date":"2026-01-01","weight":70},{"id":"b"}],"findings":[{"id":"x","region":"herz","title":"T","status":"ok"},{"id":"y","region":"unbekannt","title":"T","status":"ok"}]}"#
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let read = try? decoder.decode(ProfileBundle.self, from: Data(broken.utf8))
    check(read?.scans?.count == 1 && read?.findings?.count == 1, "Kaputte Einträge werden übersprungen")
    check(BodyScan.merged(scans, scans).count == scans.count, "Gleiche Messung nicht doppelt")
    check(BodyNorms.bodyFat(sex: .male, age: 58)?.upper == 22 && BodyNorms.bodyFat(sex: .female, age: 25)?.lower == 21, "Körperfett-Bereich nach Alter")

    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("henda-scan-\(UUID().uuidString)")
    let store = BodyStore(directory: folder)
    store.addBody(BodyEntry(id: "m1", date: "2026-01-01", weight: 80, bodyFat: 23, source: "Waage"))
    store.addBody(BodyEntry(id: "h1", date: "2026-01-05", weight: 79))
    let added = store.addScans([BodyScan(id: "m1", date: "2026-01-01", weight: 80, fatPct: 28, leanKg: 57.6),
                                BodyScan(id: "m2", date: "2026-01-05", weight: 79.2, fatPct: 27, muscleKg: 54)])
    check(added == 2 && store.file.body.first { $0.id == "m1" }?.bodyFat == 28, "Bericht der Waage berichtigt einen falschen Wert")
    let extra = store.file.body.first { $0.id == "m2" }
    check(extra?.weight == nil && extra?.bodyFat == 27 && extra?.muscleKg == 54, "Gewicht vom selben Tag wird nicht doppelt gezählt")
    try? FileManager.default.removeItem(at: folder)

    section("Doppelte Profile")
    let people = FileManager.default.temporaryDirectory.appendingPathComponent("henda-doppelt-\(UUID().uuidString)")
    let profileStore = ProfileStore(directory: people)
    profileStore.upsert(PersonProfile(id: "lang-1", name: "Testperson C", birthday: "1950-02-03", sex: .male))
    let known = ProfileBundle(profile: PersonProfile(id: "kurz", name: "Anderer Name", birthday: "1950-02-03", sex: .male), labs: [])
    check(profileStore.importBundle(known).profileID == "lang-1" && profileStore.profiles.count == 1, "gleiches Geburtsdatum und Geschlecht → kein zweites Profil")
    let stranger = ProfileBundle(profile: PersonProfile(id: "kurz", name: "Kurz"), labs: [], body: [BodyEntry(id: "w", date: "2026-01-02", weight: 70)],
                              scans: [BodyScan(id: "s", date: "2026-01-03", weight: 70)])
    check(profileStore.importBundle(stranger).createdProfile && profileStore.profiles.count == 2, "ohne Geburtsdatum bleibt es ein eigenes Profil")
    var fix = ProfileBundle(profile: PersonProfile(id: "lang-1", name: "Testperson C"), labs: [])
    fix.replaces = ["kurz", "lang-1", "gibtsnicht"]
    let fixFile = (try? ProfileBundle.decode(fix.encoded())) ?? fix
    let fixed = profileStore.importBundle(fixFile)
    let merged = profileStore.bodyStore(for: profileStore.profiles[0]).file
    check(fixed.replaced == ["kurz"] && profileStore.profiles.map(\.id) == ["lang-1"], "doppeltes Profil geht im richtigen auf")
    check(merged.body.contains { $0.id == "w" } && merged.scans.map(\.id) == ["s"], "dabei gehen keine Messungen verloren")
    try? FileManager.default.removeItem(at: people)

    section("Wochenplan")
    func context(_ p: PersonProfile, weight: Double, height: Double, age: Int, loss: Double? = nil, labs: [String: LabEntry] = [:]) -> MealContext {
        MealContext(profile: p, labs: labs, weightKg: weight, heightCm: height, age: age, weightLossPercent: loss)
    }
    let start = WeekPlanner.monday(of: "2026-04-02")
    check(start == "2026-03-30", "Woche beginnt am Montag")
    let thin = context(PersonProfile(name: "A", sex: .male, goals: [.loseWeight]), weight: 60, height: 178, age: 25, loss: 12)
    let thinPlan = WeekPlanner.plan(thin, from: start)
    check(thinPlan.rhythm.mains == 3 && thinPlan.focus.contains { $0.kind == .weightGain } && !thinPlan.focus.contains { $0.kind == .weightLoss }, "Untergewichtsnah: drei Mahlzeiten, kein Abnehmen")
    let need = BodyMath.energy(weightKg: 60, heightCm: 178, age: 25, sex: .male, pal: 1.55)?.tdee ?? 0
    check(thinPlan.targetKcal > need + 250, "Energieziel liegt über dem Bedarf")
    check(thinPlan.days.allSatisfy { abs($0.kcal - thinPlan.targetKcal) / thinPlan.targetKcal < 0.15 }, "Jeder Tag trifft das Energieziel auf 15 %")
    check(WeekPlanner.plan(thin, from: start, choice: .two).rhythm.caution != nil, "Zwei Mahlzeiten: ehrlicher Hinweis")
    let heavy = context(PersonProfile(name: "B", sex: .female, goals: [.loseWeight]), weight: 80, height: 160, age: 50)
    let two = WeekPlanner.plan(heavy, from: start)
    check(two.rhythm.mains == 2 && two.days.allSatisfy { $0.meals.count == 3 }, "Abnehmen: zwei Mahlzeiten plus Snack")
    check(two.days.count == 7, "Sieben Tage")
    let mains = two.days.flatMap { $0.meals.filter { $0.slot != .snack }.map(\.recipe.id) }
    check(Set(mains).count == mains.count, "Kein Hauptgericht doppelt in der Woche")
    let fish = two.days.flatMap(\.meals).filter { $0.recipe.source == .fish && $0.slot != .snack }.count
    check(fish >= 2 && fish <= 4, "Etwa zweimal Fisch (\(fish))")
    check(two.days.flatMap(\.meals).filter { $0.recipe.source == .redMeat || $0.recipe.source == .pork }.count <= 2, "Rotes Fleisch höchstens zweimal")
    let again = WeekPlanner.plan(heavy, from: start)
    check(again.days.flatMap { $0.meals.map(\.recipe.id) } == two.days.flatMap { $0.meals.map(\.recipe.id) }, "Gleicher Tag, gleicher Plan")
    let other = WeekPlanner.alternatives(heavy, slot: .dinner, except: Set(mains)).first
    if let other {
        let swapped = WeekPlanner.plan(heavy, from: start, overrides: [WeekPlanner.overrideKey(start, .dinner): other.id])
        check(swapped.days[0].meals.last?.recipe.id == other.id, "Tauschen setzt das gewählte Gericht")
    }
    let reflux = context(PersonProfile(name: "C", sex: .male, conditions: [.reflux]), weight: 75, height: 175, age: 58)
    let mild = WeekPlanner.plan(reflux, from: start)
    check(mild.rhythm.mains == 3 && (mild.rhythm.slots.last?.minutes ?? 0) <= 17.5 * 60, "Reflux: drei kleinere, abends früh")
    check(two.days.flatMap(\.meals).allSatisfy { !WeekPlanner.benefits($0, kinds: []).isEmpty }, "Jede Mahlzeit nennt einen Nutzen")
    let list = WeekPlanner.shopping(two.days)
    check(list.count > 15 && Set(list.map(\.name)).count == list.count, "Einkaufsliste ohne Doppelte (\(list.count))")
    check(RecipeBook.all.allSatisfy { !DishArt.pictures(for: $0).isEmpty }, "Jedes Gericht hat ein Bild")

    check(RecipeBook.all.first { $0.id == "linseneintopf" }.map { !DishArt.pictures(for: $0).contains("hot-dog") } ?? false, "„Ohne Wurst“ zeigt keine Wurst")

    section("Essensfoto")
    let plate = FoodVision.guesses([("food", 0.95), ("rice", 0.71), ("grilled_chicken", 0.55), ("meat", 0.6), ("tableware", 0.8), ("vegetable", 0.2)])
    check(plate.filter(\.selected).map(\.id) == ["reis", "haehnchen"], "Reis mit Hähnchen erkannt")
    check(!plate.contains { $0.id == "rind" }, "„Fleisch“ doppelt Hähnchen nicht")
    check(FoodVision.guesses([("banana", 0.9), ("fruit", 0.92)]).map(\.id) == ["banane"], "Banane bleibt Banane")
    check(FoodVision.guesses([("car", 0.9)]).isEmpty, "Kein Essen: keine Vorschläge")
    let reply = FoodVision.parse("Hier: {\"title\":\"Teller\",\"items\":[{\"name\":\"Reis\",\"grams\":200,\"kcal\":260,\"protein\":5,\"carbs\":56,\"fat\":1,\"fiber\":1,\"sure\":0.9},{\"name\":\"\"}]} fertig")
    check(reply?.items.count == 1 && reply?.items.first?.picture == "cooked-rice" && abs((reply?.items.first?.kcal ?? 0) - 260) < 0.01, "KI-Antwort gelesen")
    check(FoodVision.parse("kein JSON") == nil, "Unlesbare Antwort abgelehnt")
    check(FoodVision.foods.allSatisfy { abs($0.protein * 4 + $0.carbs * 4 + $0.fat * 9 + $0.fiber * 2 - $0.kcal) <= max(25, $0.kcal * 0.2) || $0.tags.contains(.alcohol) }, "Nährwerte passen zur Energie")
    for food in FoodVision.foods where abs(food.protein * 4 + food.carbs * 4 + food.fat * 9 + food.fiber * 2 - food.kcal) > max(25, food.kcal * 0.2) && !food.tags.contains(.alcohol) { print("   prüfen: \(food.name)") }
}
