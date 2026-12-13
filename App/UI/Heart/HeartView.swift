import SwiftUI
import Charts

// MARK: - Karte auf „Heute“

/// Kurzüberblick Herz (Apple Watch) auf der Heute-Seite.
struct HeartDashboardCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let overview = model.heartOverview
        NavigationLink {
            HeartView()
        } label: {
            SectionCard(model.loc("Herz (Apple Watch)", "Heart (Apple Watch)")) {
                if overview.hasAppleHeartData {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            StatCell(
                                label: model.loc("EKGs (30 T.)", "ECGs (30 d)"),
                                value: "\(overview.ecgs.count)",
                                sub: overview.ecgs.first.map { $0.classification.label(model.language) },
                                color: overview.afibECGCount > 0 ? Theme.red : Theme.textPrimary
                            )
                            StatCell(
                                label: model.loc("Mitteilungen", "Notifications"),
                                value: "\(overview.events.count)",
                                color: overview.eventCount(.irregularRhythm) > 0 ? Theme.red : Theme.textPrimary
                            )
                            StatCell(
                                label: "HRV (SDNN)",
                                value: overview.hrvSdnnMedian.map { "\(Int($0.rounded())) ms" } ?? "–"
                            )
                        }
                        if let first = HeartInsights.notes(overview, language: model.language).first(where: \.important) {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(Theme.orange)
                                Text(first.text)
                                    .font(.caption)
                                    .foregroundStyle(Theme.textPrimary)
                                    .multilineTextAlignment(.leading)
                            }
                        }
                    }
                } else {
                    Text(model.appleHealthEnabled
                         ? model.loc("Noch keine Herzdaten der Apple Watch. EKG, Herz-Mitteilungen und HRV erscheinen nach dem nächsten Sync.", "No Apple Watch heart data yet. ECG, notifications and HRV appear after the next sync.")
                         : model.loc("Apple Health ist aus. Unter Mehr → Apple Health einschalten, um EKG, Herz-Mitteilungen und HRV der Apple Watch zu sehen.", "Apple Health is off. Turn it on under More → Apple Health to see ECG, notifications and HRV."))
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Herz-Übersicht

struct HeartView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let overview = model.heartOverview
        let notes = HeartInsights.notes(overview, language: model.language)
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    disclaimer

                    if !notes.isEmpty {
                        SectionCard(model.loc("Hinweise", "Notes")) {
                            VStack(alignment: .leading, spacing: 10) {
                                ForEach(notes, id: \.self) { note in
                                    HStack(alignment: .top, spacing: 8) {
                                        Image(systemName: note.important ? "exclamationmark.triangle.fill" : "info.circle")
                                            .foregroundStyle(note.important ? Theme.orange : Theme.teal)
                                        Text(note.text)
                                            .font(.footnote)
                                            .foregroundStyle(Theme.textPrimary)
                                    }
                                }
                            }
                        }
                    }

                    valuesCard(overview)
                    trendCard(
                        title: model.loc("Ruhepuls – 30 Tage", "Resting HR – 30 days"),
                        color: Theme.red,
                        unit: "S/min"
                    ) { $0.restingHR }
                    trendCard(
                        title: model.loc("HRV (SDNN) – 30 Tage", "HRV (SDNN) – 30 days"),
                        color: Theme.teal,
                        unit: "ms",
                        footnote: model.loc("Apple misst HRV als SDNN über kurze Messungen. Nicht mit dem RMSSD-Wert von Fitbit vergleichen.", "Apple measures HRV as SDNN. Do not compare with Fitbit's RMSSD.")
                    ) { $0.hrvSdnn }
                    trendCard(
                        title: model.loc("Vorhofflimmern-Anteil", "AFib burden"),
                        color: Theme.orange,
                        unit: "%",
                        footnote: model.loc("Nur verfügbar, wenn „Vorhofflimmern-Verlauf“ in der Health-App eingerichtet ist (setzt eine AFib-Diagnose voraus).", "Only available if AFib History is set up in the Health app (requires an AFib diagnosis).")
                    ) { $0.afibBurden }

                    ecgCard(overview)
                    eventsCard(overview)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle(model.loc("Herz", "Heart"))
    }

    private var disclaimer: some View {
        Text(model.loc(
            "Daten der Apple Watch aus Apple Health, letzte 30 Tage bis \(Fmt.dayShort(model.selectedDayKey)). Henda ist kein Medizinprodukt: Einstufungen stammen von Apple, Hinweise hier sind keine Diagnose. Bei Brustschmerz, Atemnot oder Ohnmacht sofort 112.",
            "Apple Watch data from Apple Health, last 30 days. Henda is not a medical device: classifications come from Apple, notes here are not a diagnosis. For chest pain, shortness of breath or fainting call emergency services."
        ))
        .font(.footnote)
        .foregroundStyle(Theme.textSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func valuesCard(_ o: HeartOverview) -> some View {
        SectionCard(model.loc("Werte (Median 30 Tage)", "Values (30-day median)")) {
            VStack(spacing: 12) {
                HStack {
                    StatCell(label: model.loc("Ruhepuls", "Resting HR"), value: o.restingHRMedian.map { "\(Int($0.rounded()))" } ?? "–",
                             sub: o.restingHRChange.map { String(format: model.loc("%+.0f ggü. Vorwoche", "%+.0f vs last week"), $0) })
                    StatCell(label: model.loc("Gehpuls", "Walking HR"), value: o.walkingHRMedian.map { "\(Int($0.rounded()))" } ?? "–")
                    StatCell(label: "HRV (SDNN)", value: o.hrvSdnnMedian.map { "\(Int($0.rounded())) ms" } ?? "–")
                }
                HStack {
                    StatCell(label: model.loc("Erholungspuls 1 min", "HR recovery 1 min"), value: o.hrRecoveryMedian.map { "−\(Int($0.rounded()))" } ?? "–")
                    StatCell(label: model.loc("AFib-Anteil", "AFib burden"), value: o.latestAfibBurden.map { String(format: "%.0f %%", $0.value) } ?? "–")
                    StatCell(label: model.loc("Atemaussetzer max.", "Breathing dist. max"), value: o.breathingDisturbancesMax.map { String(format: "%.0f/h", $0) } ?? "–")
                }
            }
        }
    }

    private func trendCard(
        title: String,
        color: Color,
        unit: String,
        footnote: String? = nil,
        _ value: @escaping (DayRecord) -> Double?
    ) -> some View {
        let points = trendPoints(model.trend(30, value))
        return Group {
            if points.count >= 2 {
                SectionCard(title) {
                    VStack(alignment: .leading, spacing: 8) {
                        if let last = points.last {
                            Text(String(format: "%.0f %@", last.value, unit))
                                .font(.system(.title2, design: .rounded).weight(.bold))
                                .foregroundStyle(Theme.textPrimary)
                        }
                        BaselineLineChart(points: points, baseline: nil, color: color, height: 110)
                        if let footnote {
                            Text(footnote)
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
            }
        }
    }

    private func ecgCard(_ o: HeartOverview) -> some View {
        SectionCard(model.loc("EKG-Aufnahmen", "ECG recordings")) {
            if o.ecgs.isEmpty {
                Text(model.loc("Keine EKGs in den letzten 30 Tagen. Aufnahme: EKG-App auf der Uhr öffnen, Finger 30 Sekunden auf die Krone.", "No ECGs in the last 30 days. Open the ECG app on the watch and hold your finger on the crown for 30 seconds."))
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(o.ecgs) { ecg in
                        NavigationLink {
                            ECGDetailView(ecg: ecg)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "waveform.path.ecg")
                                    .foregroundStyle(color(for: ecg.classification))
                                    .frame(width: 26)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(ecg.classification.label(model.language))
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text(ecgSubtitle(ecg))
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func eventsCard(_ o: HeartOverview) -> some View {
        SectionCard(model.loc("Herz-Mitteilungen der Uhr", "Watch heart notifications")) {
            if o.events.isEmpty {
                Text(model.loc("Keine Mitteilungen in den letzten 30 Tagen. Ob sie aktiv sind, stellst du in der Watch-App auf dem iPhone unter Herz ein.", "No notifications in the last 30 days. Turn them on in the Watch app under Heart."))
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(o.events) { event in
                        HStack(spacing: 12) {
                            Image(systemName: event.kind == .irregularRhythm ? "heart.slash" : "heart")
                                .foregroundStyle(event.kind == .irregularRhythm ? Theme.red : Theme.orange)
                                .frame(width: 26)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(event.kind.label(model.language))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(eventSubtitle(event))
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                }
            }
        }
    }

    private func ecgSubtitle(_ ecg: ECGRecord) -> String {
        var parts = ["\(Fmt.dayShort(DayKey.string(from: ecg.date))) \(Fmt.clock(ecg.date))"]
        if let hr = ecg.averageHR { parts.append("Ø \(Int(hr.rounded())) S/min") }
        if ecg.symptomsReported { parts.append(model.loc("mit Symptomen", "with symptoms")) }
        return parts.joined(separator: " · ")
    }

    private func eventSubtitle(_ event: HeartEvent) -> String {
        var text = "\(Fmt.dayShort(DayKey.string(from: event.start))) \(Fmt.clock(event.start))"
        if let threshold = event.threshold {
            text += model.loc(" · Schwelle \(Int(threshold)) S/min", " · threshold \(Int(threshold)) bpm")
        }
        return text
    }

    private func color(for classification: ECGClassification) -> Color {
        switch classification {
        case .sinusRhythm: return Theme.green
        case .atrialFibrillation: return Theme.red
        default: return Theme.yellow
        }
    }
}

// MARK: - EKG-Kurve

struct ECGDetailView: View {
    @Environment(AppModel.self) private var model
    let ecg: ECGRecord

    @State private var points: [ECGPoint] = []
    @State private var loading = true
    @State private var error: String?

    struct ECGPoint: Identifiable {
        let id: Int
        let seconds: Double
        let microvolts: Double
    }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    SectionCard(ecg.classification.label(model.language)) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(Fmt.dayLong(DayKey.string(from: ecg.date))), \(Fmt.clock(ecg.date))")
                                .font(.subheadline)
                                .foregroundStyle(Theme.textPrimary)
                            if let hr = ecg.averageHR {
                                Text(model.loc("Durchschnittspuls \(Int(hr.rounded())) S/min", "Average heart rate \(Int(hr.rounded())) bpm"))
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }

                    SectionCard(model.loc("Kurve (Ableitung wie I)", "Trace (similar to lead I)")) {
                        if loading {
                            ProgressView().frame(maxWidth: .infinity)
                        } else if let error {
                            Text(error)
                                .font(.footnote)
                                .foregroundStyle(Theme.textSecondary)
                        } else if points.isEmpty {
                            Text(model.loc("Keine Kurvendaten vorhanden.", "No trace data."))
                                .font(.footnote)
                                .foregroundStyle(Theme.textSecondary)
                        } else {
                            ScrollView(.horizontal, showsIndicators: true) {
                                Chart(points) { point in
                                    LineMark(
                                        x: .value("s", point.seconds),
                                        y: .value("µV", point.microvolts)
                                    )
                                    .foregroundStyle(Theme.red)
                                    .lineStyle(StrokeStyle(lineWidth: 1))
                                }
                                .chartYAxis(.hidden)
                                .chartXAxis {
                                    AxisMarks(values: .stride(by: 1)) { _ in
                                        AxisGridLine().foregroundStyle(Theme.stroke)
                                        AxisValueLabel().foregroundStyle(Theme.textSecondary)
                                    }
                                }
                                // 25 mm/s wie auf Papier: ca. 120 pt pro Sekunde.
                                .frame(width: max(320, (points.last?.seconds ?? 0) * 120), height: 180)
                            }
                            Text(model.loc("Zum Scrollen wischen. Für den Arzt besser das PDF aus der Health-App nutzen (Herz → EKG → PDF exportieren).", "Swipe to scroll. For your doctor, use the PDF from the Health app (Heart → ECG → Export PDF)."))
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle("EKG")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        guard ecg.id.hasPrefix("demo-") == false else {
            points = Self.demoTrace()
            loading = false
            return
        }
        do {
            let result = try await model.appleHealth.ecgVoltages(id: ecg.id, stride: 4)
            let frequency = max(1, result.samplingFrequency)
            points = result.microvolts.enumerated().map { index, value in
                ECGPoint(id: index, seconds: Double(index) / frequency, microvolts: value)
            }
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
        loading = false
    }

    /// Künstliche Kurve für den Demo-Modus (klar als Demo erkennbar am Eintrag).
    static func demoTrace() -> [ECGPoint] {
        let frequency = 128.0
        let beat = 60.0 / 68.0
        return (0..<Int(frequency * 10)).map { i in
            let t = Double(i) / frequency
            let phase = t.truncatingRemainder(dividingBy: beat) / beat
            var v = 30 * sin(2 * .pi * phase)            // Grundlinie leicht wellig
            v += 900 * exp(-pow((phase - 0.40) / 0.012, 2)) // R-Zacke
            v -= 150 * exp(-pow((phase - 0.37) / 0.010, 2)) // Q
            v -= 200 * exp(-pow((phase - 0.43) / 0.012, 2)) // S
            v += 150 * exp(-pow((phase - 0.22) / 0.035, 2)) // P
            v += 250 * exp(-pow((phase - 0.68) / 0.060, 2)) // T
            return ECGPoint(id: i, seconds: t, microvolts: v)
        }
    }
}
