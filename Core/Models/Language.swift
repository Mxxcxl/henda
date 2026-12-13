import Foundation

/// App-Sprache. Bewusst eine leichte eigene Schicht statt System-Lokalisierung:
/// der Nutzer schaltet in der App um, die Änderung wirkt sofort (kein Neustart).
public enum PulseLanguage: String, Codable, CaseIterable, Sendable, Identifiable {
    case de
    case en

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .de: return "Deutsch"
        case .en: return "English"
        }
    }

    /// Systemsprache als sinnvoller Erststart-Default.
    public static var systemDefault: PulseLanguage {
        (Locale.preferredLanguages.first ?? "en").hasPrefix("de") ? .de : .en
    }

    /// Kürzel für Formatierungs-Locales.
    public var localeIdentifier: String {
        switch self {
        case .de: return "de_DE"
        case .en: return "en_US"
        }
    }
}

// MARK: - Lokalisierte Labels der Core-Typen

public extension JournalFactor {
    func label(_ lang: PulseLanguage) -> String {
        switch (self, lang) {
        case (.alcohol, .de): return "Alkohol"
        case (.alcohol, .en): return "Alcohol"
        case (.lateCaffeine, .de): return "Koffein spät"
        case (.lateCaffeine, .en): return "Late caffeine"
        case (.lateMeal, .de): return "Spätes Essen"
        case (.lateMeal, .en): return "Late meal"
        case (.stress, .de): return "Stress"
        case (.stress, .en): return "Stress"
        case (.sick, .de): return "Krank"
        case (.sick, .en): return "Sick"
        case (.screenBeforeBed, .de): return "Bildschirm vor dem Schlaf"
        case (.screenBeforeBed, .en): return "Screen before bed"
        case (.exercised, .de): return "Trainiert"
        case (.exercised, .en): return "Worked out"
        case (.sex, .de): return "Sex"
        case (.sex, .en): return "Sex"
        case (.dairy, .de): return "Milchprodukte"
        case (.dairy, .en): return "Dairy"
        case (.fish, .de): return "Fisch"
        case (.fish, .en): return "Fish"
        case (.morningLight, .de): return "Morgenlicht"
        case (.morningLight, .en): return "Morning light"
        case (.lateWorkout, .de): return "Spätes Training"
        case (.lateWorkout, .en): return "Late workout"
        case (.meditation, _): return "Meditation"
        case (.sauna, _): return "Sauna"
        case (.bloating, .de): return "Blähbauch"
        case (.bloating, .en): return "Bloating"
        case (.headache, .de): return "Kopfschmerz"
        case (.headache, .en): return "Headache"
        case (.fatigue, .de): return "Schlapp"
        case (.fatigue, .en): return "Tired"
        case (.soreness, .de): return "Muskelkater"
        case (.soreness, .en): return "Sore muscles"
        case (.lowMood, .de): return "Gedrückte Stimmung"
        case (.lowMood, .en): return "Low mood"
        }
    }
}

public extension BiologicalSex {
    func label(_ lang: PulseLanguage) -> String {
        switch (self, lang) {
        case (.male, .de): return "Männlich"
        case (.male, .en): return "Male"
        case (.female, .de): return "Weiblich"
        case (.female, .en): return "Female"
        case (.unspecified, .de): return "Keine Angabe"
        case (.unspecified, .en): return "Not specified"
        }
    }
}

public extension HealthMetricKind {
    func label(_ lang: PulseLanguage) -> String {
        switch (self, lang) {
        case (.restingHR, .de): return "Ruhepuls"
        case (.restingHR, .en): return "Resting HR"
        case (.hrv, _): return "HRV"
        case (.respiratoryRate, .de): return "Atemfrequenz"
        case (.respiratoryRate, .en): return "Respiratory rate"
        case (.spo2, _): return "SpO₂"
        case (.bodyTemp, .de): return "Hauttemperatur"
        case (.bodyTemp, .en): return "Skin temperature"
        }
    }

    func unit(_ lang: PulseLanguage) -> String {
        switch (self, lang) {
        case (.restingHR, .de): return "S/min"
        case (.restingHR, .en): return "bpm"
        case (.hrv, _): return "ms"
        case (.respiratoryRate, _): return "/min"
        case (.spo2, _): return "%"
        case (.bodyTemp, _): return "°C"
        }
    }
}

public extension StrainEngine {
    static func zoneLabels(_ lang: PulseLanguage) -> [String] {
        switch lang {
        case .de: return zoneLabels
        case .en: return ["Very light", "Light", "Moderate", "Demanding", "Hard", "Max"]
        }
    }
}

public extension HealthMonitor {
    /// Lokalisierte Variante der Warnung (die parameterlose bleibt deutsch).
    static func alert(records: [DayRecord], lookback: Int = 3, language: PulseLanguage) -> HealthAlert? {
        guard let base = alert(records: records, lookback: lookback) else { return nil }
        guard language == .en else { return base }

        // Meldung auf Englisch neu formulieren (gleiche Regeln wie im Kern).
        if base.kinds.count >= 2 {
            let names = base.kinds.map { $0.label(.en) }.sorted().joined(separator: ", ")
            return HealthAlert(
                kinds: base.kinds,
                message: "\(base.kinds.count) values outside your baseline (\(names)) – possible infection or overtraining. Take it easy today.",
                isWarning: base.isWarning
            )
        }
        if let kind = base.kinds.first {
            let direction: String
            switch kind {
            case .hrv, .spo2: direction = "low"
            case .restingHR, .respiratoryRate, .bodyTemp: direction = "elevated"
            }
            // Streak-Länge steckt im deutschen Text; robust: generisch formulieren.
            return HealthAlert(
                kinds: base.kinds,
                message: "\(kind.label(.en)) has been \(direction) for 2+ days – prioritize recovery.",
                isWarning: base.isWarning
            )
        }
        return base
    }
}
