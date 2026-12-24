import Charts
import SwiftUI

struct SleepDetailView: View {
    @Environment(AppModel.self) private var model
    @State private var openComponent: String?
    @State private var chartTab: NightTab = .hr
    @State private var span: VitalSpan = .day
    @State private var metric: VitalKind = .sleep
    @State private var showFull = false

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    SpanPicker(spans: VitalSpan.allCases, selection: $span, tint: Theme.sleepPurple)
                        .padding(.top, 4)
                    if span != .day {
                        VitalHistoryContent(kind: $metric, kinds: VitalKind.sleepGroup, span: $span)
                            .padding(.top, 6)
                    } else if let sleep = model.sleep(for: model.selectedDayKey), sleep.hasData {
                        let score = model.sleepScore(for: model.selectedDayKey)
                        nightCard(sleep)
                        if !model.isDeviceProfileActive {
                            GuestBreathingCard()
                            ProfileHealthNotice(topic: .sleep)
                        }
                        heroCard(sleep, score: score)
                        HStack(spacing: 10) {
                            NavigationLink { SleepNightView() } label: {
                                Label(model.loc("Nacht im Detail", "Night in detail"), systemImage: "waveform.path.ecg").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(PillButtonStyle(compact: true))
                            if model.isDeviceProfileActive {
                                NavigationLink { SleepPlannerView() } label: {
                                    Label(model.loc("Schlafplaner", "Planner"), systemImage: "alarm").frame(maxWidth: .infinity)
                                }
                                .buttonStyle(GhostButtonStyle(compact: true))
                            }
                        }
                        if let score { componentGrid(score) }
                        needCard(sleep)
                        if let score, let latency = score.latencyMinutes { latencyCard(latency, score.latencyClass) }
                        NightChartCard(samples: score?.sleepHRSamples ?? [], night: model.selectedRecord?.night,
                                       session: model.selectedRecord?.mainSleep, tab: $chartTab)
                        if let session = model.selectedRecord?.mainSleep, !session.stages.isEmpty {
                            SectionCard(model.loc("Verteilung", "Distribution")) {
                                StageDistributionView(stageMinutes: sleep.stageMinutes)
                            }
                        }
                        napsCard
                        trendCard
                    } else {
                        EmptyDataHint(text: model.loc("Kein Schlaf für diesen Tag erfasst.", "No sleep recorded for this day."))
                    }
                    GuestSleepSource()
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .screenshotScroll()
        }
        .navigationTitle(model.loc("Schlaf", "Sleep"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            // Nur für Bildschirmfotos: henda://schlaf#monat öffnet den Verlauf.
            if let wanted = model.openSpan { span = wanted; model.openSpan = nil }
        }
    }

    /// Letzte Nacht: Dauer mit Normalbereich, Phasen als Spuren.
    private func nightCard(_ sleep: SleepAnalysis) -> some View {
        let range = BodyNorms.sleep(age: model.personAge)
        let state = range.state(sleep.sleptMinutes)
        let detail = model.nightDetail(for: model.selectedDayKey, sessionID: nil)
        return SectionCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(NightTimeline.duration(sleep.sleptMinutes))
                            .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Theme.textPrimary)
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                        if let bed = sleep.bedTime, let wake = sleep.wakeTime {
                            Text(model.loc("\(Fmt.clock(bed)) bis \(Fmt.clock(wake)) Uhr", "\(Fmt.clock(bed)) to \(Fmt.clock(wake))"))
                                .font(.system(.headline, design: .rounded))
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 10) {
                        PillBadge(text: VitalText.state(state, kind: .sleep, model.language), color: Theme.bandColor(state))
                        if detail != nil { ExpandButton { showFull = true } }
                    }
                }
                RangeBar(value: sleep.sleptMinutes, range: range)
                Text(model.loc("Normal sind 7 bis \(BodyFormat.de((range.upper ?? 540) / 60, 0)) Stunden.", "Normal: 7 to \(BodyFormat.de((range.upper ?? 540) / 60, 0)) hours.")
                     + (detail?.efficiency.map { model.loc(model.isDeviceProfileActive ? " Du warst \(NightTimeline.duration(detail?.inBedMinutes ?? 0)) im Bett und hast \(BodyFormat.de($0, 0)) % davon geschlafen." : " Im Bett: \(NightTimeline.duration(detail?.inBedMinutes ?? 0)), davon \(BodyFormat.de($0, 0)) % geschlafen.", " In bed \(NightTimeline.duration(detail?.inBedMinutes ?? 0)), \(BodyFormat.de($0, 0)) % asleep.") } ?? ""))
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                if let detail { NightTimeline(night: detail, showsCurves: false) }
            }
        }
        .fullScreenCover(isPresented: $showFull) {
            if let detail {
                ExpandedPanel(title: model.loc("Letzte Nacht", "Last night"), subtitle: "\(Fmt.clock(detail.session.start))–\(Fmt.clock(detail.session.end))") {
                    NightTimeline(night: detail, laneHeight: 44)
                }
                .environment(model)
            }
        }
    }

    static func rating(_ score: Int) -> SleepRating {
        score >= 85 ? .excellent : (score >= 70 ? .good : (score >= 55 ? .fair : .poor))
    }

    static func color(_ rating: SleepRating) -> Color {
        switch rating {
        case .excellent: return Theme.green
        case .good: return Theme.textPrimary
        case .fair: return Theme.yellow
        case .poor: return Theme.red
        }
    }

    private func heroCard(_ sleep: SleepAnalysis, score: SleepScore?) -> some View {
        SectionCard {
            VStack(spacing: 14) {
                ZStack {
                    RingGauge(progress: Double(score?.score ?? Int(sleep.performance.rounded())) / 100,
                              color: Theme.sleepPurple, lineWidth: 12) { EmptyView() }
                        .frame(width: 190, height: 190)
                    VStack(spacing: 2) {
                        CountUpText(value: Double(score?.score ?? Int(sleep.performance.rounded())), suffix: "%",
                                    font: .system(size: 50, weight: .bold, design: .rounded))
                        if let score {
                            let r = Self.rating(score.score)
                            Text(r.label(model.language))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Self.color(r))
                        } else {
                            Text(model.loc("Schlafleistung", "Sleep performance"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                Text(model.loc("Schlafwert", "Sleep score").uppercased())
                    .font(.caption.weight(.semibold))
                    .tracking(1.5)
                    .foregroundStyle(Theme.textSecondary)
                HStack(spacing: 18) {
                    heroFact("\(Fmt.hm(sleep.sleptMinutes)) h", model.loc("geschlafen", "slept"))
                    if let bed = sleep.bedTime, let wake = sleep.wakeTime {
                        heroFact("\(Fmt.clock(bed))–\(Fmt.clock(wake))", model.loc("im Bett", "in bed"))
                    }
                    if let avg = score?.sleepHRAverage {
                        heroFact("\(Int(avg.rounded()))", model.loc("Ø Puls", "avg HR"))
                    }
                }
                if sleep.napMinutes > 1 {
                    Label(model.loc("+ \(Int(sleep.napMinutes.rounded())) min Nickerchen", "+ \(Int(sleep.napMinutes.rounded())) min nap"), systemImage: "powersleep")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func heroFact(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(.headline, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func componentGrid(_ score: SleepScore) -> some View {
        SectionCard(model.loc("Woraus sich der Wert ergibt", "What makes up the score")) {
            VStack(spacing: 10) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(Array(score.components.enumerated()), id: \.element.id) { index, part in
                        Button {
                            Haptics.select()
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                                openComponent = openComponent == part.key ? nil : part.key
                            }
                        } label: {
                            componentTile(part, selected: openComponent == part.key)
                        }
                        .buttonStyle(PressableStyle())
                        .appear(delay: Double(index) * 0.05)
                    }
                }
                if let key = openComponent, let part = score.components.first(where: { $0.key == key }) {
                    Text(part.explanation)
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.05)))
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                if score.components.count < 6 {
                    Text(model.loc("Fehlende Bausteine brauchen Pulsdaten in der Nacht oder Schlafphasen. Der Wert wird nur aus vorhandenen Daten berechnet.",
                                   "Missing parts need overnight heart rate or sleep stages. The score only uses data that exists."))
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func componentTile(_ part: SleepScoreComponent, selected: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(part.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Circle().fill(Self.color(part.rating)).frame(width: 7, height: 7)
            }
            Text(part.valueText)
                .font(.system(.subheadline, design: .rounded).weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            MiniBar(fraction: part.fraction, color: Self.color(part.rating))
            Text(part.rating.label(model.language))
                .font(.caption2)
                .foregroundStyle(Self.color(part.rating))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(selected ? 0.10 : 0.04)))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.white.opacity(selected ? 0.35 : 0.06), lineWidth: 1))
    }

    private func needCard(_ sleep: SleepAnalysis) -> some View {
        SectionCard(model.loc("Schlafbedarf", "Sleep need")) {
            VStack(alignment: .leading, spacing: 14) {
                let ratio = sleep.needMinutes > 0 ? sleep.sleptMinutes / sleep.needMinutes : 0
                HStack(alignment: .firstTextBaseline) {
                    Text("\(Fmt.hm(sleep.sleptMinutes))")
                        .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Theme.textPrimary)
                    Text(model.loc("von \(Fmt.hm(sleep.needMinutes)) h", "of \(Fmt.hm(sleep.needMinutes)) h"))
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text("\(Int((ratio * 100).rounded())) %")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(Theme.textPrimary)
                }
                MiniBar(fraction: ratio, color: Theme.textPrimary)
                HStack(spacing: 12) {
                    StatCell(label: model.loc("Schlafschuld danach", "Debt after"),
                             value: "\(Fmt.hm(sleep.debtAfterMinutes)) h",
                             color: sleep.debtAfterMinutes > 60 ? Theme.orange : Theme.textPrimary)
                    if let tonight = model.bedtimeTonight {
                        StatCell(label: model.loc("Bedarf heute Nacht", "Need tonight"), value: "\(Fmt.hm(tonight.projectedNeedMinutes)) h")
                        if let bed = tonight.recommendedBedtimeMinutes {
                            StatCell(label: model.loc("Ins Bett um", "Bed at"), value: Fmt.clockFromMinutes(bed))
                        }
                    }
                }
                Text(model.loc(model.isDeviceProfileActive ? "Bedarf = deine Basis + ein Teil der Schlafschuld + Zuschlag nach hoher Belastung." : "Bedarf = 7:36 h Basis + ein Teil der Schlafschuld. Belastung am Tag ist nicht eingerechnet.",
                               "Need = your base + part of the debt + extra after high strain."))
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private func latencyCard(_ minutes: Double, _ cls: LatencyClass?) -> some View {
        SectionCard(model.loc("Einschlafzeit", "Time to fall asleep")) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(Int(minutes.rounded())) min")
                        .font(.system(size: 28, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    if let cls {
                        Text(cls.label(model.language))
                            .font(.headline)
                            .foregroundStyle(cls == .late ? Theme.yellow : Theme.textPrimary)
                    }
                }
                LatencySlider(minutes: minutes, labels: [LatencyClass.fast, .normal, .late].map { $0.label(model.language) })
                Text(model.loc("Gemessen vom Beginn der Schlafaufzeichnung bis zum ersten Schlafabschnitt. 10–20 min sind normal; unter 5 min deutet oft auf Schlafmangel hin.",
                               "From the start of the recording to the first asleep segment. 10–20 min is normal; under 5 min often means sleep deprivation."))
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    @ViewBuilder
    private var napsCard: some View {
        if let record = model.selectedRecord, !record.naps.isEmpty {
            SectionCard(model.loc("Nickerchen", "Naps")) {
                VStack(spacing: 8) {
                    ForEach(record.naps, id: \.id) { nap in
                        HStack {
                            Image(systemName: "powersleep")
                                .foregroundStyle(Theme.textSecondary)
                            Text("\(Fmt.clock(nap.start)) – \(Fmt.clock(nap.end))\(model.loc(" Uhr", ""))")
                                .font(.subheadline)
                                .foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Text("\(Int(nap.minutesAsleep.rounded())) min")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
            }
        }
    }

    private var trendCard: some View {
        SectionCard(model.loc("Letzte 14 Nächte", "Last 14 nights")) {
            let slept = trendPoints(model.trend(14) { record in
                model.sleep(for: record.date)?.hasData == true ? model.sleep(for: record.date)?.sleptMinutes : nil
            })
            let need = trendPoints(model.trend(14) { record in
                model.sleep(for: record.date)?.needMinutes
            })
            if slept.count >= 2 {
                SleepTrendChart(slept: slept, need: need)
                HStack(spacing: 14) {
                    HStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 2).fill(Theme.sleepPurple).frame(width: 10, height: 10)
                        Text(model.loc("Geschlafen", "Slept"))
                    }
                    HStack(spacing: 5) {
                        Capsule().fill(.white.opacity(0.7)).frame(width: 12, height: 2)
                        Text(model.loc("Bedarf", "Need"))
                    }
                }
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
            } else {
                EmptyDataHint(text: model.loc("Noch zu wenige Nächte für den Trend.", "Not enough nights for a trend yet."))
            }
        }
    }
}

// MARK: - Einschlafzeit-Regler (Schnell · Normal · Spät)

struct LatencySlider: View {
    let minutes: Double
    let labels: [String]
    @State private var shown = 0.0

    /// 0–10 min = erstes Drittel, 10–20 = zweites, 20–40 = drittes.
    static func position(_ m: Double) -> Double {
        let x = max(0, m)
        if x <= 10 { return x / 10 / 3 }
        if x <= 20 { return 1.0 / 3 + (x - 10) / 10 / 3 }
        return min(1, 2.0 / 3 + (x - 20) / 20 / 3)
    }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    HStack(spacing: 3) {
                        ForEach(0..<3, id: \.self) { i in
                            Capsule().fill(Color.white.opacity(i == 1 ? 0.22 : 0.10))
                        }
                    }
                    .frame(height: 6)
                    Circle()
                        .fill(Theme.textPrimary)
                        .frame(width: 18, height: 18)
                        .shadow(color: .white.opacity(0.5), radius: 6)
                        .offset(x: max(0, min(w - 18, w * shown - 9)))
                }
                .frame(height: 18)
            }
            .frame(height: 18)
            HStack {
                ForEach(labels.indices, id: \.self) { i in
                    Text(labels[i])
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .onAppear { withAnimation(.spring(response: 0.9, dampingFraction: 0.7).delay(0.2)) { shown = Self.position(minutes) } }
    }
}

// MARK: - Nacht-Diagramm (HF · HRV · Atmung · SpO₂)

enum NightTab: String, CaseIterable, Hashable { case hr, hrv, resp, spo2 }

struct NightChartCard: View {
    @Environment(AppModel.self) private var model
    let samples: [HRSample]
    let night: NightSeries?
    let session: SleepSession?
    @Binding var tab: NightTab
    @State private var selected: Date?

    private var points: [TimedValue] {
        switch tab {
        case .hr: return samples.map { TimedValue(t: $0.t, v: $0.bpm) }
        case .hrv: return night?.hrv ?? []
        case .resp: return night?.respiratory ?? []
        case .spo2: return night?.spo2 ?? []
        }
    }

    private var unit: String {
        switch tab {
        case .hr: return model.loc("S/min", "bpm")
        case .hrv: return "ms"
        case .resp: return model.loc("/min", "/min")
        case .spo2: return "%"
        }
    }

    private var options: [(value: NightTab, label: String)] {
        [(value: .hr, label: model.loc("HF", "HR")), (value: .hrv, label: "HRV"), (value: .resp, label: model.loc("Atmung", "Resp.")), (value: .spo2, label: "SpO₂")]
    }

    var body: some View {
        SectionCard(model.loc("Während des Schlafs", "During sleep")) {
            VStack(alignment: .leading, spacing: 12) {
                PillPicker(options: options, selection: $tab)
                    .frame(maxWidth: .infinity)
                let pts = points
                if pts.count >= 2 {
                    summary(pts)
                    chart(pts)
                } else if pts.count == 1, let only = pts.first {
                    Text(String(format: "%.0f %@", only.v, unit))
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                    hint
                } else {
                    hint
                }
            }
        }
        .onChange(of: tab) { _, _ in selected = nil }
    }

    private var hint: some View {
        let text: String
        switch tab {
        case .hr:
            text = model.loc("Keine Pulsdaten in dieser Nacht. Sie kommen von der Fitbit-Synchronisierung (Intraday) oder der Apple Watch.",
                             "No heart rate for this night. It comes from Fitbit intraday sync or the Apple Watch.")
        case .hrv, .resp, .spo2:
            text = model.loc("Einzelmessungen in der Nacht liefert die Apple Watch über Apple Health. Fitbit liefert nur Nachtmittelwerte.",
                             "Overnight readings come from the Apple Watch via Apple Health. Fitbit only provides nightly averages.")
        }
        return EmptyDataHint(text: text)
    }

    private func summary(_ pts: [TimedValue]) -> some View {
        let values = pts.map(\.v)
        let current = selected.flatMap { date in pts.min { abs($0.t.timeIntervalSince(date)) < abs($1.t.timeIntervalSince(date)) } }
        return HStack(alignment: .firstTextBaseline, spacing: 16) {
            if let current {
                VStack(alignment: .leading, spacing: 0) {
                    Text(String(format: tab == .hrv ? "%.0f" : (tab == .resp ? "%.1f" : "%.0f"), current.v) + " " + unit)
                        .font(.system(.title2, design: .rounded).weight(.bold).monospacedDigit())
                        .foregroundStyle(Theme.textPrimary)
                        .contentTransition(.numericText(value: current.v))
                    Text(Fmt.clock(current.t))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            } else {
                stat(model.loc("Ø", "Avg"), Stats.mean(values))
                stat("Min", values.min() ?? 0)
                stat("Max", values.max() ?? 0)
            }
            Spacer()
        }
        .animation(.snappy, value: selected)
    }

    private func stat(_ label: String, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(format: tab == .resp ? "%.1f" : "%.0f", value))
                .font(.system(.title3, design: .rounded).weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
            Text("\(label) · \(unit)")
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func chart(_ pts: [TimedValue]) -> some View {
        let values = pts.map(\.v)
        let lo = (values.min() ?? 0)
        let hi = (values.max() ?? 1)
        let pad = max(1, (hi - lo) * 0.15)
        let sparse = pts.count < 40
        return Chart {
            ForEach(pts, id: \.t) { p in
                AreaMark(x: .value("Zeit", p.t), yStart: .value("Basis", lo - pad), yEnd: .value("Wert", p.v))
                    .foregroundStyle(LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0.0)], startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.catmullRom)
                LineMark(x: .value("Zeit", p.t), y: .value("Wert", p.v))
                    .foregroundStyle(Theme.textPrimary)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    .interpolationMethod(.catmullRom)
                if sparse {
                    PointMark(x: .value("Zeit", p.t), y: .value("Wert", p.v))
                        .foregroundStyle(Theme.textPrimary)
                        .symbolSize(18)
                }
            }
            if let selected {
                RuleMark(x: .value("Auswahl", selected))
                    .foregroundStyle(Color.white.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
        .chartYScale(domain: (lo - pad)...(hi + pad))
        .chartXSelection(value: $selected)
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour, count: 2)) { _ in
                AxisValueLabel(format: .dateTime.hour().locale(Fmt.locale))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(Color.white.opacity(0.06))
                AxisValueLabel().foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(height: 170)
        .sensoryFeedback(.selection, trigger: selected)
    }
}
