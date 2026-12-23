import Charts
import SwiftUI

/// Persönlicher Startbildschirm für Personen ohne Geräteverbindung auf diesem iPhone.
struct ProfileHomeView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    HomeWeekSummaryCard()
                    SectionCard(model.loc("Alle Daten von \(model.activeProfile.name)", "All data for \(model.activeProfile.name)")) {
                        HStack {
                            StatCell(label: model.loc("Laborwerte", "Lab results"), value: "\(model.bodyFile.labs.count)")
                            StatCell(label: model.loc("Körpermessungen", "Body measurements"), value: "\(model.bodyFile.body.count)")
                            StatCell(label: model.loc("Dokumente", "Documents"), value: "\(model.profileDocuments.count)")
                        }
                        if let years = model.personAge {
                            Text(model.loc("Kalenderalter: \(years) Jahre", "Calendar age: \(years) years"))
                        }
                        Text(model.loc("Für das Henda-/Vital-Alter fehlen eigene ausreichende Uhrdaten. Es werden keine Messwerte einer anderen Person eingesetzt.", "Henda/vital age needs sufficient personal watch data. Another person's measurements are never substituted."))
                            .font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                    SectionCard(model.loc("Daten und Funktionen", "Data and features")) {
                        ForEach(BodyRoute.simple.filter { $0 != .share && $0 != .weather }, id: \.self) { route in
                            NavigationLink(value: route) {
                                Text(title(route)).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                            }
                        }
                    }
                }.padding(16)
            }
            .background(Theme.bg)
            .navigationDestination(for: BodyRoute.self) { $0.destination }
            .navigationTitle(model.activeProfile.name)
            .toolbar { ToolbarItem(placement: .topBarLeading) { ProfileSwitcherButton() } }
        }
    }
    private func title(_ route: BodyRoute) -> String {
        switch route {
        case .labs: return "Laborwerte und Verläufe"
        case .measurements: return "Körpermessungen"
        case .doctor: return "Diagnosen, Medikamente, Notizen · Arztbericht"
        case .documents: return "Originalbefunde und Dateien"
        case .profiles: return "Profile und persönliche Angaben"
        case .summaries: return "Wochen- und Monatszusammenfassungen"
        case .heart: return "Herz und Blutdruck"
        case .hendaAge: return "Henda-/Vital-Alter"
        case .genes: return "Gen-Daten"
        case .dnaPlan: return "DNA-Plan"
        case .origin: return "Herkunft als Karte"
        case .geneReport: return "DNA-Übersicht"
        case .mealPlan: return "Essensplan"
        case .askAI: return "KI fragen · persönlicher Verlauf"
        case .sleep, .sleepNight: return route == .sleep ? "Schlaf" : "Schlaf im Detail"
        case .sleepPlan: return "Schlafplaner"
        case .training: return "Training"
        case .nutrition: return "Ernährung"
        case .achievements: return "Erfolge"
        case .trends: return "Trends"
        default: return route.slug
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
