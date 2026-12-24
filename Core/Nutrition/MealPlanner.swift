import Foundation

/// Was der Essensplan über eine Person weiß.
public struct MealContext: Sendable {
    public var profile: PersonProfile
    public var labs: [String: LabEntry]
    public var genes: GeneProfile
    public var weightKg: Double?
    public var heightCm: Double?
    public var age: Int?
    public var pal: Double
    /// Tagesbelastung heute (0–21), nil = unbekannt (andere Person oder keine Uhr).
    public var strainToday: Double?
    /// Neuester Blutdruck (systolisch).
    public var systolic: Double?
    /// Gewichtsverlust in Prozent über rund ein halbes Jahr (positiv = leichter geworden).
    public var weightLossPercent: Double?

    public init(profile: PersonProfile, labs: [String: LabEntry], genes: GeneProfile = GeneProfile(), weightKg: Double? = nil,
                heightCm: Double? = nil, age: Int? = nil, pal: Double = 1.55, strainToday: Double? = nil, systolic: Double? = nil,
                weightLossPercent: Double? = nil) {
        self.profile = profile
        self.labs = labs
        self.genes = genes
        self.weightKg = weightKg
        self.heightCm = heightCm
        self.age = age
        self.pal = pal
        self.strainToday = strainToday
        self.systolic = systolic
        self.weightLossPercent = weightLossPercent
    }

    public var bmi: Double? { BodyMath.bmi(weightKg: weightKg, heightCm: heightCm) }

    /// Zu wenig Reserve: BMI unter 20 oder mindestens 10 % leichter als vor einem halben Jahr (ohne Übergewicht).
    public var needsWeight: Bool {
        guard let bmi else { return false }
        return bmi < 20 || (bmi < 25 && (weightLossPercent ?? 0) >= 10)
    }
}

/// Ein aus Laborwerten/Genen/Zielen abgeleiteter Schwerpunkt, z. B. „Blutzucker“.
public struct MealFocus: Sendable, Identifiable, Equatable {
    public enum Kind: String, Sendable {
        case sugar, ldl, triglycerides, hdl, uricAcid, liver, kidney, ironLow, ironHigh, vitaminD, b12, folate, bloodPressure
        case weightLoss, weightGain, muscle, lactose, omega3Gene
        case reflux, diverticulosis, atrialFibrillation, sleepApnea
    }

    public let kind: Kind
    /// Begründung („HbA1c 6,1 % – über 5,7“).
    public let because: String
    /// Was der Plan deshalb tut.
    public let action: String
    /// Hinweis auf ärztliche Abklärung, wenn auffällig.
    public let doctorHint: String?

    public var id: String { kind.rawValue }
}

public struct PlannedMeal: Sendable, Identifiable {
    public let slot: MealSlot
    public let recipe: Recipe
    /// Portionsfaktor (1 = Rezeptmenge).
    public let portion: Double
    public let reasons: [String]
    public let score: Double

    public var id: String { slot.rawValue }
    public var kcal: Double { recipe.kcal * portion }
    public var protein: Double { recipe.protein * portion }
    public var carbs: Double { recipe.carbs * portion }
    public var fat: Double { recipe.fat * portion }
    public var fiber: Double { recipe.fiber * portion }
}

public struct MealPlan: Sendable {
    public let dayKey: String
    public let targetKcal: Double
    public let kcalNote: String
    public let focus: [MealFocus]
    public let meals: [PlannedMeal]
    public let excludedCount: Int

    public var totalKcal: Double { meals.reduce(0) { $0 + $1.kcal } }
    public var totalProtein: Double { meals.reduce(0) { $0 + $1.protein } }
    public var totalFiber: Double { meals.reduce(0) { $0 + $1.fiber } }
}

struct ScoredRecipe {
    let recipe: Recipe
    let score: Double
    let reasons: [String]
}

/// Personalisierter Tagesplan aus der festen Rezeptliste. Regeln (vereinfachte Ernährungsempfehlungen,
/// u. a. DGE, ESC/EAS-Leitlinie Fette, ADA, EULAR Gicht) – keine Diät-Therapie.
public enum MealPlanner {
    // MARK: Schwerpunkte

    public static func focus(_ ctx: MealContext) -> [MealFocus] {
        var out: [MealFocus] = []
        func lab(_ key: String) -> LabEntry? { ctx.labs[key] }
        func txt(_ e: LabEntry) -> String { "\(e.displayName) \(e.valueText) \(e.displayUnit)".trimmingCharacters(in: .whitespaces) }

        // Zucker
        let a1c = lab("hba1c"), glu = lab("glucose")
        if let a = a1c, a.value >= 5.7 {
            let diabetic = a.value >= 6.5
            out.append(MealFocus(kind: .sugar, because: "\(txt(a)) (\(diabetic ? "im Diabetes-Bereich" : "Prädiabetes-Bereich 5,7–6,4"))",
                                 action: "Wenig Zucker und Weißmehl, viele Ballaststoffe, Hülsenfrüchte und Vollkorn.",
                                 doctorHint: diabetic ? "HbA1c ≥ 6,5 %: bitte ärztlich abklären lassen." : "Prädiabetes: Verlauf mit dem Hausarzt besprechen."))
        } else if let g = glu, g.value >= 100 {
            out.append(MealFocus(kind: .sugar, because: "\(txt(g)) (nüchtern ≥ 100)", action: "Wenig Zucker, mehr Ballaststoffe.",
                                 doctorHint: g.value >= 126 ? "Nüchternzucker ≥ 126 mg/dl: ärztlich abklären." : nil))
        } else if ctx.profile.goals.contains(.bloodSugar) || (ctx.genes.diabetesCopies ?? 0) >= 1 {
            out.append(MealFocus(kind: .sugar, because: ctx.profile.goals.contains(.bloodSugar) ? "Ziel „Blutzucker senken“" : "Gen-Hinweis TCF7L2 (Diabetes-Neigung)",
                                 action: "Bevorzugt Gerichte mit niedriger glykämischer Last.", doctorHint: nil))
        }
        // Fette
        let ldl = lab("ldl") ?? lab("nonhdl"), chol = lab("chol"), apob = lab("apob")
        if let l = ldl, l.status == .high || l.status == .borderline || (l.key == "ldl" && l.value >= 116) {
            out.append(MealFocus(kind: .ldl, because: txt(l), action: "Wenig gesättigte Fette (Butter, Wurst, Käse), mehr Hafer, Hülsenfrüchte, Nüsse, Fisch.",
                                 doctorHint: l.value >= 190 ? "LDL ≥ 190 mg/dl: ärztlich abklären (familiäre Ursache?)." : nil))
        } else if let c = chol, c.value > 200 {
            out.append(MealFocus(kind: .ldl, because: txt(c), action: "Weniger gesättigte Fette, mehr Ballaststoffe.", doctorHint: nil))
        } else if let b = apob, b.value >= 100 {
            out.append(MealFocus(kind: .ldl, because: txt(b), action: "Weniger gesättigte Fette, mehr Ballaststoffe.", doctorHint: nil))
        } else if let lp = lab("lpa"), lp.status == .high {
            out.append(MealFocus(kind: .ldl, because: "\(txt(lp)) (erblich)", action: "Lp(a) selbst senkt Essen kaum. Deshalb zählt der Rest: wenig gesättigte Fette, viel Hafer, Hülsenfrüchte, Nüsse, Fisch.",
                                 doctorHint: "Lp(a) ist erhöht: das Herz-Risiko einmal insgesamt ärztlich besprechen."))
        } else if ctx.profile.goals.contains(.cholesterol) {
            out.append(MealFocus(kind: .ldl, because: "Ziel „Cholesterin senken“", action: "Wenig gesättigte Fette.", doctorHint: nil))
        }
        if let t = lab("tg"), t.value >= 150 {
            out.append(MealFocus(kind: .triglycerides, because: txt(t), action: "Wenig Zucker und Alkohol, mehr Omega-3 (fetter Fisch, Leinöl, Walnüsse).",
                                 doctorHint: t.value >= 500 ? "Triglyceride ≥ 500: ärztlich abklären." : nil))
        } else if (ctx.genes.apoa5Copies ?? 0) >= 1 {
            out.append(MealFocus(kind: .triglycerides, because: "Gen-Hinweis APOA5 (Triglyceride empfindlich)", action: "Zucker sparsam.", doctorHint: nil))
        }
        if let h = lab("hdl"), h.value < 40 {
            out.append(MealFocus(kind: .hdl, because: txt(h), action: "Omega-3-reiche Gerichte; HDL steigt vor allem durch Bewegung.", doctorHint: nil))
        }
        // Harnsäure
        if let u = lab("harnsaeure"), u.value >= 7 {
            out.append(MealFocus(kind: .uricAcid, because: txt(u), action: "Wenig purinreiche Lebensmittel (Hering, Makrele, Sardinen, rotes Fleisch), keine Süßgetränke.",
                                 doctorHint: u.value >= 9 ? "Harnsäure ≥ 9 mg/dl: ärztlich besprechen." : nil))
        }
        // Leber
        let liverHigh = ["alt", "ast", "ggt"].compactMap(lab).filter { $0.status == .high }
        if !liverHigh.isEmpty || ctx.profile.goals.contains(.liver) {
            let because = liverHigh.isEmpty ? "Ziel „Leber entlasten“" : liverHigh.map(txt).joined(separator: ", ")
            out.append(MealFocus(kind: .liver, because: because, action: "Wenig Zucker und gesättigte Fette, viel Gemüse und Vollkorn, kein Alkohol.",
                                 doctorHint: liverHigh.isEmpty ? nil : "Erhöhte Leberwerte: Ursache ärztlich klären lassen."))
        }
        // Niere
        let egfr = lab("egfr"), krea = lab("krea")
        if let e = egfr, e.value < 60 {
            out.append(MealFocus(kind: .kidney, because: txt(e), action: "Wenig Salz, Eiweiß in normalen Mengen (keine Eiweiß-Extras).",
                                 doctorHint: "eGFR < 60: Ernährung bei Nierenschwäche mit Arzt/Ernährungsberatung abstimmen (z. B. Kalium, Phosphat)."))
        } else if let k = krea, k.status == .high {
            out.append(MealFocus(kind: .kidney, because: txt(k), action: "Wenig Salz, keine Eiweiß-Extras.", doctorHint: "Erhöhtes Kreatinin ärztlich einordnen lassen."))
        } else if ctx.profile.goals.contains(.kidney) {
            out.append(MealFocus(kind: .kidney, because: "Ziel „Niere schonen“", action: "Wenig Salz.", doctorHint: nil))
        }
        // Eisen
        let ferritin = lab("ferritin"), hb = lab("hb"), tsat = lab("tsat")
        if let f = ferritin, f.value < 30 {
            out.append(MealFocus(kind: .ironLow, because: txt(f), action: "Eisenreiche Gerichte (Linsen, Spinat, mageres Fleisch) mit Vitamin C.",
                                 doctorHint: (hb?.status == .low) ? "Ferritin und Hämoglobin niedrig: Ursache ärztlich klären." : nil))
        } else if let h = hb, h.status == .low {
            out.append(MealFocus(kind: .ironLow, because: txt(h), action: "Eisenreiche Gerichte mit Vitamin C.", doctorHint: "Niedriges Hämoglobin ärztlich abklären."))
        } else if (ferritin.map { $0.value > 300 } ?? false) || (tsat.map { $0.value > 45 } ?? false) || ctx.genes.ironOverload {
            let because = ferritin.map(txt) ?? tsat.map(txt) ?? "Gen-Hinweis HFE (Eisenspeicher)"
            out.append(MealFocus(kind: .ironHigh, because: because, action: "Eisenreiche Gerichte (rotes Fleisch) seltener.",
                                 doctorHint: ctx.genes.ironOverload || (ferritin?.value ?? 0) > 500 ? "Eisenspeicher ärztlich abklären (Hämochromatose?)." : nil))
        }
        // Vitamine
        if let d = lab("vitd"), d.value < 30 {
            out.append(MealFocus(kind: .vitaminD, because: txt(d), action: "Fetter Fisch und Eier; Essen allein reicht selten – Ergänzung mit Arzt besprechen.",
                                 doctorHint: d.value < 20 ? "Vitamin D < 20 ng/ml: Ergänzung ärztlich besprechen." : nil))
        } else if (ctx.genes.vitDLowCopies ?? 0) >= 2 {
            out.append(MealFocus(kind: .vitaminD, because: "Gen-Hinweis GC (niedrigere Vitamin-D-Spiegel)", action: "Vitamin-D-reiche Gerichte bevorzugt.", doctorHint: nil))
        }
        let b12 = lab("b12"), holo = lab("holotc")
        if let b = b12, b.value < 300 {
            out.append(MealFocus(kind: .b12, because: txt(b), action: "B12-reiche Gerichte (Fisch, Eier, Milchprodukte).",
                                 doctorHint: b.value < 200 ? "B12 < 200 pg/ml: ärztlich abklären." : nil))
        } else if let h = holo, h.value < 50 {
            out.append(MealFocus(kind: .b12, because: txt(h), action: "B12-reiche Gerichte.", doctorHint: nil))
        } else if ctx.profile.diet == .vegan {
            out.append(MealFocus(kind: .b12, because: "vegane Ernährung", action: "B12 kommt vegan praktisch nur aus Ergänzung – mit Arzt besprechen.", doctorHint: nil))
        }
        if let f = lab("folat"), f.value < 5.4 {
            out.append(MealFocus(kind: .folate, because: txt(f), action: "Folatreich: Blattgemüse, Hülsenfrüchte.", doctorHint: nil))
        } else if ctx.genes.mthfrTT {
            out.append(MealFocus(kind: .folate, because: "Gen-Hinweis MTHFR (TT)", action: "Folatreiche Gerichte bevorzugt.", doctorHint: nil))
        }
        // Blutdruck
        if let s = ctx.systolic, s >= 130 {
            out.append(MealFocus(kind: .bloodPressure, because: "Blutdruck \(BodyFormat.de(s, 0)) mmHg systolisch", action: "Wenig Salz, kaliumreiches Gemüse und Hülsenfrüchte.",
                                 doctorHint: s >= 140 ? "Blutdruck ≥ 140: mehrfach messen und ärztlich besprechen." : nil))
        } else if ctx.profile.goals.contains(.bloodPressure) {
            out.append(MealFocus(kind: .bloodPressure, because: "Ziel „Blutdruck senken“", action: "Wenig Salz.", doctorHint: nil))
        }
        // Gewicht, Muskeln
        let bmi = ctx.bmi
        if ctx.needsWeight {
            let lost = (ctx.weightLossPercent ?? 0) >= 5 ? ", \(BodyFormat.de(ctx.weightLossPercent, 0)) % leichter als vor einem halben Jahr" : ""
            out.append(MealFocus(kind: .weightGain, because: "BMI \(BodyFormat.de(bmi, 1))\(lost)",
                                 action: "Nicht weiter abnehmen: genug essen, etwa 300 kcal über dem Bedarf, viel Eiweiß, keine Mahlzeit auslassen.",
                                 doctorHint: (ctx.weightLossPercent ?? 0) >= 5 ? "Gewicht verloren, ohne es zu wollen? Dann bitte bald zum Arzt." : nil))
        } else if ctx.profile.goals.contains(.loseWeight) || (bmi ?? 0) >= 27 {
            let because = ctx.profile.goals.contains(.loseWeight) ? "Ziel „Abnehmen“" : "BMI \(BodyFormat.de(bmi, 1))"
            out.append(MealFocus(kind: .weightLoss, because: because, action: "Etwa 400 kcal unter dem Bedarf, viel Eiweiß und Ballaststoffe für die Sättigung.", doctorHint: nil))
        }
        if ctx.profile.goals.contains(.buildMuscle) {
            out.append(MealFocus(kind: .muscle, because: "Ziel „Muskeln aufbauen“", action: "Eiweißreich (≈ 1,6 g/kg/Tag), leichter Überschuss.", doctorHint: nil))
        }
        if ctx.genes.lactose == .maybeIntolerant && !ctx.profile.avoid.contains(.milk) {
            out.append(MealFocus(kind: .lactose, because: "Gen-Hinweis LCT (Laktose evtl. schlechter verträglich)", action: "Milchgerichte seltener (laktosefreie Varianten gehen).", doctorHint: nil))
        }
        if (ctx.genes.omega3Conversion ?? 0) >= 1 {
            out.append(MealFocus(kind: .omega3Gene, because: "Gen-Hinweis FADS1 (wandelt pflanzliches Omega-3 schlechter um)", action: "Fisch-Omega-3 bevorzugt.", doctorHint: nil))
        }
        // Erkrankungen aus dem Profil (feste Felder).
        let has = Set(out.map(\.kind))
        let c = Set(ctx.profile.conditions)
        if c.contains(.reflux) || c.contains(.gastritis) {
            let names = [HealthCondition.reflux, .gastritis].filter(c.contains).map(\.label).joined(separator: ", ")
            out.append(MealFocus(kind: .reflux, because: names,
                                 action: "Kleines, mildes, fettarmes Abendessen mindestens 3 h vor dem Schlafen; Hauptmahlzeit mittags. Wenig Scharfes, Saures, Frittiertes, Kaffee und Alkohol.",
                                 doctorHint: nil))
        }
        if c.contains(.diverticulosis) {
            out.append(MealFocus(kind: .diverticulosis, because: HealthCondition.diverticulosis.label,
                                 action: "Ballaststoffreich (Vollkorn, Gemüse, Hülsenfrüchte), langsam steigern und viel trinken. Nüsse und Samen sind nach heutigem Stand erlaubt.",
                                 doctorHint: "Bei akuten Bauchschmerzen/Fieber (Divertikulitis) gilt anderes Essen – ärztlich klären."))
        }
        if c.contains(.fattyLiver) && !has.contains(.liver) {
            out.append(MealFocus(kind: .liver, because: HealthCondition.fattyLiver.label, action: "Wenig Zucker und gesättigte Fette, viel Gemüse und Vollkorn, kein Alkohol.", doctorHint: nil))
        }
        if c.contains(.hypertension) && !has.contains(.bloodPressure) {
            out.append(MealFocus(kind: .bloodPressure, because: HealthCondition.hypertension.label, action: "Wenig Salz, kaliumreiches Gemüse und Hülsenfrüchte.", doctorHint: nil))
        }
        if c.contains(.gout) && !has.contains(.uricAcid) {
            out.append(MealFocus(kind: .uricAcid, because: HealthCondition.gout.label, action: "Keine purinreichen Gerichte, keine Süßgetränke, wenig Alkohol.", doctorHint: nil))
        }
        if c.contains(.kidneyDisease) && !has.contains(.kidney) {
            out.append(MealFocus(kind: .kidney, because: HealthCondition.kidneyDisease.label, action: "Wenig Salz, keine Eiweiß-Extras.",
                                 doctorHint: "Ernährung bei Nierenerkrankung mit Arzt/Ernährungsberatung abstimmen (Kalium, Phosphat)."))
        }
        if c.contains(.diabetes) && !has.contains(.sugar) {
            out.append(MealFocus(kind: .sugar, because: HealthCondition.diabetes.label, action: "Wenig Zucker und Weißmehl, viele Ballaststoffe.",
                                 doctorHint: "Bei Diabetes-Medikamenten (v. a. Insulin, Sulfonylharnstoffe) Kohlenhydrat-Änderungen mit dem Arzt abstimmen."))
        }
        if c.contains(.hypercholesterolemia) && !has.contains(.ldl) {
            out.append(MealFocus(kind: .ldl, because: HealthCondition.hypercholesterolemia.label,
                                 action: "Wenig gesättigte Fette (Butter, Wurst, Käse), mehr Hafer, Hülsenfrüchte, Nüsse, Fisch – auch wenn das LDL unter Medikamenten schon gut ist.",
                                 doctorHint: nil))
        }
        if c.contains(.atrialFibrillation) {
            out.append(MealFocus(kind: .atrialFibrillation, because: HealthCondition.atrialFibrillation.label,
                                 action: "Alkohol meiden, Koffein mäßig. Bei Gerinnungshemmern (z. B. Marcumar) Vitamin-K-Menge gleichmäßig halten.", doctorHint: nil))
        }
        if c.contains(.sleepApnea) {
            out.append(MealFocus(kind: .sleepApnea, because: HealthCondition.sleepApnea.label,
                                 action: "Abends leicht und ohne Alkohol; Gewicht senken wirkt auf die Atemaussetzer.",
                                 doctorHint: "Therapie (z. B. CPAP, Schiene, Seitenlage) mit der Schlafmedizin besprechen."))
        }
        return out
    }

    /// Anteil je Mahlzeit; bei Reflux/Gastritis wandert Energie vom Abend zum Mittag.
    public static func shares(_ kinds: Set<MealFocus.Kind>) -> [MealSlot: Double] {
        var shares: [MealSlot: Double] = [:]
        for slot in MealSlot.allCases { shares[slot] = slot.share }
        if kinds.contains(.reflux) || kinds.contains(.sleepApnea) {
            shares[.dinner] = 0.22
            shares[.lunch] = 0.43
        }
        return shares
    }

    // MARK: Kalorien

    public static func targetKcal(_ ctx: MealContext, focus: [MealFocus]) -> (kcal: Double, note: String) {
        var note: [String] = []
        var kcal: Double
        if let w = ctx.weightKg, let h = ctx.heightCm, let age = ctx.age,
           let e = BodyMath.energy(weightKg: w, heightCm: h, age: age, sex: ctx.profile.sex, pal: ctx.pal) {
            kcal = e.tdee
            note.append("Bedarf ≈ \(BodyFormat.de(e.tdee, 0)) kcal (Mifflin-St Jeor × \(BodyFormat.de(ctx.pal, 2)))")
        } else {
            kcal = ctx.profile.sex == .female ? 2000 : 2400
            note.append("Ohne Größe/Gewicht/Alter: Richtwert \(BodyFormat.de(kcal, 0)) kcal")
        }
        if focus.contains(where: { $0.kind == .weightLoss }) {
            kcal -= 400
            note.append("−400 kcal zum Abnehmen")
        } else if focus.contains(where: { $0.kind == .weightGain }) {
            kcal += 300
            note.append("+300 kcal, damit das Gewicht wieder steigt")
        } else if focus.contains(where: { $0.kind == .muscle }) {
            kcal += 250
            note.append("+250 kcal für Muskelaufbau")
        }
        if let strain = ctx.strainToday {
            if strain >= 14 {
                kcal += 300
                note.append("+300 kcal: harter Trainingstag (Belastung \(BodyFormat.de(strain, 1)))")
            } else if strain >= 10 {
                kcal += 150
                note.append("+150 kcal: Trainingstag")
            }
        }
        let floor: Double = ctx.profile.sex == .female ? 1400 : 1600
        return (max(kcal, floor), note.joined(separator: " · "))
    }

    // MARK: Plan

    public static func plan(_ ctx: MealContext, dayKey: String, recipes: [Recipe] = RecipeBook.all) -> MealPlan {
        let focusList = Self.focus(ctx)
        let target = targetKcal(ctx, focus: focusList)
        let kinds = Set(focusList.map(\.kind))
        let likes = words(ctx.profile.foodLikes)
        let (allowed, excluded) = allowedRecipes(ctx, kinds: kinds, recipes: recipes)

        let dayIndex = (DayKey.date(from: dayKey).map { Int($0.timeIntervalSince1970 / 86400) } ?? 0)
        var used = Set<String>()
        var meals: [PlannedMeal] = []
        for (slotIndex, slot) in MealSlot.allCases.enumerated() {
            let slotKcal = target.kcal * (shares(kinds)[slot] ?? slot.share)
            var scored: [ScoredRecipe] = []
            for recipe in allowed where recipe.slots.contains(slot) && !used.contains(recipe.id) {
                let result = score(recipe, slot: slot, kinds: kinds, focus: focusList, likes: likes, ctx: ctx)
                scored.append(ScoredRecipe(recipe: recipe, score: result.score, reasons: result.reasons))
            }
            scored.sort { a, b in
                if a.score == b.score { return a.recipe.id < b.recipe.id }
                return a.score > b.score
            }
            guard !scored.isEmpty else { continue }
            // Abwechslung: aus den besten (höchstens 1,5 Punkte hinter dem besten) täglich rotieren.
            let best = scored[0].score
            var pool: [ScoredRecipe] = []
            for candidate in scored where candidate.score >= best - 1.5 && pool.count < 6 { pool.append(candidate) }
            let pick = pool[(dayIndex + slotIndex * 3) % pool.count]
            used.insert(pick.recipe.id)
            let portion = Stats.clamp(slotKcal / pick.recipe.kcal, 0.75, 1.5)
            let rounded = (portion * 4).rounded() / 4
            meals.append(PlannedMeal(slot: slot, recipe: pick.recipe, portion: rounded, reasons: pick.reasons, score: pick.score))
        }
        return MealPlan(dayKey: dayKey, targetKcal: target.kcal, kcalNote: target.note, focus: focusList, meals: meals, excludedCount: excluded)
    }

    /// Gerichte, die Ernährungsform, Allergien, Abneigungen und Harnsäure zulassen.
    static func allowedRecipes(_ ctx: MealContext, kinds: Set<MealFocus.Kind>, recipes: [Recipe]) -> (allowed: [Recipe], excluded: Int) {
        let dislikes = words(ctx.profile.foodDislikes)
        let avoidSet = Set(ctx.profile.avoid)
        let uricHigh = kinds.contains(.uricAcid)
        let allowed = recipes.filter { recipe in
            if !recipe.fits(ctx.profile.diet) { return false }
            if !recipe.allergens.isDisjoint(with: avoidSet) { return false }
            if avoidSet.contains(.pork) && recipe.source == .pork { return false }
            if dislikes.contains(where: { recipe.searchText.contains($0) }) { return false }
            // Harnsäure erhöht: purinreiche Gerichte ganz weglassen (nicht nur abwerten).
            return !(uricHigh && recipe.tags.contains(.highPurine))
        }
        return (allowed, recipes.count - allowed.count)
    }

    static func words(_ text: String) -> [String] {
        text.lowercased().components(separatedBy: CharacterSet(charactersIn: ",;\n/"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.count >= 3 }
    }

    /// Punkte und Begründungen eines Rezepts für die Schwerpunkte der Person.
    public static func score(_ r: Recipe, slot: MealSlot, kinds: Set<MealFocus.Kind>, focus: [MealFocus], likes: [String], ctx: MealContext)
        -> (score: Double, reasons: [String]) {
        var s = 0.0
        var reasons: [String] = []
        func because(_ kind: MealFocus.Kind) -> String { focus.first { $0.kind == kind }?.because ?? "" }
        let main = slot == .lunch || slot == .dinner
        let g = { (v: Double) in BodyFormat.de(v, 0) }

        // Grundqualität: Ballaststoffe, Vollkorn, wenig Zucker/Salz/gesättigte Fette.
        s += min(r.fiber, 15) / 5
        if r.tags.contains(.wholeGrain) { s += 0.3 }
        s -= max(0, r.sugar - 15) / 10
        s -= max(0, r.salt - 2) * 0.5
        s -= max(0, r.satFat - 6) / 4

        if kinds.contains(.sugar) {
            var d = 0.0
            if r.tags.contains(.lowGI) { d += 1.5 }
            d += min(r.fiber, 15) / 6
            d -= max(0, r.sugar - 10) / 4
            d -= max(0, r.carbs - (main ? 65 : 50)) / 15
            s += d
            if d > 1.5 { reasons.append("weil \(because(.sugar)): \(g(r.sugar)) g Zucker, \(g(r.fiber)) g Ballaststoffe\(r.tags.contains(.lowGI) ? ", niedrige glykämische Last" : "")") }
        }
        if kinds.contains(.ldl) {
            var d = 0.0
            d += r.satFat <= 3 ? 1.2 : r.satFat <= 5 ? 0.4 : -(r.satFat - 5) / 2
            if r.fiber >= 8 { d += 0.6 }
            if r.tags.contains(.omega3) { d += 0.4 }
            if r.source == .redMeat || r.source == .pork { d -= 0.8 }
            s += d
            if d > 1.2 { reasons.append("weil \(because(.ldl)): nur \(BodyFormat.de(r.satFat, 1)) g gesättigte Fette, \(g(r.fiber)) g Ballaststoffe") }
        }
        if kinds.contains(.triglycerides) {
            var d = 0.0
            if r.tags.contains(.omega3) { d += 1.2 }
            d -= max(0, r.sugar - 10) / 4
            s += d
            if d > 1 { reasons.append("weil \(because(.triglycerides)): Omega-3, wenig Zucker") }
        }
        if kinds.contains(.hdl), r.tags.contains(.omega3) {
            s += 0.5
        }
        if kinds.contains(.uricAcid) {
            if r.tags.contains(.highPurine) {
                s -= 3
            } else if r.source == .redMeat || r.source == .pork || r.allergens.contains(.shellfish) {
                s -= 1
            } else if r.source == .vegetarian || r.source == .vegan {
                s += 0.6
                if main { reasons.append("weil \(because(.uricAcid)): purinarm (kein Fleisch/Fisch)") }
            }
        }
        if kinds.contains(.liver) {
            var d = 0.0
            d -= max(0, r.sugar - 10) / 5
            d -= max(0, r.satFat - 5) / 3
            if r.fiber >= 8 { d += 0.5 }
            s += d
            if d > 0.4 && main { reasons.append("weil \(because(.liver)): wenig Zucker und gesättigte Fette") }
        }
        if kinds.contains(.kidney) {
            s -= max(0, r.salt - 1.2) * 1.5
            s -= max(0, r.protein - 35) / 8
            if r.salt <= 1.2 && main { reasons.append("weil \(because(.kidney)): nur \(BodyFormat.de(r.salt, 1)) g Salz"); s += 0.3 }
        }
        if kinds.contains(.ironLow), r.tags.contains(.ironRich) {
            s += r.tags.contains(.vitC) ? 1.6 : 1.0
            reasons.append("weil \(because(.ironLow)): eisenreich\(r.tags.contains(.vitC) ? " mit Vitamin C (bessere Aufnahme)" : "")")
        }
        if kinds.contains(.ironHigh), r.tags.contains(.ironRich), r.source == .redMeat {
            s -= 1.5
        }
        if kinds.contains(.vitaminD), r.tags.contains(.vitD) {
            s += 1.0
            reasons.append("weil \(because(.vitaminD)): enthält Vitamin D")
        }
        if kinds.contains(.b12), r.tags.contains(.b12) {
            s += 0.8
            reasons.append("weil \(because(.b12)): enthält B12")
        }
        if kinds.contains(.folate), r.tags.contains(.folate) {
            s += 0.7
            reasons.append("weil \(because(.folate)): folatreich")
        }
        if kinds.contains(.bloodPressure) {
            s -= max(0, r.salt - 1.2) * 1.2
            if r.tags.contains(.potassium) { s += 0.5 }
            if r.salt <= 1.2 && r.tags.contains(.potassium) && main { reasons.append("weil \(because(.bloodPressure)): wenig Salz, viel Kalium") }
        }
        if kinds.contains(.weightLoss) {
            let density = r.protein / max(r.kcal, 1) * 100 // g Eiweiß je 100 kcal
            let densityPart: Double = min(density, 9) / 4
            let fiberPart: Double = min(r.fiber, 15) / 8
            var d = densityPart + fiberPart
            if r.kcal > (main ? 600 : 450) { d -= 0.5 }
            s += d
            if density >= 6 && main { reasons.append("weil \(because(.weightLoss)): \(g(r.protein)) g Eiweiß, \(g(r.fiber)) g Ballaststoffe machen satt") }
        }
        if kinds.contains(.weightGain) {
            let energyPart: Double = min(r.kcal, 620) / 220
            let proteinPart: Double = min(r.protein, 40) / 16
            s += energyPart + proteinPart
            if main { reasons.append("weil \(because(.weightGain)): \(g(r.kcal)) kcal und \(g(r.protein)) g Eiweiß pro Portion geben Reserve") }
        }
        if kinds.contains(.muscle) {
            s += min(r.protein, 45) / 15
            if r.protein >= 30 { reasons.append("weil \(because(.muscle)): \(g(r.protein)) g Eiweiß") }
        }
        if kinds.contains(.lactose), r.allergens.contains(.milk) {
            s -= 0.8
        }
        if kinds.contains(.omega3Gene), r.tags.contains(.omega3), r.source == .fish {
            s += 0.8
            reasons.append("weil \(because(.omega3Gene)): Fisch-Omega-3")
        }
        if kinds.contains(.reflux) {
            let text = r.searchText
            let spicy = ["chili", "curry", "scharf", "meerrettich"].contains { text.contains($0) }
            let acidic = ["tomate", "essig", "zitrone", "limette"].contains { text.contains($0) }
            var d = 0.0
            if spicy { d -= slot == .dinner ? 3 : 1.2 }
            if acidic { d -= slot == .dinner ? 0.8 : 0.3 }
            if slot == .dinner {
                d -= max(0, r.fat - 18) / 6
                d -= max(0, r.kcal - 500) / 150
            }
            s += d
            if slot == .dinner && !spicy && !acidic && r.fat <= 18 {
                s += 0.6
                reasons.append("weil \(because(.reflux)): leichtes, mildes Abendessen (\(g(r.fat)) g Fett) – mindestens 3 h vor dem Schlafen essen")
            }
        }
        if kinds.contains(.diverticulosis) && main && r.fiber >= 10 {
            s += 0.5
            reasons.append("weil \(because(.diverticulosis)): \(g(r.fiber)) g Ballaststoffe – langsam steigern, viel trinken")
        }
        if ctx.profile.diet == .flexitarian && (r.source == .redMeat || r.source == .pork) {
            s -= 1
        }
        if let strain = ctx.strainToday, strain >= 14, main {
            let carbPart: Double = min(r.carbs, 80) / 80 * 0.6
            let proteinPart: Double = min(r.protein, 40) / 40 * 0.4
            s += carbPart + proteinPart
            if r.carbs >= 55 { reasons.append("Trainingstag: \(g(r.carbs)) g Kohlenhydrate zum Auffüllen") }
        }
        if likes.contains(where: { r.searchText.contains($0) }) {
            s += 1.2
            reasons.append("passt zu deinen Vorlieben")
        }
        if reasons.isEmpty {
            reasons.append("ausgewogen: \(g(r.fiber)) g Ballaststoffe, \(g(r.protein)) g Eiweiß")
        }
        return (s, reasons)
    }

    /// Text für „Mit KI abwandeln“ (Gemini). Enthält die Schwerpunkte, keine Rohwerte außer den Begründungen.
    public static func aiPrompt(_ plan: MealPlan, profile: PersonProfile) -> String {
        var lines: [String] = []
        lines.append("Wandle diesen Tagesplan für \(profile.name) ab: gleiche Ziele, andere Gerichte, alltagstauglich, deutsche Küche, mit Mengen und Nährwerten je Portion.")
        lines.append("Zielkalorien: \(BodyFormat.de(plan.targetKcal, 0)) kcal.")
        if !plan.focus.isEmpty {
            lines.append("Schwerpunkte:")
            for f in plan.focus { lines.append("- \(f.because) → \(f.action)") }
        }
        if !profile.avoid.isEmpty { lines.append("Meiden (Allergien): \(profile.avoid.map(\.label).joined(separator: ", ")).") }
        if !profile.allergiesNote.isEmpty { lines.append("Allergien/Unverträglichkeiten: \(profile.allergiesNote)") }
        lines.append("Ernährungsform: \(profile.diet.label).")
        if !profile.foodLikes.isEmpty { lines.append("Mag: \(profile.foodLikes)") }
        if !profile.foodDislikes.isEmpty { lines.append("Mag nicht: \(profile.foodDislikes)") }
        if !profile.conditions.isEmpty { lines.append("Erkrankungen: \(profile.conditions.map(\.label).joined(separator: ", ")).") }
        if !profile.medicationsText.isEmpty { lines.append("Medikamente (nur beachten, nichts daran ändern): \(profile.medicationsText)") }
        lines.append("Bisheriger Plan:")
        for meal in plan.meals { lines.append("- \(meal.slot.label): \(meal.recipe.name)") }
        lines.append("Keine Medikamentenänderungen empfehlen. Kurz begründen, warum jedes Gericht zu den Schwerpunkten passt.")
        return lines.joined(separator: "\n")
    }
}
