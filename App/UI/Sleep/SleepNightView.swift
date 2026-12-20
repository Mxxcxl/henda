import Charts
import SwiftUI

/// Eine Nacht (oder ein Nickerchen) im Detail: Hypnogramm, Puls und HRV mit gemeinsamem Zoom,
/// Scrollen und Fadenkreuz; Kennzahlen und Vergleich mit 7/30 Tagen.
struct SleepNightView: View {
    @Environment(AppModel.self) private var model
    @State private var dayKey = ""
    @State private var sessionID: String?
    /// Sichtbare Länge in Sekunden (0 = ganze Nacht).
    @State private var visible: Double = 0
    @State private var pinchBase: Double = 0
    @State private var scrollX = Date()
    @State private var selected: Date?
    @State private var showFull = false

    private static let stageOrder: [SleepStage] = [.awake, .rem, .light, .deep]

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    if !model.isDeviceProfileActive {
                        OtherProfileBanner(text: model.loc("Schlafdaten kommen von der Uhr dieses iPhones und gehören zu „\(model.deviceProfileName)“.", "Sleep data comes from this iPhone's watch and belongs to “\(model.deviceProfileName)”."))
                    }
                    ProfileHealthNotice(topic: .sleep)
                    dayHeader
                    let sessions = model.sleepSessions(for: dayKey)
                    if sessions.count > 1 { sessionPicker(sessions) }
                    if let detail = model.nightDetail(for: dayKey, sessionID: sessionID) {
                        metricsCard(detail)
                        chartsCard(detail)
                        stagesCard(detail)
                        if detail.hasStages { wakeCard(detail) }
                        if !detail.isNap { comparisonCard(detail) }
                        Text(model.loc("Schlafphasen schätzt die Uhr aus Bewegung und Puls – sie sind keine Messung wie im Schlaflabor. Nickerchen-Regel: unter 1 h immer Nickerchen; ab 1 h Hauptschlaf, wenn die Mitte zwischen 20 und 10 Uhr liegt.", "Sleep stages are estimated by the watch from motion and heart rate – not a sleep-lab measurement. Nap rule: under 1 h always a nap; from 1 h main sleep if its middle lies between 8 pm and 10 am."))
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        EmptyDataHint(text: model.loc("Für diesen Tag ist kein Schlaf erfasst.", "No sleep recorded for this day."))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle(model.loc("Schlaf im Detail", "Sleep in detail"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if dayKey.isEmpty { dayKey = model.selectedDayKey }
        }
        .fullScreenCover(isPresented: $showFull) {
            if let detail = model.nightDetail(for: dayKey, sessionID: sessionID) {
                ExpandedPanel(title: model.loc("Schlaf im Detail", "Sleep in detail"),
                              subtitle: "\(Fmt.dayTitle(dayKey)) · \(Fmt.clock(detail.session.start))–\(Fmt.clock(detail.session.end))") {
                    timeline(detail, scale: 2.1)
                    stagesCard(detail)
                }
            }
        }
        .task {
            // Deep-Link …#gross: Verlauf direkt groß öffnen und eine Uhrzeit auswählen (für Bildschirmfotos).
            guard model.expandOnOpen else { return }
            model.expandOnOpen = false
            try? await Task.sleep(nanoseconds: 500_000_000)
            if let detail = model.nightDetail(for: dayKey.isEmpty ? model.selectedDayKey : dayKey, sessionID: sessionID) {
                selected = detail.session.start.addingTimeInterval(detail.session.end.timeIntervalSince(detail.session.start) * 0.42)
            }
            showFull = true
        }
        .onChange(of: dayKey) { _, _ in resetZoom() }
        .onChange(of: sessionID) { _, _ in resetZoom() }
    }

    private func resetZoom() {
        visible = 0
        pinchBase = 0
        selected = nil
    }

    // MARK: - Kopf

    private var dayHeader: some View {
        let keys = model.availableKeys
        let index = keys.firstIndex(of: dayKey)
        return HStack {
            Button {
                if let index, index > 0 { dayKey = keys[index - 1]; sessionID = nil }
            } label: { Image(systemName: "chevron.left") }
            .disabled(index == nil || index == 0)
            Spacer()
            Text(dayKey.isEmpty ? "" : Fmt.dayTitle(dayKey))
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            Button {
                if let index, index < keys.count - 1 { dayKey = keys[index + 1]; sessionID = nil }
            } label: { Image(systemName: "chevron.right") }
            .disabled(index == nil || index == keys.count - 1)
        }
        .font(.headline)
        .padding(.vertical, 4)
    }

    private func sessionPicker(_ sessions: [SleepSession]) -> some View {
        Picker("", selection: Binding(get: { sessionID ?? sessions.first?.id ?? "" }, set: { sessionID = $0 })) {
            ForEach(Array(sessions.enumerated()), id: \.element.id) { index, s in
                Text(index == 0 ? model.loc("Hauptschlaf", "Main sleep") : model.loc("Nickerchen \(Fmt.clock(s.start))", "Nap \(Fmt.clock(s.start))"))
                    .tag(s.id)
            }
        }
        .pickerStyle(.segmented)
    }

    // MARK: - Kennzahlen

    private func metricsCard(_ d: NightDetail) -> some View {
        SectionCard(d.isNap ? model.loc("Nickerchen", "Nap") : model.loc("Nacht", "Night")) {
            VStack(alignment: .leading, spacing: 14) {
                Text("\(Fmt.clock(d.session.start)) – \(Fmt.clock(d.session.end))")
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                HStack(alignment: .top) {
                    StatCell(label: model.loc("Schlaf", "Asleep"), value: "\(Fmt.hm(d.asleepMinutes)) h")
                    StatCell(label: model.loc("im Bett", "In bed"), value: "\(Fmt.hm(d.inBedMinutes)) h")
                    StatCell(label: model.loc("Effizienz", "Efficiency"), value: d.efficiency.map { "\(BodyFormat.de($0, 0)) %" } ?? "–",
                             color: (d.efficiency ?? 100) < 85 ? Theme.yellow : Theme.textPrimary)
                }
                HStack(alignment: .top) {
                    StatCell(label: model.loc("Einschlafen", "Latency"), value: d.latencyMinutes.map { "\(BodyFormat.de($0, 0)) min" } ?? "–",
                             color: (d.latencyMinutes ?? 0) > 30 ? Theme.yellow : Theme.textPrimary)
                    StatCell(label: model.loc("Aufwachen", "Awakenings"), value: d.hasStages ? "\(d.wakeEvents.count)" : "–",
                             sub: d.wasoMinutes.map { model.loc("\(BodyFormat.de($0, 0)) min wach", "\(BodyFormat.de($0, 0)) min awake") })
                    StatCell(label: model.loc("Ø Puls", "Avg HR"), value: d.avgHR.map { BodyFormat.de($0, 0) } ?? "–",
                             sub: d.minHR.map { model.loc("tiefster \(BodyFormat.de($0, 0))", "lowest \(BodyFormat.de($0, 0))") })
                }
                if let hrv = d.avgHRV {
                    Text(model.loc("Ø HRV in der Nacht: \(BodyFormat.de(hrv, 0)) ms (\(d.hrv.count) Messungen der Uhr)", "Avg night HRV: \(BodyFormat.de(hrv, 0)) ms (\(d.hrv.count) watch readings)"))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                if !d.hasStages {
                    Text(model.loc("Ohne Schlafphasen von der Uhr: Einschlafdauer und Aufwachen lassen sich nicht bestimmen.", "No sleep stages from the watch: latency and awakenings can't be determined."))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    // MARK: - Diagramme

    private func stageLabel(_ stage: SleepStage) -> String { Theme.stageName(stage) }

    private func chartsCard(_ d: NightDetail) -> some View {
        SectionCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(model.loc("VERLAUF", "TIMELINE"))
                        .font(.system(.caption, design: .rounded).weight(.semibold))
                        .kerning(1.1)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    ExpandButton { showFull = true }
                }
                timeline(d, scale: 1)
            }
        }
    }

    /// Hypnogramm, Puls und HRV mit gemeinsamem Zoom; `scale` vergrößert die Höhen (Vollbild ≈ 2,2).
    private func timeline(_ d: NightDetail, scale: CGFloat) -> some View {
        let start = d.session.start
        let end = max(d.session.end, start.addingTimeInterval(600))
        let total = end.timeIntervalSince(start)
        let zoomed = visible > 0 && visible < total - 60
        let length = zoomed ? visible : total
        let pinch = MagnifyGesture()
            .onChanged { value in
                let base = pinchBase > 0 ? pinchBase : (visible > 0 ? visible : total)
                if pinchBase == 0 { pinchBase = base }
                let next = min(total, max(1800, base / value.magnification))
                if visible == 0 || !zoomed { scrollX = start }
                visible = next >= total - 60 ? 0 : next
            }
            .onEnded { _ in pinchBase = 0 }
        return VStack(alignment: .leading, spacing: 10 * scale) {
            selectionInfo(d)
            hypnogram(d, start: start, end: end, zoomed: zoomed, length: length)
                .frame(height: 130 * scale)
            heartChart(d, start: start, end: end, zoomed: zoomed, length: length)
                .frame(height: 120 * scale)
            if !d.hrv.isEmpty {
                hrvChart(d, start: start, end: end, zoomed: zoomed, length: length)
                    .frame(height: 90 * scale)
            }
            HStack(spacing: 10) {
                Button { zoom(by: 0.5, total: total, start: start) } label: { Image(systemName: "plus.magnifyingglass") }
                Button { zoom(by: 2, total: total, start: start) } label: { Image(systemName: "minus.magnifyingglass") }
                    .disabled(!zoomed)
                Button(model.loc("Ganze Nacht", "Whole night")) { resetZoom() }
                    .disabled(!zoomed)
                Spacer()
                Text(zoomed ? model.loc("\(Fmt.hm(length / 60)) h sichtbar", "\(Fmt.hm(length / 60)) h visible") : "")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.borderless)
            Text(zoomed
                 ? model.loc("Mit zwei Fingern zoomen, wischen zum Scrollen. Gedrückt halten und ziehen zeigt die genaue Uhrzeit.", "Pinch to zoom, swipe to scroll. Press and drag for the exact time.")
                 : model.loc("Antippen oder ziehen zeigt die genaue Uhrzeit und Werte. Mit zwei Fingern hineinzoomen.", "Tap or drag for the exact time and values. Pinch to zoom in."))
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
        .contentShape(Rectangle())
        .simultaneousGesture(pinch)
    }

    private func zoom(by factor: Double, total: Double, start: Date) {
        let current = visible > 0 ? visible : total
        let next = min(total, max(1800, current * factor))
        if visible == 0 { scrollX = selected.map { $0.addingTimeInterval(-next / 2) } ?? start }
        visible = next >= total - 60 ? 0 : next
    }

    private func selectionInfo(_ d: NightDetail) -> some View {
        let t = selected
        let stage = t.flatMap { time in d.hypnogram.first { $0.start <= time && time < $0.end }?.stage }
        let hr = t.flatMap { time in d.heartRate.min { abs($0.t.timeIntervalSince(time)) < abs($1.t.timeIntervalSince(time)) } }
            .flatMap { s -> HRSample? in abs(s.t.timeIntervalSince(t ?? s.t)) <= 180 ? s : nil }
        let hrv = t.flatMap { time in d.hrv.min { abs($0.t.timeIntervalSince(time)) < abs($1.t.timeIntervalSince(time)) } }
            .flatMap { v -> TimedValue? in abs(v.t.timeIntervalSince(t ?? v.t)) <= 900 ? v : nil }
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text(t.map { Fmt.clock($0) } ?? "––:––")
                    .font(.system(.title3, design: .rounded).weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.textPrimary)
                Text(model.loc("Uhrzeit", "Time")).font(.caption2).foregroundStyle(Theme.textSecondary)
            }
            infoCell(stage.map { stageLabel($0) } ?? "–", model.loc("Phase", "Stage"), color: stage.map { Theme.stageColor($0) } ?? Theme.textSecondary)
            infoCell(hr.map { "\(BodyFormat.de($0.bpm, 0))" } ?? "–", "bpm", color: Theme.red)
            if !d.hrv.isEmpty { infoCell(hrv.map { "\(BodyFormat.de($0.v, 0))" } ?? "–", "HRV ms", color: Theme.textPrimary) }
            Spacer(minLength: 0)
        }
        .animation(.snappy(duration: 0.15), value: t)
    }

    private func infoCell(_ value: String, _ label: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.system(.subheadline, design: .rounded).weight(.semibold).monospacedDigit()).foregroundStyle(color)
            Text(label).font(.caption2).foregroundStyle(Theme.textSecondary)
        }
    }

    @ChartContentBuilder
    private func selectionRule() -> some ChartContent {
        if let selected {
            RuleMark(x: .value("Auswahl", selected))
                .foregroundStyle(Theme.textPrimary.opacity(0.55))
                .lineStyle(StrokeStyle(lineWidth: 1))
        }
    }

    private func hypnogram(_ d: NightDetail, start: Date, end: Date, zoomed: Bool, length: Double) -> some View {
        let spans = d.hypnogram.filter { $0.stage != .unknown }
        return Chart {
            ForEach(Array(spans.enumerated()), id: \.offset) { _, span in
                RectangleMark(xStart: .value("Start", span.start), xEnd: .value("Ende", span.end),
                              y: .value("Phase", stageLabel(span.stage)), height: .ratio(0.82))
                    .foregroundStyle(Theme.stageColor(span.stage))
                    .cornerRadius(2)
            }
            ForEach(d.wakeEvents) { event in
                PointMark(x: .value("Aufwachen", event.start), y: .value("Phase", stageLabel(.awake)))
                    .symbol(.triangle)
                    .symbolSize(30)
                    .foregroundStyle(Theme.orange)
            }
            selectionRule()
        }
        .chartYScale(domain: Self.stageOrder.map { stageLabel($0) })
        .modifier(NightAxis(start: start, end: end, zoomed: zoomed, length: length, scrollX: $scrollX, selected: $selected))
    }

    private func heartChart(_ d: NightDetail, start: Date, end: Date, zoomed: Bool, length: Double) -> some View {
        let bpms = d.heartRate.map(\.bpm)
        let lo = (bpms.min() ?? 40) - 4
        let hi = (bpms.max() ?? 90) + 4
        return Chart {
            ForEach(d.heartRate, id: \.t) { s in
                LineMark(x: .value("Zeit", s.t), y: .value("Puls", s.bpm))
                    .foregroundStyle(Theme.red.opacity(0.85))
                    .interpolationMethod(.monotone)
            }
            if let minHR = d.minHR {
                RuleMark(y: .value("Tiefster Puls", minHR))
                    .foregroundStyle(Theme.textTertiary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
            }
            selectionRule()
        }
        .chartYScale(domain: lo...hi)
        .padding(.top, 16)
        .overlay(alignment: .topLeading) {
            Text(d.heartRate.isEmpty ? model.loc("Kein Puls in dieser Zeit", "No heart rate in this period") : model.loc("Puls (bpm)", "Heart rate (bpm)"))
                .font(.caption2).foregroundStyle(Theme.textSecondary)
        }
        .modifier(NightAxis(start: start, end: end, zoomed: zoomed, length: length, scrollX: $scrollX, selected: $selected))
    }

    private func hrvChart(_ d: NightDetail, start: Date, end: Date, zoomed: Bool, length: Double) -> some View {
        Chart {
            ForEach(d.hrv, id: \.t) { v in
                LineMark(x: .value("Zeit", v.t), y: .value("HRV", v.v))
                    .foregroundStyle(Theme.textSecondary)
                PointMark(x: .value("Zeit", v.t), y: .value("HRV", v.v))
                    .foregroundStyle(Theme.textPrimary)
                    .symbolSize(18)
            }
            selectionRule()
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .padding(.top, 16)
        .overlay(alignment: .topLeading) {
            Text(model.loc("HRV (ms, Einzelmessungen der Uhr)", "HRV (ms, watch readings)")).font(.caption2).foregroundStyle(Theme.textSecondary)
        }
        .modifier(NightAxis(start: start, end: end, zoomed: zoomed, length: length, scrollX: $scrollX, selected: $selected))
    }

    // MARK: - Phasen, Aufwachen, Vergleich

    private func stagesCard(_ d: NightDetail) -> some View {
        let c7 = d.isNap ? nil : model.sleepComparison(days: 7, before: dayKey)
        let c30 = d.isNap ? nil : model.sleepComparison(days: 30, before: dayKey)
        return SectionCard(model.loc("Phasen", "Stages")) {
            VStack(spacing: 10) {
                ForEach([SleepStage.light, .deep, .rem], id: \.self) { stage in
                    let share = d.stageShares[stage]
                    let ref7: Double? = stage == .deep ? c7?.deepShare : stage == .rem ? c7?.remShare : nil
                    let ref30: Double? = stage == .deep ? c30?.deepShare : stage == .rem ? c30?.remShare : nil
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Circle().fill(Theme.stageColor(stage)).frame(width: 8, height: 8)
                            Text(stageLabel(stage)).font(.subheadline).foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Text("\(Fmt.hm(d.stageMinutes[stage] ?? 0)) h · \(share.map { BodyFormat.de($0 * 100, 0) } ?? "–") %")
                                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Theme.cardElevated)
                                Capsule().fill(Theme.stageColor(stage)).frame(width: geo.size.width * min(1, (share ?? 0) / 0.6))
                            }
                        }
                        .frame(height: 6)
                        if ref7 != nil || ref30 != nil {
                            Text(model.loc("Ø 7 Tage \(ref7.map { BodyFormat.de($0 * 100, 0) } ?? "–") % · Ø 30 Tage \(ref30.map { BodyFormat.de($0 * 100, 0) } ?? "–") %",
                                           "7-day avg \(ref7.map { BodyFormat.de($0 * 100, 0) } ?? "–") % · 30-day avg \(ref30.map { BodyFormat.de($0 * 100, 0) } ?? "–") %"))
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                if !d.hasStages {
                    Text(model.loc("Keine Phasen von der Uhr.", "No stages from the watch.")).font(.footnote).foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    private func wakeCard(_ d: NightDetail) -> some View {
        SectionCard(model.loc("Aufwachen (≥ 3 min)", "Awakenings (≥ 3 min)")) {
            if d.wakeEvents.isEmpty {
                Text(model.loc("Keine längeren Wachphasen zwischen Einschlafen und Aufstehen.", "No longer wake phases between falling asleep and getting up."))
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(d.wakeEvents) { event in
                        Button {
                            selected = event.start
                        } label: {
                            HStack {
                                Image(systemName: "eye").foregroundStyle(Theme.orange)
                                Text("\(Fmt.clock(event.start)) – \(Fmt.clock(event.end))").foregroundStyle(Theme.textPrimary)
                                Spacer()
                                Text("\(BodyFormat.de(event.minutes, 0)) min").foregroundStyle(Theme.textSecondary)
                            }
                            .font(.subheadline)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func comparisonCard(_ d: NightDetail) -> some View {
        let c7 = model.sleepComparison(days: 7, before: dayKey)
        let c30 = model.sleepComparison(days: 30, before: dayKey)
        func pct(_ v: Double?) -> String { v.map { "\(BodyFormat.de($0, 0)) %" } ?? "–" }
        func share(_ v: Double?) -> String { v.map { "\(BodyFormat.de($0 * 100, 0)) %" } ?? "–" }
        func mins(_ v: Double?) -> String { v.map { "\(BodyFormat.de($0, 0)) min" } ?? "–" }
        func hm(_ v: Double?) -> String { v.map { "\(Fmt.hm($0)) h" } ?? "–" }
        func num(_ v: Double?) -> String { v.map { BodyFormat.de($0, 1) } ?? "–" }
        let rows: [(String, String, String, String)] = [
            (model.loc("Schlaf", "Asleep"), hm(d.asleepMinutes), hm(c7?.asleepMinutes), hm(c30?.asleepMinutes)),
            (model.loc("Effizienz", "Efficiency"), pct(d.efficiency), pct(c7?.efficiency), pct(c30?.efficiency)),
            (model.loc("Tiefschlaf", "Deep"), share(d.stageShares[.deep]), share(c7?.deepShare), share(c30?.deepShare)),
            ("REM", share(d.stageShares[.rem]), share(c7?.remShare), share(c30?.remShare)),
            (model.loc("Einschlafen", "Latency"), mins(d.latencyMinutes), mins(c7?.latencyMinutes), mins(c30?.latencyMinutes)),
            (model.loc("Aufwachen", "Awakenings"), d.hasStages ? "\(d.wakeEvents.count)" : "–", num(c7?.wakeEvents), num(c30?.wakeEvents)),
            (model.loc("Ø Puls", "Avg HR"), d.avgHR.map { BodyFormat.de($0, 0) } ?? "–", c7?.avgHR.map { BodyFormat.de($0, 0) } ?? "–", c30?.avgHR.map { BodyFormat.de($0, 0) } ?? "–"),
        ]
        return SectionCard(model.loc("Vergleich", "Comparison")) {
            Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("").gridColumnAlignment(.leading)
                    Text(model.loc("Nacht", "Night"))
                    Text(model.loc("Ø 7 T.", "7-d avg"))
                    Text(model.loc("Ø 30 T.", "30-d avg"))
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                ForEach(rows, id: \.0) { row in
                    GridRow {
                        Text(row.0).foregroundStyle(Theme.textPrimary).gridColumnAlignment(.leading)
                        Text(row.1).foregroundStyle(Theme.textPrimary).fontWeight(.semibold)
                        Text(row.2).foregroundStyle(Theme.textSecondary)
                        Text(row.3).foregroundStyle(Theme.textSecondary)
                    }
                    .font(.system(.footnote, design: .rounded))
                }
            }
            if let c30 {
                Text(model.loc("Durchschnitt aus \(c30.nights) Nächten der letzten 30 Tage (\(c7?.nights ?? 0) in 7 Tagen).", "Average of \(c30.nights) nights in the last 30 days (\(c7?.nights ?? 0) in 7 days)."))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

/// Gemeinsame X-Achse für alle Nacht-Diagramme: gleicher Bereich, Zoom, Scrollen und Fadenkreuz.
private struct NightAxis: ViewModifier {
    let start: Date
    let end: Date
    let zoomed: Bool
    let length: Double
    @Binding var scrollX: Date
    @Binding var selected: Date?

    func body(content: Content) -> some View {
        content
            .chartXScale(domain: start...end)
            .chartScrollableAxes(zoomed ? .horizontal : [])
            .chartXVisibleDomain(length: length)
            .chartScrollPosition(x: $scrollX)
            .chartXSelection(value: $selected)
            .chartXAxis {
                AxisMarks(values: .stride(by: .hour, count: zoomed && length <= 3 * 3600 ? 1 : 2)) { value in
                    AxisGridLine().foregroundStyle(Theme.stroke)
                    AxisValueLabel(collisionResolution: .greedy) {
                        if let date = value.as(Date.self) {
                            Text(Fmt.clock(date)).font(.caption2).foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisValueLabel().foregroundStyle(Theme.textSecondary)
                }
            }
    }
}
