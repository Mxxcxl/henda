import Charts
import SwiftUI

/// Schlafplaner: Bedarf heute, Zubettgeh-/Aufwachfenster, Regelmäßigkeit, Erinnerung.
struct SleepPlannerView: View {
    @Environment(AppModel.self) private var model
    @State private var reminderText: String?
    @State private var wakeTime = Date()
    @State private var selectedNight: Date?
    @State private var showFull = false

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    if !model.isDeviceProfileActive {
                        OtherProfileBanner(text: model.loc("Der Schlafplaner rechnet mit der Uhr dieses iPhones („\(model.deviceProfileName)“).", "The sleep planner uses this iPhone's watch (“\(model.deviceProfileName)”)."))
                    }
                    ProfileHealthNotice(topic: .sleep)
                    if let plan = model.sleepPlan {
                        needCard(plan)
                        timesCard(plan)
                        regularityCard(plan)
                        reminderCard
                        Text(model.loc("Bedarf = Basis (Mehr → Einstellungen) + 30 % der Schlafschuld + bis 45 min für hohe Belastung − Nickerchen (höchstens 90 min). Vereinfachtes Modell, Schätzung.", "Need = base (More → Settings) + 30 % of sleep debt + up to 45 min for high strain − naps (max 90 min). Simplified model, estimate."))
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        EmptyDataHint(text: model.loc("Für den Schlafplaner braucht es Schlafdaten (Apple Health oder Google Health).", "The sleep planner needs sleep data (Apple Health or Google Health)."))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle(model.loc("Schlafplaner", "Sleep planner"))
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $showFull) {
            if let plan = model.sleepPlan {
                ExpandedPanel(title: model.loc("Schlafzeiten", "Sleep times"), subtitle: model.loc("letzte 14 Nächte", "last 14 nights")) {
                    let bars = nightBars()
                    Text(selectedBar(bars).map { b in "\(Fmt.dayLong(b.id)): \(BodyFormat.clock(b.bed * 60)) – \(BodyFormat.clock(b.wake * 60))" }
                         ?? model.loc("Balken antippen oder ziehen: genaue Zeiten", "Tap or drag a bar: exact times"))
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                    nightsChart(bars, plan: plan, height: 420)
                    Label(model.loc("Grüne Linie: empfohlenes Zubettgehen · gelbe Linie: Aufstehen", "Green line: recommended bedtime · yellow line: wake time"), systemImage: "info.circle")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .onAppear {
            let minutes = model.plannerWakeMinutes ?? model.sleepPlan?.wakeMinutes ?? 420
            wakeTime = Calendar.current.startOfDay(for: Date()).addingTimeInterval(minutes * 60)
        }
    }

    private func needCard(_ plan: SleepPlan) -> some View {
        SectionCard(model.loc("Schlafbedarf heute Nacht", "Sleep need tonight")) {
            VStack(alignment: .leading, spacing: 10) {
                Text("\(Fmt.hm(plan.needMinutes)) h")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                row(model.loc("Basis", "Base"), plan.baseMinutes, sign: "")
                row(model.loc("Schlafschuld (\(Fmt.hm(plan.debtMinutes)) h × 30 %)", "Sleep debt (\(Fmt.hm(plan.debtMinutes)) h × 30 %)"), plan.debtAddMinutes, sign: "+")
                row(model.loc("Belastung heute", "Strain today"), plan.strainAddMinutes, sign: "+")
                row(model.loc("Nickerchen heute", "Naps today"), plan.napCreditMinutes, sign: "−")
            }
        }
    }

    private func row(_ label: String, _ minutes: Double, sign: String) -> some View {
        HStack {
            Text(label).font(.subheadline).foregroundStyle(Theme.textSecondary)
            Spacer()
            Text("\(sign)\(Fmt.hm(minutes)) h").font(.system(.subheadline, design: .rounded).weight(.semibold)).foregroundStyle(Theme.textPrimary)
        }
    }

    private func timesCard(_ plan: SleepPlan) -> some View {
        SectionCard(model.loc("Empfohlene Zeiten", "Recommended times")) {
            VStack(alignment: .leading, spacing: 12) {
                if let bed = plan.bedWindow, let wake = plan.wakeWindow {
                    HStack(alignment: .top) {
                        StatCell(label: model.loc("ins Bett", "Bedtime"), value: "\(BodyFormat.clock(bed.from))–\(BodyFormat.clock(bed.to))")
                        StatCell(label: model.loc("aufstehen", "Wake"), value: "\(BodyFormat.clock(wake.from))–\(BodyFormat.clock(wake.to))")
                    }
                    Text(model.loc("Enthält \(BodyFormat.de(plan.latencyMinutes, 0)) min zum Einschlafen (aus deinen letzten Nächten). Aufwachzeit: \(plan.wakeIsFixed ? "dein Wecker" : "gewohnt (Median der letzten \(plan.nightsUsed) Nächte)").", "Includes \(BodyFormat.de(plan.latencyMinutes, 0)) min to fall asleep (from recent nights). Wake time: \(plan.wakeIsFixed ? "your alarm" : "habitual (median of last \(plan.nightsUsed) nights)")."))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                } else {
                    Text(model.loc("Noch zu wenige Nächte für eine gewohnte Aufwachzeit – lege unten eine Weckzeit fest.", "Too few nights for a habitual wake time – set an alarm time below."))
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
                Toggle(model.loc("Feste Weckzeit", "Fixed alarm time"), isOn: Binding(
                    get: { model.plannerWakeMinutes != nil },
                    set: { on in model.plannerWakeMinutes = on ? minutes(of: wakeTime) : nil }
                ))
                if model.plannerWakeMinutes != nil {
                    DatePicker(model.loc("Wecker", "Alarm"), selection: $wakeTime, displayedComponents: .hourAndMinute)
                        .onChange(of: wakeTime) { _, value in model.plannerWakeMinutes = minutes(of: value) }
                }
            }
        }
    }

    private func minutes(of date: Date) -> Double {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return Double((c.hour ?? 7) * 60 + (c.minute ?? 0))
    }

    private struct NightBar: Identifiable {
        let id: String
        let day: Date
        let bed: Double
        let wake: Double
    }

    private func regularityCard(_ plan: SleepPlan) -> some View {
        let bars = nightBars()
        return SectionCard(model.loc("Regelmäßigkeit (14 Tage)", "Regularity (14 days)")) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    StatCell(label: SleepPlanner.regularityLabel(plan.regularity ?? 0), value: plan.regularity.map { "\(BodyFormat.de($0, 0)) %" } ?? "–",
                             color: (plan.regularity ?? 0) >= 70 ? Theme.green : Theme.yellow)
                    StatCell(label: model.loc("Streuung Zubettgehen", "Bedtime spread"), value: plan.bedSpreadMinutes.map { "± \(BodyFormat.de($0, 0)) min" } ?? "–")
                    StatCell(label: model.loc("Streuung Aufstehen", "Wake spread"), value: plan.wakeSpreadMinutes.map { "± \(BodyFormat.de($0, 0)) min" } ?? "–")
                }
                if !bars.isEmpty {
                    HStack {
                        Text(selectedBar(bars).map { b in "\(Fmt.dayShort(b.id)): \(BodyFormat.clock(b.bed * 60)) – \(BodyFormat.clock(b.wake * 60))" }
                             ?? model.loc("Balken antippen: genaue Zeiten", "Tap a bar: exact times"))
                            .font(.footnote.weight(selectedNight == nil ? .regular : .semibold))
                            .foregroundStyle(selectedNight == nil ? Theme.textSecondary : Theme.textPrimary)
                        Spacer()
                        ExpandButton { showFull = true }
                    }
                    nightsChart(bars, plan: plan, height: 160)
                }
                Text(model.loc("Überlappung der Schlafzeiten von Tag zu Tag (Näherung an den Sleep Regularity Index). Ab 70 % gilt sie als gut.", "Day-to-day overlap of sleep times (approximation of the Sleep Regularity Index). 70 % or more counts as good."))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func nightBars() -> [NightBar] {
        (0..<14).reversed().compactMap { offset in
            let key = DayKey.addDays(DayKey.today(), -offset)
            guard let main = model.sleepSessions(for: key).first, let day = DayKey.date(from: key) else { return nil }
            let c1 = Calendar.current.dateComponents([.hour, .minute], from: main.start)
            let c2 = Calendar.current.dateComponents([.hour, .minute], from: main.end)
            var bed = Double((c1.hour ?? 0) * 60 + (c1.minute ?? 0))
            if bed >= 720 { bed -= 1440 }
            var wake = Double((c2.hour ?? 0) * 60 + (c2.minute ?? 0))
            if wake < bed { wake += 1440 }
            return NightBar(id: key, day: day, bed: bed / 60, wake: wake / 60)
        }
    }

    private func selectedBar(_ bars: [NightBar]) -> NightBar? {
        guard let selectedNight else { return nil }
        return bars.min { abs($0.day.timeIntervalSince(selectedNight)) < abs($1.day.timeIntervalSince(selectedNight)) }
    }

    /// Zubettgeh- bis Aufstehzeit je Nacht; antippen/ziehen wählt eine Nacht, Linien = Empfehlung.
    private func nightsChart(_ bars: [NightBar], plan: SleepPlan, height: CGFloat) -> some View {
        let picked = selectedBar(bars)
        return Chart {
            ForEach(bars) { b in
                BarMark(x: .value("Tag", b.day, unit: .day), yStart: .value("Bett", b.bed), yEnd: .value("Auf", b.wake), width: .ratio(0.55))
                    .foregroundStyle(picked?.id == b.id ? Theme.textPrimary : Theme.sleepPurple)
                    .cornerRadius(3)
            }
            if let bed = plan.bedMinutes {
                RuleMark(y: .value("Empfohlen ins Bett", (bed >= 720 ? bed - 1440 : bed) / 60))
                    .foregroundStyle(Theme.green.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
            if let wake = plan.wakeMinutes {
                RuleMark(y: .value("Aufstehen", wake / 60))
                    .foregroundStyle(Theme.yellow.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        .chartYScale(domain: .automatic(includesZero: false, reversed: true))
        .chartXSelection(value: $selectedNight)
        .chartYAxis {
            AxisMarks(position: .leading) { v in
                AxisGridLine().foregroundStyle(Theme.stroke)
                AxisValueLabel {
                    if let h = v.as(Double.self) { Text(BodyFormat.clock(h * 60)).foregroundStyle(Theme.textSecondary) }
                }
            }
        }
        .frame(height: height)
        .sensoryFeedback(.selection, trigger: picked?.id)
    }

    private var reminderCard: some View {
        SectionCard(model.loc("Erinnerung", "Reminder")) {
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    Task { reminderText = await model.scheduleSleepPlanReminder() }
                } label: {
                    Label(model.loc("30 min vor dem Zubettgehen erinnern", "Remind me 30 min before bedtime"), systemImage: "bell.badge")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle(compact: true))
                if let reminderText {
                    Text(reminderText).font(.footnote).foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }
}
