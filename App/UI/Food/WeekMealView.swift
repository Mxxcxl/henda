import SwiftUI

/// Essensplan für die ganze Woche: Bilder, zwei oder drei Mahlzeiten mit Begründung, Nutzen im Alltag,
/// Tauschen, „Gegessen“ und Einkaufsliste – passend zu Körper und Blutwerten der aktiven Person.
struct WeekMealView: View {
    @Environment(AppModel.self) private var model
    @State private var week = 0
    @State private var dayKey = DayKey.today()
    @State private var openMeal: String?
    @State private var swapping: SwapTarget?
    @State private var showShopping = false
    @State private var showWhy = false
    @State private var logged = Set<String>()

    struct SwapTarget: Identifiable {
        let day: String
        let meal: PlannedMeal
        var id: String { WeekPlanner.overrideKey(day, meal.slot) }
    }

    var body: some View {
        let plan = model.weekPlan(offset: week)
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 14) {
                        rhythmCard(plan)
                        weekCard(plan) { key in
                            withAnimation(.snappy) { dayKey = key }
                            withAnimation(.snappy) { proxy.scrollTo("tag", anchor: .top) }
                        }
                        if let day = plan.day(dayKey) ?? plan.days.first {
                            dayHeader(day, plan).id("tag")
                            ForEach(day.meals) { meal in mealCard(meal, day: day.dayKey, plan: plan) }
                        }
                        whyCard(plan)
                        Text(model.loc("Vorschläge, keine Diät-Therapie. Nährwerte sind Richtwerte aus typischen Zutatenmengen. Bei Krankheiten, Medikamenten oder ungewolltem Gewichtsverlust bitte mit Arzt oder Ernährungsberatung absprechen. Bilder sind Symbolbilder.", "Suggestions, not diet therapy. Nutrition values are estimates. Pictures are illustrations."))
                            .font(.caption2)
                            .foregroundStyle(Theme.textTertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
                .task {
                    guard model.expandOnOpen else { return }
                    model.expandOnOpen = false
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    openMeal = plan.day(dayKey)?.meals.first?.id
                    proxy.scrollTo("tag", anchor: .top)
                }
            }
        }
        .navigationTitle(model.loc("Essensplan · \(model.activeProfile.name)", "Meal plan · \(model.activeProfile.name)"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showShopping = true } label: { Image(systemName: "cart") }
                    .accessibilityLabel(model.loc("Einkaufsliste", "Shopping list"))
            }
        }
        .sheet(item: $swapping) { target in
            SwapSheet(target: target, plan: plan).environment(model).presentationDetents([.medium, .large]).presentationBackground(Theme.bg)
        }
        .sheet(isPresented: $showShopping) {
            ShoppingSheet(plan: plan).environment(model).presentationDetents([.large]).presentationBackground(Theme.bg)
        }
        .onChange(of: week) { _, w in
            dayKey = w == 0 ? DayKey.today() : DayKey.addDays(WeekPlanner.monday(of: DayKey.today()), 7)
            openMeal = nil
        }
        .onChange(of: model.activeProfileID) { _, _ in openMeal = nil }
    }

    // MARK: Rhythmus

    private func rhythmCard(_ plan: WeekPlan) -> some View {
        SectionCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(plan.rhythm.title).font(.system(.title2, design: .rounded).weight(.bold)).foregroundStyle(Theme.textPrimary)
                        Text("\(BodyFormat.de(plan.targetKcal, 0)) kcal am Tag").font(.system(.subheadline, design: .rounded).weight(.semibold)).foregroundStyle(Theme.foodOrange)
                    }
                    Spacer()
                    Menu {
                        ForEach(MealCountChoice.allCases) { c in
                            Button {
                                Haptics.select()
                                withAnimation(.snappy) { model.mealChoice = c }
                            } label: {
                                if model.mealChoice == c { Label(c == .auto ? model.loc("Passend für mich", "Best fit") : c.label, systemImage: "checkmark") } else { Text(c == .auto ? model.loc("Passend für mich", "Best fit") : c.label) }
                            }
                        }
                    } label: {
                        Label(model.loc("Ändern", "Change"), systemImage: "slider.horizontal.3").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textPrimary).padding(.horizontal, 12).frame(height: 34).background(Capsule().fill(Theme.cardElevated))
                    }
                }
                Text(plan.rhythm.reason).font(.subheadline).foregroundStyle(Theme.textPrimary)
                if let caution = plan.rhythm.caution {
                    Label(caution, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(Theme.orange)
                }
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(plan.rhythm.benefits, id: \.self) { b in
                        Label(b, systemImage: "checkmark.circle.fill").font(.footnote).foregroundStyle(Theme.textSecondary).labelStyle(TintedIcon(color: Theme.green))
                    }
                }
                HStack(spacing: 6) {
                    ForEach(plan.rhythm.slots) { s in
                        VStack(spacing: 2) {
                            Text(BodyFormat.clock(s.minutes)).font(.system(.footnote, design: .rounded).weight(.bold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
                            Text(s.title).font(.system(size: 10)).foregroundStyle(Theme.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.cardElevated))
                    }
                }
            }
        }
    }

    // MARK: Woche

    private func weekCard(_ plan: WeekPlan, open: @escaping (String) -> Void) -> some View {
        SectionCard {
            VStack(spacing: 10) {
                HStack {
                    Text(week == 0 ? model.loc("Diese Woche", "This week") : model.loc("Nächste Woche", "Next week")).font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Button { withAnimation(.snappy) { week = week == 0 ? 1 : 0 } } label: {
                        Text(week == 0 ? model.loc("Nächste", "Next") : model.loc("Diese", "This")).font(.footnote.weight(.semibold)).foregroundStyle(Theme.textPrimary).padding(.horizontal, 12).frame(height: 32).background(Capsule().fill(Theme.cardElevated))
                    }
                    .buttonStyle(.plain)
                }
                ForEach(plan.days) { day in weekRow(day, open: open) }
            }
        }
    }

    private func weekRow(_ day: WeekDay, open: @escaping (String) -> Void) -> some View {
        let today = day.dayKey == DayKey.today(), on = day.dayKey == dayKey
        return Button {
            Haptics.select()
            open(day.dayKey)
        } label: {
            HStack(spacing: 10) {
                VStack(spacing: 1) {
                    Text(Fmt.weekdayLetter(day.dayKey)).font(.caption2.weight(.semibold)).foregroundStyle(today ? Theme.foodOrange : Theme.textSecondary)
                    Text(Fmt.dayNumber(day.dayKey)).font(.system(.headline, design: .rounded).weight(.bold)).foregroundStyle(Theme.textPrimary)
                }
                .frame(width: 30)
                ForEach(day.meals.filter { $0.slot != .snack }) { meal in
                    VStack(spacing: 4) {
                        DishPicture(recipe: meal.recipe)
                            .frame(height: 62)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        Text(meal.recipe.name)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(2, reservesSpace: true)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(on ? Color.white.opacity(0.09) : .clear))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(today ? Theme.foodOrange.opacity(0.6) : .clear, lineWidth: 1.2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(Fmt.dayLong(day.dayKey)): " + day.meals.map(\.recipe.name).joined(separator: ", "))
    }

    private func dayHeader(_ day: WeekDay, _ plan: WeekPlan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(Fmt.dayTitle(day.dayKey)).font(.system(.title2, design: .rounded).weight(.bold)).foregroundStyle(Theme.textPrimary)
            HStack(spacing: 8) {
                fact("\(BodyFormat.de(day.kcal, 0))", "kcal")
                fact("\(BodyFormat.de(day.protein, 0)) g", model.loc("Eiweiß", "Protein"))
                fact("\(BodyFormat.de(day.fiber, 0)) g", model.loc("Ballaststoffe", "Fibre"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }

    private func fact(_ value: String, _ label: String) -> some View {
        HStack(spacing: 5) {
            Text(value).font(.system(.subheadline, design: .rounded).weight(.bold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .padding(.horizontal, 10).frame(height: 32)
        .background(Capsule().fill(Theme.card))
    }

    // MARK: Mahlzeit

    private func mealCard(_ meal: PlannedMeal, day: String, plan: WeekPlan) -> some View {
        let slot = plan.rhythm.slots.first { $0.slot == meal.slot }
        let open = openMeal == meal.id
        let done = logged.contains(day + meal.id)
        return VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                DishPicture(recipe: meal.recipe).frame(height: meal.slot == .snack ? 120 : 176)
                Text("\(slot?.title ?? meal.slot.label) · \(BodyFormat.clock(slot?.minutes ?? 720))")
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).frame(height: 28)
                    .background(Capsule().fill(.black.opacity(0.45)))
                    .padding(12)
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(meal.recipe.name).font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(Theme.textPrimary)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down").font(.footnote.weight(.bold)).foregroundStyle(Theme.textSecondary).rotationEffect(.degrees(open ? 180 : 0))
                }
                Text("\(BodyFormat.de(meal.kcal, 0)) kcal · \(BodyFormat.de(meal.protein, 0)) g Eiweiß · \(meal.recipe.minutes) min" + (meal.portion != 1 ? " · \(BodyFormat.compact(meal.portion)) Portionen" : ""))
                    .font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.textSecondary)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(WeekPlanner.benefits(meal, kinds: Set(plan.focus.map(\.kind)))) { b in
                        Label(b.text, systemImage: b.symbol).font(.footnote).foregroundStyle(Theme.textPrimary).labelStyle(TintedIcon(color: Theme.foodOrange))
                    }
                }
                if open { details(meal) }
                HStack(spacing: 8) {
                    Button {
                        Haptics.success()
                        model.logMeal(meal, day: day, minutes: slot?.minutes ?? 720)
                        withAnimation(.snappy) { _ = logged.insert(day + meal.id) }
                    } label: {
                        Label(done ? model.loc("Eingetragen", "Logged") : model.loc("Gegessen", "Eaten"), systemImage: done ? "checkmark" : "fork.knife").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle(compact: true))
                    .disabled(done || day > DayKey.today())
                    .opacity(day > DayKey.today() ? 0.4 : 1)
                    Button { swapping = SwapTarget(day: day, meal: meal) } label: {
                        Label(model.loc("Tauschen", "Swap"), systemImage: "arrow.triangle.2.circlepath").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GhostButtonStyle(compact: true))
                }
            }
            .padding(16)
        }
        .background(Theme.cardGradient)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture {
            Haptics.tap()
            withAnimation(.snappy) { openMeal = open ? nil : meal.id }
        }
    }

    private func details(_ meal: PlannedMeal) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider().overlay(Theme.stroke)
            Text(model.loc("Zutaten für dich", "Ingredients for you")).font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(meal.recipe.ingredients, id: \.self) { item in
                    HStack(spacing: 8) {
                        FoodImage(name: DishArt.picture(for: item)).frame(width: 28, height: 28)
                        Text(item).font(.caption).foregroundStyle(Theme.textPrimary).lineLimit(2)
                        Spacer(minLength: 0)
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.cardElevated))
                }
            }
            if meal.portion != 1 {
                Text(model.loc("Mengen für 1 Portion. Für dich: \(BodyFormat.compact(meal.portion))-mal nehmen. Die Nährwerte oben gelten schon für deine Menge.", "Amounts for 1 serving; take × \(BodyFormat.compact(meal.portion))."))
                    .font(.caption2).foregroundStyle(Theme.textTertiary)
            }
            HStack(alignment: .top) {
                small("\(BodyFormat.de(meal.carbs, 0)) g", model.loc("Kohlenh.", "Carbs"))
                small("\(BodyFormat.de(meal.fat, 0)) g", model.loc("Fett", "Fat"))
                small("\(BodyFormat.de(meal.fiber, 0)) g", model.loc("Ballast", "Fibre"))
                small("\(BodyFormat.de(meal.recipe.sugar * meal.portion, 0)) g", model.loc("Zucker", "Sugar"))
                small("\(BodyFormat.de(meal.recipe.salt * meal.portion, 1)) g", model.loc("Salz", "Salt"))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(model.loc("Warum gerade das", "Why this")).font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                ForEach(meal.reasons, id: \.self) { r in Text("• " + r).font(.caption).foregroundStyle(Theme.textPrimary) }
            }
        }
        .transition(.opacity)
    }

    private func small(_ value: String, _ label: String) -> some View {
        VStack(spacing: 1) {
            Text(value).font(.system(.footnote, design: .rounded).weight(.bold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
            Text(label).font(.system(size: 10)).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Warum

    private func whyCard(_ plan: WeekPlan) -> some View {
        SectionCard(model.loc("Darauf achtet der Plan", "What the plan focuses on")) {
            VStack(alignment: .leading, spacing: 12) {
                if plan.focus.isEmpty {
                    Text(model.loc("Keine auffälligen Werte: ausgewogen, viele Ballaststoffe, wenig Zucker und Salz.", "Balanced, high fibre, low sugar and salt.")).font(.footnote).foregroundStyle(Theme.textSecondary)
                }
                ForEach(showWhy ? plan.focus : Array(plan.focus.prefix(3))) { f in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(f.because).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                        Text(f.action).font(.footnote).foregroundStyle(Theme.textSecondary)
                        if let hint = f.doctorHint { Label(hint, systemImage: "stethoscope").font(.caption).foregroundStyle(Theme.orange) }
                    }
                }
                if plan.focus.count > 3 {
                    Button(showWhy ? model.loc("Weniger", "Less") : model.loc("Alle \(plan.focus.count) Punkte", "All \(plan.focus.count)")) { withAnimation { showWhy.toggle() } }.font(.footnote.weight(.semibold))
                }
                Text(plan.kcalNote + (plan.excludedCount > 0 ? model.loc(" · \(plan.excludedCount) Gerichte ausgeschlossen", " · \(plan.excludedCount) dishes excluded") : "")).font(.caption2).foregroundStyle(Theme.textTertiary)
            }
        }
    }
}

struct TintedIcon: LabelStyle {
    let color: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            configuration.icon.foregroundStyle(color).frame(width: 18)
            configuration.title
        }
    }
}

private struct SwapSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let target: WeekMealView.SwapTarget
    let plan: WeekPlan

    var body: some View {
        let used = Set(plan.days.flatMap { $0.meals.map(\.recipe.id) })
        let options = WeekPlanner.alternatives(model.mealContext, slot: target.meal.slot, except: used, limit: 12)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(model.loc("Statt \(target.meal.recipe.name)", "Instead of \(target.meal.recipe.name)")).font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(Theme.textPrimary)
                Text(model.loc("Das passt am besten zu deinen Werten, bestes zuerst.", "Best matches first.")).font(.footnote).foregroundStyle(Theme.textSecondary)
                ForEach(options) { r in
                    Button {
                        Haptics.success()
                        model.swapMeal(day: target.day, slot: target.meal.slot, to: r)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            DishPicture(recipe: r).frame(width: 92, height: 74).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(r.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary).multilineTextAlignment(.leading)
                                Text("\(BodyFormat.de(r.kcal, 0)) kcal · \(BodyFormat.de(r.protein, 0)) g Eiweiß · \(r.minutes) min").font(.caption).foregroundStyle(Theme.textSecondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card))
                    }
                    .buttonStyle(PressableStyle())
                }
                if model.mealSwaps[target.id] != nil {
                    Button(model.loc("Zurück zum Vorschlag", "Back to suggestion")) {
                        model.swapMeal(day: target.day, slot: target.meal.slot, to: nil)
                        dismiss()
                    }
                    .buttonStyle(GhostButtonStyle(compact: true))
                }
            }
            .padding(18)
        }
    }
}

private struct ShoppingSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let plan: WeekPlan
    @State private var got = Set<String>()
    @State private var rest = true

    var body: some View {
        let days = rest ? plan.days.filter { $0.dayKey >= DayKey.today() } : plan.days
        let items = WeekPlanner.shopping(days)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Picker("", selection: $rest) {
                        Text(model.loc("Ab heute", "From today")).tag(true)
                        Text(model.loc("Ganze Woche", "Whole week")).tag(false)
                    }
                    .pickerStyle(.segmented)
                    .padding(.bottom, 6)
                    ForEach(items) { item in
                        let on = got.contains(item.name)
                        Button {
                            Haptics.select()
                            if on { got.remove(item.name) } else { got.insert(item.name) }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(on ? Theme.green : Theme.textTertiary)
                                FoodImage(name: item.picture).frame(width: 30, height: 30).opacity(on ? 0.35 : 1)
                                Text(item.name).font(.subheadline).strikethrough(on).foregroundStyle(on ? Theme.textTertiary : Theme.textPrimary)
                                Spacer()
                                Text(item.amount).font(.system(.subheadline, design: .rounded).monospacedDigit()).foregroundStyle(Theme.textSecondary)
                            }
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    Text(model.loc("Mengen sind für eine Person gerechnet.", "Amounts are for one person.")).font(.caption2).foregroundStyle(Theme.textTertiary).padding(.top, 8)
                }
                .padding(18)
            }
            .background(Theme.bg)
            .navigationTitle(model.loc("Einkaufsliste", "Shopping list"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(model.loc("Fertig", "Done")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    ShareLink(item: items.filter { !got.contains($0.name) }.map { "☐ \($0.amount) \($0.name)".replacingOccurrences(of: "  ", with: " ") }.joined(separator: "\n"))
                }
            }
        }
    }
}
