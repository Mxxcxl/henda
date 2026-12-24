import Foundation

// Bilder zum Essen: Aus den Zutaten eines Gerichts werden die passenden Einzelbilder (App/Food/food-*.png,
// Fluent Emoji 3D, MIT-Lizenz) auf Teller oder Schüssel gelegt.

public enum DishArt {
    public enum Vessel: String, Sendable { case plate, bowl, board }

    /// Stichwort → Bildname. Reihenfolge zählt: Genaueres zuerst.
    static let words: [(String, String)] = [
        ("süßkartoffel", "roasted-sweet-potato"), ("erdnuss", "peanuts"), ("kokosmilch", "coconut"), ("kokos", "coconut"),
        ("vollkornnudel", "spaghetti"), ("spaghetti", "spaghetti"), ("nudel", "spaghetti"), ("pasta", "spaghetti"),
        ("reis", "cooked-rice"), ("bulgur", "cooked-rice"), ("quinoa", "cooked-rice"), ("hirse", "cooked-rice"), ("graupen", "cooked-rice"),
        ("haferflocken", "sheaf-of-rice"), ("buchweizen", "sheaf-of-rice"), ("knäcke", "waffle"), ("wrap", "stuffed-flatbread"), ("toast", "bread"),
        ("brot", "bread"), ("pfannkuchen", "pancakes"), ("lachs", "fish"), ("garnele", "shrimp"), ("forelle", "fish"), ("hering", "fish"), ("makrele", "fish"),
        ("sardine", "fish"), ("thunfisch", "fish"), ("kabeljau", "fish"), ("seelachs", "fish"), ("fisch", "fish"),
        ("hähnchen", "poultry-leg"), ("huhn", "poultry-leg"), ("hühner", "poultry-leg"), ("pute", "poultry-leg"), ("rind", "cut-of-meat"), ("schwein", "cut-of-meat"),
        ("steak", "cut-of-meat"), ("fleisch", "cut-of-meat"), ("speck", "bacon"), ("wurst", "hot-dog"), ("falafel", "falafel"), ("tempeh", "tofu"), ("tofu", "tofu"),
        ("ei ", "egg"), ("eier", "egg"), ("rührei", "cooking"), ("spiegelei", "cooking"), ("omelett", "cooking"),
        ("skyr", "yogurt"), ("joghurt", "yogurt"), ("quark", "bowl-with-spoon"), ("hüttenkäse", "bowl-with-spoon"), ("kefir", "glass-of-milk"), ("milch", "glass-of-milk"), ("drink", "glass-of-milk"),
        ("feta", "cheese-wedge"), ("parmesan", "cheese-wedge"), ("käse", "cheese-wedge"), ("butter", "butter"),
        ("beeren", "blueberries"), ("erdbeer", "strawberry"), ("apfel", "red-apple"), ("banane", "banana"), ("birne", "pear"), ("mango", "mango"), ("kiwi", "kiwi-fruit"),
        ("traube", "grapes"), ("orange", "tangerine"), ("mandarine", "tangerine"), ("zitron", "lemon"), ("limette", "lemon"), ("pfirsich", "peach"), ("melone", "watermelon"),
        ("ananas", "pineapple"), ("kirsche", "cherries"),
        ("avocado", "avocado"), ("brokkoli", "broccoli"), ("blumenkohl", "broccoli"), ("möhre", "carrot"), ("karotte", "carrot"), ("kartoffel", "potato"),
        ("tomate", "tomato"), ("gurke", "cucumber"), ("zucchini", "cucumber"), ("aubergine", "eggplant"), ("paprikapulver", ""), ("paprika", "bell-pepper"),
        ("spinat", "leafy-green"), ("salat", "leafy-green"), ("rucola", "leafy-green"), ("kohl", "leafy-green"), ("pak choi", "leafy-green"), ("lauch", "leafy-green"), ("sellerie", "leafy-green"),
        ("champignon", "brown-mushroom"), ("pilz", "brown-mushroom"), ("mais", "ear-of-corn"), ("edamame", "pea-pod"), ("erbsen", "pea-pod"), ("zuckerschote", "pea-pod"), ("grüne bohnen", "pea-pod"),
        ("kichererbse", "falafel"), ("hummus", "falafel"), ("bohne", "beans"), ("linse", "beans"), ("dal", "beans"),
        ("mandel", "chestnut"), ("walnuss", "chestnut"), ("walnüsse", "chestnut"), ("nüsse", "chestnut"), ("samen", "seedling"),
        ("rote bete", "beans"), ("radieschen", "cherries"), ("zwiebel", "onion"), ("knoblauch", "garlic"), ("ingwer", "ginger-root"), ("chili", "hot-pepper"), ("curry", "hot-pepper"),
        ("olivenöl", "olive"), ("olive", "olive"), ("honig", "honey-pot"), ("schokolade", "chocolate-bar"), ("kaffee", "hot-beverage"), ("tee", "teacup-without-handle"),
        ("bier", "beer-mug"), ("wein", "wine-glass"), ("saft", "cup-with-straw"), ("limo", "cup-with-straw"), ("cola", "cup-with-straw"), ("wasser", "droplet"),
        ("pizza", "pizza"), ("burger", "hamburger"), ("pommes", "french-fries"), ("döner", "stuffed-flatbread"), ("sandwich", "sandwich"), ("sushi", "sushi"), ("suppe", "pot-of-food"), ("eintopf", "pot-of-food"),
        ("croissant", "croissant"), ("kuchen", "shortcake"), ("torte", "birthday-cake"), ("keks", "cookie"), ("eis", "ice-cream"), ("donut", "doughnut"), ("popcorn", "popcorn"), ("müsli", "bowl-with-spoon"),
        ("shake", "cup-with-straw"), ("gemüse", "green-salad"), ("kräuter", "herb"), ("petersilie", "herb"), ("basilikum", "herb"), ("koriander", "herb"), ("dill", "herb"), ("kresse", "herb"), ("schnittlauch", "herb"),
        ("salz", "salt"), ("öl", "olive"),
    ]

    /// Zutaten, die auf dem Teller nicht auffallen sollen.
    private static let minor = ["öl", "essig", "senf", "zimt", "pulver", "pfeffer", "salz", "kümmel", "brühe", "soße", "sesam", "kurkuma", "oregano", "thymian", "majoran", "meerrettich", "zitronensaft", "currypaste", "knoblauch"]

    /// Bild für ein Lebensmittel (ohne „food-“), nil = keins passend.
    public static func picture(for name: String) -> String? {
        let text = name.lowercased() + " "
        for (word, image) in words where text.contains(word) { return image.isEmpty ? nil : resolve(image) }
        return nil
    }

    /// Für Tofu und Joghurt gibt es kein eigenes Bild.
    private static func resolve(_ image: String) -> String {
        switch image {
        case "tofu": return "butter"
        case "yogurt": return "glass-of-milk"
        default: return image
        }
    }

    /// Bilder eines Gerichts, wichtigste zuerst, ohne Doppelte.
    public static func pictures(for recipe: Recipe, limit: Int = 5) -> [String] {
        var out: [String] = []
        func add(_ image: String?) { if let image, !out.contains(image) { out.append(image) } }
        // Was im Namen steht, ist die Hauptsache.
        // Klammern wie „(ohne Wurst)“ zählen nicht.
        let name = recipe.name.replacingOccurrences(of: #"\([^)]*\)"#, with: "", options: .regularExpression)
        let title = name.lowercased()
        for part in name.components(separatedBy: CharacterSet(charactersIn: " -,(")) where part.count > 2 { add(picture(for: part)) }
        for line in recipe.ingredients {
            let text = line.lowercased()
            if minor.contains(where: { text.contains($0) }) { continue }
            add(picture(for: line))
        }
        if title.contains("suppe") || title.contains("eintopf") || title.contains("minestrone") {
            out.removeAll { $0 == "pot-of-food" }
            out.insert("pot-of-food", at: 0)
        }
        if out.isEmpty { out = ["green-salad"] }
        return Array(out.prefix(limit))
    }

    public static func vessel(for recipe: Recipe) -> Vessel {
        let t = (recipe.name + " " + recipe.id).lowercased()
        if ["suppe", "eintopf", "bowl", "curry", "dal", "chili", "brei", "porridge", "müsli", "joghurt", "skyr", "pudding", "oats", "salat", "minestrone", "kefir", "edamame", "quark mit"].contains(where: { t.contains($0) }) { return .bowl }
        if ["brot", "knäcke", "wrap", "sticks", "nüsse", "mandeln", "banane", "toast"].contains(where: { t.contains($0) }) { return .board }
        return .plate
    }
}
