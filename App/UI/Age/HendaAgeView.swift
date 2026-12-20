import Charts
import SwiftUI

/// Henda-Alter (Schätzung): 9 Lebensstil-Werte nach Gompertz, Alterungstempo, Beiträge je Wert.
struct HendaAgeView: View {
    @Environment(AppModel.self) private var model
    @State private var showMethod = false
    @State private var openFactor: HendaAgeFactorKey?
    @State private var showHistory = false

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    if !model.isDeviceProfileActive {
                        OtherProfileBanner(text: model.loc("Das Henda-Alter braucht Uhr-Daten und gilt nur für „\(model.deviceProfileName)“ (Profil auf diesem iPhone) – nicht für \(model.activeProfile.name).", "Henda age needs watch data and only applies to “\(model.deviceProfileName)” (profile on this iPhone) – not to \(model.activeProfile.name)."))
                    }
                    if let result = model.hendaAgeResult {
                        hero(result)
                        factorsCard(result)
                        historyCard
                        methodCard(result)
                    } else {
                        EmptyDataHint(text: model.loc("Für das Henda-Alter braucht es mindestens 3 der 9 Werte aus den letzten 6 Monaten (z. B. Schlaf, Schritte, Ruhepuls).", "Henda age needs at least 3 of the 9 values from the last 6 months (e.g. sleep, steps, resting HR)."))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle(model.loc("Henda-Alter", "Henda age"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard model.expandOnOpen else { return }
            model.expandOnOpen = false
            openFactor = model.hendaAgeResult?.factors.filter(\.available).max { $0.years < $1.years }?.key
        }
    }

    private func hero(_ r: HendaAgeResult) -> some View {
        let delta = r.deltaYears
        let pace = model.hendaPace
        return SectionCard(model.loc("Henda-Alter (Schätzung)", "Henda age (estimate)")) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(BodyFormat.de(r.displayAge, 1))
                        .font(.system(size: 56, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text(model.loc("Jahre", "years")).foregroundStyle(Theme.textSecondary)
                }
                HStack(alignment: .top) {
                    StatCell(label: model.loc("Kalenderalter", "Calendar age"), value: BodyFormat.de(r.chronoAge, 1))
                    StatCell(label: model.loc("Unterschied", "Difference"), value: "\(delta > 0 ? "+" : "")\(BodyFormat.de(delta, 1))",
                             color: delta <= 0 ? Theme.green : Theme.orange)
                    StatCell(label: model.loc("Tempo (30 Tage)", "Pace (30 days)"), value: pace.map { "\(BodyFormat.de($0, 2))×" } ?? "–",
                             sub: pace.map { $0 < 1 ? model.loc("langsamer als die Zeit", "slower than time") : model.loc("schneller als die Zeit", "faster than time") },
                             color: (pace ?? 1) <= 1 ? Theme.green : Theme.orange)
                }
                Text(model.loc("Aus \(r.availableCount) von 9 Werten (6-Monats-Schnitt). Fehlende Werte zählen neutral. Anzeige nie unter 18.", "From \(r.availableCount) of 9 values (6-month average). Missing values count as neutral. Display never below 18."))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func factorsCard(_ r: HendaAgeResult) -> some View {
        let sorted = r.factors.sorted { a, b in
            if a.available != b.available { return a.available }
            return a.years > b.years
        }
        let maxAbs = max(1, r.factors.map { abs($0.years) }.max() ?? 1)
        return SectionCard(model.loc("Was dich älter oder jünger macht", "What makes you older or younger")) {
            VStack(spacing: 14) {
                ForEach(sorted) { f in
                    let open = openFactor == f.key
                    Button {
                        withAnimation(.snappy) { openFactor = open ? nil : f.key }
                    } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(f.label).font(.subheadline.weight(.semibold)).foregroundStyle(f.available ? Theme.textPrimary : Theme.textTertiary)
                            Spacer()
                            Text(f.available ? "\(f.years > 0 ? "+" : "")\(BodyFormat.de(f.years, 1)) J." : model.loc("fehlt", "missing"))
                                .font(.system(.subheadline, design: .rounded).weight(.bold))
                                .foregroundStyle(!f.available ? Theme.textTertiary : f.years > 0.05 ? Theme.orange : f.years < -0.05 ? Theme.green : Theme.textSecondary)
                        }
                        GeometryReader { geo in
                            let half = geo.size.width / 2
                            let w = half * min(1, abs(f.years) / maxAbs)
                            ZStack(alignment: .leading) {
                                Capsule().fill(Theme.cardElevated)
                                Rectangle().fill(Theme.textTertiary).frame(width: 1).offset(x: half)
                                Capsule().fill(f.years > 0 ? Theme.orange : Theme.green)
                                    .frame(width: max(2, w))
                                    .offset(x: f.years > 0 ? half : half - w)
                                    .opacity(f.available ? 1 : 0)
                            }
                        }
                        .frame(height: 6)
                        Text(model.loc("Wert \(f.valueText) · Ziel \(f.targetText) · Risiko ×\(BodyFormat.de(f.hazardRatio, 2))", "Value \(f.valueText) · target \(f.targetText) · risk ×\(BodyFormat.de(f.hazardRatio, 2))"))
                            .font(.caption2).foregroundStyle(Theme.textSecondary)
                        if open {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(mathText(f))
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(f.source).font(.caption).foregroundStyle(Theme.textSecondary)
                                Label(f.tip, systemImage: "lightbulb").font(.caption).foregroundStyle(Theme.textPrimary)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.cardElevated))
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        } else if f.available && f.years > 0.2 {
                            Text(f.tip).font(.caption).foregroundStyle(Theme.textPrimary.opacity(0.85))
                        }
                    }
                    .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Text(model.loc("Einen Wert antippen: Rechnung, Studie und Tipp.", "Tap a value: math, study and tip."))
                    .font(.caption2).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func mathText(_ f: HendaAgeFactor) -> String {
        guard f.available else {
            return model.loc("Kein Wert in den letzten 6 Monaten – zählt neutral (Risiko × 1).", "No value in the last 6 months – counts as neutral (risk × 1).")
        }
        let w = BodyFormat.de(f.weight, 2)
        let hr = BodyFormat.de(f.hazardRatio, 2)
        let sign = f.years > 0 ? "+" : ""
        let years = BodyFormat.de(f.years, 2)
        return model.loc("Rechnung: \(w) × 10 × ln(\(hr)) = \(sign)\(years) Jahre", "Math: \(w) × 10 × ln(\(hr)) = \(sign)\(years) years")
    }

    @ViewBuilder
    private var historyCard: some View {
        let history = model.hendaAgeHistory
        if history.count >= 2 {
            SectionCard(model.loc("Verlauf (je 30 Tage)", "History (30-day windows)")) {
                HStack {
                    Text(model.loc("Henda-Alter am Ende jedes Monats", "Henda age at the end of each month"))
                        .font(.caption).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    ExpandButton { showHistory = true }
                }
                historyChart(history, height: 140)
            }
            .fullScreenCover(isPresented: $showHistory) {
                ExpandedPanel(title: model.loc("Henda-Alter – Verlauf", "Henda age – history"), subtitle: model.loc("je 30-Tage-Fenster", "30-day windows")) {
                    historyChart(history, height: 380)
                    ForEach(history.reversed(), id: \.key) { point in
                        HStack {
                            Text(Fmt.dayLong(point.key)).foregroundStyle(Theme.textSecondary)
                            Spacer()
                            Text(BodyFormat.de(point.age, 1)).font(.system(.body, design: .rounded).weight(.semibold)).foregroundStyle(Theme.textPrimary)
                        }
                        .font(.subheadline)
                    }
                }
            }
        }
    }

    private func historyChart(_ history: [(key: String, age: Double)], height: CGFloat) -> some View {
                Chart(history, id: \.key) { point in
                    LineMark(x: .value("Monat", DayKey.date(from: point.key) ?? Date()), y: .value("Henda-Alter", point.age))
                        .foregroundStyle(Theme.textPrimary)
                        .interpolationMethod(.monotone)
                    PointMark(x: .value("Monat", DayKey.date(from: point.key) ?? Date()), y: .value("Henda-Alter", point.age))
                        .foregroundStyle(Theme.textPrimary)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .interactiveChart("Henda-Alter", readings: history.map { ChartReading(date: DayKey.date(from: $0.key) ?? Date(), label: "Henda-Alter", value: decimal($0.age, 1) + " Jahre") }, height: height)
    }

    private func methodCard(_ r: HendaAgeResult) -> some View {
        SectionCard(model.loc("Wie gerechnet wird", "How it's calculated")) {
            VStack(alignment: .leading, spacing: 8) {
                Text(model.loc("Henda-Alter = Kalenderalter + Σ Gewicht × 10 × ln(Risiko). Jedes Risiko (Hazard Ratio) stammt aus großen Studien zur Sterblichkeit: Schlafregelmäßigkeit (UK Biobank), Schlafdauer, Ausdauer- und Intensivminuten, Kraft, Schritte, VO₂max (−13 % je MET), Ruhepuls (+9 % je 10 bpm), Körperfett (+11 % je 10 %).",
                               "Henda age = calendar age + Σ weight × 10 × ln(risk). Each hazard ratio comes from large mortality studies: sleep regularity (UK Biobank), sleep duration, endurance and vigorous minutes, strength, steps, VO₂max (−13 % per MET), resting HR (+9 % per 10 bpm), body fat (+11 % per 10 %)."))
                Text(model.loc("Ehrlich: Die 9 Gewichte sind an nur 4 Bezugspunkten geschätzt (US-Durchschnitt und WHOOP-Median, je Mann/Frau) – das ist unterbestimmt. Abweichung dort ≤ 0,2 Jahre. Schritte rechnet Henda vorsichtiger (−12 % je 1.000) als die Vorlage (−23 %), weil Studien eher 11–15 % zeigen.",
                               "Honestly: the 9 weights are fitted to only 4 reference points (US average and WHOOP median, male/female) – underdetermined. Error there ≤ 0.2 years. Steps are counted more cautiously (−12 % per 1,000) than the template (−23 %), as studies show 11–15 %."))
                Text(model.loc("Das bisherige Pulse-Alter (Herz-Kreislauf aus VO₂max, HRV, Ruhepuls) bleibt daneben bestehen – es misst etwas Engeres. Kein Medizinprodukt.",
                               "The existing pulse age (cardiovascular from VO₂max, HRV, resting HR) stays alongside – it measures something narrower. Not a medical device."))
            }
            .font(.caption)
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
