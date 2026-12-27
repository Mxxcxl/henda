import Foundation

/// Beschwerden-Tagebuch: speichern je Person und auswerten. Rechenlogik: Core/Nutrition/Complaints.swift.
/// Bleibt auf dem Gerät, geht an keine KI.
extension AppModel {
    private func complaintURL(profileID: String, isDevice: Bool) -> URL {
        let safe = profileID.addingPercentEncoding(withAllowedCharacters: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-"))) ?? profileID
        return store.fileURL.deletingLastPathComponent().appendingPathComponent(isDevice ? "complaints.json" : "complaints-\(safe).json")
    }

    /// Beschwerden und Weglass-Tests der aktiven Person.
    var complaintFile: ComplaintFile {
        get {
            _ = complaintRevision
            if let cached = performanceCache.complaints[activeProfileID] { return cached }
            let loaded: ComplaintFile = Self.loadJSON(complaintURL(profileID: activeProfileID, isDevice: isDeviceProfileActive)) ?? ComplaintFile()
            performanceCache.complaints[activeProfileID] = loaded
            return loaded
        }
        set {
            performanceCache.complaints[activeProfileID] = newValue
            Self.saveJSON(newValue, to: complaintURL(profileID: activeProfileID, isDevice: isDeviceProfileActive))
            complaintRevision &+= 1
        }
    }

    func removeComplaints(profileID: String, isDevice: Bool) {
        performanceCache.complaints.removeValue(forKey: profileID)
        try? FileManager.default.removeItem(at: complaintURL(profileID: profileID, isDevice: isDevice))
        complaintRevision &+= 1
    }

    /// Vergleich über alle Einträge; rechnet nur neu, wenn sich Essen oder Beschwerden geändert haben.
    var complaintAnalysis: ComplaintAnalysis {
        let file = complaintFile
        guard !file.complaints.isEmpty || !file.tests.isEmpty else { return ComplaintAnalysis() }
        let food = profileNutritionFile.entries
        let foodRevision = isDeviceProfileActive ? nutritionRevision : performanceCache.nutritionRevisions[activeProfileID, default: 0]
        let hour = Calendar.current.component(.hour, from: Date())
        let key = "\(activeProfileID)|\(foodRevision)|\(food.count)|\(complaintRevision)|\(DayKey.today())|\(hour)"
        if let cached = performanceCache.complaintAnalysis, cached.key == key { return cached.value }
        let value = ComplaintEngine.analyze(food, file.complaints)
        performanceCache.complaintAnalysis = (key, value)
        return value
    }

    /// Anzeigename: eigene Beschwerden behalten die zuletzt benutzte Schreibweise.
    func complaintKind(_ key: String) -> ComplaintCatalog.Kind {
        ComplaintCatalog.shared.kind(key, label: complaintFile.complaints.last { $0.kind == key }?.label)
    }

    // MARK: Ändern

    func saveComplaint(_ complaint: Complaint) {
        var file = complaintFile
        // Ein guter Tag zählt nur einmal: Ein neuer Eintrag ersetzt den alten.
        let isGood = ComplaintCatalog.shared.isGood(complaint.kind)
        file.complaints.removeAll { $0.id == complaint.id || (isGood && $0.kind == complaint.kind && $0.date == complaint.date) }
        file.complaints.append(complaint)
        file.complaints.sort { $0.time < $1.time }
        complaintFile = file
    }

    func deleteComplaint(id: String) {
        complaintFile.complaints.removeAll { $0.id == id }
    }

    /// 14 Tage ab morgen. Es läuft immer nur ein Test, sonst wäre unklar, was geholfen hat.
    func startFoodTest(trigger: String, kind: String) {
        var file = complaintFile
        for i in file.tests.indices where file.tests[i].stopped == nil { file.tests[i].stopped = DayKey.today() }
        file.tests.append(FoodTest(trigger: trigger, kind: kind, start: DayKey.addDays(DayKey.today(), 1)))
        complaintFile = file
    }

    func stopFoodTest(id: String) {
        guard let i = complaintFile.tests.firstIndex(where: { $0.id == id }) else { return }
        complaintFile.tests[i].stopped = DayKey.today()
    }

    var activeFoodTests: [FoodTest] {
        complaintFile.tests.filter { $0.stopped == nil && ComplaintCatalog.shared.trigger($0.trigger) != nil }
    }

    func foodTestState(_ test: FoodTest) -> FoodTestState {
        ComplaintEngine.testState(test, complaintAnalysis.items, complaintFile.complaints, today: DayKey.today())
    }

    /// Essen ohne Nährwerte nachtragen (Name genügt für den Vergleich).
    func addForgottenFood(_ name: String, day: String, minutes: Int, meal: PlannedMeal? = nil) {
        let text = String(name.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(120))
        guard !text.isEmpty else { return }
        profileNutritionFile.entries.append(FoodEntry(date: day, time: ComplaintEngine.at(day, minutes), name: text, kcal: meal?.kcal ?? 0,
                                                      protein: meal?.protein ?? 0, carbs: meal?.carbs ?? 0, fat: meal?.fat ?? 0, fiber: meal?.fiber))
    }

    /// Erkannten Auslöser eines Eintrags an- oder abwählen.
    func toggleTrigger(_ key: String, foodID: String) {
        guard let i = profileNutritionFile.entries.firstIndex(where: { $0.id == foodID }) else { return }
        var set = ComplaintEngine.triggers(of: profileNutritionFile.entries[i])
        if set.contains(key) { set.removeAll { $0 == key } } else { set.append(key) }
        profileNutritionFile.entries[i].triggers = set
    }

    /// Was der Essensplan an einem Tag vorgeschlagen hat (Gedächtnisstütze).
    func plannedMeals(on key: String) -> [(meal: PlannedMeal, minutes: Int)] {
        let days = DayKey.distance(from: WeekPlanner.monday(of: DayKey.today()), to: WeekPlanner.monday(of: key)) ?? 0
        let plan = weekPlan(offset: days / 7)
        return (plan.day(key)?.meals ?? []).map { meal in (meal, Int(plan.rhythm.slots.first { $0.slot == meal.slot }?.minutes ?? 720)) }
    }

    /// Hinweise beim Eintragen: laufender Weglass-Test und eigene Auffälligkeiten.
    func complaintHints(for entry: FoodEntry) -> [String] {
        let file = complaintFile
        guard !file.complaints.isEmpty || !file.tests.isEmpty else { return [] }
        let contained = ComplaintEngine.triggers(of: entry)
        let running = activeFoodTests.first { test in
            test.start <= entry.date && contained.contains(test.trigger) && !foodTestState(test).finished
        }
        let test = running.map { "Dein Test ohne \(ComplaintCatalog.shared.short($0.trigger)) läuft, hier ist es wohl enthalten." }
        return [test].compactMap { $0 } + ComplaintEngine.personalHints(entry, complaintAnalysis)
    }

    /// Schlaf je Aufwachtag in Minuten, nur für die Person auf diesem iPhone.
    var complaintSleep: [String: Double] {
        isDeviceProfileActive ? store.days.compactMapValues { $0.mainSleep?.minutesAsleep } : [:]
    }

    /// Schlaf und Schritte je Tag für den Vergleich guter Tage, nur für die Person auf diesem iPhone.
    var bodyValues: BodyValues {
        guard isDeviceProfileActive else { return BodyValues() }
        return BodyValues(sleep: complaintSleep, steps: store.days.compactMapValues { $0.steps.map(Double.init) })
    }

    /// Zeilen für den Arztbericht (letzte 90 Tage).
    var complaintReportRows: [DoctorReportVital] {
        let since = DayKey.addDays(DayKey.today(), -89)
        let analysis = complaintAnalysis
        let catalog = ComplaintCatalog.shared
        return analysis.kinds.compactMap { kind in
            let list = complaintFile.complaints.filter { $0.kind == kind.kind && $0.date >= since }
            guard let last = list.last else { return nil }
            let days = Set(list.map(\.date)).count
            let strong = list.filter { $0.level == 3 }.count
            let suspects = analysis.suspects.filter { $0.kind == kind.kind }.prefix(3)
                .map { "\(catalog.short($0.key)) (\($0.a) von \($0.with) Tagen, sonst \($0.b) von \($0.without))" }
            let text = "Selbst notiert, in 90 Tagen an \(ComplaintText.days(days))" + (strong > 0 ? ", \(strong)-mal stark" : "") + " · zuletzt \(Fmt.dayShort(last.date)) · "
                + (suspects.isEmpty ? "kein klarer Zusammenhang mit Essen" : "auffällig nach: " + suspects.joined(separator: "; "))
            return DoctorReportVital(label: complaintKind(kind.kind).label, value: text)
        }
    }

    /// Erfundene Beispiele nur für Simulator-Screenshots (nur im Arbeitsspeicher).
    func fillScreenshotComplaints() {
        guard ProcessInfo.processInfo.arguments.contains("-hendaScreenshotDemo"), complaintFile.complaints.isEmpty else { return }
        let today = DayKey.today()
        var food: [FoodEntry] = [], complaints: [Complaint] = []
        let dinners = ["Gemüsepfanne mit Reis", "Brot mit Schinken", "Tomatensuppe", "Chili con Carne", "Wraps mit Pute"]
        for ago in 1...34 {
            let day = DayKey.addDays(today, -ago)
            let milk = ago % 3 == 1
            var meals = [(milk ? "Müsli mit Joghurt" : "Rührei mit Brot", 480), (milk && ago % 2 == 0 ? "Pizza Margherita" : "Hähnchen mit Reis", 780), (dinners[ago % 5], 1140)]
            if ago == 1 { meals.remove(at: 1) }
            for (name, minute) in meals {
                food.append(FoodEntry(id: "demo-\(ago)-\(minute)", date: day, time: ComplaintEngine.at(day, minute), name: name, kcal: 480, protein: 22, carbs: 50, fat: 14))
            }
            if milk, ago % 12 != 1 || ago == 1 {
                complaints.append(Complaint(id: "demo-c\(ago)", kind: "blaehung", date: day, time: ComplaintEngine.at(day, 1000), level: 1 + ago % 3, around: ago % 2 == 0 ? ["stress"] : []))
            }
            if ago % 3 == 0 {
                complaints.append(Complaint(id: "demo-g\(ago)", kind: "gut", date: day, time: ComplaintEngine.at(day, 1200), level: 0, around: ago % 2 == 0 ? ["ausgeschlafen", "ruhe"] : ["draussen", "ausgeschlafen"]))
            }
            if ago % 11 == 5 { complaints.append(Complaint(id: "demo-k\(ago)", kind: "kopf", date: day, time: ComplaintEngine.at(day, 1020), level: 2)) }
        }
        nutritionFile.entries.append(contentsOf: food)
        performanceCache.complaints[activeProfileID] = ComplaintFile(complaints: complaints.sorted { $0.time < $1.time })
        complaintRevision &+= 1
    }
}
