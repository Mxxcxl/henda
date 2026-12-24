import SwiftUI

/// Eine Nacht (oder ein Nickerchen) im Detail: Phasen, Puls und HRV auf einer Zeitachse;
/// Kennzahlen und Vergleich mit 7/30 Tagen.
struct SleepNightView: View {
    @Environment(AppModel.self) private var model
    @State private var dayKey = ""
    @State private var sessionID: String?
    /// Aus der Aufwach-Liste angesprungene Stelle.
    @State private var jump: Date?
    @State private var showFull = false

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
                    NightTimeline(night: detail, laneHeight: 44)
                    stagesCard(detail)
                }
            }
        }
        .task {
            // Deep-Link …#gross: Verlauf direkt groß öffnen und eine Uhrzeit auswählen (für Bildschirmfotos).
            guard model.expandOnOpen else { return }
            model.expandOnOpen = false
            try? await Task.sleep(nanoseconds: 500_000_000)
            showFull = true
        }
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
                NightTimeline(night: d, jumpTo: jump)
            }
        }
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
                            jump = event.start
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

