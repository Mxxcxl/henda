import SwiftUI
import Charts

/// Stress-Monitor eines Tages: aktueller Wert (0–3), Tagesverlauf mit Schlaf
/// und Aktivität, ehrliche Zusammenfassung und Vergleich mit deinem typischen
/// gleichen Wochentag.
struct StressMonitorView: View {
    @Environment(AppModel.self) private var model
    @State var dayKey: String
    @State private var showBreathing = false

    init(dayKey: String) {
        _dayKey = State(initialValue: dayKey)
    }

    var body: some View {
        let day = model.stressDay(for: dayKey)
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    StressHeroCard(dayKey: dayKey, day: day)
                    if let day {
                        SectionCard(model.loc("Verlauf", "Timeline")) {
                            StressTimelineChart(day: day)
                            StressLegend()
                        }
                        summaryCard(day)
                        StressComparisonCard(dayKey: dayKey, day: day)
                    } else {
                        EmptyDataHint(text: model.loc(
                            "Für diesen Tag gibt es zu wenig Pulsdaten. Der Stress-Monitor braucht den Tagesverlauf aus Google (Intraday-Puls) oder Live-Puls vom Sensor.",
                            "Not enough heart-rate data for this day. The stress monitor needs the intraday heart rate from Google or live heart rate from the sensor."
                        ))
                    }
                    methodCard
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle(model.loc("Stress-Monitor", "Stress monitor"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    dayKey = DayKey.addDays(dayKey, -1)
                } label: { Image(systemName: "chevron.left") }
                Button {
                    dayKey = DayKey.addDays(dayKey, 1)
                } label: { Image(systemName: "chevron.right") }
                .disabled(dayKey >= DayKey.today())
            }
        }
        .fullScreenCover(isPresented: $showBreathing) { BreathingView() }
    }

    private func summaryCard(_ day: StressDay) -> some View {
        SectionCard(model.loc("Zusammenfassung", "Summary")) {
            VStack(alignment: .leading, spacing: 12) {
                Text(day.summary(model.language, clock: Fmt.clock))
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button {
                        model.coachPrefill = model.loc(
                            "Wie war mein Stress \(dayKey == DayKey.today() ? "heute" : "an diesem Tag") und was kann ich konkret tun?",
                            "How was my stress \(dayKey == DayKey.today() ? "today" : "that day") and what can I do about it?"
                        )
                        model.selectedTab = .coach
                    } label: {
                        Label(model.loc("Frag den Coach", "Ask the coach"), systemImage: "bubble.left.and.text.bubble.right")
                            .font(.footnote.weight(.semibold))
                    }
                    .buttonStyle(GhostButtonStyle(compact: true))
                    Button {
                        showBreathing = true
                    } label: {
                        Label(model.loc("Atemübung", "Breathing"), systemImage: "wind")
                            .font(.footnote.weight(.semibold))
                    }
                    .buttonStyle(GhostButtonStyle(compact: true))
                }
            }
        }
    }

    private var methodCard: some View {
        SectionCard(model.loc("So wird gerechnet", "How it's calculated")) {
            Text(model.loc(
                "Pro 5-Minuten-Fenster vergleicht die App deinen Median-Puls mit deinem Ruhepuls und skaliert den Abstand an deinen typischen ruhigen Wachphasen der letzten 14 Tage (0 = entspannt, 3 = stark erhöht). Schlaf, Workouts (plus 20 Minuten danach) und Bewegung ab 40 % deiner Herzfrequenz-Reserve zählen nicht als Stress. Ehrliche Grenzen: Der Fitbit Air liefert tagsüber nur den Puls – Koffein, Hitze, Krankheit oder ein Spaziergang ohne Workout-Eintrag erhöhen ihn ebenfalls. Das ist eine Schätzung, keine Messung von Stresshormonen und keine Diagnose.",
                "For each 5-minute window the app compares your median heart rate with your resting heart rate and scales the gap against your typical calm waking periods of the last 14 days (0 = relaxed, 3 = strongly elevated). Sleep, workouts (plus 20 minutes after) and movement above 40 % of your heart-rate reserve don't count as stress. Honest limits: during the day the Fitbit Air only provides heart rate – caffeine, heat, illness or a walk without a workout entry raise it too. This is an estimate, not a measurement of stress hormones and not a diagnosis."
            ))
            .font(.caption)
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Bogen

private struct StressHeroCard: View {
    @Environment(AppModel.self) private var model
    let dayKey: String
    let day: StressDay?

    var body: some View {
        let isToday = dayKey == DayKey.today()
        let live = model.live
        let liveValue = model.isDeviceProfileActive && isToday && live.hasSignal ? live.stressValue : nil
        let value = liveValue ?? (isToday ? day?.current?.value : day?.average)
        SectionCard {
            VStack(spacing: 4) {
                HStack {
                    Text(Fmt.dayTitle(dayKey))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    if liveValue != nil {
                        PillBadge(text: "LIVE", color: Theme.red)
                    } else if !isToday {
                        PillBadge(text: model.loc("Tagesschnitt", "Daily average"), color: Theme.textSecondary)
                    }
                }
                ZStack {
                    StressGauge(value: value, lineWidth: 16)
                        .frame(width: 230, height: 230)
                    VStack(spacing: 2) {
                        Text(value.map { decimal($0) } ?? "–")
                            .font(.system(size: 54, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                            .contentTransition(.numericText())
                        if let value {
                            Text(StressBand.band(for: value).label(model.language).uppercased())
                                .font(.system(.subheadline, design: .rounded).weight(.bold))
                                .kerning(1.2)
                                .foregroundStyle(Theme.stressColor(value))
                        }
                    }
                }
                .frame(height: 230)
                Text(updateText(isToday: isToday, liveValue: liveValue))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                if !(day?.reference ?? model.stressReference).isPersonal {
                    Text(model.loc("Noch nicht persönlich kalibriert (braucht ≥ 3 Tage Pulsverlauf).", "Not personally calibrated yet (needs ≥ 3 days of heart-rate history)."))
                        .font(.caption2)
                        .foregroundStyle(Theme.yellow)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func updateText(isToday: Bool, liveValue: Double?) -> String {
        if liveValue != nil {
            return model.loc("Live aus den letzten 2 Minuten · Echtzeit", "Live from the last 2 minutes · real time")
        }
        if isToday, let point = day?.current {
            let end = point.t.addingTimeInterval(StressMonitor.windowSeconds)
            return model.loc("Letzte Aktualisierung: \(Fmt.clock(end))", "Last update: \(Fmt.clock(end))")
        }
        if let avg = day?.average {
            return model.loc("Durchschnitt der wachen Ruhephasen: \(decimal(avg))", "Average of calm waking periods: \(decimal(avg))")
        }
        return model.loc("Keine Werte", "No values")
    }
}

// MARK: - Verlauf

struct StressTimelineChart: View {
    let day: StressDay
    var height: CGFloat = 200

    private struct Segment: Identifiable {
        let id: Int
        let state: StressPointState
        let start: Date
        let end: Date
    }

    var body: some View {
        let window = StressMonitor.windowSeconds
        let segments = Self.segments(day.points, window: window)
        let first = day.points.first?.t ?? Date()
        let last = (day.points.last?.t ?? Date()).addingTimeInterval(window)
        Chart {
            RuleMark(y: .value("Grenze", 1.0))
                .foregroundStyle(Theme.stroke)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            RuleMark(y: .value("Grenze", 2.0))
                .foregroundStyle(Theme.stroke)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            ForEach(day.points.filter { $0.state == .stress && $0.value != nil }) { p in
                let v = p.value ?? 0
                RectangleMark(
                    xStart: .value("Start", p.t),
                    xEnd: .value("Ende", p.t.addingTimeInterval(window)),
                    yStart: .value("Basis", 0.0),
                    yEnd: .value("Stress", max(0.04, v))
                )
                .foregroundStyle(Theme.stressColor(v).opacity(0.85))
            }
            ForEach(segments) { seg in
                RectangleMark(
                    xStart: .value("Start", seg.start),
                    xEnd: .value("Ende", seg.end),
                    yStart: .value("Unten", -0.42),
                    yEnd: .value("Oben", -0.12)
                )
                .foregroundStyle(seg.state == .sleep ? Theme.sleepPurple.opacity(0.75) : Theme.strainBlue.opacity(0.75))
                .annotation(position: .top, alignment: .leading, spacing: 2) {
                    if seg.end.timeIntervalSince(seg.start) >= 20 * 60 {
                        Image(systemName: seg.state == .sleep ? "moon.fill" : "figure.run")
                            .font(.system(size: 9))
                            .foregroundStyle(seg.state == .sleep ? Theme.sleepPurple : Theme.strainBlue)
                    }
                }
            }
        }
        .chartXScale(domain: first...max(last, first.addingTimeInterval(3600)))
        .chartYScale(domain: -0.45...3.0)
        .chartYAxis {
            AxisMarks(position: .trailing, values: [0.0, 1.0, 2.0, 3.0]) { value in
                AxisValueLabel {
                    if let v = value.as(Double.self) { Text(decimal(v)) }
                }
                .foregroundStyle(Theme.textSecondary)
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour, count: 3)) { _ in
                AxisGridLine().foregroundStyle(Theme.stroke.opacity(0.6))
                AxisValueLabel(format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute())
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .interactiveChart("Stress im Tagesverlauf", readings: day.points.map { ChartReading(date: $0.t, label: $0.state.rawValue, value: $0.value.map { decimal($0, 2) + " / 3" } ?? "keine Stressmessung") }, height: height, intraday: true)
    }

    /// Zusammenhängende Schlaf- bzw. Aktivitätsblöcke.
    private static func segments(_ points: [StressPoint], window: TimeInterval) -> [Segment] {
        var result: [Segment] = []
        var current: (state: StressPointState, start: Date, end: Date)?
        for p in points where p.state != .stress {
            let end = p.t.addingTimeInterval(window)
            if let c = current, c.state == p.state, p.t.timeIntervalSince(c.end) <= window {
                current = (c.state, c.start, end)
            } else {
                if let c = current { result.append(Segment(id: result.count, state: c.state, start: c.start, end: c.end)) }
                current = (p.state, p.t, end)
            }
        }
        if let c = current { result.append(Segment(id: result.count, state: c.state, start: c.start, end: c.end)) }
        return result
    }
}

private struct StressLegend: View {
    var body: some View {
        HStack(spacing: 12) {
            item(Theme.green, StressBand.low.label(Fmt.language))
            item(Theme.yellow, StressBand.medium.label(Fmt.language))
            item(Theme.red, StressBand.high.label(Fmt.language))
            item(Theme.sleepPurple, Fmt.language == .de ? "Schlaf" : "Sleep")
            item(Theme.strainBlue, Fmt.language == .de ? "Aktivität" : "Activity")
        }
        .font(.caption2)
        .foregroundStyle(Theme.textSecondary)
    }

    private func item(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
            Text(text)
        }
    }
}

// MARK: - Tag gesamt vs. typischer Wochentag

private struct StressComparisonCard: View {
    @Environment(AppModel.self) private var model
    let dayKey: String
    let day: StressDay

    var body: some View {
        let typical = model.typicalStressMinutes(for: dayKey)
        SectionCard(title) {
            VStack(spacing: 12) {
                ForEach([StressBand.high, .medium, .low], id: \.self) { band in
                    row(
                        label: band.label(model.language),
                        color: Theme.stressColor(band == .low ? 0.5 : band == .medium ? 1.5 : 2.5),
                        today: day.bandMinutes[band] ?? 0,
                        typical: typical?[band]
                    )
                }
                Divider().overlay(Theme.stroke)
                row(label: model.loc("Schlaf", "Sleep"), color: Theme.sleepPurple, today: day.sleepMinutes, typical: nil)
                row(label: model.loc("Aktivität", "Activity"), color: Theme.strainBlue, today: day.activityMinutes, typical: nil)
                if typical == nil {
                    Text(model.loc("Für den Vergleich braucht es mindestens einen gleichen Wochentag mit ≥ 4 Stunden Ruhe-Wachdaten in den letzten 8 Wochen.", "The comparison needs at least one same weekday with ≥ 4 hours of calm waking data in the last 8 weeks."))
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                } else {
                    Text(model.loc("Heller Balken = heute, Strich = typischer Wert (Median der gleichen Wochentage, 1–8 Wochen zurück).", "Bright bar = today, tick = typical value (median of the same weekdays, 1–8 weeks back)."))
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    private var title: String {
        let weekday = weekdayName(dayKey)
        return model.loc("Tag gesamt – \(Fmt.dayShort(dayKey)) vs. typischer \(weekday)", "Whole day – \(Fmt.dayShort(dayKey)) vs. typical \(weekday)")
    }

    private func row(label: String, color: Color, today: Double, typical: Double?) -> some View {
        let maxValue = max(today, typical ?? 0, 60)
        return HStack(spacing: 10) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 66, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.cardElevated)
                    Capsule()
                        .fill(color)
                        .frame(width: max(3, geo.size.width * CGFloat(today / maxValue)))
                    if let typical {
                        Rectangle()
                            .fill(Color.white.opacity(0.85))
                            .frame(width: 2, height: 14)
                            .offset(x: geo.size.width * CGFloat(typical / maxValue) - 1)
                    }
                }
            }
            .frame(height: 10)
            VStack(alignment: .trailing, spacing: 0) {
                Text(Fmt.hm(today))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.textPrimary)
                if let typical {
                    Text(Fmt.hm(typical))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(width: 48, alignment: .trailing)
        }
    }
}

/// Wochentag ausgeschrieben („Dienstag“).
func weekdayName(_ key: String) -> String {
    guard let date = DayKey.date(from: key) else { return "" }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: Fmt.language == .de ? "de_DE" : "en_US")
    formatter.dateFormat = "EEEE"
    return formatter.string(from: date)
}

// MARK: - Dashboard-Karte

struct StressDashboardCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let key = model.selectedDayKey
        let day = model.stressDay(for: key)
        let isToday = key == DayKey.today()
        let liveValue = model.isDeviceProfileActive && isToday && model.live.hasSignal ? model.live.stressValue : nil
        let value = liveValue ?? (isToday ? day?.current?.value : day?.average)
        NavigationLink {
            StressMonitorView(dayKey: key)
        } label: {
            SectionCard(model.loc("Stress-Monitor", "Stress monitor")) {
                if day == nil && liveValue == nil {
                    EmptyDataHint(text: model.loc("Zu wenig Pulsdaten für diesen Tag.", "Not enough heart-rate data for this day."))
                } else {
                    HStack(spacing: 16) {
                        ZStack {
                            StressGauge(value: value, lineWidth: 9, showScaleLabels: false)
                                .frame(width: 96, height: 96)
                            VStack(spacing: 0) {
                                Text(value.map { decimal($0) } ?? "–")
                                    .font(.system(size: 24, weight: .bold, design: .rounded))
                                    .foregroundStyle(Theme.textPrimary)
                                if let value {
                                    Text(StressBand.band(for: value).label(model.language))
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(Theme.stressColor(value))
                                }
                            }
                        }
                        .frame(width: 96, height: 96)
                        VStack(alignment: .leading, spacing: 6) {
                            if liveValue != nil {
                                PillBadge(text: "LIVE", color: Theme.red)
                            }
                            if let day {
                                Text(model.loc("Ø \(day.average.map { decimal($0) } ?? "–") · hoch \(Fmt.hm(day.bandMinutes[.high] ?? 0)) h", "avg \(day.average.map { decimal($0) } ?? "–") · high \(Fmt.hm(day.bandMinutes[.high] ?? 0)) h"))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(Theme.textPrimary)
                                if let period = day.longestHigh, period.minutes >= 10 {
                                    Text(model.loc("Längste Phase: \(Fmt.clock(period.start)), \(Int(period.minutes.rounded())) min", "Longest period: \(Fmt.clock(period.start)), \(Int(period.minutes.rounded())) min"))
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                            }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").foregroundStyle(Theme.textSecondary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }
}
