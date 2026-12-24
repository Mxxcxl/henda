import Foundation

// Essen auf einem Foto erkennen: Die Bilderkennung des iPhones liefert englische Stichwörter,
// daraus werden Lebensmittel mit üblichen Mengen. Mit eigenem KI-Schlüssel kommt eine genauere Liste.
// Nährwerte sind Durchschnittswerte je 100 g (gerundet), Mengen sind geschätzt und werden immer bestätigt.

public struct KnownFood: Sendable, Identifiable, Hashable {
    public let id: String
    public let name: String
    public let kcal: Double
    public let protein: Double
    public let carbs: Double
    public let fat: Double
    public let fiber: Double
    /// Übliche Portion in Gramm (mittel); klein = ×0,6, groß = ×1,5.
    public let grams: Double
    public let picture: String?
    public let tags: Set<FoodTag>

    public var product: FoodProduct {
        FoodProduct(id: "k-\(id)", name: name, kcal100: kcal, protein100: protein, carbs100: carbs, fat100: fat, fiber100: fiber, servingGrams: grams, tags: tags)
    }
}

public enum FoodPortion: String, CaseIterable, Sendable, Identifiable {
    case small, medium, large

    public var id: String { rawValue }
    public var factor: Double { self == .small ? 0.6 : self == .medium ? 1 : 1.5 }
    public var label: String { self == .small ? "Klein" : self == .medium ? "Mittel" : "Groß" }
}

/// Ein erkannter Teil des Essens; der Nutzer bestätigt, ändert die Menge oder wählt etwas anderes.
public struct FoodGuess: Sendable, Identifiable, Equatable {
    public var id: String
    public var name: String
    public var grams: Double
    public var kcal100: Double
    public var protein100: Double
    public var carbs100: Double
    public var fat100: Double
    public var fiber100: Double
    public var tags: Set<FoodTag>
    public var picture: String?
    /// 0…1.
    public var confidence: Double
    /// Ausgewählt (zählt mit).
    public var selected: Bool
    /// Naheliegende andere Lebensmittel (IDs aus der Liste).
    public var alternatives: [String]

    public init(food: KnownFood, confidence: Double, selected: Bool, alternatives: [String] = []) {
        id = food.id
        name = food.name
        grams = food.grams
        kcal100 = food.kcal
        protein100 = food.protein
        carbs100 = food.carbs
        fat100 = food.fat
        fiber100 = food.fiber
        tags = food.tags
        picture = food.picture
        self.confidence = confidence
        self.selected = selected
        self.alternatives = alternatives
    }

    init(id: String, name: String, grams: Double, kcal: Double, protein: Double, carbs: Double, fat: Double, fiber: Double, confidence: Double) {
        let k = 100 / max(grams, 1)
        self.id = id
        self.name = name
        self.grams = grams
        kcal100 = kcal * k
        protein100 = protein * k
        carbs100 = carbs * k
        fat100 = fat * k
        fiber100 = fiber * k
        let known = FoodVision.find(name)
        tags = known?.tags ?? []
        picture = known?.picture ?? DishArt.picture(for: name)
        self.confidence = confidence
        selected = true
        alternatives = known.map { FoodVision.siblings(of: $0.id) } ?? []
    }

    public var kcal: Double { kcal100 * grams / 100 }
    public var protein: Double { protein100 * grams / 100 }

    /// Anderes Lebensmittel an derselben Stelle; die Menge wird auf die übliche Portion gesetzt.
    public func replaced(by food: KnownFood) -> FoodGuess {
        var next = FoodGuess(food: food, confidence: 1, selected: true, alternatives: [])
        next.alternatives = ([id] + alternatives).filter { $0 != food.id && FoodVision.food($0) != nil }
        return next
    }

    public func entry(date: String, time: Date) -> FoodEntry {
        let k = grams / 100
        return FoodEntry(date: date, time: time, name: name, grams: grams, kcal: kcal100 * k, protein: protein100 * k, carbs: carbs100 * k,
                         fat: fat100 * k, fiber: fiber100 * k, tags: tags)
    }
}

public enum FoodVision {
    private static func f(_ id: String, _ name: String, _ kcal: Double, _ p: Double, _ c: Double, _ fat: Double, _ fib: Double, _ g: Double, _ pic: String?, _ tags: Set<FoodTag> = []) -> KnownFood {
        KnownFood(id: id, name: name, kcal: kcal, protein: p, carbs: c, fat: fat, fiber: fib, grams: g, picture: pic, tags: tags)
    }

    public static let foods: [KnownFood] = [
        // Beilagen
        f("reis", "Reis (gekocht)", 130, 2.7, 28, 0.3, 0.4, 180, "cooked-rice"), f("nudeln", "Nudeln (gekocht)", 158, 5.8, 31, 0.9, 1.8, 200, "spaghetti"),
        f("kartoffeln", "Kartoffeln (gekocht)", 77, 2, 17, 0.1, 2.1, 200, "potato"), f("pommes", "Pommes", 290, 3.5, 37, 14, 3.5, 150, "french-fries"),
        f("bratkartoffeln", "Bratkartoffeln", 150, 2.5, 21, 6.5, 2.3, 200, "potato"), f("suesskartoffel", "Süßkartoffel", 90, 2, 21, 0.2, 3.3, 180, "roasted-sweet-potato"),
        f("bulgur", "Bulgur / Couscous", 100, 3.4, 20, 0.3, 3, 180, "cooked-rice", [.wholegrain]), f("quinoa", "Quinoa (gekocht)", 120, 4.4, 21, 1.9, 2.8, 180, "cooked-rice", [.wholegrain]),
        f("brot", "Brot", 230, 8, 44, 1.6, 6, 60, "bread"), f("broetchen", "Weißbrot / Brötchen", 270, 9, 53, 1.5, 3, 60, "baguette-bread"), f("fladenbrot", "Fladenbrot / Naan", 280, 9, 50, 4.5, 2.5, 100, "flatbread"),
        f("toast", "Toast", 260, 8, 48, 3.5, 3, 50, "bread"),
        // Fleisch, Fisch, Ei
        f("haehnchen", "Hähnchen (gebraten)", 170, 30, 0, 5, 0, 150, "poultry-leg"), f("haehnchen-paniert", "Hähnchen, paniert", 250, 19, 13, 14, 0.7, 150, "poultry-leg"),
        f("rind", "Rindfleisch", 200, 28, 0, 10, 0, 150, "cut-of-meat"), f("steak", "Steak", 210, 27, 0, 11, 0, 200, "cut-of-meat"), f("lamm", "Lammfleisch", 250, 25, 0, 17, 0, 150, "cut-of-meat"),
        f("hack", "Hackfleisch (gebraten)", 240, 22, 1, 17, 0, 130, "cut-of-meat"), f("frikadelle", "Frikadelle / Köfte", 240, 18, 7, 16, 0.5, 130, "falafel"), f("spiess", "Fleischspieß / Kebab", 215, 23, 2, 13, 0.2, 150, "meat-on-bone"),
        f("schwein", "Schweinefleisch", 220, 26, 0, 13, 0, 150, "cut-of-meat"), f("wurst", "Wurst", 290, 13, 1.5, 26, 0, 100, "hot-dog"), f("speck", "Speck", 420, 25, 1, 35, 0, 30, "bacon"),
        f("fisch", "Fisch (gebraten)", 150, 22, 2, 6, 0, 150, "fish", [.fish]), f("lachs", "Lachs", 206, 21, 0, 13, 0, 140, "fish", [.fish]), f("thunfisch", "Thunfisch", 120, 26, 0, 1, 0, 100, "fish", [.fish]),
        f("garnelen", "Garnelen", 100, 21, 0.5, 1.5, 0, 120, "shrimp"), f("ei", "Ei", 155, 13, 1.1, 11, 0, 60, "egg"), f("spiegelei", "Spiegelei", 196, 13.5, 1, 15, 0, 60, "cooking"),
        f("ruehrei", "Rührei", 165, 11, 1.8, 12.5, 0, 130, "cooking"), f("omelett", "Omelett", 170, 11, 1.5, 13, 0.2, 150, "cooking"),
        // Hülsenfrüchte, Gemüse
        f("linsen", "Linsen (gekocht)", 116, 9, 20, 0.4, 8, 180, "beans"), f("bohnen", "Bohnen (gekocht)", 120, 8, 21, 0.5, 7, 150, "beans"), f("kichererbsen", "Kichererbsen", 150, 8, 23, 2.6, 7, 130, "falafel"),
        f("falafel", "Falafel", 310, 11, 30, 16, 6, 120, "falafel"), f("hummus", "Hummus", 240, 8, 14, 16, 6, 60, "falafel"), f("tofu", "Tofu", 140, 14, 2, 8, 1, 130, "butter"),
        f("salat", "Salat (gemischt)", 25, 1.3, 3.5, 0.4, 1.8, 120, "green-salad", [.vegetables]), f("gemuese", "Gemüse (gegart)", 45, 2, 7, 0.8, 3, 150, "carrot", [.vegetables]), f("brokkoli", "Brokkoli", 34, 2.8, 4, 0.4, 2.6, 150, "broccoli", [.vegetables]),
        f("tomate", "Tomaten", 18, 0.9, 3.5, 0.2, 1.2, 100, "tomato", [.vegetables]), f("gurke", "Gurke", 13, 0.6, 2, 0.1, 0.6, 100, "cucumber", [.vegetables]), f("karotte", "Karotten", 38, 0.9, 7, 0.2, 2.8, 80, "carrot", [.vegetables]),
        f("mais", "Mais", 95, 3.3, 18, 1.4, 2.7, 120, "ear-of-corn", [.vegetables]), f("spinat", "Spinat", 25, 2.9, 1.5, 0.5, 2.3, 120, "leafy-green", [.vegetables]), f("pilze", "Pilze", 28, 3, 2, 0.6, 1.5, 100, "brown-mushroom", [.vegetables]),
        f("paprika", "Paprika", 30, 1, 5, 0.3, 2, 100, "bell-pepper", [.vegetables]), f("aubergine", "Aubergine (gebraten)", 85, 1, 6, 6, 3, 150, "eggplant", [.vegetables]), f("zucchini", "Zucchini", 22, 1.5, 2.5, 0.4, 1.1, 120, "cucumber", [.vegetables]),
        f("blumenkohl", "Blumenkohl", 25, 2, 3, 0.3, 2.3, 150, "broccoli", [.vegetables]), f("avocado", "Avocado", 160, 2, 2, 15, 6.7, 80, "avocado"), f("oliven", "Oliven", 145, 1, 3, 15, 3, 40, "olive"), f("edamame", "Edamame", 120, 11, 8, 5, 5, 100, "pea-pod"),
        // Obst
        f("banane", "Banane", 89, 1.1, 21, 0.3, 2.6, 120, "banana"), f("apfel", "Apfel", 52, 0.3, 11.5, 0.2, 2.4, 150, "red-apple"), f("orange", "Orange", 47, 0.9, 9.5, 0.1, 2.2, 150, "tangerine"), f("mandarine", "Mandarine", 50, 0.8, 11, 0.3, 1.8, 70, "tangerine"),
        f("beeren", "Beeren", 45, 1, 8, 0.4, 4, 120, "blueberries"), f("erdbeeren", "Erdbeeren", 33, 0.7, 6, 0.3, 2, 150, "strawberry"), f("trauben", "Trauben", 69, 0.7, 16, 0.2, 0.9, 120, "grapes"), f("birne", "Birne", 57, 0.4, 12, 0.1, 3.1, 160, "pear"),
        f("mango", "Mango", 60, 0.8, 13.5, 0.4, 1.6, 150, "mango"), f("ananas", "Ananas", 50, 0.5, 12, 0.1, 1.4, 130, "pineapple"), f("melone", "Melone", 32, 0.7, 7, 0.2, 0.5, 250, "watermelon"), f("kiwi", "Kiwi", 61, 1.1, 12, 0.5, 3, 75, "kiwi-fruit"),
        f("pfirsich", "Pfirsich", 41, 0.9, 9, 0.2, 1.5, 130, "peach"), f("kirschen", "Kirschen", 60, 1, 13, 0.2, 2, 120, "cherries"), f("granatapfel", "Granatapfel", 83, 1.7, 15, 1.2, 4, 120, "red-apple"),
        f("datteln", "Datteln", 280, 2, 65, 0.4, 8, 30, "chestnut", [.sugar]), f("obst", "Obst (gemischt)", 52, 0.7, 12, 0.2, 2, 150, "strawberry"),
        // Frühstück, Milch, Nüsse
        f("haferbrei", "Haferbrei", 95, 3.8, 14, 2.4, 1.9, 300, "bowl-with-spoon", [.wholegrain]), f("muesli", "Müsli mit Milch", 130, 4.5, 20, 3.4, 2.4, 250, "bowl-with-spoon", [.wholegrain, .dairy]),
        f("joghurt", "Joghurt", 62, 4.5, 5, 2.5, 0, 200, "glass-of-milk", [.dairy]), f("kaese", "Käse", 350, 25, 1, 28, 0, 40, "cheese-wedge", [.dairy]), f("nuesse", "Nüsse", 620, 18, 12, 55, 7, 30, "chestnut"),
        f("erdnuesse", "Erdnüsse", 590, 26, 10, 49, 8, 30, "peanuts"), f("butter", "Butter", 740, 0.7, 0.6, 82, 0, 10, "butter", [.dairy]), f("honig", "Honig", 320, 0.4, 80, 0, 0, 15, "honey-pot", [.sugar]),
        // Ganze Gerichte
        f("pizza", "Pizza", 255, 11, 31, 9.5, 2, 350, "pizza"), f("burger", "Burger", 250, 13, 24, 11.5, 1.5, 230, "hamburger"), f("doener", "Döner / Shawarma", 215, 12, 20, 10, 1.7, 380, "stuffed-flatbread"), f("sandwich", "Sandwich", 240, 11, 27, 9.5, 2.3, 200, "sandwich"),
        f("wrap", "Wrap / Burrito", 205, 9.5, 23, 8, 2.7, 280, "burrito"), f("tacos", "Tacos", 220, 10, 20, 11, 3, 200, "taco"), f("hotdog", "Hotdog", 270, 10, 24, 15, 1.3, 150, "hot-dog"),
        f("curry", "Curry mit Soße", 120, 7, 7, 7, 1.7, 300, "curry-rice"), f("eintopf", "Eintopf / Suppe", 65, 4, 7, 2.2, 1.7, 400, "pot-of-food"), f("ramen", "Nudelsuppe / Ramen", 90, 5, 11, 3, 0.8, 500, "steaming-bowl"),
        f("lasagne", "Auflauf / Lasagne", 150, 8, 13, 7, 1.2, 350, "shallow-pan-of-food", [.dairy]), f("bolognese", "Nudeln mit Hackfleischsoße", 150, 8, 18, 5, 1.7, 400, "spaghetti"), f("risotto", "Risotto", 145, 3.8, 22, 4.5, 0.6, 300, "cooked-rice", [.dairy]),
        f("reispfanne", "Reispfanne / Biryani", 165, 7, 23, 5, 1, 350, "shallow-pan-of-food"), f("wok", "Gemüse-Wok", 95, 6, 9, 4, 2.2, 350, "shallow-pan-of-food", [.vegetables]), f("sushi", "Sushi", 145, 6, 27, 1.2, 0.7, 220, "sushi", [.fish]),
        f("teigtaschen", "Teigtaschen (Mantu, Gyoza)", 190, 8, 26, 6, 1.4, 250, "dumpling"), f("fruehlingsrolle", "Frühlingsrolle / Samosa", 250, 5, 28, 13, 2, 120, "dumpling"), f("crepe", "Pfannkuchen / Crêpe", 210, 6.5, 28, 8, 1, 180, "pancakes"), f("waffel", "Waffel", 310, 7, 41, 13, 1.5, 100, "waffle", [.sugar]),
        // Süßes, Snacks
        f("kuchen", "Kuchen / Torte", 350, 4.5, 45, 17, 1.2, 110, "shortcake", [.sugar]), f("gebaeck", "Croissant / Gebäck", 410, 8, 45, 22, 2.3, 60, "croissant", [.sugar]), f("donut", "Donut", 420, 5, 50, 22, 1.5, 60, "doughnut", [.sugar]), f("keks", "Kekse", 480, 6, 65, 21, 2.2, 40, "cookie", [.sugar]),
        f("schokolade", "Schokolade", 540, 7, 55, 32, 4, 30, "chocolate-bar", [.sugar]), f("eis", "Eis", 200, 3.6, 24, 10, 0.5, 100, "ice-cream", [.sugar, .dairy]), f("baklava", "Baklava", 430, 6, 48, 24, 2.5, 60, "honey-pot", [.sugar]), f("popcorn", "Popcorn", 390, 12, 63, 5, 13, 30, "popcorn"),
        f("chips", "Chips / Nachos", 530, 6, 52, 33, 4, 50, "french-fries"), f("suessigkeiten", "Süßigkeiten", 380, 2, 88, 1.5, 0, 40, "doughnut", [.sugar]), f("pudding", "Pudding", 115, 3, 18, 3.3, 0.3, 150, "glass-of-milk", [.sugar, .dairy]),
        // Getränke
        f("kaffee", "Kaffee", 2, 0.1, 0, 0, 0, 200, "hot-beverage", [.caffeine]), f("milchkaffee", "Milchkaffee", 40, 2.2, 3.2, 2, 0, 250, "hot-beverage", [.caffeine, .dairy]), f("tee", "Tee", 1, 0, 0.2, 0, 0, 250, "teacup-without-handle"), f("saft", "Saft", 45, 0.5, 10.5, 0.1, 0.2, 250, "cup-with-straw", [.sugar]),
        f("smoothie", "Smoothie", 57, 0.8, 12.5, 0.4, 1.3, 300, "cup-with-straw"), f("limo", "Limo / Cola", 42, 0, 10.5, 0, 0, 330, "cup-with-straw", [.sugar]), f("shake", "Milchshake", 110, 3.5, 17, 3.2, 0.3, 300, "cup-with-straw", [.sugar, .dairy]),
        f("bier", "Bier", 43, 0.5, 3.6, 0, 0, 500, "beer-mug", [.alcohol]), f("wein", "Wein", 83, 0.1, 2.6, 0, 0, 200, "wine-glass", [.alcohol]), f("wasser", "Wasser", 0, 0, 0, 0, 0, 300, "droplet"),
    ]

    private static let byID: [String: KnownFood] = Dictionary(uniqueKeysWithValues: foods.map { ($0.id, $0) })
    public static func food(_ id: String) -> KnownFood? { byID[id] }

    /// Suche nach Namen (für „etwas anderes“ und KI-Antworten).
    public static func search(_ text: String, limit: Int = 12) -> [KnownFood] {
        let q = text.lowercased().trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else { return [] }
        let hits = foods.filter { $0.name.lowercased().contains(q) }
        return Array((hits.filter { $0.name.lowercased().hasPrefix(q) } + hits.filter { !$0.name.lowercased().hasPrefix(q) }).prefix(limit))
    }

    static func find(_ name: String) -> KnownFood? {
        let n = name.lowercased()
        return foods.first { $0.name.lowercased() == n } ?? foods.first { food in
            let first = food.name.lowercased().components(separatedBy: CharacterSet(charactersIn: " (/")).first ?? ""
            return first.count > 2 && n.contains(first)
        }
    }

    /// Stichwort der iPhone-Bilderkennung → Lebensmittel; das erste ist das wahrscheinlichste, weitere sind Auswahl.
    static let labels: [String: [String]] = [
        "rice": ["reis", "reispfanne"], "biryani": ["reispfanne", "reis"], "paella": ["reispfanne", "reis"], "risotto": ["risotto", "reis"], "pasta": ["nudeln", "bolognese"], "spaghetti": ["nudeln", "bolognese"],
        "ramen": ["ramen", "eintopf"], "potato": ["kartoffeln", "bratkartoffeln"], "fries": ["pommes", "bratkartoffeln"], "yam": ["suesskartoffel"], "quinoa": ["quinoa", "bulgur"], "tabbouleh": ["bulgur", "salat"],
        "bread": ["brot", "broetchen", "fladenbrot"], "white_bread": ["broetchen", "toast"], "toaster": [], "naan": ["fladenbrot"], "pita": ["fladenbrot"], "tortilla": ["wrap", "fladenbrot"], "bagel": ["broetchen"], "matzo": ["brot"], "bruschetta": ["brot", "tomate"],
        "grilled_chicken": ["haehnchen", "haehnchen-paniert"], "fried_chicken": ["haehnchen-paniert", "haehnchen"], "poultry": ["haehnchen"], "rotisserie": ["haehnchen"], "teriyaki": ["haehnchen", "rind"], "satay": ["spiess", "haehnchen"],
        "meat": ["rind", "haehnchen", "lamm", "schwein"], "beef": ["rind", "steak"], "steak": ["steak", "rind"], "meatball": ["frikadelle", "hack"], "kebab": ["spiess", "doener"], "souvlaki": ["spiess"], "shawarma": ["doener"],
        "spareribs": ["schwein"], "ham": ["schwein", "wurst"], "sausage": ["wurst"], "salami": ["wurst"], "pepperoni": ["wurst"], "bacon": ["speck"], "lamb": ["lamm"],
        "seafood": ["fisch", "garnelen"], "salmon": ["lachs", "fisch"], "tuna": ["thunfisch", "fisch"], "sardine": ["fisch"], "mackerel": ["fisch"], "trout": ["fisch"], "seabass": ["fisch"], "snapper": ["fisch"], "anchovy": ["fisch"],
        "shellfish_prepared": ["garnelen"], "shellfish": ["garnelen"], "lobster": ["garnelen"], "crab": ["garnelen"], "scallop": ["garnelen"], "clam": ["garnelen"], "mussel": ["garnelen"], "tempura": ["garnelen", "haehnchen-paniert"],
        "egg": ["ei", "spiegelei"], "fried_egg": ["spiegelei", "ei"], "yolk": ["spiegelei", "ei"], "scrambled_eggs": ["ruehrei", "omelett"], "omelet": ["omelett", "ruehrei"], "quiche": ["omelett"],
        "bean": ["bohnen", "linsen"], "falafel": ["falafel", "frikadelle"], "hummus": ["hummus"], "guacamole": ["avocado"], "edamame": ["edamame"], "pea": ["gemuese", "edamame"], "green_beans": ["gemuese", "bohnen"], "tofu": ["tofu"],
        "salad": ["salat", "gemuese"], "coleslaw": ["salat"], "caprese": ["tomate", "kaese"], "lettuce": ["salat"], "arugula": ["salat"], "vegetable": ["gemuese", "salat"], "broccoli": ["brokkoli"], "cauliflower": ["blumenkohl"], "tomato": ["tomate"], "cucumber": ["gurke"],
        "carrot": ["karotte"], "corn": ["mais"], "spinach": ["spinat"], "mushroom": ["pilze"], "bell_pepper": ["paprika"], "pepper_veggie": ["paprika"], "eggplant": ["aubergine"], "zucchini": ["zucchini"], "asparagus": ["gemuese"], "cabbage": ["salat"],
        "artichoke": ["gemuese"], "beet": ["gemuese"], "celery": ["gemuese"], "leek": ["gemuese"], "radish": ["salat"], "kohlrabi": ["gemuese"], "pumpkin": ["gemuese"], "squash": ["gemuese"], "okra": ["gemuese"], "pickle": ["gurke"], "sauerkraut": ["gemuese"], "antipasti": ["gemuese", "oliven"],
        "avocado": ["avocado"], "olive": ["oliven"],
        "banana": ["banane"], "apple": ["apfel"], "oranges": ["orange", "mandarine"], "mandarine": ["mandarine", "orange"], "citrus_fruit": ["orange", "mandarine"], "grapefruit": ["orange"], "lemon": [], "berry": ["beeren", "erdbeeren"], "blueberry": ["beeren"], "raspberry": ["beeren"],
        "blackberry": ["beeren"], "cranberry": ["beeren"], "strawberry": ["erdbeeren", "beeren"], "grape": ["trauben"], "pear": ["birne", "apfel"], "mango": ["mango"], "papaya": ["mango"], "pineapple": ["ananas"], "melon": ["melone"], "watermelon": ["melone"], "cantaloupe": ["melone"], "honeydew": ["melone"],
        "kiwi": ["kiwi"], "peach": ["pfirsich"], "nectarine": ["pfirsich"], "apricot": ["pfirsich"], "plum": ["kirschen"], "cherry": ["kirschen"], "pomegranate": ["granatapfel"], "persimmon": ["mango"], "fig": ["datteln"], "fruit": ["obst", "apfel", "banane"],
        "oatmeal": ["haferbrei", "muesli"], "cereal": ["muesli", "haferbrei"], "yogurt": ["joghurt"], "cheese": ["kaese"], "fondue": ["kaese"], "nut": ["nuesse", "erdnuesse"], "almond": ["nuesse"], "walnut": ["nuesse"], "pecan": ["nuesse"], "cashew": ["nuesse"], "pistachio": ["nuesse"], "macadamia": ["nuesse"], "peanut": ["erdnuesse"],
        "butter": ["butter"], "honey": ["honig"],
        "pizza": ["pizza"], "hamburger": ["burger"], "sandwich": ["sandwich", "burger", "doener"], "burrito": ["wrap", "doener"], "quesadilla": ["wrap"], "taco": ["tacos"], "hotdog": ["hotdog"], "curry": ["curry", "eintopf"], "soup": ["eintopf", "ramen"], "casserole": ["lasagne", "eintopf"],
        "stir_fry": ["wok", "reispfanne"], "samba": [], "sushi": ["sushi"], "sashimi": ["lachs"], "dumpling": ["teigtaschen"], "gyoza": ["teigtaschen"], "wonton": ["teigtaschen"], "pierogi": ["teigtaschen"], "springroll": ["fruehlingsrolle"], "samosa": ["fruehlingsrolle", "teigtaschen"],
        "crepe": ["crepe"], "pancake": ["crepe"], "waffle": ["waffel"], "pie": ["kuchen"], "nachos": ["chips"], "tapas": ["gemuese", "oliven"],
        "cake": ["kuchen"], "cake_regular": ["kuchen"], "birthday_cake": ["kuchen"], "cheesecake": ["kuchen"], "fruitcake": ["kuchen"], "tiramisu": ["kuchen"], "strudel": ["kuchen", "gebaeck"], "brownie": ["kuchen"], "muffin": ["kuchen", "gebaeck"], "cupcake": ["kuchen"], "croissant": ["gebaeck"], "pastry": ["gebaeck", "kuchen"],
        "scone": ["gebaeck"], "pretzel": ["broetchen"], "donut": ["donut"], "cookie": ["keks"], "biscuit": ["keks", "broetchen"], "biscotti": ["keks"], "gingerbread": ["keks"], "chocolate": ["schokolade"], "candy": ["suessigkeiten"], "candy_other": ["suessigkeiten"], "lollipop": ["suessigkeiten"], "caramel": ["suessigkeiten"],
        "ice_cream": ["eis"], "frozen_dessert": ["eis"], "popsicle": ["eis"], "baklava": ["baklava"], "popcorn": ["popcorn"], "pudding": ["pudding"], "flan": ["pudding"], "jello": ["pudding"], "dessert": ["kuchen", "eis", "pudding"],
        "coffee": ["kaffee", "milchkaffee"], "tea_drink": ["tee"], "juice": ["saft", "smoothie"], "smoothie": ["smoothie", "saft"], "soda": ["limo"], "bubble_tea": ["shake"], "milkshake": ["shake"], "beer": ["bier"], "red_wine": ["wein"], "white_wine": ["wein"], "sparkling_wine": ["wein"], "wine": ["wein"],
        "cocktail": ["limo"], "drinking_glass": ["wasser", "saft"],
    ]

    /// Sammelbegriffe: nur als Auswahl anbieten, wenn nichts Genaueres erkannt ist.
    static let vague: Set<String> = ["meat", "fruit", "vegetable", "dessert", "seafood", "bean", "citrus_fruit", "poultry", "pastry", "drinking_glass", "nut", "egg", "sandwich"]

    static func siblings(of id: String) -> [String] {
        var out: [String] = []
        for list in labels.values.sorted(by: { $0.joined() < $1.joined() }) where list.first == id { for other in list where other != id && !out.contains(other) { out.append(other) } }
        return Array(out.prefix(4))
    }

    /// Ergebnis der iPhone-Bilderkennung → Vorschläge. Sicher Erkanntes ist schon ausgewählt.
    public static func guesses(_ found: [(label: String, confidence: Double)], limit: Int = 6) -> [FoodGuess] {
        var best: [String: (Double, [String], Bool)] = [:]
        for item in found where item.confidence >= 0.08 {
            guard let ids = labels[item.label], let first = ids.first else { continue }
            let isVague = vague.contains(item.label)
            let score = item.confidence * (isVague ? 0.55 : 1)
            if score > (best[first]?.0 ?? 0) { best[first] = (score, Array(ids.dropFirst()), isVague) }
        }
        let ranked = best.sorted { $0.value.0 == $1.value.0 ? $0.key < $1.key : $0.value.0 > $1.value.0 }
        guard let top = ranked.first?.value.0 else { return [] }
        // Genaueres verdrängt Sammelbegriffe, die nur dasselbe sagen.
        let exact = Set(ranked.filter { !$0.value.2 }.map(\.key))
        var out: [FoodGuess] = []
        for (id, value) in ranked where out.count < limit {
            guard let food = food(id) else { continue }
            if value.2 && !exact.isDisjoint(with: value.1) { continue }
            let chosen = value.0 >= max(0.25, top * 0.45) && !(value.2 && !exact.isEmpty)
            out.append(FoodGuess(food: food, confidence: min(1, value.0), selected: chosen, alternatives: value.1))
        }
        if !out.contains(where: \.selected), !out.isEmpty { out[0].selected = true }
        return out
    }

    // MARK: KI (eigener Schlüssel)

    public static let prompt = """
    Auf dem Foto ist Essen oder Trinken. Zerlege es in seine Bestandteile (z. B. Reis, Hähnchen, Salat, Soße) und schätze die Mengen anhand von Teller, Besteck und Höhe.
    Antworte nur mit JSON, ohne Text davor oder danach:
    {"title":"kurzer Name","items":[{"name":"Reis","grams":180,"kcal":234,"protein":4.9,"carbs":50,"fat":0.5,"fiber":0.7,"sure":0.9}]}
    Regeln: deutsche Namen, höchstens 8 Bestandteile, Zahlen für die geschätzte Menge (nicht je 100 g), "sure" von 0 bis 1. Ist kein Essen zu sehen: {"title":"","items":[]}.
    """

    /// Liest die KI-Antwort; tolerant gegenüber Text drumherum.
    public static func parse(_ text: String) -> (title: String, items: [FoodGuess])? {
        guard let a = text.firstIndex(of: "{"), let b = text.lastIndex(of: "}"), a < b,
              let json = (try? JSONSerialization.jsonObject(with: Data(text[a...b].utf8))) as? [String: Any],
              let items = json["items"] as? [[String: Any]] else { return nil }
        func num(_ v: Any?) -> Double {
            let d = (v as? NSNumber)?.doubleValue ?? (v as? String).flatMap { Double($0.replacingOccurrences(of: ",", with: ".")) } ?? 0
            return d.isFinite ? max(0, d) : 0
        }
        var out: [FoodGuess] = []
        for (index, item) in items.prefix(8).enumerated() {
            guard let name = (item["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { continue }
            let grams = Stats.clamp(num(item["grams"]), 1, 2000)
            let sure = item["sure"] == nil ? 0.6 : Stats.clamp(num(item["sure"]), 0, 1)
            out.append(FoodGuess(id: "ki-\(index)", name: String(name.prefix(60)), grams: grams, kcal: min(num(item["kcal"]), 5000), protein: min(num(item["protein"]), 400),
                                 carbs: min(num(item["carbs"]), 800), fat: min(num(item["fat"]), 500), fiber: min(num(item["fiber"]), 150), confidence: sure))
        }
        return ((json["title"] as? String) ?? "", out)
    }
}
