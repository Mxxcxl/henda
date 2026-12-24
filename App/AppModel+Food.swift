import SwiftUI
import Vision

// Wochenplan, Essensfoto und Körperfigur der aktiven Person.

extension AppModel {
    // MARK: Körperfigur

    var bodyMap: BodyMap {
        BodyMap.build(profile: activeProfile, file: bodyFile, heightCm: personHeight,
                      geneHints: dnaFindings.filter { $0.flag == .attention }.map(\.variant.gene))
    }

    /// Puls, mit dem das Herz der Figur schlägt: live, sonst Ruhepuls.
    var figurePulse: Double? {
        if isDeviceProfileActive, live.hasSignal, let bpm = live.bpm { return Double(bpm) }
        guard let own = shownStore else { return nil }
        return own.sortedKeys.suffix(14).reversed().lazy.compactMap { own.days[$0]?.restingHR }.first
    }

    // MARK: Wochenplan

    private var choiceKey: String { "meal.count.\(activeProfileID)" }
    private var swapKey: String { "meal.swap.\(activeProfileID)" }

    var mealChoice: MealCountChoice {
        get {
            _ = mealSettingsRevision
            return UserDefaults.standard.string(forKey: choiceKey).flatMap(MealCountChoice.init(rawValue:)) ?? .auto
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: choiceKey)
            mealSettingsRevision += 1
        }
    }

    var mealSwaps: [String: String] {
        _ = mealSettingsRevision
        return UserDefaults.standard.dictionary(forKey: swapKey) as? [String: String] ?? [:]
    }

    func swapMeal(day: String, slot: MealSlot, to recipe: Recipe?) {
        // Alte Wochen aufräumen.
        let limit = DayKey.addDays(DayKey.today(), -14)
        var swaps = mealSwaps.filter { $0.key >= limit }
        swaps[WeekPlanner.overrideKey(day, slot)] = recipe?.id
        UserDefaults.standard.set(swaps, forKey: swapKey)
        mealSettingsRevision += 1
    }

    /// Plan der Woche (0 = diese, 1 = nächste).
    func weekPlan(offset: Int = 0) -> WeekPlan {
        let monday = DayKey.addDays(WeekPlanner.monday(of: DayKey.today()), offset * 7)
        return WeekPlanner.plan(mealContext, from: monday, choice: mealChoice, overrides: mealSwaps)
    }

    /// Gericht aus dem Plan als gegessen eintragen.
    func logMeal(_ meal: PlannedMeal, day: String, minutes: Double) {
        let base = DayKey.date(from: day) ?? Date()
        let time = day == DayKey.today() ? Date() : base.addingTimeInterval(minutes * 60)
        var tags: Set<FoodTag> = []
        if meal.recipe.source == .fish { tags.insert(.fish) }
        if meal.recipe.allergens.contains(.milk) { tags.insert(.dairy) }
        if meal.recipe.tags.contains(.wholeGrain) { tags.insert(.wholegrain) }
        addFood(FoodEntry(date: day, time: time, name: meal.recipe.name, kcal: meal.kcal, protein: meal.protein, carbs: meal.carbs, fat: meal.fat, fiber: meal.fiber, tags: tags))
    }

    // MARK: Essensfoto

    enum FoodAI { case gemini, claude }

    /// Welcher eigene KI-Schlüssel da ist (Gemini zuerst, weil kostenlos nutzbar).
    var foodAI: FoodAI? {
        if GeminiCredentials.hasKey { return .gemini }
        if CoachCredentials.hasKey { return .claude }
        return nil
    }

    /// Nutzer hat zugestimmt, dass Essensfotos an seinen KI-Dienst gehen.
    var foodPhotoConsent: Bool {
        get {
            _ = mealSettingsRevision
            return UserDefaults.standard.bool(forKey: "food.photo.consent")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "food.photo.consent")
            mealSettingsRevision += 1
        }
    }

    func askAIAboutFood(_ jpeg: Data) async throws -> (title: String, items: [FoodGuess]) {
        let text: String
        switch foodAI {
        case .gemini:
            text = try await GeminiClient(apiKey: GeminiCredentials.apiKey ?? "", model: geminiModelName).look(at: jpeg, prompt: FoodVision.prompt)
        case .claude:
            text = try await CoachClient(apiKey: CoachCredentials.apiKey ?? "").look(at: jpeg, prompt: FoodVision.prompt)
        case nil:
            throw CoachError.missingKey
        }
        guard let result = FoodVision.parse(text) else { throw CoachError.emptyResponse }
        return result
    }
}

/// Bilderkennung auf dem iPhone (Apple Vision) – ohne Netz.
enum FoodRecognizer {
    static func labels(in image: UIImage) async -> [(label: String, confidence: Double)] {
        guard let cg = image.upright.cgImage else { return [] }
        return await Task.detached(priority: .userInitiated) {
            var best: [String: Double] = [:]
            func run(_ picture: CGImage, weight: Double) {
                let request = VNClassifyImageRequest()
                try? VNImageRequestHandler(cgImage: picture).perform([request])
                for r in request.results ?? [] where r.confidence > 0.05 { best[r.identifier] = max(best[r.identifier] ?? 0, Double(r.confidence) * weight) }
            }
            run(cg, weight: 1)
            // Mehrere Speisen auf einem Teller: auch Ausschnitte ansehen.
            let w = cg.width, h = cg.height, side = min(w, h) * 3 / 5
            let points = [(0, 0), (w - side, 0), (0, h - side), (w - side, h - side), ((w - side) / 2, (h - side) / 2)]
            for (x, y) in points {
                if let crop = cg.cropping(to: CGRect(x: x, y: y, width: side, height: side)) { run(crop, weight: 0.8) }
            }
            #if targetEnvironment(simulator)
            // Der Simulator kann die Bilderkennung nicht ausführen: für Bildschirmfotos ein festes Beispiel.
            if best.isEmpty, ProcessInfo.processInfo.arguments.contains("-hendaScreenshotDemo") { best = ["rice": 0.74, "grilled_chicken": 0.58, "salad": 0.41, "meat": 0.5] }
            #endif
            return best.map { ($0.key, $0.value) }.sorted { $0.1 > $1.1 }
        }.value
    }
}

extension UIImage {
    /// Aufrecht gedreht und auf höchstens 1280 Punkte verkleinert.
    var upright: UIImage {
        let longest = max(size.width, size.height) * scale
        let k = min(1, 1280 / max(longest, 1))
        let target = CGSize(width: size.width * scale * k, height: size.height * scale * k)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in draw(in: CGRect(origin: .zero, size: target)) }
    }
}
