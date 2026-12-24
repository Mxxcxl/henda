import Charts
import SwiftUI

/// Vergleichsbasis in der Übersicht.
enum LabCompare: String, CaseIterable, Identifiable {
    case previous, year1, year3, year5
    var id: String { rawValue }

    func label(_ de: Bool) -> String {
        switch self {
        case .previous: return de ? "Vorher" : "Previous"
        case .year1: return de ? "1 Jahr" : "1 year"
        case .year3: return de ? "3 Jahre" : "3 years"
        case .year5: return de ? "5 Jahre" : "5 years"
        }
    }

    func change(_ s: LabSeries) -> LabChange? {
        switch self {
        case .previous: return s.changeVsPrevious
        case .year1: return s.changeVsYearsAgo(1)
        case .year3: return s.changeVsYearsAgo(3)
        case .year5: return s.changeVsYearsAgo(5)
        }
    }
}

enum LabColors {
    static func status(_ status: LabStatus?) -> Color {
        guard let status else { return Theme.textSecondary }
        return LabRow.color(status)
    }

    static func change(_ kind: LabChangeKind?) -> Color {
        guard let kind else { return Theme.textSecondary }
        switch kind {
        case .improved: return Theme.green
        case .worsened: return Theme.orange
        case .stable, .unclear: return Theme.textSecondary
        }
    }

    static func arrow(_ change: LabChange?) -> String {
        guard let change else { return "minus" }
        if change.kind == .stable { return "equal" }
        return change.delta > 0 ? "arrow.up.right" : "arrow.down.right"
    }
}

/// Laborverlauf der aktiven Person: was hat sich verbessert/verschlechtert, Gruppen, alle Marker.
struct LabTrendsView: View {
    @Environment(AppModel.self) private var model
    @State private var compare: LabCompare = .previous

    var body: some View {
        let series = model.labSeries
        let groups = LabTrends.groups(series)
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                LazyVStack(spacing: 14) {
                    if series.isEmpty {
                        EmptyDataHint(text: model.loc("Für \(model.activeProfile.name) sind noch keine Laborwerte gespeichert. Im Körper-Tab über + → „Datei einlesen“ eine CSV oder Profil-Datei laden.", "No lab values for \(model.activeProfile.name) yet. In the Body tab use + → Import file to load a CSV or profile file."))
                    } else {
                        summaryCard(series)
                        Picker("", selection: $compare) {
                            ForEach(LabCompare.allCases) { c in Text(c.label(model.language == .de)).tag(c) }
                        }
                        .pickerStyle(.segmented)
                        ForEach(groups) { group in
                            groupCard(group)
                        }
                        NavigationLink {
                            LabEntriesEditView()
                        } label: {
                            Label(model.loc("Alle \(model.bodyFile.labs.count) Einträge bearbeiten", "Edit all \(model.bodyFile.labs.count) entries"), systemImage: "list.bullet")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GhostButtonStyle(compact: true))
                        Text(model.loc("Bewertung nach dem Referenzbereich des Labors (sonst allgemeine Erwachsenen-Werte). „Besser/schlechter“ ist eine einfache Regel, keine Diagnose – Veränderungen mit dem Arzt besprechen.", "Rating by the lab's reference range (else general adult values). Better/worse is a simple rule, not a diagnosis – discuss changes with your doctor."))
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle(model.loc("Laborverlauf", "Lab history"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func summaryCard(_ series: [LabSeries]) -> some View {
        let days = LabTrends.drawDays(model.bodyFile.labs)
        let changes = series.compactMap { s in compare.change(s).map { (s, $0) } }
        let improved = changes.filter { $0.1.kind == .improved }
        let worsened = changes.filter { $0.1.kind == .worsened }
        let outside = series.filter { $0.latest?.status == .high || $0.latest?.status == .low }
        return SectionCard(model.activeProfile.name) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    StatCell(label: model.loc("Werte", "Markers"), value: "\(series.count)")
                    StatCell(label: model.loc("Abnahmetage", "Draw days"), value: "\(days.count)",
                             sub: days.last.flatMap { first in days.first.map { "\(first.prefix(4))–\($0.prefix(4))" } })
                    StatCell(label: model.loc("außerhalb", "out of range"), value: "\(outside.count)", color: outside.isEmpty ? Theme.green : Theme.orange)
                }
                HStack(alignment: .top) {
                    StatCell(label: model.loc("besser", "better"), value: "\(improved.count)", color: Theme.green)
                    StatCell(label: model.loc("schlechter", "worse"), value: "\(worsened.count)", color: worsened.isEmpty ? Theme.textPrimary : Theme.orange)
                    StatCell(label: model.loc("Vergleich", "Compared to"), value: compare.label(model.language == .de))
                }
                if !worsened.isEmpty {
                    changeList(model.loc("Verschlechtert", "Worse"), worsened.sorted { abs($0.1.percent ?? 0) > abs($1.1.percent ?? 0) })
                }
                if !improved.isEmpty {
                    changeList(model.loc("Verbessert", "Better"), improved.sorted { abs($0.1.percent ?? 0) > abs($1.1.percent ?? 0) })
                }
                if changes.isEmpty {
                    Text(model.loc("Für diesen Vergleich gibt es keine passenden älteren Werte.", "No older values for this comparison."))
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    private func changeList(_ title: String, _ items: [(LabSeries, LabChange)]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
            ForEach(items.prefix(6), id: \.0.key) { item in
                NavigationLink(value: BodyRoute.labMarker(item.0.key)) {
                    HStack {
                        Image(systemName: LabColors.arrow(item.1))
                            .foregroundStyle(LabColors.change(item.1.kind))
                            .frame(width: 18)
                        Text(item.0.name).font(.subheadline).foregroundStyle(Theme.textPrimary).lineLimit(1)
                        Spacer()
                        Text("\(BodyFormat.compact(item.1.fromValue)) → \(BodyFormat.compact(item.1.toValue)) \(item.0.unit)")
                            .font(.system(.footnote, design: .rounded).weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func groupCard(_ group: LabGroupSummary) -> some View {
        SectionCard(group.group) {
            VStack(spacing: 10) {
                ForEach(group.series) { s in
                    NavigationLink(value: BodyRoute.labMarker(s.key)) {
                        LabSeriesRow(series: s, change: compare.change(s))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Zeile: Name, letzter Wert, Bewertung, Veränderung, Mini-Verlauf.
struct LabSeriesRow: View {
    let series: LabSeries
    var change: LabChange?

    var body: some View {
        let latest = series.latest
        let shownChange = change ?? series.changeVsPrevious
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(series.name)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text([latest.map { Fmt.dayShort($0.date) }, series.referenceText.map { "Ref. \($0)" }].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if series.points.count >= 2 {
                Chart(series.points) { p in
                    LineMark(x: .value("Tag", p.day), y: .value("Wert", p.value))
                        .foregroundStyle(Theme.textSecondary)
                        .interpolationMethod(.monotone)
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(width: 54, height: 22)
                .accessibilityHidden(true)
            }
            VStack(alignment: .trailing, spacing: 3) {
                HStack(spacing: 4) {
                    if let shownChange {
                        Image(systemName: LabColors.arrow(shownChange))
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(LabColors.change(shownChange.kind))
                    }
                    Text("\(latest?.valueText ?? "–") \(series.unit)")
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                }
                if let status = latest?.status {
                    PillBadge(text: status.label, color: LabColors.status(status))
                }
            }
        }
        .contentShape(Rectangle())
    }
}

/// Ein Laborwert über alle Abnahmetage: Diagramm mit Referenzband, Fadenkreuz, Tabelle.
struct LabMarkerView: View {
    @Environment(AppModel.self) private var model
    let markerKey: String
    @State private var selectedDay: Date?
    @State private var showFull = false
    /// Zeitraum im Vollbild (0 = alle Jahre).
    @State private var years = 0

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            if let series = model.labSeries.first(where: { $0.key == markerKey }) {
                ScrollView {
                    VStack(spacing: 14) {
                        chartCard(series)
                        compareCard(series)
                        tableCard(series)
                        if let latest = series.latest, latest.status == .high || latest.status == .low {
                            Label(model.loc("Der letzte Wert liegt außerhalb des Referenzbereichs. Bitte mit dem Arzt besprechen – Henda ist kein Medizinprodukt.", "The last value is outside the reference range. Please discuss with your doctor – Henda is not a medical device."), systemImage: "stethoscope")
                                .font(.footnote)
                                .foregroundStyle(Theme.orange)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
                .navigationTitle(series.name)
                .fullScreenCover(isPresented: $showFull) {
                    ExpandedPanel(title: series.name, subtitle: series.group) {
                        chartPanel(series, height: 420, expanded: true)
                        tableCard(series)
                    }
                }
                .task {
                    // Deep-Link …#gross (z. B. für Bildschirmfotos): direkt groß öffnen, vorletzten Wert auswählen.
                    guard model.expandOnOpen else { return }
                    model.expandOnOpen = false
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    if series.points.count >= 2 { selectedDay = series.points[series.points.count - 2].day }
                    showFull = true
                }
            } else {
                EmptyDataHint(text: model.loc("Dieser Wert ist für \(model.activeProfile.name) nicht gespeichert.", "This value isn't stored for \(model.activeProfile.name)."))
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func nearest(_ series: LabSeries, to date: Date?) -> LabPoint? {
        guard let date else { return nil }
        return series.points.min { abs($0.day.timeIntervalSince(date)) < abs($1.day.timeIntervalSince(date)) }
    }

    private func yDomain(_ series: LabSeries) -> ClosedRange<Double> {
        var values = series.points.map(\.value)
        if let lo = series.refMin { values.append(lo) }
        if let hi = series.refMax { values.append(hi) }
        let lo = values.min() ?? 0, hi = values.max() ?? 1
        let pad = max((hi - lo) * 0.15, abs(hi) * 0.05, 0.1)
        return max(lo - pad, lo >= 0 ? 0 : lo - pad)...(hi + pad)
    }

    private func chartCard(_ series: LabSeries) -> some View {
        SectionCard {
            chartPanel(series, height: 230, expanded: false)
        }
    }

    /// Diagramm mit Kopfzeile; im Vollbild höher und mit Zeitraum-Auswahl.
    private func chartPanel(_ series: LabSeries, height: CGFloat, expanded: Bool) -> some View {
        let selected = nearest(series, to: selectedDay)
        let domain = yDomain(series)
        let first = series.points.first?.day ?? Date()
        let last = series.points.last?.day ?? Date()
        let rangeStart: Date = {
            guard years > 0, let cut = Calendar.current.date(byAdding: .year, value: -years, to: last) else { return first }
            return max(first, cut)
        }()
        let span = max(last.timeIntervalSince(rangeStart), 86400 * 30)
        let xStart = rangeStart.addingTimeInterval(-span * 0.04)
        let xEnd = last.addingTimeInterval(span * 0.04)
        let shown: LabPoint? = selected ?? series.latest
        let headline: String = "\(shown?.valueText ?? "–") \(series.unit)"
        var caption: String = model.loc("zuletzt ", "latest ") + (series.latest.map { Fmt.dayLong($0.date) } ?? "–")
        if let selected {
            caption = Fmt.dayLong(selected.date)
            if let lab = selected.lab { caption += " · " + lab }
        }
        let refHint: String = series.referenceText.map { " (\($0) \(series.unit))" } ?? ""
        let visible = series.points.filter { $0.day >= xStart }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(headline)
                        .font(.system(expanded ? .largeTitle : .title, design: .rounded).weight(.bold))
                        .foregroundStyle(LabColors.status(shown?.status))
                        .contentTransition(.numericText())
                    Text(caption)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                if let status = shown?.status {
                    PillBadge(text: status.label, color: LabColors.status(status))
                }
                if !expanded {
                    Button {
                        showFull = true
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(model.loc("Diagramm groß anzeigen", "Show chart large"))
                }
            }
            if expanded && series.points.count > 2 {
                Picker("", selection: $years) {
                    Text(model.loc("Alle", "All")).tag(0)
                    Text(model.loc("5 J.", "5 y")).tag(5)
                    Text(model.loc("3 J.", "3 y")).tag(3)
                    Text(model.loc("1 J.", "1 y")).tag(1)
                }
                .pickerStyle(.segmented)
            }
            Chart {
                if series.refMin != nil || series.refMax != nil {
                    RectangleMark(xStart: .value("Start", xStart), xEnd: .value("Ende", xEnd),
                                  yStart: .value("Ref. min", series.refMin ?? domain.lowerBound),
                                  yEnd: .value("Ref. max", series.refMax ?? domain.upperBound))
                        .foregroundStyle(Theme.green.opacity(0.10))
                }
                ForEach(visible) { p in
                    LineMark(x: .value("Datum", p.day), y: .value(series.name, p.value))
                        .foregroundStyle(Theme.textSecondary.opacity(0.7))
                        .interpolationMethod(.monotone)
                    PointMark(x: .value("Datum", p.day), y: .value(series.name, p.value))
                        .foregroundStyle(LabColors.status(p.status))
                        .symbolSize(selected?.id == p.id ? (expanded ? 220 : 140) : (expanded ? 90 : 60))
                }
                if let selected {
                    RuleMark(x: .value("Auswahl", selected.day))
                        .foregroundStyle(Theme.textPrimary.opacity(0.35))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                            Text("\(selected.valueText) · \(Fmt.dayShort(selected.date))")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Theme.onAccent)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Theme.accent))
                        }
                }
            }
            .chartXScale(domain: xStart...xEnd)
            .chartYScale(domain: domain)
            .chartXSelection(value: $selectedDay)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: expanded ? 6 : 5)) { _ in
                    AxisGridLine().foregroundStyle(Theme.stroke)
                    AxisValueLabel(format: (years == 1 ? Date.FormatStyle.dateTime.month(.abbreviated) : Date.FormatStyle.dateTime.year()).locale(Fmt.locale), centered: false).foregroundStyle(Theme.textSecondary)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine().foregroundStyle(Theme.stroke)
                    AxisValueLabel().foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(height: height)
            .sensoryFeedback(.selection, trigger: selected?.id)
            Text(model.loc("Antippen oder ziehen: genauer Wert, Datum und Labor. Grünes Band = Referenzbereich\(refHint).", "Tap or drag: exact value, date and lab. Green band = reference range\(refHint)."))
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func compareCard(_ series: LabSeries) -> some View {
        let rows: [(String, LabChange?)] = [
            (model.loc("Zum vorherigen Wert", "vs previous"), series.changeVsPrevious),
            (model.loc("Vor 1 Jahr", "1 year ago"), series.changeVsYearsAgo(1)),
            (model.loc("Vor 3 Jahren", "3 years ago"), series.changeVsYearsAgo(3)),
            (model.loc("Vor 5 Jahren", "5 years ago"), series.changeVsYearsAgo(5)),
        ]
        return SectionCard(model.loc("Veränderung", "Change")) {
            VStack(spacing: 10) {
                ForEach(rows, id: \.0) { row in
                    HStack {
                        Text(row.0).font(.subheadline).foregroundStyle(Theme.textPrimary)
                        Spacer()
                        if let c = row.1 {
                            Text("\(BodyFormat.compact(c.fromValue)) (\(Fmt.dayShort(c.fromDate))) → \(BodyFormat.compact(c.toValue))")
                                .font(.footnote)
                                .foregroundStyle(Theme.textSecondary)
                            Image(systemName: LabColors.arrow(c)).foregroundStyle(LabColors.change(c.kind))
                            Text(c.kind.label).font(.caption.weight(.semibold)).foregroundStyle(LabColors.change(c.kind))
                        } else {
                            Text(model.loc("kein Wert", "no value")).font(.footnote).foregroundStyle(Theme.textTertiary)
                        }
                    }
                }
                HStack(alignment: .top) {
                    StatCell(label: model.loc("Messungen", "Measurements"), value: "\(series.points.count)")
                    StatCell(label: model.loc("niedrigster", "lowest"), value: BodyFormat.compact(series.min))
                    StatCell(label: model.loc("höchster", "highest"), value: BodyFormat.compact(series.max))
                }
            }
        }
    }

    private func tableCard(_ series: LabSeries) -> some View {
        SectionCard(model.loc("Alle Werte", "All values")) {
            VStack(spacing: 8) {
                ForEach(series.points.reversed()) { p in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(Fmt.dayLong(p.date)).font(.footnote).foregroundStyle(Theme.textPrimary)
                            if let lab = p.lab { Text(lab).font(.caption2).foregroundStyle(Theme.textSecondary) }
                            if let note = p.note, !note.isEmpty { Text(note).font(.caption2).foregroundStyle(Theme.textSecondary) }
                        }
                        Spacer()
                        Text("\(p.valueText) \(series.unit)")
                            .font(.system(.footnote, design: .rounded).weight(.semibold))
                            .foregroundStyle(LabColors.status(p.status))
                    }
                    .onTapGesture { selectedDay = p.day }
                }
            }
        }
    }
}

/// Alle Laborwerte der aktiven Person nach Abnahmetag, zum Löschen einzelner Einträge.
struct LabEntriesEditView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let days = LabTrends.drawDays(model.bodyFile.labs)
        List {
            ForEach(days, id: \.self) { day in
                Section(Fmt.dayLong(day)) {
                    ForEach(model.bodyFile.labs.filter { $0.date == day }.sorted { $0.displayName < $1.displayName }) { entry in
                        HStack {
                            Text(entry.displayName).foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Text("\(entry.valueText) \(entry.displayUnit)")
                                .font(.system(.body, design: .rounded).weight(.semibold))
                                .foregroundStyle(LabColors.status(entry.status))
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                model.deleteLab(id: entry.id)
                            } label: {
                                Label(model.loc("Löschen", "Delete"), systemImage: "trash")
                            }
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle(model.loc("Einträge", "Entries"))
    }
}
