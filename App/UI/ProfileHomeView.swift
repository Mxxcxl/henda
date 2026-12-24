import Charts
import SwiftUI

/// Startseite für Personen ohne Geräteverbindung auf diesem iPhone (z. B. Eltern): Körper, Werte, Essen.
struct ProfileHomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    header
                    BodyHeroCard()
                    if model.guestDays != nil {
                        LastSleepCard()
                        let nights = VitalKind.nightGroup.filter { !model.vitalSamples($0).isEmpty }
                        if !nights.isEmpty {
                            HomeSectionTitle(text: model.loc("Nachtwerte", "Night values"))
                            VitalGrid(kinds: nights)
                        }
                    }
                    let kinds = VitalKind.bodyGroup.filter { !model.vitalSamples($0).isEmpty }
                    if !kinds.isEmpty {
                        HomeSectionTitle(text: model.loc("Werte mit Normalbereich", "Values with normal range"))
                        VitalGrid(kinds: kinds)
                    }
                    LabAlertsCard()
                    HomeFoodCard()
                    HomeSectionTitle(text: model.loc("Mehr zu \(model.activeProfile.name)", "More about \(model.activeProfile.name)"))
                    links
                    Text(model.guestDays != nil
                         ? model.loc("Schlaf und Nachtwerte kommen aus dem Apple-Health-Export von \(model.activeProfile.name). Werte anderer Personen werden nie vermischt.", "Sleep and night values come from \(model.activeProfile.name)'s Apple Health export. Values are never mixed.")
                         : model.loc("Schlaf und Puls kommen von der Uhr dieses iPhones und gehören zu „\(model.deviceProfileName)“. Werte anderer Personen werden nie vermischt. Unter „Schlaf“ kannst du einen Apple-Health-Export von \(model.activeProfile.name) einlesen.", "Sleep and heart rate belong to “\(model.deviceProfileName)”. Values are never mixed. Under “Sleep” you can import an Apple Health export."))
                        .font(.caption2).foregroundStyle(Theme.textTertiary).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .screenshotScroll()
            .background(Theme.bg)
            .navigationDestination(for: BodyRoute.self) { $0.destination }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { ProfileSwitcherButton() }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { model.selectedTab = .coach } label: { Image(systemName: "bubble.left.and.text.bubble.right") }
                        .accessibilityLabel(model.loc("KI fragen", "Ask AI"))
                }
            }
        }
    }

    private var header: some View {
        let top = model.bodyMap.top(20)
        let act = top.filter { $0.status == .alert }.count
        let odd = model.labSeries.filter { $0.latest?.status == .high || $0.latest?.status == .low }.count
        var parts: [String] = []
        if let years = model.personAge { parts.append(model.loc("\(years) Jahre", "\(years) years")) }
        if odd > 0 { parts.append(model.loc("\(odd) \(odd == 1 ? "Blutwert" : "Blutwerte") außerhalb des Bereichs", "\(odd) lab values out of range")) }
        if act > 0 { parts.append(model.loc("\(act) \(act == 1 ? "Punkt" : "Punkte") zum Handeln", "\(act) to act on")) }
        return VStack(alignment: .leading, spacing: 4) {
            Text(model.activeProfile.name).font(.system(.title, design: .rounded).weight(.bold)).foregroundStyle(Theme.textPrimary)
            Text(parts.joined(separator: " · ")).font(.subheadline).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 2)
    }

    private var links: some View {
        let items: [(BodyRoute, String, String, Color)] = [
            (.labs, model.loc("Blutwerte", "Labs"), "drop.fill", Theme.heartRed),
            (.doctor, model.loc("Arztbericht", "Doctor report"), "stethoscope", Theme.strainBlue),
            (.measurements, model.loc("Messungen", "Measurements"), "scalemass.fill", Theme.green),
            (.documents, model.loc("Befunde", "Documents"), "doc.text.fill", Theme.foodOrange),
            (.mealPlan, model.loc("Essensplan", "Meal plan"), "fork.knife", Theme.foodOrange),
            (.heart, model.loc("Herz & Blutdruck", "Heart"), "heart.fill", Theme.heartRed),
            (.origin, model.loc("Herkunft", "Origin"), "globe.europe.africa.fill", Theme.strainBlue),
            (.geneReport, model.loc("DNA-Übersicht", "DNA overview"), "allergens", Theme.sleepPurple),
            (.summaries, model.loc("Wochen & Monate", "Weeks & months"), "calendar", Theme.green),
            (.profiles, model.loc("Profil bearbeiten", "Edit profile"), "person.crop.circle", Theme.textSecondary),
        ]
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(items, id: \.0) { item in
                NavigationLink(value: item.0) {
                    HStack(spacing: 10) {
                        Image(systemName: item.2).font(.subheadline).foregroundStyle(item.3).frame(width: 34, height: 34).background(Circle().fill(item.3.opacity(0.16)))
                        Text(item.1).font(.system(.footnote, design: .rounded).weight(.semibold)).foregroundStyle(Theme.textPrimary).lineLimit(2).minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card))
                }
                .buttonStyle(PressableStyle())
            }
        }
    }
}

struct HomeWeekSummaryCard: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let anchor = model.summaryAnchor
        let window = SummaryWindow(period: .week, anchor: anchor)
        let reports = model.periodMetrics.map { PeriodSummaries.summarize($0, in: window) }.filter { !$0.samples.isEmpty }
        let primary = reports.first { $0.id == "sleep" } ?? reports.first { $0.id == "weight" } ?? reports.first
        return SectionCard(model.loc("Wochenansicht", "Weekly view")) {
            Text(window.firstKey + " – " + window.lastKey).font(.headline)
            if DayKey.string(from: anchor) < DayKey.today() {
                Label(model.loc("Historischer Rückblick · letzte eigene Messwerte \(DayKey.string(from: anchor))", "Historical review · last personal measurements \(DayKey.string(from: anchor))"), systemImage: "clock")
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            } else {
                Text(model.loc("Aktuelle Woche · eigene Messwerte", "Current week · personal measurements"))
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
            if let report = primary {
                HStack {
                    StatCell(label: report.metric.label + " · Ø", value: formatted(report.mean, report.metric.unit))
                    StatCell(label: model.loc("Messtage", "Measured days"), value: "\(report.measuredDays)/\(window.days)")
                }
                Chart {
                    ForEach(Array(report.samples.enumerated()), id: \.offset) { _, sample in
                        let date = DayKey.date(from: sample.day)!
                        LineMark(x: .value("Tag", date), y: .value(report.metric.label, sample.value)).foregroundStyle(Theme.textPrimary)
                        PointMark(x: .value("Tag", date), y: .value(report.metric.label, sample.value)).foregroundStyle(Theme.teal)
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartXAxis { defaultXAxis() }
                .chartYAxis { defaultYAxis() }
                .interactiveChart(report.metric.label, readings: report.samples.map { ChartReading(date: DayKey.date(from: $0.day)!, label: report.metric.label, value: formatted($0.value, report.metric.unit)) }, height: 130)
            } else {
                Text(model.loc("Noch keine Messwerte in diesem Zeitraum.", "No measurements in this period yet."))
                    .foregroundStyle(Theme.textSecondary)
            }
            NavigationLink { PeriodSummaryView(initialDate: anchor) } label: {
                Label(model.loc("Alle Werte · Wochen und Monate", "All metrics · weeks and months"), systemImage: "calendar")
            }
        }
    }
    private func formatted(_ value: Double?, _ unit: String) -> String {
        guard let value else { return "–" }
        return unit == "min" ? Fmt.hm(value) + " h" : decimal(value, 2) + (unit.isEmpty ? "" : " " + unit)
    }
}
