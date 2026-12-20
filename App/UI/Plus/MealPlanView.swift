import SwiftUI

/// Personalisierter Essensplan der aktiven Person: aus 71 festen Rezepten, gewichtet nach Laborwerten,
/// Genen, Zielen, Kalorienbedarf und Training – jede Empfehlung mit Begründung.
struct MealPlanView: View {
    @Environment(AppModel.self) private var model
    @State private var offset = 0
    @State private var openRecipe: String?

    var body: some View {
        let dayKey = DayKey.addDays(DayKey.today(), offset)
        let plan = model.mealPlan(for: dayKey)
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    Picker("", selection: $offset) {
                        Text(model.loc("Heute", "Today")).tag(0)
                        Text(model.loc("Morgen", "Tomorrow")).tag(1)
                        Text(Fmt.dayShort(DayKey.addDays(DayKey.today(), 2))).tag(2)
                    }
                    .pickerStyle(.segmented)
                    focusCard(plan)
                    ForEach(plan.meals) { meal in mealCard(meal) }
                    totalsCard(plan)
                    aiCard(plan)
                    Text(model.loc("Allgemeine Ernährungsempfehlungen, keine Diät-Therapie. Nährwerte sind Richtwerte aus typischen Zutatenmengen. Bei Nierenerkrankung, Diabetes-Medikamenten oder Gicht die Ernährung mit Arzt oder Ernährungsberatung abstimmen.", "General nutrition guidance, not diet therapy. Nutrition values are estimates from typical ingredient amounts. With kidney disease, diabetes medication or gout, agree your diet with a doctor or dietitian."))
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle(model.loc("Essensplan · \(model.activeProfile.name)", "Meal plan · \(model.activeProfile.name)"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func focusCard(_ plan: MealPlan) -> some View {
        SectionCard(model.loc("Darauf achtet der Plan", "What the plan focuses on")) {
            VStack(alignment: .leading, spacing: 10) {
                if plan.focus.isEmpty {
                    Text(model.loc("Keine auffälligen Laborwerte oder Ziele – der Plan setzt auf ausgewogen, ballaststoffreich, wenig Zucker und Salz. Mehr Wirkung mit Laborwerten und Zielen im Profil.", "No notable labs or goals – the plan aims for balanced, high-fibre, low sugar and salt. Add labs and goals to the profile for more."))
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
                ForEach(plan.focus) { f in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(f.because).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                        Text(f.action).font(.footnote).foregroundStyle(Theme.textSecondary)
                        if let hint = f.doctorHint {
                            Label(hint, systemImage: "stethoscope").font(.caption).foregroundStyle(Theme.orange)
                        }
                    }
                }
                Divider().overlay(Theme.stroke)
                Text("\(BodyFormat.de(plan.targetKcal, 0)) kcal · \(plan.kcalNote)")
                    .font(.caption).foregroundStyle(Theme.textSecondary)
                if plan.excludedCount > 0 {
                    Text(model.loc("\(plan.excludedCount) Gerichte ausgeschlossen (Ernährungsform, Allergien, Abneigungen\(plan.focus.contains { $0.kind == .uricAcid } ? ", purinreich" : "")).", "\(plan.excludedCount) dishes excluded (diet, allergies, dislikes)."))
                        .font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    private func mealCard(_ meal: PlannedMeal) -> some View {
        let open = openRecipe == meal.recipe.id
        return SectionCard(meal.slot.label) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(meal.recipe.name).font(.headline).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    if meal.portion != 1 {
                        PillBadge(text: "× \(BodyFormat.compact(meal.portion))", color: Theme.textSecondary)
                    }
                }
                Text("\(BodyFormat.de(meal.kcal, 0)) kcal · \(BodyFormat.de(meal.protein, 0)) g Eiweiß · \(BodyFormat.de(meal.carbs, 0)) g KH · \(BodyFormat.de(meal.fat, 0)) g Fett · \(BodyFormat.de(meal.fiber, 0)) g Ballaststoffe · \(meal.recipe.minutes) min")
                    .font(.caption).foregroundStyle(Theme.textSecondary)
                ForEach(meal.reasons, id: \.self) { reason in
                    Label(reason, systemImage: "checkmark.seal").font(.footnote).foregroundStyle(Theme.textPrimary)
                }
                Button(open ? model.loc("Zutaten ausblenden", "Hide ingredients") : model.loc("Zutaten", "Ingredients")) {
                    withAnimation { openRecipe = open ? nil : meal.recipe.id }
                }
                .font(.footnote.weight(.semibold))
                if open {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(meal.recipe.ingredients, id: \.self) { item in
                            Text("• \(item)").font(.footnote).foregroundStyle(Theme.textSecondary)
                        }
                        Text(model.loc("Mengen für 1 Portion; Faktor \(BodyFormat.compact(meal.portion)) für deinen Bedarf.", "Amounts per serving; factor \(BodyFormat.compact(meal.portion)) for your needs."))
                            .font(.caption2).foregroundStyle(Theme.textTertiary)
                    }
                }
            }
        }
    }

    private func totalsCard(_ plan: MealPlan) -> some View {
        SectionCard(model.loc("Summe", "Total")) {
            HStack(alignment: .top) {
                StatCell(label: "kcal", value: BodyFormat.de(plan.totalKcal, 0), sub: model.loc("Ziel \(BodyFormat.de(plan.targetKcal, 0))", "target \(BodyFormat.de(plan.targetKcal, 0))"))
                StatCell(label: model.loc("Eiweiß", "Protein"), value: "\(BodyFormat.de(plan.totalProtein, 0)) g")
                StatCell(label: model.loc("Ballaststoffe", "Fibre"), value: "\(BodyFormat.de(plan.totalFiber, 0)) g", sub: model.loc("Ziel ≥ 30 g", "target ≥ 30 g"))
            }
        }
    }

    private func aiCard(_ plan: MealPlan) -> some View {
        SectionCard(model.loc("Mit KI abwandeln", "Vary with AI")) {
            VStack(alignment: .leading, spacing: 8) {
                Text(model.loc("Schickt Plan, Schwerpunkte (mit den begründenden Laborwerten), Allergien und Vorlieben an Gemini und bittet um andere Gerichte.", "Sends plan, focus (with the lab values behind it), allergies and preferences to Gemini and asks for other dishes."))
                    .font(.caption).foregroundStyle(Theme.textSecondary)
                Button {
                    Task { await model.varyMealPlanWithAI(plan) }
                } label: {
                    HStack {
                        if model.mealAIBusy { ProgressView() }
                        Label(model.loc("Vorschläge holen", "Get suggestions"), systemImage: "sparkles")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(GhostButtonStyle(compact: true))
                .disabled(model.mealAIBusy)
                if let text = model.mealAIText {
                    Text(LocalizedStringKey(text))
                        .font(.footnote)
                        .foregroundStyle(Theme.textPrimary)
                        .textSelection(.enabled)
                    Text(model.loc("KI-Antwort – nicht geprüft.", "AI answer – not verified.")).font(.caption2).foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }
}
