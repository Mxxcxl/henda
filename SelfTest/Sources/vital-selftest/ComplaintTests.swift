import Foundation
import VitalCore

/// Beschwerden-Tagebuch: rechnet dieselben Fälle wie web/test/beschwerden.test.mjs (gemeinsame Fixture).
func runComplaintTests() {
    section("Beschwerden-Tagebuch")
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Fixtures/beschwerden.json").standardizedFileURL
    guard let data = try? Data(contentsOf: url), let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        check(false, "Prüfstein beschwerden.json lesbar")
        return
    }
    typealias E = ComplaintEngine

    let texts = root["texts"] as? [[String: Any]] ?? []
    let wrongTexts = texts.filter { E.triggersInText($0["text"] as? String ?? "?") != $0["triggers"] as? [String] ?? ["?"] }
    check(!texts.isEmpty && wrongTexts.isEmpty, "Auslöser aus \(texts.count) Namen wie im Web \(wrongTexts.map { $0["text"] ?? "" })")
    let recipes = root["recipes"] as? [[String: Any]] ?? []
    let wrongRecipes = recipes.filter { r in
        E.triggers(of: FoodEntry(date: "", time: Date(), name: r["name"] as? String ?? "?", kcal: 0, protein: 0, carbs: 0, fat: 0)) != r["triggers"] as? [String] ?? ["?"]
    }
    check(recipes.count == RecipeBook.all.count && wrongRecipes.isEmpty, "Auslöser aller Rezepte wie im Web \(wrongRecipes.map { $0["name"] ?? "" })")
    for f in root["fisher"] as? [[String: Any]] ?? [] {
        guard let v = f["v"] as? [Int], let p = f["p"] as? Double else { continue }
        check(abs(E.fisher(v[0], v[1], v[2], v[3]) - p) < 1e-5, "Fisher-Test \(v)")
    }

    func rounded(_ v: Double?) -> Any { v.map { ($0 * 1e4).rounded() / 1e4 as Any } ?? NSNull() }
    func normal(_ value: Any) -> Any {
        if let d = value as? [String: Any] { return d.mapValues(normal) }
        if let a = value as? [Any] { return a.map(normal) }
        if let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { return (n.doubleValue * 1e4).rounded() / 1e4 }
        return value
    }
    func text(_ value: Any) -> String {
        guard let d = try? JSONSerialization.data(withJSONObject: normal(value), options: [.sortedKeys, .prettyPrinted, .fragmentsAllowed]) else { return "?" }
        return String(decoding: d, as: UTF8.self)
    }
    func row(_ r: ComplaintRow) -> [String: Any] {
        ["key": r.key, "a": r.a, "b": r.b, "c": r.c, "d": r.d, "p": rounded(r.p), "q": rounded(r.q), "delay": rounded(r.delay), "verdict": r.verdict.rawValue]
    }

    for sc in root["scenarios"] as? [[String: Any]] ?? [] {
        let name = sc["name"] as? String ?? "?"
        guard let nowRaw = sc["now"] as? [Any], let today = nowRaw.first as? String, let minute = nowRaw.last as? Int,
              let expected = sc["expected"] as? [String: Any] else { check(false, "\(name): lesbar"); continue }
        let now = E.at(today, minute)
        let food = (sc["food"] as? [[String: Any]] ?? []).enumerated().map { i, f in
            FoodEntry(id: "f\(i)", date: f["day"] as? String ?? "", time: E.at(f["day"] as? String ?? "", f["minute"] as? Int ?? 0), name: f["name"] as? String ?? "",
                      kcal: f["kcal"] as? Double ?? 0, protein: f["protein"] as? Double ?? 0, carbs: f["carbs"] as? Double ?? 0, fat: f["fat"] as? Double ?? 0)
        }
        let complaints = (sc["complaints"] as? [[String: Any]] ?? []).enumerated().map { i, c in
            Complaint(id: "c\(i)", kind: c["kind"] as? String ?? "", label: c["label"] as? String, date: c["day"] as? String ?? "",
                      time: E.at(c["day"] as? String ?? "", c["minute"] as? Int ?? 0), level: c["level"] as? Int ?? 0, around: c["around"] as? [String] ?? [])
        }
        let all = E.analyze(food, complaints, now: now)
        guard let last = complaints.last else { continue }
        let raw = sc["values"] as? [String: [String: Double]] ?? [:]
        let values = BodyValues(sleep: raw["sleep"] ?? [:], steps: raw["steps"] ?? [:])
        func means(_ m: ComplaintMeans?) -> Any { m.map { ["with": $0.with, "without": $0.without, "clear": $0.clear] as [String: Any] } ?? NSNull() }
        func usual(_ m: GoodDayValue?) -> Any { m.map { ["value": $0.value, "usual": $0.usual] } ?? NSNull() }
        let day = E.goodDay(last.date, values: values)
        let actual: [String: Any] = [
            "good": all.good.map { k -> [String: Any] in
                let body = E.goodBody(complaints, kind: k.kind, values: values, today: today)
                return ["kind": k.kind, "cases": k.cases, "controls": k.controls, "ready": k.ready,
                        "rows": k.rows.map { r in row(r).merging(["along": r.along]) { $1 } }, "foods": k.foods.map { r in row(r).merging(["name": r.name ?? ""]) { $1 } },
                        "rare": k.rare.map { ["key": $0.key, "a": $0.a, "b": $0.b, "with": $0.with, "without": $0.without, "p": $0.p] as [String: Any] },
                        "around": E.circumstances(complaints, kind: k.kind).map { "\($0.key):\($0.n)/\($0.of)" }, "sleep": means(body.sleep), "steps": means(body.steps)]
            },
            "goodDay": ["sleep": usual(day.sleep), "steps": usual(day.steps)], "avoided": E.avoided(all, last),
            "kinds": all.kinds.map { k -> [String: Any] in
                ["kind": k.kind, "cases": k.cases, "controls": k.controls, "blind": k.blind, "ready": k.ready, "needCases": k.needCases, "needControls": k.needControls,
                 "rows": k.rows.map { r in row(r).merging(["foods": r.foods.map { "\($0.name):\($0.count)" }, "together": r.together, "along": r.along]) { $1 } },
                 "foods": k.foods.map { r in row(r).merging(["name": r.name ?? ""]) { $1 } },
                 "often": E.daysWith(complaints, kind: k.kind, today: today, days: 28),
                 "around": E.circumstances(complaints, kind: k.kind).map { "\($0.key):\($0.n)/\($0.of)" }]
            },
            "suspects": all.suspects.map(\.id), "foods": all.foods.map(\.id), "daily": all.daily.map(\.id), "calm": all.calm,
            "lookback": E.lookback(all.items, last).map { d -> [String: Any] in
                ["key": d.key, "missing": d.missing, "eaten": d.eaten.map { ["name": $0.item.name, "hours": $0.hours, "inWindow": $0.inWindow, "triggers": $0.item.triggers] as [String: Any] }]
            },
            "likely": E.likely(all, last).map { ["key": $0.key, "verdict": $0.verdict.rawValue, "typical": $0.typical, "hours": $0.hours, "foods": $0.foods, "before": $0.before, "cases": $0.cases] as [String: Any] },
            "tests": (sc["tests"] as? [[String: Any]] ?? []).map { t -> [String: Any] in
                let s = E.testState(FoodTest(trigger: t["trigger"] as? String ?? "", kind: t["kind"] as? String ?? "", start: t["start"] as? String ?? ""), all.items, complaints, today: today)
                return ["day": s.day, "finished": s.finished, "slips": s.slips, "before": s.before, "during": s.during, "verdict": s.verdict.rawValue]
            },
            "frequent": E.frequentFoods(food),
            "hints": E.personalHints(FoodEntry(date: today, time: now, name: "Milchreis", kcal: 0, protein: 0, carbs: 0, fat: 0), all),
        ]
        let same = expected.keys.sorted().filter { text(actual[$0] ?? "fehlt") != text(expected[$0] ?? "") }
        check(same.isEmpty && Set(actual.keys) == Set(expected.keys), "\(name): gleiches Ergebnis wie im Web")
        for key in same.prefix(1) {
            let a = text(actual[key] ?? "fehlt").split(separator: "\n"), b = text(expected[key] ?? "").split(separator: "\n")
            if let i = (0..<min(a.count, b.count)).first(where: { a[$0] != b[$0] }) {
                print("    \(key): App \(a[max(0, i - 6)...min(a.count - 1, i + 2)].joined(separator: " ")) | Web \(b[max(0, i - 6)...min(b.count - 1, i + 2)].joined(separator: " "))")
            } else { print("    \(key): Länge App \(a.count), Web \(b.count)") }
        }
    }

    // Speicherformat: alte Einträge ohne `triggers` bleiben lesbar.
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let old = #"{"entries":[{"id":"1","date":"2026-12-01","time":"2026-12-01T12:00:00Z","name":"Käsebrot","kcal":300,"protein":10,"carbs":30,"fat":12,"tags":[]}]}"#
    let file = try? decoder.decode(NutritionFile.self, from: Data(old.utf8))
    check(file?.entries.first?.triggers == nil && file?.entries.count == 1, "Alte Essens-Einträge bleiben lesbar")
    check(E.triggers(of: FoodEntry(date: "", time: Date(), name: "Käsebrot", kcal: 0, protein: 0, carbs: 0, fat: 0, triggers: ["fish"])) == ["fish"], "Von Hand korrigierte Auslöser gehen vor")
    check(ComplaintCatalog.shared.warning(for: "brust")?.emergency == true, "Brustschmerzen zeigen zuerst den Notruf")
    check(ComplaintCatalog.customKey("  Augen   Jucken ") == "eigen:augen jucken", "Eigene Beschwerden zählen zusammen")

    // Ein Jahr mit vier Einträgen am Tag darf die Oberfläche nicht aufhalten.
    let names = ["Müsli mit Joghurt", "Pizza Margherita", "Hähnchen mit Reis", "Linsensuppe", "Brot mit Käse", "Lachs mit Brokkoli", "Döner mit Knoblauchsoße"]
    let year = (0..<1460).map { i -> FoodEntry in
        let day = DayKey.addDays("2026-01-01", i / 4)
        return FoodEntry(id: "y\(i)", date: day, time: E.at(day, 480 + (i % 4) * 240), name: names[i % 7] + (i % 5 == 0 ? " \(i)" : ""), kcal: 400, protein: 20, carbs: 40, fat: 10)
    }
    let aches = (0..<90).map { i -> Complaint in
        let day = DayKey.addDays("2026-01-02", i * 4)
        return Complaint(id: "a\(i)", kind: i % 3 == 0 ? "kopf" : "bauch", date: day, time: E.at(day, 1000), level: 2)
    }
    for label in ["erstes Mal", "danach"] {
        let start = Date()
        _ = E.analyze(year, aches, now: E.at("2026-12-31", 1200))
        let ms = Date().timeIntervalSince(start) * 1000
        print("  Ein Jahr Beschwerden, \(label): \(Int(ms)) ms")
        check(ms < 6000, "Auswertung eines Jahres \(label) unter 6 s (ohne Optimierung gebaut)")
    }
}
