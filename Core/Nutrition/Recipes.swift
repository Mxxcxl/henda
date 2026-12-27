import Foundation

public enum MealSlot: String, CaseIterable, Sendable, Codable, Identifiable {
    case breakfast, lunch, dinner, snack

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .breakfast: return "Frühstück"
        case .lunch: return "Mittagessen"
        case .dinner: return "Abendessen"
        case .snack: return "Snack"
        }
    }

    /// Anteil am Tagesbedarf.
    public var share: Double {
        switch self {
        case .breakfast: return 0.25
        case .lunch: return 0.35
        case .dinner: return 0.30
        case .snack: return 0.10
        }
    }
}

/// Hauptquelle von Eiweiß – für Ernährungsform und Harnsäure/LDL-Regeln.
public enum ProteinSource: String, Sendable {
    case vegan, vegetarian, fish, poultry, redMeat, pork
}

/// Inhaltliche Merkmale, die sich nicht aus den Nährwerten ablesen lassen.
public enum RecipeTag: String, Sendable, CaseIterable {
    /// Niedrige glykämische Last (Hülsenfrüchte, Vollkorn, wenig Zucker).
    case lowGI
    /// Omega-3-Fettsäuren (fetter Fisch, Leinöl, Walnüsse, Chia).
    case omega3
    case ironRich
    /// Vitamin C (verbessert die Aufnahme von pflanzlichem Eisen).
    case vitC
    case b12
    case vitD
    case folate
    case potassium
    /// Viele Purine (Hering, Makrele, Sardinen, Innereien, viel rotes Fleisch).
    case highPurine
    case wholeGrain
}

/// Ein Gericht mit Richtwerten pro Portion. Die Nährwerte sind aus typischen Zutatenmengen
/// geschätzt (gerundet, Bundeslebensmittelschlüssel-ähnliche Durchschnittswerte) – keine Laboranalyse.
public struct Recipe: Sendable, Identifiable, Hashable {
    public let id: String
    public let name: String
    public let slots: Set<MealSlot>
    public let kcal: Double
    public let protein: Double
    public let carbs: Double
    public let fat: Double
    public let satFat: Double
    public let fiber: Double
    public let sugar: Double
    public let salt: Double
    public let minutes: Int
    public let source: ProteinSource
    public let allergens: Set<Allergen>
    public let tags: Set<RecipeTag>
    public let ingredients: [String]

    public static func == (a: Recipe, b: Recipe) -> Bool { a.id == b.id }
    public func hash(into hasher: inout Hasher) { hasher.combine(id) }

    public func fits(_ diet: DietStyle) -> Bool {
        switch diet {
        case .vegan: return source == .vegan
        case .vegetarian: return source == .vegan || source == .vegetarian
        case .pescetarian: return source == .vegan || source == .vegetarian || source == .fish
        case .flexitarian, .omnivore: return true
        }
    }

    /// Text zum Durchsuchen nach Vorlieben/Abneigungen.
    public var searchText: String {
        (name + " " + ingredients.joined(separator: " ")).lowercased()
    }
}

public enum RecipeBook {
    private static func r(_ id: String, _ name: String, _ slots: Set<MealSlot>, kcal: Double, p: Double, c: Double, f: Double,
                          sat: Double, fib: Double, sug: Double, salt: Double, min: Int, src: ProteinSource,
                          all: Set<Allergen> = [], tags: Set<RecipeTag> = [], _ ingredients: [String]) -> Recipe {
        Recipe(id: id, name: name, slots: slots, kcal: kcal, protein: p, carbs: c, fat: f, satFat: sat, fiber: fib, sugar: sug,
               salt: salt, minutes: min, source: src, allergens: all, tags: tags, ingredients: ingredients)
    }

    // swiftlint:disable line_length
    public static let all: [Recipe] = [
        // MARK: Frühstück
        r("haferbrei-beeren", "Haferbrei mit Beeren und Walnüssen", [.breakfast], kcal: 420, p: 14, c: 55, f: 15, sat: 2.5, fib: 9, sug: 14, salt: 0.2, min: 10, src: .vegetarian, all: [.milk, .gluten, .nuts], tags: [.lowGI, .omega3, .wholeGrain], ["60 g Haferflocken", "250 ml Milch 1,5 %", "100 g Beeren (TK)", "15 g Walnüsse", "Zimt"]),
        r("overnight-oats-skyr", "Overnight Oats mit Skyr und Apfel", [.breakfast], kcal: 390, p: 24, c: 52, f: 8, sat: 2, fib: 7, sug: 18, salt: 0.2, min: 5, src: .vegetarian, all: [.milk, .gluten], tags: [.lowGI, .wholeGrain], ["50 g Haferflocken", "150 g Skyr", "100 ml Milch", "1 kleiner Apfel", "1 TL Leinsamen"]),
        r("brot-ruehrei-avocado", "Vollkornbrot mit Rührei und Avocado", [.breakfast], kcal: 450, p: 22, c: 32, f: 25, sat: 5, fib: 9, sug: 3, salt: 1.3, min: 10, src: .vegetarian, all: [.gluten, .egg], tags: [.b12, .vitD, .folate, .wholeGrain], ["2 Scheiben Vollkornbrot", "2 Eier", "½ Avocado", "Tomate", "Schnittlauch"]),
        r("quark-leinoel", "Kräuterquark mit Leinöl, Gurke und Vollkornbrot", [.breakfast, .dinner], kcal: 380, p: 30, c: 30, f: 14, sat: 2.5, fib: 5, sug: 7, salt: 1.0, min: 5, src: .vegetarian, all: [.milk, .gluten], tags: [.omega3, .lowGI, .wholeGrain], ["150 g Magerquark", "1 EL Leinöl", "½ Gurke", "1 Scheibe Vollkornbrot", "Kräuter"]),
        r("joghurt-nuss", "Naturjoghurt mit Nüssen und Leinsamen", [.breakfast, .snack], kcal: 360, p: 16, c: 28, f: 20, sat: 4, fib: 6, sug: 14, salt: 0.2, min: 3, src: .vegetarian, all: [.milk, .nuts], tags: [.lowGI, .omega3], ["200 g Naturjoghurt 1,5 %", "20 g Nüsse", "1 EL Leinsamen", "½ Apfel"]),
        r("brot-lachs", "Vollkornbrot mit Räucherlachs und Frischkäse", [.breakfast], kcal: 410, p: 26, c: 34, f: 17, sat: 6, fib: 6, sug: 3, salt: 2.6, min: 5, src: .fish, all: [.fish, .milk, .gluten], tags: [.omega3, .vitD, .b12, .wholeGrain], ["2 Scheiben Vollkornbrot", "60 g Räucherlachs", "30 g Frischkäse", "Gurke", "Dill"]),
        r("ruehrtofu", "Rührtofu mit Spinat auf Vollkornbrot", [.breakfast], kcal: 400, p: 24, c: 34, f: 17, sat: 2.5, fib: 8, sug: 3, salt: 1.2, min: 12, src: .vegan, all: [.soy, .gluten], tags: [.ironRich, .folate, .wholeGrain], ["150 g Tofu natur", "50 g Babyspinat", "2 Scheiben Vollkornbrot", "Kurkuma", "1 TL Rapsöl"]),
        r("chia-pudding", "Chiapudding mit Sojadrink und Mango", [.breakfast], kcal: 340, p: 12, c: 32, f: 17, sat: 2, fib: 12, sug: 15, salt: 0.1, min: 5, src: .vegan, all: [.soy, .nuts], tags: [.omega3, .vitC], ["30 g Chiasamen", "200 ml Sojadrink", "80 g Mango", "10 g Mandelblättchen"]),
        r("omelett-feta", "Gemüse-Omelett mit Feta", [.breakfast, .dinner], kcal: 380, p: 26, c: 8, f: 27, sat: 10, fib: 3, sug: 5, salt: 1.6, min: 12, src: .vegetarian, all: [.egg, .milk], tags: [.lowGI, .b12, .vitD], ["3 Eier", "30 g Feta", "Paprika", "Zwiebel", "Spinat", "1 TL Olivenöl"]),
        r("buchweizen-porridge", "Buchweizen-Porridge mit Birne und Zimt", [.breakfast], kcal: 380, p: 11, c: 62, f: 9, sat: 1.5, fib: 8, sug: 16, salt: 0.1, min: 15, src: .vegan, all: [.soy, .nuts], tags: [.wholeGrain], ["60 g Buchweizenflocken", "250 ml Sojadrink", "1 Birne", "Zimt", "1 TL Walnüsse"]),
        r("brot-huettenkaese", "Vollkornbrot mit Hüttenkäse, Tomate und Kresse", [.breakfast, .dinner], kcal: 340, p: 24, c: 36, f: 9, sat: 4, fib: 7, sug: 5, salt: 1.5, min: 5, src: .vegetarian, all: [.milk, .gluten], tags: [.lowGI, .wholeGrain], ["2 Scheiben Vollkornbrot", "150 g Hüttenkäse", "2 Tomaten", "Kresse"]),
        r("smoothie-bowl", "Grüne Smoothie-Bowl mit Haferflocken", [.breakfast], kcal: 360, p: 13, c: 55, f: 9, sat: 1.5, fib: 9, sug: 24, salt: 0.1, min: 7, src: .vegan, all: [.gluten, .soy], tags: [.vitC, .folate], ["1 Banane", "50 g Spinat", "100 g Beeren", "200 ml Sojadrink", "30 g Haferflocken", "1 TL Hanfsamen"]),
        r("bircher-muesli", "Bircher-Müsli mit Apfel und Mandeln", [.breakfast], kcal: 400, p: 13, c: 56, f: 14, sat: 2, fib: 8, sug: 20, salt: 0.1, min: 5, src: .vegetarian, all: [.milk, .nuts, .gluten], tags: [.wholeGrain], ["50 g Haferflocken", "150 g Joghurt", "1 Apfel gerieben", "15 g Mandeln", "Zitronensaft"]),
        r("spiegelei-spinat", "Spiegelei auf Spinat mit Vollkorntoast", [.breakfast], kcal: 380, p: 21, c: 28, f: 20, sat: 5, fib: 6, sug: 2, salt: 1.1, min: 10, src: .vegetarian, all: [.egg, .gluten], tags: [.ironRich, .folate, .vitD, .b12, .wholeGrain], ["2 Eier", "150 g Spinat", "1 Knoblauchzehe", "2 Scheiben Vollkorntoast", "1 TL Olivenöl"]),
        r("hafer-pfannkuchen", "Haferflocken-Pfannkuchen mit Quark und Beeren", [.breakfast], kcal: 430, p: 30, c: 50, f: 11, sat: 3, fib: 6, sug: 14, salt: 0.4, min: 15, src: .vegetarian, all: [.egg, .milk, .gluten], tags: [.wholeGrain], ["50 g Haferflocken", "1 Ei", "100 g Magerquark", "100 g Beeren", "50 ml Milch"]),
        r("brot-hummus", "Vollkornbrot mit Hummus und Paprika", [.breakfast, .dinner], kcal: 380, p: 14, c: 46, f: 15, sat: 2, fib: 10, sug: 5, salt: 1.3, min: 5, src: .vegan, all: [.gluten, .sesame], tags: [.vitC, .ironRich, .wholeGrain, .lowGI], ["2 Scheiben Vollkornbrot", "60 g Hummus", "1 rote Paprika", "Petersilie"]),

        // MARK: Mittag/Abend
        r("linsen-dal", "Rote-Linsen-Dal mit Naturreis", [.lunch, .dinner], kcal: 520, p: 24, c: 78, f: 11, sat: 1.5, fib: 15, sug: 8, salt: 1.4, min: 30, src: .vegan, tags: [.ironRich, .folate, .lowGI, .potassium, .wholeGrain], ["80 g rote Linsen", "50 g Naturreis", "Tomaten (Dose)", "Zwiebel, Ingwer, Knoblauch", "Currypulver", "1 TL Rapsöl", "Koriander"]),
        r("ofenlachs-brokkoli", "Ofenlachs mit Brokkoli und Kartoffeln", [.lunch, .dinner], kcal: 560, p: 36, c: 42, f: 26, sat: 4, fib: 8, sug: 5, salt: 0.9, min: 30, src: .fish, all: [.fish], tags: [.omega3, .vitD, .b12, .potassium, .vitC], ["130 g Lachsfilet", "250 g Brokkoli", "200 g Kartoffeln", "Zitrone", "1 TL Olivenöl", "Dill"]),
        r("haehnchen-quinoa", "Hähnchen-Quinoa-Bowl mit Gemüse", [.lunch, .dinner], kcal: 540, p: 42, c: 52, f: 16, sat: 3, fib: 9, sug: 7, salt: 1.2, min: 25, src: .poultry, tags: [.lowGI, .vitC], ["130 g Hähnchenbrust", "60 g Quinoa", "Paprika, Gurke, Tomate", "Kichererbsen (50 g)", "Zitronen-Olivenöl-Dressing"]),
        r("chili-sin-carne", "Chili sin Carne mit Kidneybohnen", [.lunch, .dinner], kcal: 480, p: 22, c: 64, f: 12, sat: 2, fib: 18, sug: 12, salt: 1.5, min: 35, src: .vegan, all: [.gluten], tags: [.ironRich, .lowGI, .potassium, .vitC], ["150 g Kidneybohnen", "100 g Mais", "Paprika, Zwiebel", "Tomaten (Dose)", "Chili, Kreuzkümmel", "1 TL Rapsöl", "Vollkornbrot oder Reis"]),
        r("linsen-bolognese", "Vollkornnudeln mit Linsen-Bolognese", [.lunch, .dinner], kcal: 560, p: 27, c: 82, f: 12, sat: 2, fib: 16, sug: 12, salt: 1.3, min: 30, src: .vegan, all: [.gluten, .celery], tags: [.ironRich, .lowGI, .wholeGrain], ["80 g Vollkornnudeln", "60 g Tellerlinsen", "Möhre, Sellerie, Zwiebel", "Tomaten passiert", "1 TL Olivenöl", "Oregano"]),
        r("kichererbsen-curry", "Kichererbsen-Spinat-Curry mit Reis", [.lunch, .dinner], kcal: 540, p: 19, c: 76, f: 16, sat: 6, fib: 13, sug: 9, salt: 1.4, min: 30, src: .vegan, tags: [.ironRich, .folate, .vitC], ["150 g Kichererbsen", "150 g Spinat", "100 ml Kokosmilch light", "Tomaten", "60 g Basmatireis", "Currypaste"]),
        r("puten-paprika", "Putenpfanne mit Paprika und Vollkornreis", [.lunch, .dinner], kcal: 520, p: 40, c: 58, f: 12, sat: 2.5, fib: 7, sug: 8, salt: 1.3, min: 25, src: .poultry, tags: [.vitC, .wholeGrain, .b12], ["130 g Putenbrust", "2 Paprika", "Zwiebel", "60 g Vollkornreis", "Paprikapulver", "1 TL Rapsöl"]),
        r("forelle-kartoffelsalat", "Gebratene Forelle mit Kartoffelsalat (Essig-Öl)", [.lunch, .dinner], kcal: 520, p: 32, c: 40, f: 24, sat: 3.5, fib: 5, sug: 4, salt: 1.4, min: 30, src: .fish, all: [.fish, .mustard], tags: [.omega3, .vitD, .b12, .potassium], ["1 Forellenfilet (130 g)", "200 g Kartoffeln", "Gurke, Radieschen", "Essig, Senf, Rapsöl", "Schnittlauch"]),
        r("minestrone-bohnen", "Minestrone mit weißen Bohnen", [.lunch, .dinner], kcal: 380, p: 16, c: 54, f: 9, sat: 1.5, fib: 13, sug: 10, salt: 1.6, min: 35, src: .vegan, all: [.celery, .gluten], tags: [.potassium, .lowGI, .vitC], ["120 g weiße Bohnen", "Möhre, Sellerie, Zucchini", "Tomaten", "30 g Vollkornnudeln", "Gemüsebrühe", "Basilikum"]),
        r("rind-brokkoli", "Rinderstreifen mit Brokkoli und Reis", [.lunch, .dinner], kcal: 560, p: 38, c: 56, f: 18, sat: 6, fib: 6, sug: 6, salt: 1.9, min: 25, src: .redMeat, all: [.soy, .gluten], tags: [.ironRich, .b12, .vitC], ["120 g Rinderhüfte", "250 g Brokkoli", "60 g Reis", "Sojasoße", "Ingwer, Knoblauch", "1 TL Rapsöl"]),
        r("tofu-wok", "Tofu-Gemüse-Wok mit Vollkornnudeln", [.lunch, .dinner], kcal: 520, p: 26, c: 62, f: 17, sat: 2.5, fib: 10, sug: 10, salt: 1.8, min: 25, src: .vegan, all: [.soy, .gluten, .sesame], tags: [.ironRich, .vitC, .wholeGrain], ["150 g Tofu", "Pak Choi, Möhre, Paprika", "70 g Vollkornnudeln", "Sojasoße", "Sesam", "1 TL Rapsöl"]),
        r("bulgur-salat", "Bulgursalat mit Kichererbsen und Feta", [.lunch, .dinner], kcal: 500, p: 20, c: 62, f: 18, sat: 6, fib: 12, sug: 7, salt: 1.6, min: 20, src: .vegetarian, all: [.gluten, .milk], tags: [.wholeGrain, .vitC], ["60 g Bulgur", "100 g Kichererbsen", "30 g Feta", "Gurke, Tomate, Petersilie", "Zitrone, Olivenöl"]),
        r("ofenkartoffel-quark", "Ofenkartoffeln mit Kräuterquark und Gurkensalat", [.lunch, .dinner], kcal: 440, p: 26, c: 58, f: 10, sat: 4, fib: 7, sug: 7, salt: 0.9, min: 40, src: .vegetarian, all: [.milk], tags: [.potassium], ["300 g Kartoffeln", "200 g Magerquark", "Kräuter", "1 Gurke", "1 TL Olivenöl"]),
        r("hering-pellkartoffeln", "Hering mit Pellkartoffeln und Dill-Joghurt", [.lunch, .dinner], kcal: 540, p: 28, c: 42, f: 28, sat: 6, fib: 6, sug: 6, salt: 2.4, min: 25, src: .fish, all: [.fish, .milk], tags: [.omega3, .vitD, .b12, .highPurine, .potassium], ["2 Heringsfilets (100 g)", "250 g Kartoffeln", "100 g Joghurt", "Dill, Zwiebel", "Grüne Bohnen"]),
        r("gefuellte-paprika", "Gefüllte Paprika mit Hirse und Feta", [.lunch, .dinner], kcal: 460, p: 18, c: 54, f: 18, sat: 7, fib: 8, sug: 12, salt: 1.4, min: 40, src: .vegetarian, all: [.milk], tags: [.vitC], ["2 Paprika", "60 g Hirse", "40 g Feta", "Tomaten", "Zucchini", "Kräuter"]),
        r("haehnchen-curry", "Hähnchen-Gemüse-Curry mit Basmati", [.lunch, .dinner], kcal: 560, p: 38, c: 62, f: 16, sat: 5, fib: 6, sug: 9, salt: 1.5, min: 30, src: .poultry, tags: [.vitC, .b12], ["130 g Hähnchenbrust", "Blumenkohl, Erbsen, Paprika", "100 ml Kokosmilch light", "60 g Basmatireis", "Currypaste"]),
        r("linsensalat-walnuss", "Linsensalat mit Rucola, Walnüssen und Apfel", [.lunch, .dinner], kcal: 470, p: 21, c: 48, f: 20, sat: 2.5, fib: 14, sug: 10, salt: 0.8, min: 25, src: .vegan, all: [.nuts, .mustard], tags: [.ironRich, .folate, .lowGI, .omega3], ["80 g Belugalinsen", "Rucola", "1 Apfel", "20 g Walnüsse", "Senf-Essig-Dressing", "Rote Zwiebel"]),
        r("wrap-haehnchen", "Vollkorn-Wrap mit Hähnchen und Salat", [.lunch, .dinner], kcal: 480, p: 34, c: 46, f: 16, sat: 4, fib: 7, sug: 5, salt: 1.8, min: 15, src: .poultry, all: [.gluten, .milk], tags: [.wholeGrain], ["1 großer Vollkornwrap", "100 g Hähnchenbrust", "Salat, Tomate, Gurke", "Joghurt-Kräuter-Soße"]),
        r("kabeljau-senf", "Kabeljau in Senfsoße mit Kartoffeln und Erbsen", [.lunch, .dinner], kcal: 480, p: 38, c: 48, f: 12, sat: 5, fib: 8, sug: 6, salt: 1.3, min: 30, src: .fish, all: [.fish, .milk, .mustard], tags: [.b12, .potassium], ["150 g Kabeljau", "200 g Kartoffeln", "100 g Erbsen", "Senf, Milch, wenig Butter"]),
        r("spaghetti-spinat", "Vollkorn-Spaghetti mit Spinat, Knoblauch und Parmesan", [.lunch, .dinner], kcal: 540, p: 22, c: 74, f: 16, sat: 5, fib: 11, sug: 5, salt: 1.0, min: 20, src: .vegetarian, all: [.gluten, .milk], tags: [.ironRich, .folate, .wholeGrain], ["90 g Vollkornspaghetti", "200 g Spinat", "Knoblauch", "15 g Parmesan", "1 EL Olivenöl", "Zitrone"]),
        r("graupen-eintopf", "Graupen-Gemüse-Eintopf", [.lunch, .dinner], kcal: 420, p: 14, c: 70, f: 8, sat: 1, fib: 12, sug: 8, salt: 1.7, min: 40, src: .vegan, all: [.gluten, .celery], tags: [.lowGI, .potassium, .wholeGrain], ["60 g Perlgraupen", "Möhre, Sellerie, Lauch, Kartoffel", "Gemüsebrühe", "Petersilie"]),
        r("thunfisch-salat", "Salat mit Thunfisch, Ei und Bohnen", [.lunch, .dinner], kcal: 450, p: 36, c: 22, f: 24, sat: 4, fib: 7, sug: 5, salt: 1.6, min: 15, src: .fish, all: [.fish, .egg, .mustard, .gluten], tags: [.lowGI, .b12, .vitD], ["1 Dose Thunfisch im eigenen Saft", "1 Ei", "100 g grüne Bohnen", "Salat, Tomaten", "Senf-Olivenöl-Dressing", "1 Scheibe Vollkornbrot"]),
        r("ofen-haehnchen-suesskartoffel", "Ofen-Hähnchen mit Süßkartoffel und grünen Bohnen", [.lunch, .dinner], kcal: 580, p: 38, c: 50, f: 24, sat: 6, fib: 9, sug: 12, salt: 1.1, min: 45, src: .poultry, tags: [.potassium, .vitC], ["1 Hähnchenschenkel ohne Haut", "250 g Süßkartoffel", "150 g grüne Bohnen", "Paprikapulver", "1 TL Olivenöl"]),
        r("shakshuka-bohnen", "Shakshuka mit Bohnen und Vollkornbrot", [.breakfast, .lunch, .dinner], kcal: 470, p: 24, c: 48, f: 18, sat: 4.5, fib: 12, sug: 12, salt: 1.6, min: 25, src: .vegetarian, all: [.egg, .gluten], tags: [.vitC, .folate, .lowGI], ["2 Eier", "Tomaten (Dose)", "Paprika, Zwiebel", "100 g weiße Bohnen", "Kreuzkümmel", "1 Scheibe Vollkornbrot"]),
        r("gerstotto-pilze", "Gerstotto mit Pilzen und Parmesan", [.lunch, .dinner], kcal: 500, p: 17, c: 72, f: 14, sat: 5, fib: 12, sug: 4, salt: 1.3, min: 40, src: .vegetarian, all: [.gluten, .milk, .celery], tags: [.lowGI, .wholeGrain], ["70 g Perlgraupen", "250 g Champignons", "Zwiebel", "Gemüsebrühe", "15 g Parmesan", "Thymian"]),
        r("lachs-spinat-nudeln", "Vollkornnudeln mit Lachs und Spinat", [.lunch, .dinner], kcal: 600, p: 36, c: 64, f: 21, sat: 4, fib: 10, sug: 4, salt: 1.1, min: 20, src: .fish, all: [.fish, .gluten, .milk], tags: [.omega3, .vitD, .b12, .ironRich, .folate, .wholeGrain], ["80 g Vollkornnudeln", "100 g Lachs", "150 g Spinat", "Knoblauch", "50 ml Kochsahne 15 %", "Zitrone"]),
        r("huehnersuppe", "Hühnersuppe mit Gemüse und Vollkornnudeln", [.lunch, .dinner], kcal: 420, p: 32, c: 40, f: 12, sat: 3, fib: 6, sug: 6, salt: 2.0, min: 40, src: .poultry, all: [.gluten, .celery], tags: [.b12, .potassium], ["120 g Hähnchenbrust", "Möhre, Sellerie, Lauch", "40 g Vollkornnudeln", "Brühe", "Petersilie"]),
        r("falafel-bowl", "Ofen-Falafel-Bowl mit Joghurt-Dip", [.lunch, .dinner], kcal: 520, p: 21, c: 62, f: 19, sat: 4, fib: 15, sug: 9, salt: 1.7, min: 35, src: .vegetarian, all: [.sesame, .milk], tags: [.ironRich, .vitC, .lowGI], ["150 g Kichererbsen (für Falafel)", "Salat, Gurke, Tomate", "Rotkohl", "100 g Joghurt mit Tahin", "Petersilie, Kreuzkümmel"]),
        r("rinderhack-zucchini", "Mageres Rinderhack mit Zucchininudeln und Tomate", [.lunch, .dinner], kcal: 450, p: 34, c: 20, f: 25, sat: 9, fib: 6, sug: 12, salt: 1.3, min: 25, src: .redMeat, all: [.milk], tags: [.ironRich, .b12, .lowGI], ["125 g Rinderhack (mager)", "2 Zucchini", "Tomaten passiert", "Zwiebel, Knoblauch", "10 g Parmesan"]),
        r("schweinefilet-rotkohl", "Schweinefilet mit Rotkohl und Kartoffeln", [.lunch, .dinner], kcal: 520, p: 36, c: 52, f: 15, sat: 4, fib: 9, sug: 14, salt: 1.4, min: 35, src: .pork, tags: [.b12, .vitC, .potassium], ["130 g Schweinefilet", "200 g Rotkohl", "200 g Kartoffeln", "Apfel", "1 TL Rapsöl"]),
        r("tofu-erdnuss", "Tofu mit Erdnusssoße, Brokkoli und Reis", [.lunch, .dinner], kcal: 600, p: 28, c: 62, f: 26, sat: 5, fib: 8, sug: 9, salt: 1.7, min: 25, src: .vegan, all: [.soy, .peanut, .gluten], tags: [.ironRich, .vitC], ["150 g Tofu", "250 g Brokkoli", "60 g Reis", "20 g Erdnussmus", "Sojasoße, Limette"]),
        r("makrele-rote-bete", "Geräucherte Makrele auf Rote-Bete-Salat mit Vollkornbrot", [.lunch, .dinner], kcal: 520, p: 26, c: 36, f: 30, sat: 6, fib: 8, sug: 11, salt: 2.3, min: 15, src: .fish, all: [.fish, .gluten], tags: [.omega3, .vitD, .b12, .highPurine, .folate, .wholeGrain], ["80 g geräucherte Makrele", "200 g Rote Bete (gekocht)", "Apfel, Meerrettich", "1 Scheibe Vollkornbrot", "Feldsalat"]),
        r("bratkartoffel-gemuese-ei", "Bratkartoffel-Gemüsepfanne mit Spiegelei", [.lunch, .dinner], kcal: 480, p: 20, c: 46, f: 23, sat: 5, fib: 7, sug: 6, salt: 1.2, min: 25, src: .vegetarian, all: [.egg], tags: [.potassium, .vitC, .b12], ["250 g Kartoffeln (vorgekocht)", "Paprika, Zucchini, Zwiebel", "2 Eier", "1 EL Rapsöl"]),
        r("pute-ratatouille", "Putenschnitzel mit Ratatouille und Hirse", [.lunch, .dinner], kcal: 500, p: 40, c: 50, f: 14, sat: 2.5, fib: 8, sug: 10, salt: 1.1, min: 35, src: .poultry, tags: [.vitC, .b12], ["130 g Putenschnitzel", "Aubergine, Zucchini, Paprika, Tomate", "60 g Hirse", "1 EL Olivenöl", "Kräuter der Provence"]),
        r("quinoa-bohnen-salat", "Quinoa-Salat mit schwarzen Bohnen, Mais und Avocado", [.lunch, .dinner], kcal: 520, p: 19, c: 62, f: 21, sat: 3, fib: 16, sug: 6, salt: 0.9, min: 20, src: .vegan, tags: [.lowGI, .folate, .potassium, .vitC], ["60 g Quinoa", "120 g schwarze Bohnen", "80 g Mais", "½ Avocado", "Limette, Koriander", "Paprika"]),
        r("linseneintopf", "Linseneintopf mit Möhren (ohne Wurst)", [.lunch, .dinner], kcal: 450, p: 24, c: 66, f: 8, sat: 1, fib: 16, sug: 9, salt: 1.6, min: 40, src: .vegan, all: [.celery], tags: [.ironRich, .lowGI, .folate, .potassium], ["90 g Tellerlinsen", "Möhren, Sellerie, Kartoffel", "Zwiebel", "Gemüsebrühe", "Essig, Majoran"]),
        r("garnelen-pfanne", "Garnelen-Gemüse-Pfanne mit Vollkornreis", [.lunch, .dinner], kcal: 480, p: 32, c: 58, f: 12, sat: 2, fib: 6, sug: 7, salt: 1.6, min: 20, src: .fish, all: [.shellfish], tags: [.b12, .vitC, .wholeGrain], ["150 g Garnelen", "Zuckerschoten, Paprika, Frühlingszwiebel", "60 g Vollkornreis", "Knoblauch, Chili", "1 TL Rapsöl"]),
        r("blumenkohl-curry", "Blumenkohl-Kichererbsen-Curry", [.lunch, .dinner], kcal: 440, p: 17, c: 52, f: 18, sat: 6, fib: 14, sug: 11, salt: 1.3, min: 30, src: .vegan, tags: [.vitC, .lowGI, .folate], ["300 g Blumenkohl", "120 g Kichererbsen", "100 ml Kokosmilch light", "Tomaten", "Currypulver", "Koriander"]),
        r("seelachs-gemuesereis", "Seelachs mit Gemüsereis", [.lunch, .dinner], kcal: 460, p: 34, c: 54, f: 11, sat: 1.5, fib: 5, sug: 5, salt: 1.0, min: 25, src: .fish, all: [.fish], tags: [.b12, .vitC], ["150 g Seelachsfilet", "60 g Reis", "Erbsen, Möhre, Paprika", "Zitrone", "1 TL Rapsöl"]),
        r("kartoffel-auflauf", "Kartoffel-Gemüse-Auflauf mit wenig Käse", [.lunch, .dinner], kcal: 520, p: 22, c: 56, f: 22, sat: 11, fib: 8, sug: 9, salt: 1.4, min: 50, src: .vegetarian, all: [.milk, .egg], tags: [.potassium], ["250 g Kartoffeln", "Brokkoli, Möhre", "1 Ei, 100 ml Milch", "30 g Bergkäse"]),
        r("haehnchen-salat-joghurt", "Hähnchensalat mit Joghurtdressing und Vollkornbrot", [.lunch, .dinner], kcal: 450, p: 38, c: 36, f: 16, sat: 3.5, fib: 7, sug: 7, salt: 1.5, min: 20, src: .poultry, all: [.milk, .gluten], tags: [.vitC, .wholeGrain], ["120 g Hähnchenbrust", "Blattsalat, Gurke, Tomate, Paprika", "100 g Joghurt", "1 Scheibe Vollkornbrot", "1 TL Olivenöl"]),
        r("tempeh-bowl", "Tempeh-Gemüse-Bowl mit Hirse", [.lunch, .dinner], kcal: 520, p: 28, c: 56, f: 20, sat: 3, fib: 12, sug: 7, salt: 1.2, min: 25, src: .vegan, all: [.soy, .gluten, .sesame], tags: [.ironRich, .vitC, .lowGI], ["120 g Tempeh", "60 g Hirse", "Grünkohl oder Spinat", "Möhre, Rotkohl", "Sojasoße, Sesamöl"]),
        r("gemuese-omelett-salat", "Kräuter-Omelett mit großem Salat", [.dinner], kcal: 400, p: 24, c: 14, f: 27, sat: 7, fib: 6, sug: 7, salt: 1.2, min: 15, src: .vegetarian, all: [.egg], tags: [.lowGI, .b12, .vitD, .folate], ["3 Eier", "Kräuter", "Blattsalat, Tomate, Gurke", "1 EL Olivenöl", "Essig"]),
        r("linsen-suppe-kokos", "Möhren-Linsen-Suppe mit Ingwer", [.lunch, .dinner], kcal: 400, p: 18, c: 56, f: 11, sat: 4, fib: 12, sug: 12, salt: 1.4, min: 30, src: .vegan, all: [.gluten, .celery], tags: [.lowGI, .ironRich, .potassium], ["60 g rote Linsen", "300 g Möhren", "Ingwer", "50 ml Kokosmilch light", "Gemüsebrühe", "1 Scheibe Vollkornbrot"]),
        r("sardinen-tomate-brot", "Sardinen in Tomate mit Vollkornbrot und Salat", [.lunch, .dinner], kcal: 460, p: 28, c: 36, f: 22, sat: 5, fib: 7, sug: 6, salt: 2.0, min: 10, src: .fish, all: [.fish, .gluten], tags: [.omega3, .vitD, .b12, .highPurine, .wholeGrain], ["1 Dose Sardinen in Tomate", "2 Scheiben Vollkornbrot", "Salat, Zwiebel", "Zitrone"]),

        // MARK: Snacks
        r("apfel-mandeln", "Apfel mit einer Handvoll Mandeln", [.snack], kcal: 210, p: 6, c: 22, f: 12, sat: 1, fib: 6, sug: 17, salt: 0, min: 1, src: .vegan, all: [.nuts], tags: [.lowGI], ["1 Apfel", "20 g Mandeln"]),
        r("skyr-beeren", "Skyr mit Beeren", [.snack, .breakfast], kcal: 170, p: 20, c: 18, f: 1, sat: 0.5, fib: 3, sug: 14, salt: 0.2, min: 2, src: .vegetarian, all: [.milk], tags: [.vitC], ["150 g Skyr", "100 g Beeren"]),
        r("gemuese-hummus", "Gemüsesticks mit Hummus", [.snack], kcal: 190, p: 7, c: 18, f: 10, sat: 1.3, fib: 7, sug: 6, salt: 0.7, min: 5, src: .vegan, all: [.sesame], tags: [.vitC, .lowGI], ["Möhre, Paprika, Gurke", "50 g Hummus"]),
        r("walnuss-schokolade", "Walnüsse und zwei Stück Zartbitterschokolade (85 %)", [.snack], kcal: 240, p: 5, c: 8, f: 21, sat: 5, fib: 3, sug: 4, salt: 0, min: 1, src: .vegan, all: [.nuts], tags: [.omega3, .lowGI], ["20 g Walnüsse", "15 g Zartbitterschokolade 85 %"]),
        r("gekochte-eier", "Zwei gekochte Eier mit Tomate", [.snack], kcal: 180, p: 14, c: 4, f: 11, sat: 3.5, fib: 1, sug: 3, salt: 0.4, min: 10, src: .vegetarian, all: [.egg], tags: [.b12, .vitD, .lowGI], ["2 Eier", "1 Tomate", "Pfeffer"]),
        r("kefir-leinsamen", "Kefir mit Leinsamen", [.snack], kcal: 170, p: 9, c: 13, f: 9, sat: 2.5, fib: 3, sug: 12, salt: 0.3, min: 1, src: .vegetarian, all: [.milk], tags: [.omega3], ["250 ml Kefir", "1 EL geschrotete Leinsamen"]),
        r("edamame", "Edamame mit etwas Meersalz", [.snack], kcal: 190, p: 17, c: 9, f: 9, sat: 1, fib: 8, sug: 3, salt: 0.8, min: 6, src: .vegan, all: [.soy], tags: [.folate, .lowGI], ["150 g Edamame (TK, in Schote)", "Meersalz"]),
        r("knaecke-frischkaese", "Vollkorn-Knäckebrot mit Frischkäse und Radieschen", [.snack], kcal: 200, p: 9, c: 24, f: 7, sat: 4, fib: 5, sug: 3, salt: 0.9, min: 3, src: .vegetarian, all: [.gluten, .milk], tags: [.wholeGrain], ["2 Scheiben Vollkorn-Knäckebrot", "40 g Frischkäse light", "Radieschen"]),
        r("banane-erdnussmus", "Banane mit Erdnussmus", [.snack], kcal: 230, p: 6, c: 30, f: 10, sat: 2, fib: 4, sug: 17, salt: 0, min: 1, src: .vegan, all: [.peanut], tags: [.potassium], ["1 Banane", "15 g Erdnussmus"]),
        r("huettenkaese-gurke", "Hüttenkäse mit Gurke und Pfeffer", [.snack], kcal: 150, p: 18, c: 6, f: 5, sat: 3, fib: 1, sug: 5, salt: 0.8, min: 2, src: .vegetarian, all: [.milk], tags: [.lowGI], ["150 g Hüttenkäse", "½ Gurke"]),
    ]
    // swiftlint:enable line_length

    public static func recipe(id: String) -> Recipe? {
        all.first { $0.id == id }
    }
}
