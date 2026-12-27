import Foundation

// Ernährung: einfache Einträge (Name, kcal, Makros, Markierungen), Tagesziele
// aus Grundumsatz und Ziel, Gen-Hinweise und Open-Food-Facts-Daten (frei, ohne
// Schlüssel). Richtwerte, keine Laboranalyse.

public enum FoodTag: String, Codable, CaseIterable, Sendable {
    case dairy, fish, alcohol, caffeine, sugar, wholegrain, vegetables

    public func label(_ lang: PulseLanguage) -> String {
        let de = lang == .de
        switch self {
        case .dairy: return de ? "Milch" : "Dairy"
        case .fish: return de ? "Fisch" : "Fish"
        case .alcohol: return "Alkohol"
        case .caffeine: return de ? "Koffein" : "Caffeine"
        case .sugar: return de ? "Zucker" : "Sugar"
        case .wholegrain: return de ? "Vollkorn" : "Wholegrain"
        case .vegetables: return de ? "Gemüse" : "Veggies"
        }
    }
}

public struct FoodEntry: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    public var date: String
    public var time: Date
    public var name: String
    public var grams: Double?
    public var kcal: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double
    public var fiber: Double?
    public var tags: Set<FoodTag>
    /// Von Hand festgelegte Auslöser (Beschwerden-Tagebuch). `nil` = Henda erkennt sie am Namen.
    public var triggers: [String]?

    public init(id: String = UUID().uuidString, date: String, time: Date, name: String, grams: Double? = nil,
                kcal: Double, protein: Double, carbs: Double, fat: Double, fiber: Double? = nil, tags: Set<FoodTag> = [],
                triggers: [String]? = nil) {
        self.id = id
        self.date = date
        self.time = time
        self.name = name
        self.grams = grams
        self.kcal = kcal
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.fiber = fiber
        self.tags = tags
        self.triggers = triggers
    }
}

public struct FoodProduct: Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var brand: String?
    public var kcal100: Double
    public var protein100: Double
    public var carbs100: Double
    public var fat100: Double
    public var fiber100: Double?
    public var servingGrams: Double?
    public var tags: Set<FoodTag>

    public init(id: String, name: String, brand: String? = nil, kcal100: Double, protein100: Double, carbs100: Double, fat100: Double,
                fiber100: Double? = nil, servingGrams: Double? = nil, tags: Set<FoodTag> = []) {
        self.id = id
        self.name = name
        self.brand = brand
        self.kcal100 = kcal100
        self.protein100 = protein100
        self.carbs100 = carbs100
        self.fat100 = fat100
        self.fiber100 = fiber100
        self.servingGrams = servingGrams
        self.tags = tags
    }

    public func entry(grams: Double, date: String, time: Date) -> FoodEntry {
        let f = grams / 100
        return FoodEntry(date: date, time: time, name: brand.map { "\(name) (\($0))" } ?? name, grams: grams,
                         kcal: kcal100 * f, protein: protein100 * f, carbs: carbs100 * f, fat: fat100 * f,
                         fiber: fiber100.map { $0 * f }, tags: tags)
    }
}

public struct NutritionFile: Codable, Sendable {
    public var entries: [FoodEntry]

    public init(entries: [FoodEntry] = []) {
        self.entries = entries
    }
}

public struct NutritionTotals: Sendable, Equatable {
    public var kcal = 0.0
    public var protein = 0.0
    public var carbs = 0.0
    public var fat = 0.0
    public var fiber = 0.0

    public init() {}
}

public struct NutritionTargets: Sendable {
    public let kcal: Double
    public let proteinLow: Double
    public let proteinHigh: Double
    public let fiber: Double
    public let reason: String
}

public enum NutritionMath {
    public static func totals(_ entries: [FoodEntry]) -> NutritionTotals {
        var t = NutritionTotals()
        for e in entries {
            t.kcal += e.kcal
            t.protein += e.protein
            t.carbs += e.carbs
            t.fat += e.fat
            t.fiber += e.fiber ?? 0
        }
        return t
    }

    /// Ziele: bei niedrigem BMI Erhaltung + 250 kcal (zunehmen), sonst Erhaltung.
    public static func targets(energy: EnergyEstimate, bmi: Double?) -> NutritionTargets {
        let lean = (bmi ?? 22) < 20
        return NutritionTargets(kcal: lean ? energy.gain : energy.tdee,
                                proteinLow: energy.proteinLow, proteinHigh: energy.proteinHigh, fiber: 30,
                                reason: lean ? "Ziel: leicht über Erhaltung, weil dein BMI unter 20 liegt." : "Ziel: Erhaltung.")
    }

    /// Fisch-Mahlzeiten der letzten 7 Tage bis `today`.
    public static func fishMeals(_ entries: [FoodEntry], today: String) -> Int {
        let start = DayKey.addDays(today, -6)
        let days = Set(entries.filter { $0.tags.contains(.fish) && $0.date >= start && $0.date <= today }.map(\.date))
        return days.count
    }

    /// Schnellwahl mit üblichen Richtwerten.
    public static let presets: [FoodProduct] = [
        FoodProduct(id: "p-coffee", name: "Kaffee", kcal100: 2, protein100: 0.1, carbs100: 0, fat100: 0, servingGrams: 200, tags: [.caffeine]),
        FoodProduct(id: "p-latte", name: "Milchkaffee", kcal100: 40, protein100: 2.2, carbs100: 3.2, fat100: 2, servingGrams: 250, tags: [.caffeine, .dairy]),
        FoodProduct(id: "p-egg", name: "Ei", kcal100: 155, protein100: 13, carbs100: 1.1, fat100: 11, servingGrams: 60),
        FoodProduct(id: "p-oats", name: "Haferflocken", kcal100: 372, protein100: 13.5, carbs100: 59, fat100: 7, fiber100: 10, servingGrams: 60, tags: [.wholegrain]),
        FoodProduct(id: "p-skyr", name: "Skyr", kcal100: 63, protein100: 11, carbs100: 4, fat100: 0.2, servingGrams: 150, tags: [.dairy]),
        FoodProduct(id: "p-banana", name: "Banane", kcal100: 89, protein100: 1.1, carbs100: 23, fat100: 0.3, fiber100: 2.6, servingGrams: 120),
        FoodProduct(id: "p-salmon", name: "Lachs", kcal100: 208, protein100: 20, carbs100: 0, fat100: 13, servingGrams: 125, tags: [.fish]),
        FoodProduct(id: "p-chicken", name: "Hähnchenbrust", kcal100: 165, protein100: 31, carbs100: 0, fat100: 3.6, servingGrams: 150),
        FoodProduct(id: "p-rice", name: "Reis (gekocht)", kcal100: 130, protein100: 2.7, carbs100: 28, fat100: 0.3, servingGrams: 200),
        FoodProduct(id: "p-lentils", name: "Linsen (gekocht)", kcal100: 116, protein100: 9, carbs100: 20, fat100: 0.4, fiber100: 8, servingGrams: 200),
        FoodProduct(id: "p-salad", name: "Gemüse / Salat", kcal100: 25, protein100: 1.5, carbs100: 4, fat100: 0.3, fiber100: 2.5, servingGrams: 200, tags: [.vegetables]),
        FoodProduct(id: "p-nuts", name: "Nüsse", kcal100: 620, protein100: 18, carbs100: 13, fat100: 54, fiber100: 7, servingGrams: 30),
        FoodProduct(id: "p-shake", name: "Proteinshake (Milch)", kcal100: 75, protein100: 9, carbs100: 5, fat100: 1.5, servingGrams: 330, tags: [.dairy]),
        FoodProduct(id: "p-beer", name: "Bier", kcal100: 43, protein100: 0.5, carbs100: 3.6, fat100: 0, servingGrams: 500, tags: [.alcohol]),
        FoodProduct(id: "p-wine", name: "Wein", kcal100: 83, protein100: 0.1, carbs100: 2.6, fat100: 0, servingGrams: 200, tags: [.alcohol]),
    ]
}

// MARK: - Gen-Hinweise beim Eintragen

public enum GeneFoodHints {
    /// `caffeineCutoff`: Uhrzeit (Minuten nach Mitternacht), ab der Koffein den Schlaf stört.
    public static func hints(for entry: FoodEntry, profile: GeneProfile, caffeineCutoff: Double?, fishThisWeek: Int) -> [String] {
        var out: [String] = []
        if entry.tags.contains(.alcohol) {
            out.append(profile.alcoholFlush
                       ? "ALDH2: Alkohol ist für dich besonders schädlich – schon kleine Mengen erhöhen das Krebsrisiko."
                       : "Alkohol dämpft heute Nacht deinen Puls-Abfall und die HRV.")
        }
        if entry.tags.contains(.caffeine), let cutoff = caffeineCutoff {
            let c = Calendar.current.dateComponents([.hour, .minute], from: entry.time)
            let minutes = Double((c.hour ?? 0) * 60 + (c.minute ?? 0))
            if minutes > cutoff {
                let gene = profile.caffeine == .slow ? " (CYP1A2: langsamer Abbau)" : ""
                out.append("Nach deinem Koffein-Stopp um \(BodyFormat.clock(cutoff))\(gene) – kann Tiefschlaf kosten. Journal: „Koffein spät“ gesetzt.")
            }
        }
        if entry.tags.contains(.dairy), profile.lactose == .maybeIntolerant {
            out.append("LCT: Laktose evtl. schlecht vertragen. Trag abends ein, ob du einen Blähbauch hattest – das Milch-Experiment wertet es aus.")
        }
        if entry.tags.contains(.fish), (profile.omega3Conversion ?? 0) >= 1 {
            out.append("FADS1: Fisch zählt für dich doppelt. Diese Woche \(fishThisWeek)/2.")
        }
        if entry.tags.contains(.sugar), (profile.apoa5Copies ?? 0) >= 1 || (profile.diabetesCopies ?? 0) >= 1 {
            out.append("Zucker wirkt bei deinen Genen (APOA5/TCF7L2) stärker – 10 Minuten gehen danach hilft.")
        }
        return out
    }
}

// MARK: - Open Food Facts

public enum OpenFoodFacts {
    public static func productURL(barcode: String) -> URL? {
        let digits = barcode.filter(\.isNumber)
        guard digits.count >= 6 else { return nil }
        return URL(string: "https://world.openfoodfacts.org/api/v2/product/\(digits).json?fields=code,product_name,product_name_de,brands,nutriments,serving_quantity,categories_tags")
    }

    public static func searchURL(_ query: String) -> URL? {
        var c = URLComponents(string: "https://world.openfoodfacts.org/cgi/search.pl")
        c?.queryItems = [
            URLQueryItem(name: "search_terms", value: query),
            URLQueryItem(name: "search_simple", value: "1"),
            URLQueryItem(name: "action", value: "process"),
            URLQueryItem(name: "json", value: "1"),
            URLQueryItem(name: "page_size", value: "20"),
            URLQueryItem(name: "fields", value: "code,product_name,product_name_de,brands,nutriments,serving_quantity,categories_tags"),
        ]
        return c?.url
    }

    static func number(_ any: Any?) -> Double? {
        if let d = any as? Double { return d }
        if let i = any as? Int { return Double(i) }
        if let s = any as? String { return Double(s.replacingOccurrences(of: ",", with: ".")) }
        return nil
    }

    public static func product(from dict: [String: Any]) -> FoodProduct? {
        let name = (dict["product_name_de"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (dict["product_name"] as? String) ?? ""
        guard !name.isEmpty, let n = dict["nutriments"] as? [String: Any] else { return nil }
        let kcal = number(n["energy-kcal_100g"]) ?? number(n["energy_100g"]).map { $0 / 4.184 }
        guard let kcal else { return nil }
        let cats = (dict["categories_tags"] as? [String]) ?? []
        var tags: Set<FoodTag> = []
        if cats.contains(where: { $0.contains("dairies") || $0.contains("milks") || $0.contains("cheeses") || $0.contains("yogurts") }) { tags.insert(.dairy) }
        if cats.contains(where: { $0.contains("fishes") || $0.contains("seafood") }) { tags.insert(.fish) }
        if cats.contains(where: { $0.contains("alcoholic-beverages") || $0.contains("beers") || $0.contains("wines") }) { tags.insert(.alcohol) }
        if cats.contains(where: { $0.contains("coffees") || $0.contains("energy-drinks") }) { tags.insert(.caffeine) }
        if (number(n["sugars_100g"]) ?? 0) >= 22.5 { tags.insert(.sugar) }
        let brand = (dict["brands"] as? String)?.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces) }
        return FoodProduct(id: (dict["code"] as? String) ?? UUID().uuidString, name: name, brand: brand,
                           kcal100: kcal, protein100: number(n["proteins_100g"]) ?? 0, carbs100: number(n["carbohydrates_100g"]) ?? 0,
                           fat100: number(n["fat_100g"]) ?? 0, fiber100: number(n["fiber_100g"]),
                           servingGrams: number(dict["serving_quantity"]), tags: tags)
    }

    public static func parseProduct(_ data: Data) -> FoodProduct? {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let product = json["product"] as? [String: Any] else { return nil }
        return self.product(from: product)
    }

    public static func parseSearch(_ data: Data) -> [FoodProduct] {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let products = json["products"] as? [[String: Any]] else { return [] }
        return products.compactMap(product(from:))
    }
}
