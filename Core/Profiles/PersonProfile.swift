import Foundation

/// Gesundheitsziel einer Person (für Essensplan, Coach, Bericht).
public enum HealthGoal: String, Codable, CaseIterable, Sendable, Identifiable {
    case loseWeight, buildMuscle, bloodSugar, cholesterol, bloodPressure, liver, kidney, sleep, endurance, longevity, energy

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .loseWeight: return "Abnehmen"
        case .buildMuscle: return "Muskeln aufbauen"
        case .bloodSugar: return "Blutzucker senken"
        case .cholesterol: return "Cholesterin senken"
        case .bloodPressure: return "Blutdruck senken"
        case .liver: return "Leber entlasten"
        case .kidney: return "Niere schonen"
        case .sleep: return "Besser schlafen"
        case .endurance: return "Ausdauer"
        case .longevity: return "Gesund älter werden"
        case .energy: return "Mehr Energie"
        }
    }
}

/// Ernährungsform.
public enum DietStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case omnivore, flexitarian, pescetarian, vegetarian, vegan

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .omnivore: return "Alles"
        case .flexitarian: return "Wenig Fleisch"
        case .pescetarian: return "Fisch, kein Fleisch"
        case .vegetarian: return "Vegetarisch"
        case .vegan: return "Vegan"
        }
    }
}

/// Allergene/Unverträglichkeiten, nach denen der Essensplan filtert (14 EU-Hauptallergene, gekürzt).
public enum Allergen: String, Codable, CaseIterable, Sendable, Identifiable {
    case gluten, milk, egg, nuts, peanut, fish, shellfish, soy, celery, mustard, sesame, pork

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .gluten: return "Gluten"
        case .milk: return "Milch/Laktose"
        case .egg: return "Ei"
        case .nuts: return "Schalenfrüchte (Nüsse)"
        case .peanut: return "Erdnuss"
        case .fish: return "Fisch"
        case .shellfish: return "Krebstiere/Muscheln"
        case .soy: return "Soja"
        case .celery: return "Sellerie"
        case .mustard: return "Senf"
        case .sesame: return "Sesam"
        case .pork: return "Schwein (kein Allergen, aber oft gemieden)"
        }
    }
}

/// Eine Person in Henda (Ich, Vater, Mutter …). Laborwerte, Messungen und DNA liegen in
/// einer eigenen Körper-Datei je Person (`ProfileStore.bodyFileName`).
public struct PersonProfile: Codable, Identifiable, Sendable, Equatable {
    public var id: String
    public var name: String
    /// Geburtsdatum yyyy-MM-dd (genauer als nur das Alter).
    public var birthday: String?
    /// Alter in Jahren, falls kein Geburtsdatum bekannt ist (z. B. nach der Migration).
    public var ageYears: Int?
    public var sex: BiologicalSex
    public var heightCm: Double?
    public var weightKg: Double?
    /// Dieses Profil gehört zum iPhone: nur hier fließen Apple Health, Google Health und Pulsoid ein.
    public var isThisDevice: Bool
    public var goals: [HealthGoal]
    public var goalNote: String
    public var diagnoses: String
    public var medications: String
    public var allergiesNote: String
    public var avoid: [Allergen]
    public var diet: DietStyle
    public var foodLikes: String
    public var foodDislikes: String
    public var notes: String
    /// Darf das Profil an die KI (Gemini) gesendet werden? Standard: aus, bis der Nutzer zustimmt.
    public var aiSharing: Bool
    public var createdAt: Date

    public init(id: String = UUID().uuidString, name: String, birthday: String? = nil, ageYears: Int? = nil,
                sex: BiologicalSex = .unspecified, heightCm: Double? = nil, weightKg: Double? = nil,
                isThisDevice: Bool = false, goals: [HealthGoal] = [], goalNote: String = "", diagnoses: String = "",
                medications: String = "", allergiesNote: String = "", avoid: [Allergen] = [], diet: DietStyle = .omnivore,
                foodLikes: String = "", foodDislikes: String = "", notes: String = "", aiSharing: Bool = false,
                createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.birthday = birthday
        self.ageYears = ageYears
        self.sex = sex
        self.heightCm = heightCm
        self.weightKg = weightKg
        self.isThisDevice = isThisDevice
        self.goals = goals
        self.goalNote = goalNote
        self.diagnoses = diagnoses
        self.medications = medications
        self.allergiesNote = allergiesNote
        self.avoid = avoid
        self.diet = diet
        self.foodLikes = foodLikes
        self.foodDislikes = foodDislikes
        self.notes = notes
        self.aiSharing = aiSharing
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id, name, birthday, ageYears, sex, heightCm, weightKg, isThisDevice, goals, goalNote, diagnoses, medications
        case allergiesNote, avoid, diet, foodLikes, foodDislikes, notes, aiSharing, createdAt
    }

    // Tolerant laden: unbekannte Ziele/Allergene werden übersprungen, fehlende Felder bekommen Standardwerte.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Profil"
        birthday = try c.decodeIfPresent(String.self, forKey: .birthday)
        ageYears = try c.decodeIfPresent(Int.self, forKey: .ageYears)
        sex = (try? c.decodeIfPresent(BiologicalSex.self, forKey: .sex)) ?? .unspecified
        heightCm = try c.decodeIfPresent(Double.self, forKey: .heightCm)
        weightKg = try c.decodeIfPresent(Double.self, forKey: .weightKg)
        isThisDevice = try c.decodeIfPresent(Bool.self, forKey: .isThisDevice) ?? false
        goals = (try c.decodeIfPresent([String].self, forKey: .goals) ?? []).compactMap(HealthGoal.init(rawValue:))
        goalNote = try c.decodeIfPresent(String.self, forKey: .goalNote) ?? ""
        diagnoses = try c.decodeIfPresent(String.self, forKey: .diagnoses) ?? ""
        medications = try c.decodeIfPresent(String.self, forKey: .medications) ?? ""
        allergiesNote = try c.decodeIfPresent(String.self, forKey: .allergiesNote) ?? ""
        avoid = (try c.decodeIfPresent([String].self, forKey: .avoid) ?? []).compactMap(Allergen.init(rawValue:))
        diet = (try? c.decodeIfPresent(DietStyle.self, forKey: .diet)) ?? .omnivore
        foodLikes = try c.decodeIfPresent(String.self, forKey: .foodLikes) ?? ""
        foodDislikes = try c.decodeIfPresent(String.self, forKey: .foodDislikes) ?? ""
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        aiSharing = try c.decodeIfPresent(Bool.self, forKey: .aiSharing) ?? false
        createdAt = (try? c.decodeIfPresent(Date.self, forKey: .createdAt)) ?? Date()
    }

    /// Alter am Stichtag: aus dem Geburtsdatum, sonst die gespeicherte Jahreszahl.
    public func age(on day: Date = Date()) -> Int? {
        if let birthday, let born = DayKey.date(from: birthday) {
            return Calendar.current.dateComponents([.year], from: born, to: day).year
        }
        return ageYears
    }

    /// Genaues Alter in Jahren mit Nachkommastellen (für das Henda-Alter).
    public func exactAge(on day: Date = Date()) -> Double? {
        if let birthday, let born = DayKey.date(from: birthday) {
            return day.timeIntervalSince(born) / (365.2425 * 86400)
        }
        return ageYears.map(Double.init)
    }

    public var initials: String {
        let parts = name.split(separator: " ").filter { $0.first?.isLetter == true }.prefix(2)
        let letters = parts.compactMap { $0.first.map(String.init) }.joined()
        return letters.isEmpty ? "?" : letters.uppercased()
    }

    /// Hat das Profil Freitext-Notizen zu Gesundheit/Essen?
    public var hasNotes: Bool {
        ![diagnoses, medications, allergiesNote, foodLikes, foodDislikes, notes, goalNote]
            .allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}

/// Inhalt von profiles.json.
public struct ProfilesFile: Codable, Sendable, Equatable {
    public static let currentVersion = 1

    public var version: Int
    public var activeID: String?
    public var profiles: [PersonProfile]

    public init(version: Int = ProfilesFile.currentVersion, activeID: String? = nil, profiles: [PersonProfile] = []) {
        self.version = version
        self.activeID = activeID
        self.profiles = profiles
    }
}
