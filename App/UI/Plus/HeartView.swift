import Charts
import SwiftUI

/// Herz-Cockpit: Ruhepuls, Gehpuls, Pulserholung, VO₂max, Nacht-Abfall, HRV, Blutdruck,
/// EKGs und Herz-Mitteilungen der Apple Watch – plus Hebel aus Genen und Blutwerten.
struct HeartView: View {
    @Environment(AppModel.self) private var model
    @State private var open: String?

    var body: some View {
        let report = model.heartReport()
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                LazyVStack(spacing: 14) {
                    header(report)
                    ForEach(report.alerts, id: \.self) { alert in alertCard(alert) }
                    metricsGrid(report)
                    if let burden = report.latestAfibBurden { afibCard(burden) }
                    if !report.ecgs.isEmpty { ecgCard(report.ecgs) }
                    if !report.events.isEmpty { eventsCard(report.events) }
                    if report.breathingNights.count >= 2 { breathingCard(report.breathingNights) }
                    if !report.levers.isEmpty { leversCard(report.levers) }
                    disclaimer
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
        }
        .navigationTitle(model.loc("Herz", "Heart"))
        .navigationBarTitleDisplayMode(.inline)
    }

    static func color(_ r: HeartRating) -> Color {
        switch r {
        case .excellent: return Theme.green
        case .good: return Theme.textPrimary
        case .fair: return Theme.yellow
        case .concern: return Theme.red
        case .unknown: return Theme.textTertiary
        }
    }

    private func header(_ report: HeartReport) -> some View {
        let rated = report.metrics.filter { $0.rating != .unknown }
        let good = rated.filter { $0.rating >= .good && $0.rating != .unknown }.count
        return SectionCard {
            VStack(spacing: 10) {
                ZStack {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 54))
                        .foregroundStyle(Theme.textPrimary)
                        .symbolEffect(.pulse, options: .repeating)
                        .shadow(color: .white.opacity(0.35), radius: 16)
                }
                .frame(height: 70)
                if rated.isEmpty {
                    Text(model.loc("Noch keine Herzdaten", "No heart data yet"))
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                } else {
                    Text(model.loc("\(good) von \(rated.count) Werten im grünen Bereich", "\(good) of \(rated.count) markers look good"))
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                        .multilineTextAlignment(.center)
                }
                Text(report.hasWatchData
                     ? model.loc("Mit Apple-Watch-Daten: Gehpuls, Pulserholung, EKG, Herz-Mitteilungen und Nachtwerte.",
                                 "With Apple Watch data: walking HR, HR recovery, ECG, heart notifications and overnight readings.")
                     : model.loc("Mit einer Apple Watch (Einstellungen → Apple Health) kommen Gehpuls, Pulserholung, EKG und Herz-Mitteilungen dazu.",
                                 "With an Apple Watch (Settings → Apple Health) you also get walking HR, HR recovery, ECG and heart notifications."))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func alertCard(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.red)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Theme.textPrimary)
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18).fill(Theme.red.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.red.opacity(0.4), lineWidth: 1))
    }

    private func metricsGrid(_ report: HeartReport) -> some View {
        SectionCard(model.loc("Kennzahlen", "Markers")) {
            VStack(spacing: 10) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(Array(report.metrics.enumerated()), id: \.element.id) { index, metric in
                        Button {
                            Haptics.select()
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { open = open == metric.key ? nil : metric.key }
                        } label: {
                            metricTile(metric, selected: open == metric.key)
                        }
                        .buttonStyle(PressableStyle())
                        .appear(delay: Double(index) * 0.04)
                    }
                }
                if let key = open, let metric = report.metrics.first(where: { $0.key == key }) {
                    metricDetail(metric)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }

    private func metricTile(_ m: HeartMetric, selected: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(m.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                Circle().fill(Self.color(m.rating)).frame(width: 7, height: 7)
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(m.valueText)
                    .font(.system(.title3, design: .rounded).weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.textPrimary)
                Text(m.unit)
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
            }
            if m.series.count >= 3 {
                Sparkline(points: m.series.suffix(30).compactMap { TrendPoint(key: DayKey.string(from: $0.t), value: $0.v) }, color: Self.color(m.rating), title: m.title, unit: m.unit)
                    .frame(height: 28)
            } else {
                Text(m.rating.label(model.language))
                    .font(.caption2)
                    .foregroundStyle(Self.color(m.rating))
                    .frame(height: 28, alignment: .bottomLeading)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(selected ? 0.10 : 0.04)))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.white.opacity(selected ? 0.35 : 0.06), lineWidth: 1))
    }

    private func metricDetail(_ m: HeartMetric) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(m.title)
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                PillBadge(text: m.rating.label(model.language), color: Self.color(m.rating))
            }
            if m.series.count >= 2 {
                Chart(m.series, id: \.t) { p in
                    LineMark(x: .value("Tag", p.t), y: .value(m.title, p.v))
                        .foregroundStyle(Theme.textPrimary)
                        .interpolationMethod(.monotone)
                    PointMark(x: .value("Tag", p.t), y: .value(m.title, p.v))
                        .foregroundStyle(Theme.textPrimary)
                        .symbolSize(m.series.count > 40 ? 0 : 14)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartXAxis { defaultXAxis() }
                .chartYAxis { defaultYAxis() }
                .interactiveChart(m.title, readings: m.series.map { ChartReading(date: $0.t, label: m.title, value: decimal($0.v, 2) + " " + m.unit) }, height: 140)
            }
            Text(m.detail)
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.04)))
    }

    private func afibCard(_ burden: Double) -> some View {
        SectionCard(model.loc("Vorhofflimmern-Last", "AFib history")) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(burden < 2 ? model.loc("unter 2 %", "under 2 %") : String(format: "%.0f %%", burden))
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .foregroundStyle(burden < 2 ? Theme.textPrimary : Theme.orange)
                    Spacer()
                }
                Text(model.loc("Anteil der Zeit mit Anzeichen von Vorhofflimmern (nur bei Menschen mit bekanntem Vorhofflimmern in der Health-App eingerichtet). Apple meldet Werte unter 2 % nur als „unter 2 %“.",
                               "Share of time with signs of AFib (only for people with diagnosed AFib who set it up in Health). Apple reports values under 2 % as “under 2 %”."))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func ecgCard(_ ecgs: [ECGRecord]) -> some View {
        SectionCard(model.loc("EKG", "ECG")) {
            VStack(spacing: 10) {
                ForEach(ecgs.prefix(6)) { ecg in
                    HStack(spacing: 12) {
                        Image(systemName: ecg.classification == .sinusRhythm ? "waveform.path.ecg" : "waveform.path.ecg.rectangle")
                            .foregroundStyle(ecg.classification.isConcerning ? Theme.red : Theme.textPrimary)
                            .frame(width: 26)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ecg.classification.label(model.language))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(ecg.classification.isConcerning ? Theme.red : Theme.textPrimary)
                            Text(Fmt.relative(ecg.date) + (ecg.symptoms == true ? model.loc(" · mit Symptomen", " · with symptoms") : ""))
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        if let hr = ecg.averageHR {
                            Text("\(Int(hr.rounded())) \(model.loc("S/min", "bpm"))")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                Text(model.loc("Die Einordnung stammt von der Apple Watch (EKG-App). Henda zeigt sie nur an und stellt keine Diagnose.",
                               "The classification comes from the Apple Watch ECG app. Henda only displays it and does not diagnose."))
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func eventsCard(_ events: [HeartEvent]) -> some View {
        SectionCard(model.loc("Herz-Mitteilungen", "Heart notifications")) {
            VStack(spacing: 10) {
                ForEach(Array(events.prefix(8).enumerated()), id: \.offset) { _, event in
                    HStack(spacing: 12) {
                        Image(systemName: event.kind == .irregularRhythm ? "heart.text.square.fill" : (event.kind == .highHeartRate ? "arrow.up.heart.fill" : "arrow.down.heart.fill"))
                            .foregroundStyle(event.kind == .irregularRhythm ? Theme.orange : Theme.textPrimary)
                            .frame(width: 26)
                        Text(event.kind.label(model.language))
                            .font(.subheadline)
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Text(Fmt.relative(event.date))
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
        }
    }

    private func breathingCard(_ nights: [TimedValue]) -> some View {
        SectionCard(model.loc("Atemaussetzer (Apple Watch)", "Breathing disturbances (Apple Watch)")) {
            VStack(alignment: .leading, spacing: 8) {
                Chart(nights.suffix(30), id: \.t) { p in
                    BarMark(x: .value("Nacht", p.t, unit: .day), y: .value("pro Stunde", p.v))
                        .foregroundStyle(p.v >= 10 ? Theme.orange : Theme.textPrimary.opacity(0.8))
                        .cornerRadius(2)
                }
                .chartXAxis { defaultXAxis() }
                .chartYAxis { defaultYAxis() }
                .interactiveChart("Atemstörungen", readings: nights.suffix(30).map { ChartReading(date: $0.t, label: "Atemstörungen", value: decimal($0.v, 1) + " / h") }, height: 140)
                Text(model.loc("Atemstörungen pro Stunde Schlaf. Die Watch wertet 30 Tage aus und meldet sich bei Hinweisen auf Schlafapnoe; das ersetzt keine Untersuchung im Schlaflabor.",
                               "Disturbances per hour of sleep. The Watch looks at 30 days and notifies about possible sleep apnea; not a sleep-lab diagnosis."))
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private func leversCard(_ levers: [HeartLever]) -> some View {
        SectionCard(model.loc("Deine größten Hebel", "Your biggest levers")) {
            VStack(spacing: 12) {
                ForEach(Array(levers.enumerated()), id: \.element.id) { index, lever in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(index + 1)")
                            .font(.system(.subheadline, design: .rounded).weight(.bold))
                            .foregroundStyle(Theme.onAccent)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Theme.accent))
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(lever.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Spacer(minLength: 4)
                                Text(model.loc("Evidenz \(lever.evidence.label)", "Evidence \(lever.evidence.rawValue)"))
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            Text(lever.text)
                                .font(.footnote)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .appear(delay: Double(index) * 0.05)
                }
            }
        }
    }

    private var disclaimer: some View {
        Text(model.loc("Henda ist kein Medizinprodukt. Bei Brustschmerz, Atemnot, Ohnmacht oder Herzrasen in Ruhe: 112 bzw. ärztliche Abklärung.",
                       "Henda is not a medical device. Chest pain, shortness of breath, fainting or racing heart at rest: call emergency services or see a doctor."))
            .font(.caption2)
            .foregroundStyle(Theme.textTertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }
}
