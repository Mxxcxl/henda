import Charts
import SwiftUI

struct PeriodSummaryView: View {
    @Environment(AppModel.self) private var model
    @State private var period = SummaryPeriod.week
    @State private var anchor = Date()
    private let useLatestOnOpen: Bool
    @State private var expanded: Set<String> = ["sleep", "rhr"]

    private var window: SummaryWindow { SummaryWindow(period: period, anchor: anchor) }
    init(initialDate: Date? = nil, initialPeriod: SummaryPeriod = .week) {
        useLatestOnOpen = initialDate == nil
        _anchor = State(initialValue: initialDate ?? Date())
        _period = State(initialValue: initialPeriod)
    }

    private var reports: [PeriodMetricSummary] {
        model.periodMetrics.map { PeriodSummaries.summarize($0, in: window) }.filter { !$0.samples.isEmpty }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                ProfileSwitcherButton()
                Picker(model.loc("Zeitraum", "Period"), selection: $period) {
                    Text(model.loc("Woche", "Week")).tag(SummaryPeriod.week)
                    Text(model.loc("Monat", "Month")).tag(SummaryPeriod.month)
                }.pickerStyle(.segmented)
                HStack {
                    Button { anchor = window.shifted(-1).start } label: { Image(systemName: "chevron.left") }
                    Spacer()
                    Text(window.firstKey + " – " + window.lastKey).font(.headline)
                    Spacer()
                    Button { anchor = window.shifted(1).start } label: { Image(systemName: "chevron.right") }
                        .disabled(window.end > Date())
                }
                DatePicker(model.loc("Datum auswählen", "Choose date"), selection: $anchor, in: ...Date(), displayedComponents: .date)
                Text(model.loc("Nur Daten von \(model.activeProfile.name). Mittelwerte zählen vorhandene Messungen; fehlende Tage zählen nicht als 0. Der aktuelle Zeitraum kann noch unvollständig sein.", "Only \(model.activeProfile.name)'s data. Averages use recorded measurements; missing days are not zero. The current period may still be incomplete."))
                    .font(.caption).foregroundStyle(Theme.textSecondary)
                if reports.isEmpty {
                    EmptyDataHint(text: model.loc("In diesem Zeitraum sind für diese Person keine Werte gespeichert. Wähle eine frühere Woche oder einen früheren Monat.", "No measurements for this person in this period. Choose an earlier week or month."))
                }
                ForEach(reports) { report in summaryCard(report) }
                Text(model.loc("Persönlicher Normalbereich = Mittelwert ± 1 Standardabweichung aus mindestens 5 Messungen in den 30 Tagen vor diesem Zeitraum (HRV logarithmisch). Das ist ein Vergleich mit dir selbst, keine medizinische Referenz. Laborreferenzen stammen aus dem Befund, sonst aus dem Henda-Katalog.", "Personal range = mean ± 1 standard deviation from at least 5 measurements in the 30 days before this period (HRV logarithmic). This compares you with yourself; it is not a medical reference. Lab references use the report, otherwise Henda's catalog."))
                    .font(.caption2).foregroundStyle(Theme.textSecondary)
            }.padding(16)
        }
        .onAppear { if useLatestOnOpen { anchor = model.summaryAnchor } }
        .onChange(of: model.activeProfileID) { _, _ in anchor = model.summaryAnchor; expanded = ["sleep", "rhr"] }
        .background(Theme.bg)
        .navigationTitle(model.loc("Wochen & Monate", "Weeks & months"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ShareLink(item: shareText) { Image(systemName: "square.and.arrow.up") } }
    }

    private func value(_ number: Double?, unit: String) -> String {
        guard let number else { return "–" }
        if unit == "min" { return Fmt.hm(number) + " h" }
        let text = number.formatted(.number.precision(.significantDigits(1...7)).locale(Locale(identifier: model.language == .de ? "de_DE" : "en_US")))
        return text + (unit.isEmpty ? "" : " " + unit)
    }

    private func reference(_ report: PeriodMetricSummary) -> String {
        if let range = report.baseline {
            return model.loc("Eigener Normalbereich: ", "Personal range: ") + value(range.lowerBound, unit: report.metric.unit) + " – " + value(range.upperBound, unit: report.metric.unit)
        }
        if let last = report.samples.last, last.lower != nil || last.upper != nil {
            let prefix = report.metric.id.hasPrefix("lab/") ? model.loc("Befund/Katalogreferenz: ", "Report/catalog reference: ") : report.metric.id == "sleep" ? model.loc("Schlafbedarf zuletzt: ", "Latest sleep need: ") : model.loc("Grüner Recovery-Bereich: ", "Green recovery range: ")
            if let lo = last.lower, let hi = last.upper { return prefix + value(lo, unit: report.metric.unit) + " – " + value(hi, unit: report.metric.unit) }
            if let lo = last.lower { return prefix + "≥ " + value(lo, unit: report.metric.unit) }
            if let hi = last.upper { return prefix + "≤ " + value(hi, unit: report.metric.unit) }
        }
        return report.metric.personalBaseline
            ? model.loc("Noch zu wenig frühere Messungen für einen eigenen Normalbereich.", "Not enough earlier measurements for a personal range.")
            : model.loc("Kein fester Normalbereich hinterlegt.", "No fixed reference range available.")
    }

    private func summaryCard(_ report: PeriodMetricSummary) -> some View {
        SectionCard(report.metric.label) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Ø " + value(report.mean, unit: report.metric.unit))
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .onTapGesture { if !expanded.insert(report.id).inserted { expanded.remove(report.id) } }
                        .accessibilityAddTraits(.isButton)
                    Spacer()
                    Text("\(report.measuredDays)/\(window.days) " + model.loc("Messtage", "measured days"))
                        .font(.caption).foregroundStyle(Theme.textSecondary)
                }
                if let change = report.delta {
                    Text((change >= 0 ? "+" : "−") + value(abs(change), unit: report.metric.unit) + model.loc(" zur Vorperiode", " vs. previous period"))
                        .font(.subheadline)
                } else {
                    Text(model.loc("Kein Vergleichswert in der Vorperiode.", "No value in the previous period."))
                        .font(.caption).foregroundStyle(Theme.textSecondary)
                }
                Text(reference(report)).font(.caption).foregroundStyle(Theme.textSecondary)
                DisclosureGroup(isExpanded: Binding(get: { expanded.contains(report.id) }, set: { if $0 { expanded.insert(report.id) } else { expanded.remove(report.id) } })) {
                    summaryChart(report)
                    Text(model.loc("Spanne: ", "Range: ") + value(report.min, unit: report.metric.unit) + " – " + value(report.max, unit: report.metric.unit))
                        .font(.caption)
                    if ["steps", "training", "kcal", "protein", "carbs", "fatIntake", "fiber"].contains(report.id) {
                        Text(model.loc("Summe der aufgezeichneten Werte: ", "Total recorded: ") + value(report.total, unit: report.metric.unit)).font(.caption)
                    }
                } label: { Text(model.loc("Verlauf und Details", "History and details")).font(.subheadline) }
            }
        }
    }

    private func summaryChart(_ report: PeriodMetricSummary) -> some View {
        Chart {
            if let band = report.baseline {
                RuleMark(y: .value("Untergrenze", band.lowerBound)).foregroundStyle(Theme.teal.opacity(0.5)).lineStyle(StrokeStyle(dash: [4, 4]))
                RuleMark(y: .value("Obergrenze", band.upperBound)).foregroundStyle(Theme.teal.opacity(0.5)).lineStyle(StrokeStyle(dash: [4, 4]))
            }
            ForEach(Array(report.samples.enumerated()), id: \.offset) { _, sample in
                let date = DayKey.date(from: sample.day)!
                LineMark(x: .value("Tag", date), y: .value(report.metric.label, sample.value)).foregroundStyle(Theme.textPrimary)
                PointMark(x: .value("Tag", date), y: .value(report.metric.label, sample.value)).foregroundStyle(Theme.teal)
            }
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis { defaultXAxis() }
        .chartYAxis { defaultYAxis() }
        .interactiveChart(report.metric.label, readings: report.samples.map { ChartReading(date: DayKey.date(from: $0.day)!, label: report.metric.label, value: value($0.value, unit: report.metric.unit)) }, height: 170)
    }

    private var shareText: String {
        let heading = "Henda · \(model.activeProfile.name) · \(window.firstKey) – \(window.lastKey)"
        return heading + "\n\n" + reports.map { $0.metric.label + ": Ø " + value($0.mean, unit: $0.metric.unit) + " (\($0.measuredDays) Messtage)\n" + reference($0) }.joined(separator: "\n\n")
    }
}
