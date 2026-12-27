import Foundation

// Beschwerden-Tagebuch: Rückblick auf die letzten Mahlzeiten und fairer Vergleich
// „Tage mit Beschwerde“ gegen „Tage ohne“. Reine Rechenlogik, keine Anzeige.
// Dieselbe Rechnung wie web/js/beschwerden.js; gemeinsamer Prüfstein: SelfTest/Fixtures/beschwerden.json.
// Ein auffälliger Zusammenhang ist kein Beweis und keine Diagnose.

// MARK: - Katalog (aus web/js/beschwerden-daten.js erzeugt)

public struct ComplaintCatalog: Decodable, Sendable {
    public struct Kind: Decodable, Sendable, Identifiable, Hashable {
        public let key: String
        public let label: String
        public let hours: Double
        public let typical: [String]
        public let warn: String?
        /// Nur bei Gutem: Uhrzeit, bis zu der zurückgeschaut wird.
        public var minute: Int?
        public var id: String { key }
        public var isCustom: Bool { key.hasPrefix("eigen:") }
    }
    public struct Level: Decodable, Sendable, Hashable { public let value: Int; public let label: String }
    public struct Circumstance: Decodable, Sendable, Hashable { public let key: String; public let label: String }
    public struct Warning: Decodable, Sendable { public let emergency: Bool; public let title: String; public let text: String }
    public struct Trigger: Decodable, Sendable {
        public let key: String
        public let label: String
        public let short: String
        public let tag: String?
        public let words: [String]?
        public let not: [String]?
        public let none: [String]?
        public let minFat: Double?
        public let pattern: Bool?
        public let next: String?
        public var isPattern: Bool { pattern == true }
    }
    public struct Slot: Decodable, Sendable, Hashable { public let key: String; public let label: String; public let minutes: Int }

    public let complaints: [Kind]
    /// Guter Tag, guter Schlaf usw.: steht im selben Tagebuch, zählt aber nie als Beschwerde.
    public let good: [Kind]
    public let goodReasons: [Circumstance]
    public let customHours: Double
    public let levels: [Level]
    public let circumstances: [Circumstance]
    public let warnings: [String: Warning]
    public let disclaimer: String
    public let triggers: [Trigger]
    public let defaultNext: String
    public let slots: [Slot]

    public static let shared: ComplaintCatalog = {
        do { return try JSONDecoder().decode(ComplaintCatalog.self, from: Data(ComplaintData.json.utf8)) }
        catch { preconditionFailure("Beschwerden-Daten nicht lesbar: \(error)") }
    }()

    public func trigger(_ key: String) -> Trigger? { triggers.first { $0.key == key } }
    public func short(_ key: String) -> String { trigger(key)?.short ?? key }
    public func slot(_ key: String) -> Slot? { slots.first { $0.key == key } }

    /// Bekannte Beschwerde oder eine eigene (`eigen:…`).
    public func kind(_ key: String, label: String? = nil) -> Kind {
        if let known = complaints.first(where: { $0.key == key }) ?? good.first(where: { $0.key == key }) { return known }
        let text = key.hasPrefix("eigen:") ? String(key.dropFirst(6)) : key
        return Kind(key: key, label: label ?? (text.prefix(1).uppercased() + text.dropFirst()), hours: customHours, typical: [], warn: nil)
    }

    public func isGood(_ key: String) -> Bool { good.contains { $0.key == key } }
    public func reasons(for key: String) -> [Circumstance] { isGood(key) ? goodReasons : circumstances }
    public func warning(for key: String) -> Warning? { kind(key).warn.flatMap { warnings[$0] } }

    /// Schlüssel für eine eigene Beschwerde: gleiche Schreibweise zählt zusammen.
    public static func customKey(_ text: String) -> String {
        "eigen:" + String(ComplaintEngine.clean(text).prefix(60)).lowercased()
    }
}

// MARK: - Gespeicherte Einträge

public struct Complaint: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    public var kind: String
    public var label: String?
    public var date: String
    public var time: Date
    public var level: Int
    public var around: [String]
    public var note: String

    public init(id: String = UUID().uuidString, kind: String, label: String? = nil, date: String, time: Date,
                level: Int = 2, around: [String] = [], note: String = "") {
        self.id = id
        self.kind = kind
        self.label = label
        self.date = date
        self.time = time
        self.level = level
        self.around = around
        self.note = note
    }
}

/// Weglass-Test: 14 Tage ohne ein Lebensmittel.
public struct FoodTest: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    public var trigger: String
    public var kind: String
    public var start: String
    public var stopped: String?

    public init(id: String = UUID().uuidString, trigger: String, kind: String, start: String, stopped: String? = nil) {
        self.id = id
        self.trigger = trigger
        self.kind = kind
        self.start = start
        self.stopped = stopped
    }
}

public struct ComplaintFile: Codable, Sendable, Equatable {
    public var complaints: [Complaint]
    public var tests: [FoodTest]
    public init(complaints: [Complaint] = [], tests: [FoodTest] = []) {
        self.complaints = complaints
        self.tests = tests
    }
}

// MARK: - Ergebnisse

public struct ComplaintItem: Sendable, Identifiable {
    public let entry: FoodEntry
    public let day: String
    public let name: String
    public var set: Set<String>
    public var id: String { entry.id }
    public var time: Date { entry.time }
    /// Auslöser in der festen Reihenfolge des Katalogs.
    public var triggers: [String] { ComplaintCatalog.shared.triggers.map(\.key).filter(set.contains) }
}

public enum ComplaintVerdict: String, Sendable {
    case strong, suspect, daily, unclear, few, early, ok
    var rank: Int {
        switch self {
        case .strong: return 0
        case .suspect: return 1
        case .daily: return 2
        case .unclear: return 3
        case .few: return 4
        case .early: return 5
        case .ok: return 6
        }
    }
    public var isFlagged: Bool { self == .strong || self == .suspect }
}

public struct ComplaintRow: Sendable, Identifiable {
    public struct Food: Sendable, Hashable { public let name: String; public let count: Int }
    public let key: String
    /// Lebensmittel statt Gruppe: Anzeigename.
    public var name: String?
    public var kind = ""
    public var a = 0, b = 0, c = 0, d = 0
    public var delays: [Double] = []
    public var hits: Set<String> = []
    public var p = 1.0, q = 1.0
    public var verdict = ComplaintVerdict.unclear
    public var foods: [Food] = []
    public var together: [String] = []
    /// Stärkeres Lebensmittel, das diese Auffälligkeit erklärt.
    public var via: String?
    /// Mitläufer: fielen auch auf, aber nicht an Tagen ohne dieses Lebensmittel.
    public var along: [String] = []
    public var id: String { kind + "/" + key }
    public var with: Int { a + c }
    public var without: Int { b + d }
    public var rateWith: Double { with > 0 ? Double(a) / Double(with) : 0 }
    public var rateWithout: Double { without > 0 ? Double(b) / Double(without) : 0 }
    public var delay: Double? { ComplaintEngine.median(delays) }
}

public struct ComplaintWindow: Sendable {
    public let time: Date
    public let day: String
    public let eaten: [ComplaintItem]
}

/// Etwas, das an guten Tagen auffällig selten dabei war.
public struct GoodRare: Sendable, Identifiable {
    public let key: String
    public let a: Int, b: Int, with: Int, without: Int
    public let p: Double
    public var id: String { key }
}

public struct ComplaintKindResult: Sendable, Identifiable {
    public let kind: String
    public let rare: [GoodRare]
    public let cases: Int
    public let controls: Int
    public let blind: Int
    public let rows: [ComplaintRow]
    public let foods: [ComplaintRow]
    public let caseDays: [String]
    public let controlDays: [String]
    public var id: String { kind }
    public var ready: Bool { cases >= ComplaintEngine.minCases && controls >= ComplaintEngine.minControls }
    public var needCases: Int { max(0, ComplaintEngine.minCases - cases) }
    public var needControls: Int { max(0, ComplaintEngine.minControls - controls) }
}

public struct ComplaintAnalysis: Sendable {
    public var items: [ComplaintItem] = []
    public var kinds: [ComplaintKindResult] = []
    /// Gute Tage, guter Schlaf usw.; nie in `kinds`, `suspects`, `daily` oder `calm`.
    public var good: [ComplaintKindResult] = []
    public var suspects: [ComplaintRow] = []
    public var foods: [ComplaintRow] = []
    public var daily: [ComplaintRow] = []
    public var calm: [String] = []
    public init() {}
}

public struct ComplaintDay: Sendable, Identifiable {
    public struct Eaten: Sendable, Identifiable {
        public let item: ComplaintItem
        public let hours: Double
        public let inWindow: Bool
        public var id: String { item.id }
    }
    public let key: String
    public let ago: Int
    public let missing: [String]
    public let eaten: [Eaten]
    public var id: String { key }
}

public struct ComplaintLikely: Sendable, Identifiable {
    public let key: String
    public let verdict: ComplaintVerdict
    public let typical: Bool
    public let score: Double
    public let hours: Double
    public let foods: [String]
    public let before: Int
    public let cases: Int
    public let row: ComplaintRow?
    public var id: String { key }
}

public struct FoodTestState: Sendable {
    public enum Verdict: String, Sendable { case running, broken, gaps, rare, better, same }
    public let day: Int
    public let finished: Bool
    public let slips: [String]
    public let before: Int
    public let during: Int
    public let verdict: Verdict
}

/// Mittelwerte zweier Gruppen von Tagen. `clear` nur bei deutlichem Unterschied.
public struct ComplaintMeans: Sendable {
    public let with: Double
    public let without: Double
    public let clear: Bool
}

/// Messwerte je Tag: Schlaf in Minuten (Aufwachtag) und Schritte.
public struct BodyValues: Sendable {
    public var sleep: [String: Double]
    public var steps: [String: Double]
    public init(sleep: [String: Double] = [:], steps: [String: Double] = [:]) {
        self.sleep = sleep
        self.steps = steps
    }
}

public struct GoodDayValue: Sendable {
    public let value: Double
    public let usual: Double
}

// MARK: - Rechnung

public enum ComplaintEngine {
    public static let minCases = 3
    public static let minControls = 4
    public static let testDays = 14
    /// Zufallsgrenze für „Verdacht“: bekannte Auslöser dieser Beschwerde und alles andere.
    static let suspectKnown = 0.03
    static let suspectOther = 0.005
    /// Ab so vielen Tagen in 28 Tagen raten wir zum Arzt.
    public static let oftenDays = 6
    private static let hour = 3600.0
    private static var catalog: ComplaintCatalog { .shared }

    // MARK: Zeit

    /// Zeitpunkt an einem Kalendertag, Minuten ab Mitternacht (lokale Uhrzeit).
    public static func at(_ key: String, _ minutes: Int) -> Date {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return .distantPast }
        var c = DateComponents()
        c.year = parts[0]
        c.month = parts[1]
        c.day = parts[2]
        c.hour = minutes / 60
        c.minute = minutes % 60
        return Calendar.current.date(from: c) ?? .distantPast
    }

    public static func minuteOfDay(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    static func median(_ list: [Double]) -> Double? {
        guard !list.isEmpty else { return nil }
        let s = list.sorted()
        let m = s.count / 2
        return s.count % 2 == 1 ? s[m] : (s[m - 1] + s[m]) / 2
    }

    // MARK: Was steckt in einer Mahlzeit?

    static func clean(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static let recipeText: [String: String] = Dictionary(
        RecipeBook.all.map { ($0.name.lowercased(), ([$0.name] + $0.ingredients).joined(separator: " · ").lowercased()) },
        uniquingKeysWith: { first, _ in first })

    private static func containsWord(_ text: String, _ word: String) -> Bool {
        var from = text.startIndex
        while let range = text.range(of: word, options: .literal, range: from..<text.endIndex) {
            let before = range.lowerBound > text.startIndex ? text[text.index(before: range.lowerBound)] : " "
            let after = range.upperBound < text.endIndex ? text[range.upperBound] : " "
            if !before.isLetter && !after.isLetter { return true }
            from = text.index(after: range.lowerBound)
        }
        return false
    }

    private static func has(_ text: String, _ part: String) -> Bool { text.range(of: part, options: .literal) != nil }

    /// Schon erkannte Texte: Menschen essen oft dasselbe, die Wortsuche ist der teuerste Teil.
    private final class Memo: @unchecked Sendable {
        private let lock = NSLock()
        private var known: [String: [String]] = [:]
        func value(_ key: String, _ make: () -> [String]) -> [String] {
            lock.lock()
            defer { lock.unlock() }
            if let hit = known[key] { return hit }
            if known.count > 4000 { known.removeAll() }
            let fresh = make()
            known[key] = fresh
            return fresh
        }
    }
    private static let memo = Memo()

    /// Auslöser aus einem Text (Name, Zutaten), in fester Reihenfolge.
    public static func triggersInText(_ raw: String) -> [String] {
        let text = raw.lowercased()
        return memo.value(text) { search(text) }
    }

    private static func search(_ text: String) -> [String] {
        catalog.triggers.filter { group in
            if group.isPattern || (group.none ?? []).contains(where: { has(text, $0) }) { return false }
            var rest = text
            for word in group.not ?? [] { rest = rest.replacingOccurrences(of: word, with: " ", options: .literal) }
            return (group.words ?? []).contains { $0.hasPrefix("=") ? containsWord(rest, String($0.dropFirst())) : has(rest, $0) }
        }.map(\.key)
    }

    /// Auslöser eines Eintrags: von Hand festgelegt oder aus Name, Rezept, Markierungen und Fett erkannt.
    public static func triggers(of entry: FoodEntry) -> [String] {
        if let own = entry.triggers { return catalog.triggers.filter { !$0.isPattern && own.contains($0.key) }.map(\.key) }
        let name = entry.name.lowercased()
        var found = Set(triggersInText(recipeText[name] ?? name))
        for group in catalog.triggers {
            if let tag = group.tag, entry.tags.contains(where: { $0.rawValue == tag }) { found.insert(group.key) }
            if let limit = group.minFat, entry.fat >= limit { found.insert(group.key) }
        }
        return catalog.triggers.map(\.key).filter(found.contains)
    }

    /// Einträge ohne Nährwerte (nur nachgetragener Name).
    public static func hasNoNutrition(_ e: FoodEntry) -> Bool { e.kcal == 0 && e.protein == 0 && e.carbs == 0 && e.fat == 0 }

    /// Name ohne Marke in Klammern am Ende, für den Vergleich gleicher Lebensmittel.
    public static func foodName(_ e: FoodEntry) -> String {
        clean(e.name.replacingOccurrences(of: #"\s*\([^)]*\)\s*$"#, with: "", options: .regularExpression))
    }

    /// Einträge zeitlich sortiert mit Auslösern, spätem Essen und großen Mahlzeiten.
    public static func annotate(_ entries: [FoodEntry]) -> [ComplaintItem] {
        var items = entries.enumerated().sorted { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }.map { _, e in
            ComplaintItem(entry: e, day: e.date.isEmpty ? DayKey.string(from: e.time) : e.date, name: foodName(e), set: Set(triggers(of: e)))
        }
        for i in items.indices {
            let m = minuteOfDay(items[i].time)
            let name = items[i].name.lowercased()
            let drink = items[i].set.contains("caffeine") || items[i].set.contains("alcohol") || has(name, "wasser")
                || name.range(of: #"tee(?!\p{L})"#, options: .regularExpression) != nil
            let entry = items[i].entry
            if m >= 1260 || m < 240, entry.kcal >= 150 || (hasNoNutrition(entry) && !drink) { items[i].set.insert("late") }
        }
        // Was höchstens 60 Minuten auseinanderliegt, ist eine Mahlzeit.
        var start = 0
        for i in stride(from: 1, through: items.count, by: 1) {
            if i < items.count, items[i].time.timeIntervalSince(items[i - 1].time) <= hour { continue }
            let meal = start..<i
            if meal.reduce(0, { $0 + items[$1].entry.kcal }) >= 900 {
                let biggest = meal.reduce(start) { items[$1].entry.kcal > items[$0].entry.kcal ? $1 : $0 }
                items[biggest].set.insert("big")
            }
            start = i
        }
        return items
    }

    // MARK: Statistik

    private static func logFactorial(_ n: Int) -> Double { lgamma(Double(n) + 1) }
    private static func logChoose(_ n: Int, _ k: Int) -> Double { logFactorial(n) - logFactorial(k) - logFactorial(n - k) }

    /// Exakter Test nach Fisher, einseitig: Wie wahrscheinlich ist ein mindestens so starkes Zusammentreffen aus Zufall?
    public static func fisher(_ a: Int, _ b: Int, _ c: Int, _ d: Int) -> Double {
        let n = a + b + c + d, cases = a + b, exposed = a + c
        var p = 0.0
        for x in stride(from: a, through: min(cases, exposed), by: 1) where cases - x <= n - exposed {
            p += exp(logChoose(exposed, x) + logChoose(n - exposed, cases - x) - logChoose(n, cases))
        }
        return min(1, p)
    }

    /// Benjamini-Hochberg: berücksichtigt, dass viele Lebensmittel gleichzeitig geprüft werden.
    static func adjust(_ ps: [Double]) -> [Double] {
        let order = ps.indices.sorted { (ps[$0], $0) < (ps[$1], $1) }
        var q = [Double](repeating: 1, count: ps.count)
        var smallest = 1.0
        for k in order.indices.reversed() {
            smallest = min(smallest, ps[order[k]] * Double(order.count) / Double(k + 1))
            q[order[k]] = smallest
        }
        return q
    }

    // MARK: Vergleich je Beschwerde

    /// Erste Beschwerde dieser Art je Tag, zeitlich sortiert.
    static func cases(_ complaints: [Complaint], kind: String, now: Date) -> [Complaint] {
        var byDay: [String: Complaint] = [:]
        for c in complaints where c.kind == kind && c.time <= now {
            if let known = byDay[c.date], known.time <= c.time { continue }
            byDay[c.date] = c
        }
        return byDay.values.sorted { $0.time < $1.time }
    }

    /// Zeitfenster vor jeder Beschwerde und gleich lange Fenster an beschwerdefreien Tagen (gleiche Uhrzeit).
    /// Fenster ohne einen einzigen Eintrag sagen nichts und fallen heraus.
    static func windows(_ items: [ComplaintItem], _ complaints: [Complaint], kind: String, now: Date)
        -> (cases: [ComplaintWindow], controls: [ComplaintWindow], blind: Int) {
        let span = catalog.kind(kind).hours * hour
        let sick = cases(complaints, kind: kind, now: now)
        func inside(_ from: Date, _ to: Date) -> [ComplaintItem] { items.filter { $0.time > from && $0.time <= to } }
        var out: [ComplaintWindow] = [], controls: [ComplaintWindow] = [], blind = 0
        var last = Date.distantPast
        for c in sick {
            let eaten = inside(max(c.time.addingTimeInterval(-span), last), c.time)
            last = c.time
            if eaten.isEmpty { blind += 1 } else { out.append(ComplaintWindow(time: c.time, day: c.date, eaten: eaten)) }
        }
        guard let first = items.first, !sick.isEmpty else { return (out, controls, blind) }
        let sickDays = Set(sick.map(\.date))
        let minute = Int((median(sick.map { Double(minuteOfDay($0.time)) }) ?? 0).rounded(.down))
        let today = DayKey.string(from: now)
        var end = Date.distantPast
        for day in DayKey.keys(from: first.day, to: today) where !sickDays.contains(day) {
            let ref = at(day, minute)
            if ref > now || ref.addingTimeInterval(-span) < end { continue }
            var from = ref.addingTimeInterval(-span)
            for c in sick where c.time <= ref && c.time > from { from = c.time }
            let eaten = inside(from, ref)
            if eaten.isEmpty { continue }
            controls.append(ComplaintWindow(time: ref, day: day, eaten: eaten))
            end = ref
        }
        return (out, controls, blind)
    }

    private static func rows(_ cases: [ComplaintWindow], _ controls: [ComplaintWindow], keys: (ComplaintItem) -> [String]) -> [ComplaintRow] {
        var rows: [String: ComplaintRow] = [:]
        func add(_ list: [ComplaintWindow], sick: Bool) {
            for (i, w) in list.enumerated() {
                var seen: [String: ComplaintItem] = [:]
                for item in w.eaten { for k in keys(item) { seen[k] = item } }
                for (k, item) in seen {
                    var r = rows[k] ?? ComplaintRow(key: k)
                    if sick {
                        r.a += 1
                        r.delays.append(w.time.timeIntervalSince(item.time) / hour)
                    } else {
                        r.c += 1
                    }
                    r.hits.insert((sick ? "a" : "c") + String(i))
                    rows[k] = r
                }
            }
        }
        add(cases, sick: true)
        add(controls, sick: false)
        return rows.values.sorted { $0.key < $1.key }
    }

    /// Bewertet Zeilen (a = Beschwerde mit, c = beschwerdefrei mit dem Lebensmittel). Für allgemein bekannte
    /// Auslöser (`typical`) reicht ein schwächerer Hinweis als für alles andere: Bei über 20 Gruppen
    /// gleichzeitig fände sich sonst fast immer irgendein Zufallstreffer.
    private static func judge(_ input: [ComplaintRow], cases: Int, controls: Int, typical: [String] = []) -> [ComplaintRow] {
        var rows = input
        for i in rows.indices {
            rows[i].b = cases - rows[i].a
            rows[i].d = controls - rows[i].c
            rows[i].p = rows[i].with > 0 && rows[i].without > 0 ? fisher(rows[i].a, rows[i].b, rows[i].c, rows[i].d) : 1
        }
        let testable = rows.indices.filter { rows[$0].with >= 3 && rows[$0].without >= 3 }
        for (i, q) in zip(testable, adjust(testable.map { rows[$0].p })) { rows[i].q = q }
        for i in rows.indices {
            let r = rows[i]
            let diff = r.rateWith - r.rateWithout
            if cases < minCases || controls < minControls { rows[i].verdict = .early }
            else if r.with < 3 { rows[i].verdict = .few }
            else if r.without < 3 { rows[i].verdict = r.a >= 3 ? .daily : .few }
            else if r.a >= 4, r.rateWith >= 2 * r.rateWithout, diff >= 0.25, r.q <= 0.1 { rows[i].verdict = .strong }
            else if r.a >= 3, r.rateWith >= 1.5 * r.rateWithout, diff >= 0.15, r.p <= (typical.contains(r.key) ? suspectKnown : suspectOther) { rows[i].verdict = .suspect }
            else if r.with >= 8, diff <= 0 { rows[i].verdict = .ok }
            else { rows[i].verdict = .unclear }
        }
        return rows.sorted { x, y in
            if x.verdict != y.verdict { return x.verdict.rank < y.verdict.rank }
            if abs(x.p - y.p) > 1e-9 { return x.p < y.p }
            if x.a != y.a { return x.a > y.a }
            return x.key < y.key
        }
    }

    private static func overlap(_ a: Set<String>, _ b: Set<String>) -> Double {
        let both = a.intersection(b).count
        return Double(both) / Double(a.count + b.count - both)
    }

    /// Mitläufer erkennen: Wer Pizza mit Milchkäse isst, hat auch Fett und Tomate dabei. Fällt ein Lebensmittel ohne das
    /// stärkere nicht auf, das stärkere allein aber schon, steht es nur noch dort als `along`.
    private static func explain(_ rows: inout [ComplaintRow], cases: Int, controls: Int) {
        func sick(_ hits: Set<String>) -> Double { Double(hits.filter { $0.hasPrefix("a") }.count) }
        let suspects = rows.indices.filter { rows[$0].verdict.isFlagged }
        for (position, i) in suspects.enumerated() {
            let r = rows[i]
            let leader = suspects.prefix(position).first { j in
                let o = rows[j]
                if o.via != nil { return false }
                let only = r.hits.subtracting(o.hits)
                let alone = o.hits.subtracting(r.hits)
                let neither = cases + controls - o.hits.count - only.count
                let base = neither > 0 ? (Double(cases - o.a) - sick(only)) / Double(neither) : 0
                guard alone.count >= 3, sick(alone) / Double(alone.count) - base >= 0.25 else { return false }
                return only.isEmpty || sick(only) / Double(only.count) - base < 0.15
            }
            guard let leader else { continue }
            rows[i].via = rows[leader].key
            rows[leader].along.append(r.key)
        }
        for i in suspects where rows[i].via != nil { rows[i].verdict = .unclear }
    }

    /// Was an guten Tagen auffällig selten dabei war: derselbe Test, nur andersherum gefragt.
    private static func rarely(_ rows: [ComplaintRow], typical: [String]) -> [GoodRare] {
        let found = rows.filter { $0.with >= 3 && $0.without >= 3 && $0.b >= 3 && $0.rateWithout >= 1.5 * $0.rateWith && $0.rateWithout - $0.rateWith >= 0.15 }
            .map { GoodRare(key: $0.key, a: $0.a, b: $0.b, with: $0.with, without: $0.without, p: fisher($0.b, $0.a, $0.d, $0.c)) }
            .filter { $0.p <= (typical.contains($0.key) ? suspectKnown : suspectOther) }
        return Array(found.sorted { abs($0.p - $1.p) > 1e-9 ? $0.p < $1.p : $0.key < $1.key }.prefix(3))
    }

    /// Kompletter Vergleich für eine Beschwerde (oder für gute Tage).
    public static func analyzeKind(_ items: [ComplaintItem], _ complaints: [Complaint], kind: String, now: Date = Date()) -> ComplaintKindResult {
        let win = windows(items, complaints, kind: kind, now: now)
        let typical = catalog.kind(kind).typical, isGood = catalog.isGood(kind)
        // Dass ein Lebensmittel gut tut, muss sich deutlich zeigen; bekannte Auslöser gibt es dafür nicht.
        var groups = judge(rows(win.cases, win.controls) { Array($0.set) }, cases: win.cases.count, controls: win.controls.count, typical: isGood ? [] : typical)
        explain(&groups, cases: win.cases.count, controls: win.controls.count)
        for i in groups.indices {
            let row = groups[i]
            var names: [String: Int] = [:]
            for w in win.cases { for n in Set(w.eaten.filter { $0.set.contains(row.key) }.map(\.name)) { names[n, default: 0] += 1 } }
            groups[i].foods = names.sorted { $0.value != $1.value ? $0.value > $1.value : codeUnitsLess($0.key, $1.key) }.prefix(3).map { .init(name: $0.key, count: $0.value) }
            groups[i].kind = kind
        }
        let compared = groups
        for i in groups.indices where groups[i].verdict.isFlagged {
            groups[i].together = compared.filter { $0.key != compared[i].key && $0.via != compared[i].key && $0.a > 0 && overlap(compared[i].hits, $0.hits) >= 0.7 }.prefix(3).map(\.key)
        }
        var labels: [String: String] = [:]
        for w in win.cases + win.controls { for item in w.eaten where labels[item.name.lowercased()] == nil { labels[item.name.lowercased()] = item.name } }
        let foods = judge(rows(win.cases, win.controls) { $0.name.isEmpty ? [] : [$0.name.lowercased()] }, cases: win.cases.count, controls: win.controls.count)
            .filter(\.verdict.isFlagged)
            // Schon über eine verdächtige Gruppe erklärt? Dann nicht doppelt zeigen.
            .filter { food in !groups.contains { g in g.verdict.isFlagged && items.contains { $0.name.lowercased() == food.key && $0.set.contains(g.key) } } }
            .map { row -> ComplaintRow in
                var r = row
                r.name = labels[row.key] ?? row.key
                r.kind = kind
                return r
            }
        let ready = win.cases.count >= minCases && win.controls.count >= minControls
        return ComplaintKindResult(kind: kind, rare: ready && isGood ? rarely(groups, typical: typical) : [], cases: win.cases.count, controls: win.controls.count, blind: win.blind, rows: groups, foods: foods,
                                   caseDays: win.cases.map(\.day), controlDays: win.controls.map(\.day))
    }

    /// Reihenfolge wie in JavaScript (nach UTF-16-Einheiten), damit Web und App gleich sortieren.
    private static func codeUnitsLess(_ a: String, _ b: String) -> Bool { a.utf16.lexicographicallyPrecedes(b.utf16) }

    /// Alle Beschwerden und guten Tage, dazu Verdächtige, fast täglich Gegessenes und bisher Unauffälliges.
    public static func analyze(_ entries: [FoodEntry], _ complaints: [Complaint], now: Date = Date()) -> ComplaintAnalysis {
        var out = ComplaintAnalysis()
        out.items = annotate(entries)
        let count = Dictionary(complaints.map { ($0.kind, 1) }, uniquingKeysWith: +)
        let results = count.sorted { $0.value != $1.value ? $0.value > $1.value : codeUnitsLess($0.key, $1.key) }
            .map { analyzeKind(out.items, complaints, kind: $0.key, now: now) }
        out.kinds = results.filter { !catalog.isGood($0.kind) }
        out.good = results.filter { catalog.isGood($0.kind) }
        let ready = out.kinds.filter(\.ready)
        func ordered(_ rows: [ComplaintRow]) -> [ComplaintRow] {
            rows.enumerated().sorted { x, y in
                if x.element.verdict != y.element.verdict { return x.element.verdict == .strong }
                if abs(x.element.p - y.element.p) > 1e-9 { return x.element.p < y.element.p }
                if x.element.a != y.element.a { return x.element.a > y.element.a }
                return x.offset < y.offset
            }.map(\.element)
        }
        out.suspects = ordered(ready.flatMap { $0.rows.filter(\.verdict.isFlagged) })
        out.foods = ordered(ready.flatMap(\.foods))
        out.daily = ready.flatMap { k in k.rows.filter { $0.verdict == .daily && catalog.kind(k.kind).typical.contains($0.key) } }
        out.calm = ready.isEmpty ? [] : catalog.triggers.filter { t in
            !t.isPattern && ready.allSatisfy { k in k.rows.first { $0.key == t.key }?.verdict == .ok }
        }.map(\.key)
        return out
    }

    // MARK: Rückblick auf eine einzelne Beschwerde

    private static let meals = [("breakfast", 240, 660), ("lunch", 660, 1020), ("dinner", 1020, 1440)]

    /// Alles, was am Tag der Beschwerde, gestern und vorgestern gegessen wurde – mit fehlenden Mahlzeiten.
    public static func lookback(_ items: [ComplaintItem], _ complaint: Complaint, days: Int = 3) -> [ComplaintDay] {
        let span = catalog.kind(complaint.kind).hours * hour
        return (0..<days).map { ago in
            let key = DayKey.addDays(complaint.date, -ago)
            let eaten = items.filter { $0.day == key && $0.time <= complaint.time }
            let missing = meals.filter { _, from, to in
                at(key, from) < complaint.time.addingTimeInterval(-hour)
                    && !eaten.contains { (from..<to).contains(minuteOfDay($0.time)) }
            }.map(\.0)
            return ComplaintDay(key: key, ago: ago, missing: missing, eaten: eaten.reversed().map {
                let gap = complaint.time.timeIntervalSince($0.time)
                return .init(item: $0, hours: gap / hour, inWindow: gap < span)
            })
        }
    }

    /// Was kommt bei DIESER Beschwerde am ehesten infrage? Eigene Auffälligkeiten zuerst, dann allgemein bekannte
    /// Auslöser. Was bei der Person bisher unauffällig war, erscheint nicht.
    public static func likely(_ analysis: ComplaintAnalysis, _ complaint: Complaint, limit: Int = 4) -> [ComplaintLikely] {
        let info = catalog.kind(complaint.kind)
        let eaten = analysis.items.filter { $0.time <= complaint.time && $0.time > complaint.time.addingTimeInterval(-info.hours * hour) }
        guard let own = analysis.kinds.first(where: { $0.kind == complaint.kind }) else { return [] }
        var out: [ComplaintLikely] = []
        for key in Set(eaten.flatMap(\.set)) {
            let row = own.rows.first { $0.key == key }
            let typical = info.typical.contains(key)
            let verdict = row?.verdict ?? .early
            if verdict == .ok { continue }
            let share = own.cases >= 2 && (row?.a ?? 0) >= 2 ? Double(row?.a ?? 0) / Double(own.cases) : 0
            if !typical, !verdict.isFlagged, share < 0.8 { continue }
            let score = verdict == .strong ? 100 : verdict == .suspect ? 70 : (typical ? 30 : 0) + 12 * share
            let hits = eaten.filter { $0.set.contains(key) }
            guard let last = hits.last else { continue }
            var names: [String] = []
            for n in hits.map(\.name) where !names.contains(n) { names.append(n) }
            out.append(ComplaintLikely(key: key, verdict: verdict, typical: typical, score: score, hours: complaint.time.timeIntervalSince(last.time) / hour,
                                       foods: Array(names.prefix(3)), before: row?.a ?? 0, cases: own.cases, row: row))
        }
        return Array(out.sorted {
            if abs($0.score - $1.score) > 1e-9 { return $0.score > $1.score }
            if abs($0.hours - $1.hours) > 1e-9 { return $0.hours < $1.hours }
            return $0.key < $1.key
        }.prefix(limit))
    }

    /// Vorgeschlagene Namen zum Nachtragen: zuletzt und oft Gegessenes.
    public static func frequentFoods(_ entries: [FoodEntry], limit: Int = 8) -> [String] {
        var map: [String: (name: String, n: Int, last: Date, order: Int)] = [:]
        for e in entries.enumerated().sorted(by: { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }).map(\.element) {
            let name = foodName(e)
            if name.isEmpty { continue }
            let known = map[name.lowercased()]
            map[name.lowercased()] = (name, (known?.n ?? 0) + 1, e.time, known?.order ?? map.count)
        }
        return map.values.sorted {
            if $0.n != $1.n { return $0.n > $1.n }
            if $0.last != $1.last { return $0.last > $1.last }
            return $0.order < $1.order
        }.prefix(limit).map(\.name)
    }

    // MARK: Umstände, Häufigkeit, Schlaf

    public struct CircumstanceCount: Sendable { public let key: String; public let label: String; public let n: Int; public let of: Int }

    /// Wie oft Stress, wenig Schlaf usw. bei dieser Beschwerde mit angegeben wurden.
    public static func circumstances(_ complaints: [Complaint], kind: String) -> [CircumstanceCount] {
        let list = complaints.filter { $0.kind == kind }
        var found: [CircumstanceCount] = []
        for c in catalog.reasons(for: kind) {
            let n = list.filter { $0.around.contains(c.key) }.count
            if n >= 2, Double(n) / Double(list.count) >= 0.4 { found.append(CircumstanceCount(key: c.key, label: c.label, n: n, of: list.count)) }
        }
        // Gleich häufige bleiben in der Reihenfolge des Katalogs.
        return found.enumerated().sorted { x, y in x.element.n != y.element.n ? x.element.n > y.element.n : x.offset < y.offset }.map(\.element)
    }

    /// Tage mit dieser Beschwerde in den letzten `days` Tagen (heute eingeschlossen).
    public static func daysWith(_ complaints: [Complaint], kind: String, today: String, days: Int) -> Int {
        let from = DayKey.addDays(today, -days)
        return Set(complaints.filter { $0.kind == kind && $0.date <= today && $0.date > from }.map(\.date)).count
    }

    private static func mean(_ v: [Double]) -> Double { v.reduce(0, +) / Double(v.count) }

    /// `clear` nur bei mindestens `least` Unterschied und doppeltem Standardfehler.
    private static func compareMeans(_ a: [Double], _ b: [Double], least: Double) -> ComplaintMeans? {
        guard a.count >= 3, b.count >= 5 else { return nil }
        func variance(_ v: [Double]) -> Double { let m = mean(v); return v.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(v.count - 1) }
        let diff = abs(mean(a) - mean(b))
        let error = (variance(a) / Double(a.count) + variance(b) / Double(b.count)).squareRoot()
        return ComplaintMeans(with: mean(a), without: mean(b), clear: diff >= least && diff >= 2 * error)
    }

    /// Schlaf in der Nacht vor Beschwerde-Tagen gegen beschwerdefreie Tage (Minuten je Aufwachtag).
    public static func sleepBefore(_ result: ComplaintKindResult, sleep: [String: Double]) -> ComplaintMeans? {
        compareMeans(result.caseDays.compactMap { sleep[$0] }, result.controlDays.compactMap { sleep[$0] }, least: 30)
            .map { ComplaintMeans(with: $0.with, without: $0.without, clear: $0.clear && $0.with < $0.without) }
    }

    // MARK: Gute Tage: Schlaf und Bewegung

    /// Gute Tage gegen alle anderen Tage ab vier Wochen vor dem ersten Eintrag. Schlaf zählt aus der Nacht davor, Schritte
    /// vom Vortag: Am guten Tag selbst könnte viel Bewegung auch die Folge sein.
    public static func goodBody(_ complaints: [Complaint], kind: String, values: BodyValues, today: String) -> (sleep: ComplaintMeans?, steps: ComplaintMeans?) {
        let days = Set(complaints.filter { $0.kind == kind && $0.date <= today }.map(\.date))
        guard let first = days.min() else { return (nil, nil) }
        let all = DayKey.keys(from: DayKey.addDays(first, -28), to: today)
        let good = all.filter(days.contains), other = all.filter { !days.contains($0) }
        func steps(_ list: [String]) -> [Double] { list.compactMap { values.steps[DayKey.addDays($0, -1)] } }
        // Bei „Gut geschlafen“ wäre längerer Schlaf keine Erklärung.
        let sleep = kind == "gutschlaf" ? nil : compareMeans(good.compactMap { values.sleep[$0] }, other.compactMap { values.sleep[$0] }, least: 30)
        return (sleep, compareMeans(steps(good), steps(other), least: 1000))
    }

    /// Ein einzelner guter Tag: Schlaf davor und Schritte am Vortag neben dem eigenen Schnitt der vier Wochen davor.
    public static func goodDay(_ date: String, values: BodyValues) -> (sleep: GoodDayValue?, steps: GoodDayValue?) {
        func one(_ map: [String: Double], _ day: String) -> GoodDayValue? {
            let past = (1...28).compactMap { map[DayKey.addDays(day, -$0)] }
            guard let value = map[day], past.count >= 5 else { return nil }
            return GoodDayValue(value: value, usual: mean(past))
        }
        return (one(values.sleep, date), one(values.steps, DayKey.addDays(date, -1)))
    }

    /// Eigene Verdächtige, die im Zeitraum vor diesem guten Tag nicht gegessen wurden.
    public static func avoided(_ analysis: ComplaintAnalysis, _ entry: Complaint) -> [String] {
        let from = entry.time.addingTimeInterval(-catalog.kind(entry.kind).hours * hour)
        let eaten = analysis.items.filter { $0.time <= entry.time && $0.time > from }
        guard !eaten.isEmpty else { return [] }
        var out: [String] = []
        for key in analysis.suspects.map(\.key) where !out.contains(key) && !eaten.contains(where: { $0.set.contains(key) }) { out.append(key) }
        return Array(out.prefix(3))
    }

    // MARK: Weglass-Test

    /// Stand eines Weglass-Tests: 14 Tage ohne das Lebensmittel gegen die 14 Tage davor.
    public static func testState(_ test: FoodTest, _ items: [ComplaintItem], _ complaints: [Complaint], today: String) -> FoodTestState {
        let end = DayKey.addDays(test.start, testDays - 1)
        let from = DayKey.addDays(test.start, -testDays), to = DayKey.addDays(test.start, -1)
        let until = min(today, end)
        func sick(_ a: String, _ b: String) -> Int { Set(complaints.filter { $0.kind == test.kind && $0.date >= a && $0.date <= b }.map(\.date)).count }
        func logged(_ a: String, _ b: String) -> Int {
            Set(items.map(\.day).filter { $0 >= a && $0 <= b } + complaints.map(\.date).filter { $0 >= a && $0 <= b }).count
        }
        let slips = Set(items.filter { $0.day >= test.start && $0.day <= until && $0.set.contains(test.trigger) }.map(\.day)).sorted()
        let before = sick(from, to), during = sick(test.start, until)
        let finished = today > end
        let verdict: FoodTestState.Verdict
        if !finished { verdict = .running }
        else if slips.count > 3 { verdict = .broken }
        else if logged(from, to) < 7 || logged(test.start, until) < 7 { verdict = .gaps }
        else if before < 2 { verdict = .rare }
        else if during == 0 || (before >= 3 && Double(during) <= Double(before) / 2) { verdict = .better }
        else { verdict = .same }
        return FoodTestState(day: min(testDays, (DayKey.distance(from: test.start, to: today) ?? 0) + 1), finished: finished, slips: slips,
                             before: before, during: during, verdict: verdict)
    }

    /// Hinweis beim Eintragen: enthält etwas, das bei dieser Person schon auffällig war.
    public static func personalHints(_ entry: FoodEntry, _ analysis: ComplaintAnalysis) -> [String] {
        let set = Set(triggers(of: entry))
        return analysis.suspects.filter { set.contains($0.key) }.prefix(2).map {
            "\(catalog.short($0.key)): Bei dir folgte darauf an \($0.a) von \($0.with) Tagen „\(catalog.kind($0.kind).label)“, sonst an \($0.b) von \($0.without)."
        }
    }
}
