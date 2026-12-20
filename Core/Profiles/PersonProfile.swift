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

/// Erkrankungen, die Essensplan, Schlaf und Training gezielt berücksichtigen (Laborwerte reichen dafür nicht).
public enum HealthCondition: String, Codable, CaseIterable, Sendable, Identifiable {
    case reflux, gastritis, diverticulosis, fattyLiver, sleepApnea, atrialFibrillation, hypertension, gout, kidneyDisease, diabetes
    case hypercholesterolemia

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .reflux: return "Reflux (Sodbrennen)"
        case .gastritis: return "Gastritis"
        case .diverticulosis: return "Divertikulose"
        case .fattyLiver: return "Fettleber"
        case .sleepApnea: return "Schlafapnoe"
        case .atrialFibrillation: return "Vorhofflimmern"
        case .hypertension: return "Bluthochdruck"
        case .gout: return "Gicht"
        case .kidneyDisease: return "Nierenerkrankung"
        case .diabetes: return "Diabetes"
        case .hypercholesterolemia: return "Erhöhtes Cholesterin"
        }
    }
}

/// Körperliche Einschränkung fürs Training.
public enum BodyRestriction: String, Codable, CaseIterable, Sendable, Identifiable {
    case shoulder, knee, back, hip, wrist

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .shoulder: return "Schulter"
        case .knee: return "Knie"
        case .back: return "Rücken"
        case .hip: return "Hüfte"
        case .wrist: return "Handgelenk"
        }
    }

    /// Was beim Training zu meiden ist (allgemein, ersetzt keine ärztliche Freigabe).
    public var avoidText: String {
        switch self {
        case .shoulder: return "keine Überkopf-Übungen, kein Bankdrücken, keine Klimmzüge – Beine, Rumpf und lockere Ausdauer gehen meist"
        case .knee: return "keine tiefen Kniebeugen, Sprünge und Bergabläufe – Rad, Schwimmen und Gerätetraining mit kleinem Winkel gehen meist"
        case .back: return "kein schweres Heben mit rundem Rücken, keine Sit-ups – Gehen, Schwimmen, Rumpfstabilität gehen meist"
        case .hip: return "keine tiefen Ausfallschritte und Sprünge – Rad und Schwimmen gehen meist"
        case .wrist: return "keine Liegestütze/Planks auf der Hand – Fäuste oder Unterarme, Maschinen gehen meist"
        }
    }
}

/// Ein Medikament mit Herkunft (aus Arztbrief, Plan, eigener Angabe).
public struct MedicationEntry: Codable, Sendable, Identifiable, Equatable {
    public var id: String
    public var name: String
    /// z. B. „40 mg“.
    public var dose: String
    /// z. B. „1-0-0“ oder „bei Bedarf“.
    public var schedule: String
    /// yyyy-MM-dd, seit wann bzw. Datum der Quelle.
    public var since: String?
    /// Woher die Angabe stammt (z. B. „Notaufnahmebrief 26.10.2026“).
    public var source: String
    public var active: Bool

    public init(id: String = UUID().uuidString, name: String, dose: String = "", schedule: String = "", since: String? = nil,
                source: String = "", active: Bool = true) {
        self.id = id
        self.name = name
        self.dose = dose
        self.schedule = schedule
        self.since = since
        self.source = source
        self.active = active
    }

    enum CodingKeys: String, CodingKey { case id, name, dose, schedule, since, source, active }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        dose = try c.decodeIfPresent(String.self, forKey: .dose) ?? ""
        schedule = try c.decodeIfPresent(String.self, forKey: .schedule) ?? ""
        since = try c.decodeIfPresent(String.self, forKey: .since)
        source = try c.decodeIfPresent(String.self, forKey: .source) ?? ""
        active = try c.decodeIfPresent(Bool.self, forKey: .active) ?? true
    }

    /// „Pantoprazol 40 mg 1-0-0 (seit …, Quelle)“.
    public var text: String {
        var t = [name, dose, schedule].filter { !$0.isEmpty }.joined(separator: " ")
        var extra: [String] = []
        if let since { extra.append("seit \(since)") }
        if !source.isEmpty { extra.append(source) }
        if !active { extra.append("abgesetzt") }
        if !extra.isEmpty { t += " (\(extra.joined(separator: ", ")))" }
        return t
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
    /// Erkrankungen und Einschränkungen als feste Felder (Henda 0.5, ergänzt die Freitexte).
    public var conditions: [HealthCondition]
    public var restrictions: [BodyRestriction]
    public var medicationList: [MedicationEntry]
    /// Darf das Profil an die KI (Gemini) gesendet werden? Standard: aus, bis der Nutzer zustimmt.
    public var aiSharing: Bool
    public var createdAt: Date

    public init(id: String = UUID().uuidString, name: String, birthday: String? = nil, ageYears: Int? = nil,
                sex: BiologicalSex = .unspecified, heightCm: Double? = nil, weightKg: Double? = nil,
                isThisDevice: Bool = false, goals: [HealthGoal] = [], goalNote: String = "", diagnoses: String = "",
                medications: String = "", allergiesNote: String = "", avoid: [Allergen] = [], diet: DietStyle = .omnivore,
                foodLikes: String = "", foodDislikes: String = "", notes: String = "", conditions: [HealthCondition] = [],
                restrictions: [BodyRestriction] = [], medicationList: [MedicationEntry] = [], aiSharing: Bool = false,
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
        self.conditions = conditions
        self.restrictions = restrictions
        self.medicationList = medicationList
        self.aiSharing = aiSharing
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id, name, birthday, ageYears, sex, heightCm, weightKg, isThisDevice, goals, goalNote, diagnoses, medications
        case allergiesNote, avoid, diet, foodLikes, foodDislikes, notes, aiSharing, createdAt
        case conditions, restrictions, medicationList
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
        conditions = (try c.decodeIfPresent([String].self, forKey: .conditions) ?? []).compactMap(HealthCondition.init(rawValue:))
        restrictions = (try c.decodeIfPresent([String].self, forKey: .restrictions) ?? []).compactMap(BodyRestriction.init(rawValue:))
        medicationList = (try? c.decodeIfPresent([MedicationEntry].self, forKey: .medicationList)) ?? []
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

    /// Medikamente als Text: feste Liste (aktive zuerst) plus Freitext.
    public var medicationsText: String {
        let list = medicationList.sorted { $0.active && !$1.active }.map(\.text)
        return (list + [medications]).filter { !$0.isEmpty }.joined(separator: "\n")
    }

    public var initials: String {
        let parts = name.split(separator: " ").filter { $0.first?.isLetter == true }.prefix(2)
        let letters = parts.compactMap { $0.first.map(String.init) }.joined()
        return letters.isEmpty ? "?" : letters.uppercased()
    }

    /// Hat das Profil Freitext-Notizen zu Gesundheit/Essen?
    public var hasNotes: Bool {
        !conditions.isEmpty || !restrictions.isEmpty || !medicationList.isEmpty || ![diagnoses, medications, allergiesNote, foodLikes, foodDislikes, notes, goalNote]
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
