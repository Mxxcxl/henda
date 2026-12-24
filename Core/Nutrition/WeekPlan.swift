import Foundation

// Wochenplan: sieben Tage mit zwei oder drei Mahlzeiten, abgestimmt auf Körper, Blutwerte und Ziele,
// dazu der Nutzen im Alltag und eine Einkaufsliste. Vorschläge, keine Diät-Therapie.

public enum MealCountChoice: String, Codable, CaseIterable, Sendable, Identifiable {
    case auto, two, three

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .auto: return "Passend"
        case .two: return "2 Mahlzeiten"
        case .three: return "3 Mahlzeiten"
        }
    }
}

/// Wie viele Mahlzeiten, wann, warum – und was das im Alltag bringt.
public struct MealRhythm: Sendable, Equatable {
    public struct Slot: Sendable, Equatable, Identifiable {
        public let slot: MealSlot
        public let title: String
        /// Minuten nach Mitternacht.
        public let minutes: Double
        public let share: Double
        public var id: String { slot.rawValue }
    }

    public let mains: Int
    public let slots: [Slot]
    public let reason: String
    public let benefits: [String]
    /// Ehrlicher Hinweis, wenn die gewählte Zahl nicht zur Person passt.
    public let caution: String?

    public var title: String {
        let snack = slots.contains { $0.slot == .snack }
        return "\(mains) Mahlzeiten" + (snack ? " + Snack" : "")
    }

    public static func suggested(_ ctx: MealContext, focus: [MealFocus]) -> (mains: Int, reason: String) {
        let kinds = Set(focus.map(\.kind))
        func because(_ kind: MealFocus.Kind) -> String { focus.first { $0.kind == kind }?.because ?? "" }
        if kinds.contains(.weightGain) {
            return (3, "Dein Gewicht hat wenig Reserve (\(because(.weightGain))). Drei Mahlzeiten und ein Snack bringen genug Energie. Zwei wären zu wenig.")
        }
        if ctx.profile.conditions.contains(.diabetes) || (ctx.labs["hba1c"]?.value ?? 0) >= 6.5 {
            return (3, "Bei hohem Blutzucker ist ein gleichmäßiger Rhythmus sicherer. Mahlzeiten nur nach Rücksprache mit dem Arzt auslassen.")
        }
        if kinds.contains(.reflux) {
            return (3, "Bei \(because(.reflux)) sind kleinere Portionen besser als zwei große. Abends früh und leicht.")
        }
        if kinds.contains(.muscle) {
            return (3, "Für Muskeln hilft Eiweiß, das über den Tag verteilt ist.")
        }
        if let age = ctx.age, age >= 70 {
            return (3, "Ab 70 fällt es mit zwei Mahlzeiten schwer, genug Eiweiß zu essen.")
        }
        if kinds.contains(.weightLoss) {
            return (2, "Mit zwei größeren Mahlzeiten essen viele leichter etwas weniger. Entscheidend ist die Menge am Tag, nicht die Uhrzeit.")
        }
        return (3, "Drei Mahlzeiten passen für die meisten. Zwei gehen genauso, wenn du morgens keinen Hunger hast.")
    }

    public static func make(_ ctx: MealContext, focus: [MealFocus], choice: MealCountChoice) -> MealRhythm {
        let kinds = Set(focus.map(\.kind))
        let hint = suggested(ctx, focus: focus)
        let mains = choice == .auto ? hint.mains : choice == .two ? 2 : 3
        let early = kinds.contains(.reflux) || kinds.contains(.sleepApnea)
        var caution: String?
        if mains == 2 && hint.mains == 3 && (kinds.contains(.weightGain) || kinds.contains(.reflux) || ctx.profile.conditions.contains(.diabetes) || (ctx.labs["hba1c"]?.value ?? 0) >= 6.5) {
            caution = "Für dich passen drei besser. " + hint.reason
        }
        let slots: [Slot]
        let benefits: [String]
        if mains == 2 {
            slots = [
                Slot(slot: .lunch, title: "Erste Mahlzeit", minutes: 11 * 60, share: 0.47),
                Slot(slot: .snack, title: "Snack", minutes: 14 * 60 + 30, share: 0.13),
                Slot(slot: .dinner, title: "Zweite Mahlzeit", minutes: (early ? 17 : 17.5) * 60, share: 0.40),
            ]
            benefits = ["Einmal weniger kochen, abspülen und überlegen", "Größere Portionen: du wirst richtig satt", "Abends früh fertig: ruhigere Nacht, weniger Naschen"]
        } else {
            let gain = kinds.contains(.weightGain)
            slots = [
                Slot(slot: .breakfast, title: "Frühstück", minutes: 8 * 60, share: gain ? 0.27 : 0.25),
                Slot(slot: .lunch, title: "Mittagessen", minutes: 12.5 * 60, share: early ? 0.43 : gain ? 0.32 : 0.35),
                Slot(slot: .snack, title: "Snack", minutes: 15.5 * 60, share: gain ? 0.13 : 0.10),
                Slot(slot: .dinner, title: "Abendessen", minutes: (early ? 17.5 : 18.5) * 60, share: early ? 0.22 : gain ? 0.28 : 0.30),
            ]
            benefits = gain
                ? ["Energie über den ganzen Tag, weniger Schwindel und Müdigkeit", "Eiweiß alle paar Stunden: Muskeln bleiben erhalten", "Kleinere Portionen sind leichter zu schaffen"]
                : ["Gleichmäßige Energie, kein Loch am Nachmittag", "Weniger Heißhunger am Abend", early ? "Leichtes, frühes Abendessen: weniger Sodbrennen im Bett" : "Eiweiß gut verteilt: gut für die Muskeln"]
        }
        return MealRhythm(mains: mains, slots: slots, reason: mains == hint.mains ? hint.reason : "Von dir gewählt.", benefits: benefits, caution: caution)
    }
}

/// Nutzen einer Mahlzeit im Alltag.
public struct MealBenefit: Sendable, Equatable, Identifiable {
    public let symbol: String
    public let text: String
    public var id: String { text }
}

public struct WeekDay: Sendable, Identifiable {
    public let dayKey: String
    public let meals: [PlannedMeal]
    public var id: String { dayKey }
    public var kcal: Double { meals.reduce(0) { $0 + $1.kcal } }
    public var protein: Double { meals.reduce(0) { $0 + $1.protein } }
    public var fiber: Double { meals.reduce(0) { $0 + $1.fiber } }
}

public struct WeekPlan: Sendable {
    public let days: [WeekDay]
    public let rhythm: MealRhythm
    public let focus: [MealFocus]
    public let targetKcal: Double
    public let kcalNote: String
    public let excludedCount: Int

    public func day(_ key: String) -> WeekDay? { days.first { $0.dayKey == key } }
}

public enum WeekPlanner {
    /// Montag der Woche, in der `day` liegt.
    public static func monday(of day: String) -> String {
        guard let date = DayKey.date(from: day) else { return day }
        let weekday = Calendar.current.component(.weekday, from: date)
        return DayKey.addDays(day, -((weekday + 5) % 7))
    }

    public static func overrideKey(_ day: String, _ slot: MealSlot) -> String { "\(day)|\(slot.rawValue)" }

    /// Fester Zufall je Tag, Mahlzeit und Gericht (0…1), damit der Plan stabil bleibt, aber jede Woche anders ist.
    static func jitter(_ parts: String...) -> Double {
        var h: UInt64 = 14695981039346656037
        for b in parts.joined(separator: "#").utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return Double((h >> 17) % 1000) / 1000
    }

    public static func plan(_ context: MealContext, from first: String, choice: MealCountChoice = .auto, overrides: [String: String] = [:],
                            recipes: [Recipe] = RecipeBook.all) -> WeekPlan {
        // Der Plan soll sich nicht mit jeder Trainingseinheit ändern.
        var ctx = context
        ctx.strainToday = nil
        let focus = MealPlanner.focus(ctx)
        let kinds = Set(focus.map(\.kind))
        let target = MealPlanner.targetKcal(ctx, focus: focus)
        let rhythm = MealRhythm.make(ctx, focus: focus, choice: choice)
        let likes = MealPlanner.words(ctx.profile.foodLikes)
        let (allowed, excluded) = MealPlanner.allowedRecipes(ctx, kinds: kinds, recipes: recipes)

        var used: [String: Int] = [:], fish = 0, meat = 0
        var yesterday = Set<String>()
        var days: [WeekDay] = []
        for index in 0..<7 {
            let key = DayKey.addDays(first, index)
            var meals: [PlannedMeal] = []
            var today = Set<String>()
            var lastSource: ProteinSource?
            for slot in rhythm.slots {
                let main = slot.slot == .lunch || slot.slot == .dinner
                var best: (recipe: Recipe, score: Double, reasons: [String])?
                let wanted = overrides[overrideKey(key, slot.slot)]
                for r in allowed where r.slots.contains(slot.slot) && !today.contains(r.id) {
                    let base = MealPlanner.score(r, slot: slot.slot, kinds: kinds, focus: focus, likes: likes, ctx: ctx)
                    var s = base.score + jitter(key, slot.slot.rawValue, r.id) * 1.4
                    s -= Double(used[r.id] ?? 0) * (main ? 5 : 1.6)
                    if yesterday.contains(r.id) { s -= main ? 6 : 2 }
                    if main {
                        if r.source == lastSource, r.source != .vegan, r.source != .vegetarian { s -= 2 }
                        if r.source == .fish { s += fish >= 3 ? -3 : (fish < 2 && index >= 3) ? 1.5 : 0 }
                        if r.source == .redMeat || r.source == .pork { s -= meat >= 2 ? 4 : 0.6 }
                    }
                    if r.id == wanted { s = 1000 }
                    if best == nil || s > best!.score { best = (r, s, base.reasons) }
                }
                guard let pick = best else { continue }
                today.insert(pick.recipe.id)
                used[pick.recipe.id, default: 0] += 1
                if main {
                    lastSource = pick.recipe.source
                    if pick.recipe.source == .fish { fish += 1 }
                    if pick.recipe.source == .redMeat || pick.recipe.source == .pork { meat += 1 }
                }
                meals.append(PlannedMeal(slot: slot.slot, recipe: pick.recipe, portion: portion(pick.recipe, kcal: target.kcal * slot.share, rhythm: rhythm, kinds: kinds),
                                         reasons: pick.reasons, score: pick.score))
            }
            yesterday = today
            days.append(WeekDay(dayKey: key, meals: meals))
        }
        return WeekPlan(days: days, rhythm: rhythm, focus: focus, targetKcal: target.kcal, kcalNote: target.note, excludedCount: excluded)
    }

    static func portion(_ r: Recipe, kcal: Double, rhythm: MealRhythm, kinds: Set<MealFocus.Kind>) -> Double {
        let top = rhythm.mains == 2 || kinds.contains(.weightGain) ? 2.0 : 1.5
        return (Stats.clamp(kcal / r.kcal, 0.75, top) * 4).rounded() / 4
    }

    /// Andere Gerichte für dieselbe Mahlzeit, beste zuerst.
    public static func alternatives(_ context: MealContext, slot: MealSlot, except: Set<String>, limit: Int = 8, recipes: [Recipe] = RecipeBook.all) -> [Recipe] {
        var ctx = context
        ctx.strainToday = nil
        let focus = MealPlanner.focus(ctx)
        let kinds = Set(focus.map(\.kind))
        let likes = MealPlanner.words(ctx.profile.foodLikes)
        var scored: [(recipe: Recipe, score: Double)] = []
        for r in MealPlanner.allowedRecipes(ctx, kinds: kinds, recipes: recipes).allowed where r.slots.contains(slot) && !except.contains(r.id) {
            scored.append((r, MealPlanner.score(r, slot: slot, kinds: kinds, focus: focus, likes: likes, ctx: ctx).score))
        }
        scored.sort { a, b in a.score == b.score ? a.recipe.id < b.recipe.id : a.score > b.score }
        return scored.prefix(limit).map(\.recipe)
    }

    private static let cookAhead = ["dal", "curry", "chili", "bolognese", "suppe", "eintopf", "minestrone", "auflauf", "overnight", "pudding", "bulgur", "linsensalat", "quinoa-bohnen"]

    /// Was die Mahlzeit im Alltag bringt – höchstens drei Punkte, zuerst die für diese Person wichtigen.
    public static func benefits(_ meal: PlannedMeal, kinds: Set<MealFocus.Kind>) -> [MealBenefit] {
        let r = meal.recipe
        var out: [(Double, MealBenefit)] = []
        func add(_ weight: Double, _ symbol: String, _ text: String) { out.append((weight, MealBenefit(symbol: symbol, text: text))) }
        let main = meal.slot != .snack
        if meal.protein >= (main ? 28 : 12) {
            let wanted = kinds.contains(.muscle) || kinds.contains(.weightGain) || kinds.contains(.weightLoss)
            add(wanted ? 3 : 2, "dumbbell.fill", "\(BodyFormat.de(meal.protein, 0)) g Eiweiß: hält lange satt und erhält die Muskeln")
        }
        if r.tags.contains(.lowGI) || r.fiber >= 9 {
            add(kinds.contains(.sugar) ? 3 : 1.8, "bolt.fill", "Blutzucker steigt langsam: weniger müde nach dem Essen")
        }
        if r.tags.contains(.omega3) {
            add(kinds.contains(.ldl) || kinds.contains(.triglycerides) || kinds.contains(.omega3Gene) ? 2.9 : 1.6, "heart.fill", "Omega-3: gut für Herz und Blutfette")
        }
        if r.tags.contains(.ironRich) {
            add(kinds.contains(.ironLow) ? 3 : 1.2, "drop.fill", r.tags.contains(.vitC) ? "Eisen mit Vitamin C: so kommt mehr davon im Blut an" : "Liefert Eisen für die Blutbildung")
        }
        if r.salt <= 1.0 && main && (kinds.contains(.bloodPressure) || kinds.contains(.kidney)) {
            add(2.6, "gauge.with.dots.needle.33percent", "Wenig Salz: entlastet Blutdruck und Nieren")
        }
        if meal.slot == .dinner && r.fat <= 16 && meal.kcal <= 650 {
            add(kinds.contains(.reflux) || kinds.contains(.sleepApnea) ? 3 : 1.7, "moon.fill", "Leicht am Abend: liegt nachts nicht schwer im Magen")
        }
        if r.minutes <= 10 {
            add(1.9, "stopwatch.fill", "In \(r.minutes) Minuten fertig")
        } else if cookAhead.contains(where: { r.id.contains($0) || r.name.lowercased().contains($0) }) {
            add(2.0, "takeoutbag.and.cup.and.straw.fill", "Gut zum Vorkochen: morgen nur noch aufwärmen")
        }
        if r.tags.contains(.vitD) { add(kinds.contains(.vitaminD) ? 2.4 : 0.8, "sun.max.fill", "Enthält Vitamin D für Knochen und Muskeln") }
        if r.fiber >= 7 && !out.contains(where: { $0.1.symbol == "bolt.fill" }) { add(1.4, "leaf.fill", "\(BodyFormat.de(meal.fiber, 0)) g Ballaststoffe: gut für den Darm") }
        if out.isEmpty { add(1, "sparkles", main ? "Ausgewogen und schnell gemacht" : "Kleiner Schub zwischendurch") }
        let order = out.indices.sorted { a, b in out[a].0 == out[b].0 ? a < b : out[a].0 > out[b].0 }
        return order.prefix(3).map { out[$0].1 }
    }

    // MARK: Einkaufsliste

    public struct ShoppingItem: Sendable, Equatable, Identifiable {
        public let name: String
        public let amount: String
        public let picture: String?
        public var id: String { name }
    }

    /// „150 g Skyr“ → (150, "g", "Skyr"). Ohne Menge: (nil, "", Text).
    static func parse(_ text: String) -> (amount: Double?, unit: String, name: String) {
        var rest = text.trimmingCharacters(in: .whitespaces)
        var amount: Double?
        let fractions: [Character: Double] = ["½": 0.5, "¼": 0.25, "¾": 0.75]
        if let f = rest.first.flatMap({ fractions[$0] }) {
            amount = f
            rest.removeFirst()
        } else {
            let digits = rest.prefix { $0.isNumber || $0 == "," || $0 == "." }
            if !digits.isEmpty, let v = Double(digits.replacingOccurrences(of: ",", with: ".")) {
                amount = v
                rest = String(rest.dropFirst(digits.count))
                if let f = rest.first.flatMap({ fractions[$0] }) { amount = v + f; rest.removeFirst() }
            }
        }
        rest = rest.trimmingCharacters(in: .whitespaces)
        guard amount != nil else { return (nil, "", text.trimmingCharacters(in: .whitespaces)) }
        for unit in ["kg", "g", "ml", "l", "EL", "TL", "Scheiben", "Scheibe", "Zehen", "Zehe", "Dose", "Handvoll"] where rest.hasPrefix(unit + " ") {
            return (amount, unit == "Scheiben" ? "Scheibe" : unit == "Zehen" ? "Zehe" : unit, String(rest.dropFirst(unit.count + 1)))
        }
        return (amount, "", rest)
    }

    /// Alles, was für die Tage gebraucht wird, zusammengezählt.
    public static func shopping(_ days: [WeekDay]) -> [ShoppingItem] {
        var sums: [String: [String: Double]] = [:]
        var loose: [String: Int] = [:]
        for meal in days.flatMap(\.meals) {
            for line in meal.recipe.ingredients {
                let p = parse(line)
                var name = p.name
                for word in ["kleiner ", "kleine ", "großer ", "große ", "etwas ", "wenig "] where name.hasPrefix(word) { name = String(name.dropFirst(word.count)) }
                name = name.replacingOccurrences(of: #"\s*\(.*$"#, with: "", options: .regularExpression)
                let plural = ["Tomaten": "Tomate", "Eier": "Ei", "Möhren": "Möhre", "Kartoffeln": "Kartoffel"]
                if p.unit.isEmpty, let one = plural[name] { name = one }
                if let amount = p.amount { sums[name, default: [:]][p.unit, default: 0] += amount * meal.portion } else { loose[name, default: 0] += 1 }
            }
        }
        func text(_ value: Double, _ unit: String) -> String {
            if unit == "g" && value >= 1000 { return "\(BodyFormat.compact((value / 100).rounded() / 10)) kg" }
            if unit == "ml" && value >= 1000 { return "\(BodyFormat.compact((value / 100).rounded() / 10)) l" }
            let v = unit == "g" || unit == "ml" ? (value / 10).rounded(.up) * 10 : value.rounded(.up)
            return unit.isEmpty ? "\(BodyFormat.compact(v))×" : "\(BodyFormat.compact(v)) \(unit)"
        }
        let names = Set(sums.keys).union(loose.keys)
        return names.map { name in
            let parts = (sums[name] ?? [:]).sorted { $0.key < $1.key }.map { text($0.value, $0.key) }
            return ShoppingItem(name: name, amount: parts.joined(separator: " + "), picture: DishArt.picture(for: name))
        }.sorted { a, b in
            if a.amount.isEmpty != b.amount.isEmpty { return b.amount.isEmpty }
            return a.name.localizedCompare(b.name) == .orderedAscending
        }
    }
}

extension BodyEntry {
    /// Gewichtsverlust in Prozent: neuestes Gewicht gegen den Schnitt vor 4 bis 8 Monaten (nil ohne genug Daten).
    public static func lossPercent(_ entries: [BodyEntry], today: String = DayKey.today()) -> Double? {
        let weights = entries.filter { $0.weight != nil }.sorted { $0.date < $1.date }
        guard let last = weights.last, let now = last.weight, last.date >= DayKey.addDays(today, -60) else { return nil }
        let from = DayKey.addDays(last.date, -245), to = DayKey.addDays(last.date, -120)
        let old = weights.filter { $0.date >= from && $0.date <= to }.compactMap(\.weight)
        guard !old.isEmpty else { return nil }
        let before = Stats.mean(old)
        return before > 0 ? (before - now) / before * 100 : nil
    }
}
