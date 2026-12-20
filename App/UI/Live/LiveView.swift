import SwiftUI

/// Live-Tab: alles, was gerade passiert – Puls, Zone, Live-Stress, Bewegung,
/// laufende Sitzung, Live-Ticker und der Tagesstand aus Google.
struct LiveView: View {
    @Environment(AppModel.self) private var model
    @State private var showDevices = false
    @State private var showBreathing = false
    @State private var showMonitor = false
    @State private var chartMinutes = 10

    var body: some View {
        let live = model.live
        NavigationStack {
            ZStack {
                Theme.bg.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 14) {
                        if !live.hasSignal {
                            LiveConnectCard(showDevices: $showDevices)
                        }
                        LiveHeroCard()
                        LiveNowCard()
                        chartCard
                        LiveSessionCard(showBreathing: $showBreathing, showMonitor: $showMonitor)
                        if let finished = live.lastFinished {
                            LiveFinishedCard(session: finished)
                        }
                        LiveTickerCard()
                        LiveHistoryCard()
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
            }
            .fullScreenCover(isPresented: $showMonitor) { TrainingMonitorView() }
            .navigationTitle("Live")
            .toolbar {
                if live.simulating {
                    ToolbarItem(placement: .topBarLeading) {
                        PillBadge(text: "Simulation", color: Theme.yellow)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showDevices = true
                    } label: {
                        Image(systemName: live.anySourceConnected ? "dot.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash")
                    }
                    .accessibilityLabel(model.loc("Live-Sensor", "Live sensor"))
                }
            }
            .sheet(isPresented: $showDevices) { DevicePickerSheet() }
            .fullScreenCover(isPresented: $showBreathing) { BreathingView() }
            .onAppear { live.activateIfDeviceSaved() }
        }
    }

    private var chartCard: some View {
        let live = model.live
        return SectionCard(model.loc("Pulsverlauf live", "Live heart rate")) {
            Picker("", selection: $chartMinutes) {
                Text("5 min").tag(5)
                Text("10 min").tag(10)
                Text("30 min").tag(30)
                Text("60 min").tag(60)
            }
            .pickerStyle(.segmented)
            LiveHRChart(samples: live.recentWindow(minutes: Double(chartMinutes)), restingHR: live.profile.restingHR)
            if let window = stats(live.recentWindow(minutes: Double(chartMinutes))) {
                HStack {
                    StatCell(label: "Ø", value: "\(window.avg)")
                    StatCell(label: model.loc("Min", "Min"), value: "\(window.min)")
                    StatCell(label: model.loc("Max", "Max"), value: "\(window.max)")
                }
            }
        }
    }

    private func stats(_ samples: [TimedBPM]) -> (avg: Int, min: Int, max: Int)? {
        let values = samples.map(\.bpm)
        guard let lo = values.min(), let hi = values.max(), !values.isEmpty else { return nil }
        return (Int(Stats.mean(values).rounded()), Int(lo), Int(hi))
    }
}

// MARK: - Verbinden

private struct LiveConnectCard: View {
    @Environment(AppModel.self) private var model
    @Binding var showDevices: Bool

    var body: some View {
        let monitor = model.live.monitor
        SectionCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Circle().fill(monitor.state.color).frame(width: 9, height: 9)
                    Text(monitor.state.text(model.language))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
                if case .reconnecting = monitor.state {
                    Text(model.loc("Kommt kein Signal, prüfe in der Google-Health-App, ob „Herzfrequenz teilen“ noch an ist.", "If no signal arrives, check in the Google Health app that “Share heart rate” is still on."))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                } else if monitor.isConnected {
                    Text(model.loc("Verbunden, aber noch keine Werte. Beim Fitbit Air die Freigabe in der Google-Health-App bestätigen.", "Connected but no values yet. For the Fitbit Air, confirm sharing in the Google Health app."))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                } else {
                    Text(model.loc("Verbinde deinen Fitbit Air („Herzfrequenz teilen“ in der Google-Health-App) oder einen Brustgurt für Puls in Echtzeit.", "Connect your Fitbit Air (“Share heart rate” in the Google Health app) or a chest strap for real-time heart rate."))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    Button {
                        showDevices = true
                    } label: {
                        Label(model.loc("Sensor verbinden", "Connect sensor"), systemImage: "dot.radiowaves.left.and.right")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle())
                }
                Divider().overlay(Color.white.opacity(0.08))
                PulsoidPanel(showIntro: true)
            }
        }
    }
}

// MARK: - Puls groß

private struct LiveHeroCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let live = model.live
        let profile = live.profile
        SectionCard {
            VStack(spacing: 12) {
                HStack(alignment: .center) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(live.hasSignal ? Theme.red : Theme.textSecondary)
                        .symbolEffect(.pulse, isActive: live.hasSignal)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(HeartZones.label(zone: live.zone, model.language).uppercased())
                            .font(.system(.caption, design: .rounded).weight(.bold))
                            .kerning(1.1)
                            .foregroundStyle(Theme.zoneColor(live.zone))
                        Text(freshness(live))
                            .font(.caption2)
                            .foregroundStyle(live.hasSignal ? Theme.textSecondary : Theme.yellow)
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(live.bpm.map { "\($0)" } ?? "–")
                        .font(.system(size: 84, weight: .bold, design: .rounded))
                        .foregroundStyle(live.hasSignal ? Theme.textPrimary : Theme.textSecondary)
                        .contentTransition(.numericText())
                        .animation(.easeOut(duration: 0.25), value: live.bpm)
                    Text("bpm")
                        .font(.title3)
                        .foregroundStyle(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                ZoneStrip(zone: live.hasSignal ? live.zone : nil, profile: profile)
            }
        }
    }

    private func freshness(_ live: LiveModel) -> String {
        guard let seconds = live.secondsSinceLastSample else {
            return model.loc("Noch keine Messung", "No reading yet")
        }
        if seconds <= 2 { return model.loc("Echtzeit", "Real time") }
        return model.loc("vor \(seconds) s", "\(seconds) s ago")
    }
}

// MARK: - Jetzt-Übersicht

/// Ein Satz pro Signal: was gerade los ist und wie frisch jede Quelle ist.
private struct LiveNowCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let live = model.live
        let today = DayKey.today()
        SectionCard(model.loc("Gerade jetzt", "Right now")) {
            VStack(alignment: .leading, spacing: 10) {
                row("heart.fill", Theme.red, pulseText(live))
                row("waveform.path.ecg", Theme.stressColor(live.stressValue), stressText(live))
                row("waveform", Theme.sleepPurple, hrvText(live))
                if MotionContext.isAvailable && live.useMotion {
                    row(live.motion.activity.symbol, Theme.teal, model.loc("Bewegung (iPhone): \(live.motion.activity.label(model.language))", "Movement (iPhone): \(live.motion.activity.label(model.language))"))
                }
                Divider().overlay(Theme.stroke)
                row("calendar", Theme.strainBlue, dayText(today))
                NavigationLink {
                    StressMonitorView(dayKey: today)
                } label: {
                    HStack {
                        Text(model.loc("Stress-Monitor öffnen", "Open stress monitor"))
                        Spacer()
                        Image(systemName: "chevron.right")
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.teal)
                }
            }
        }
    }

    private func row(_ symbol: String, _ color: Color, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(color)
                .frame(width: 20)
            Text(text)
                .font(.footnote)
                .foregroundStyle(Theme.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func pulseText(_ live: LiveModel) -> String {
        guard live.hasSignal, let bpm = live.bpm else {
            return model.loc("Kein Live-Puls.", "No live heart rate.")
        }
        let rest = Int(live.profile.restingHR.rounded())
        let diff = bpm - rest
        let sign = diff >= 0 ? "+" : "−"
        return model.loc(
            "Puls \(bpm) bpm · \(sign)\(abs(diff)) zu deinem Ruhepuls (\(rest)).",
            "Heart rate \(bpm) bpm · \(sign)\(abs(diff)) vs your resting HR (\(rest))."
        )
    }

    private func stressText(_ live: LiveModel) -> String {
        guard live.hasSignal else { return model.loc("Live-Stress braucht Live-Puls.", "Live stress needs live heart rate.") }
        switch live.stressReading {
        case .measuring(let secondsLeft):
            return model.loc("Live-Stress: misst noch \(secondsLeft) s …", "Live stress: measuring, \(secondsLeft) s left …")
        case .moving:
            return model.loc("Live-Stress: Bewegung erkannt – zählt nicht als Stress.", "Live stress: movement detected – not counted as stress.")
        case .value(let v):
            let band = StressBand.band(for: v).label(model.language)
            let personal = model.stressReference.isPersonal ? "" : model.loc(" (noch nicht kalibriert)", " (not calibrated yet)")
            return model.loc("Live-Stress \(decimal(v)) von 3 · \(band)\(personal)", "Live stress \(decimal(v)) of 3 · \(band)\(personal)")
        }
    }

    private func hrvText(_ live: LiveModel) -> String {
        if let rmssd = live.liveRMSSD {
            return model.loc("Live-HRV (RMSSD, 60 s): \(Int(rmssd.rounded())) ms", "Live HRV (RMSSD, 60 s): \(Int(rmssd.rounded())) ms")
        }
        if live.pulsoid.isActive && !live.monitor.isConnected {
            return model.loc("Live-HRV: Pulsoid liefert keine Schlagabstände.", "Live HRV: Pulsoid sends no beat intervals.")
        }
        if live.monitor.isConnected && !live.monitor.deviceSendsRR {
            return model.loc("Live-HRV: dein Sensor sendet keine Schlagabstände (beim Fitbit Air normal).", "Live HRV: your sensor sends no beat intervals (normal for the Fitbit Air).")
        }
        return model.loc("Live-HRV: sammelt Schlagabstände …", "Live HRV: collecting beat intervals …")
    }

    private func dayText(_ today: String) -> String {
        var parts: [String] = []
        if let strain = model.strain(for: today)?.strain {
            parts.append(model.loc("Belastung \(decimal(strain))", "Strain \(decimal(strain))"))
        }
        if let steps = model.record(for: today)?.steps {
            parts.append(model.loc("\(steps.formatted()) Schritte", "\(steps.formatted()) steps"))
        }
        if let stress = model.stressDay(for: today)?.average {
            parts.append(model.loc("Stress Ø \(decimal(stress))", "Stress avg \(decimal(stress))"))
        }
        if let rec = model.recovery(for: today) {
            parts.append("Recovery \(rec.score) %")
        }
        guard !parts.isEmpty else {
            return model.loc("Heute noch keine Tagesdaten aus Google.", "No daily data from Google yet today.")
        }
        let stamp = model.lastSyncAt.map { model.loc(" (Google, Stand \(Fmt.clock($0)))", " (Google, as of \(Fmt.clock($0)))") } ?? ""
        return model.loc("Heute bisher", "Today so far") + stamp + ": " + parts.joined(separator: " · ")
    }
}

// MARK: - Sitzung

private struct LiveSessionCard: View {
    @Environment(AppModel.self) private var model
    @Binding var showBreathing: Bool
    @Binding var showMonitor: Bool
    @State private var confirmDiscard = false

    var body: some View {
        let live = model.live
        if let kind = live.activeKind {
            SectionCard(live.activeTitle) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Image(systemName: kind.symbol).foregroundStyle(Theme.teal)
                        Text(elapsedClock(live.sessionElapsed))
                            .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        if live.simulating { PillBadge(text: "Simulation", color: Theme.yellow) }
                    }
                    let acc = live.accumulator
                    HStack {
                        StatCell(label: model.loc("Ø Puls", "Avg HR"), value: acc.averageBPM.map { "\(Int($0.rounded()))" } ?? "–")
                        StatCell(label: model.loc("Max", "Max"), value: acc.peakBPM > 0 ? "\(Int(acc.peakBPM))" : "–")
                        StatCell(label: "kcal", value: "\(Int(acc.kcal.rounded()))")
                        StatCell(label: model.loc("Belastung", "Strain"), value: decimal(acc.strain), color: Theme.strainBlue)
                    }
                    if kind == .workout {
                        ZoneBarsView(zoneMinutes: acc.zoneMinutes)
                        if live.isRecovering {
                            Label(model.loc("Erholungspuls wird gemessen – noch \(live.recoverySecondsLeft ?? 0) s", "Measuring recovery – \(live.recoverySecondsLeft ?? 0) s left"), systemImage: "heart.text.square")
                                .font(.caption)
                                .foregroundStyle(Theme.green)
                        }
                        Button {
                            showMonitor = true
                        } label: {
                            Label(model.loc("Live-Monitor öffnen", "Open live monitor"), systemImage: "rectangle.expand.vertical")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GhostButtonStyle(compact: true))
                        .tint(Theme.teal)
                    }
                    if kind == .breathing {
                        Button {
                            showBreathing = true
                        } label: {
                            Label(model.loc("Atemübung öffnen", "Open breathing"), systemImage: "wind")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GhostButtonStyle(compact: true))
                    }
                    HStack {
                        Button(role: .destructive) {
                            confirmDiscard = true
                        } label: {
                            Text(model.loc("Verwerfen", "Discard")).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GhostButtonStyle(compact: true))
                        Button {
                            if kind == .workout {
                                live.finishWorkout()
                            } else {
                                live.stopSession(save: true)
                            }
                        } label: {
                            Text(kind == .workout
                                 ? (live.isRecovering ? model.loc("Jetzt sichern", "Save now") : model.loc("Beenden", "Finish"))
                                 : model.loc("Beenden & sichern", "Finish & save"))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PillButtonStyle())
                    }
                    Text(model.loc("Die Sitzung läuft weiter, wenn das iPhone gesperrt ist (Bluetooth im Hintergrund).", "The session keeps running while the iPhone is locked (Bluetooth in the background)."))
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .confirmationDialog(model.loc("Sitzung verwerfen?", "Discard session?"), isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button(model.loc("Verwerfen", "Discard"), role: .destructive) { live.stopSession(save: false) }
            }
        } else {
            SectionCard(model.loc("Sitzung starten", "Start a session")) {
                VStack(spacing: 10) {
                    startButton(model.loc("Laufband", "Treadmill"), "figure.run", model.loc("Live-Monitor mit Tempo, Anlaufzeit, Herz-Drift, Erholungspuls", "Live monitor with speed, response time, drift, recovery")) {
                        live.startSession(.workout, title: model.loc("Laufband", "Treadmill"), treadmill: true)
                        showMonitor = true
                    }
                    startButton(model.loc("Workout", "Workout"), "figure.strengthtraining.traditional", model.loc("Zonen, Kalorien, Belastung, Erholungspuls", "Zones, calories, strain, recovery")) {
                        live.startSession(.workout)
                        showMonitor = true
                    }
                    startButton(model.loc("Atemübung", "Breathing"), "wind", model.loc("Geführt, mit Live-Puls-Rückmeldung", "Guided, with live heart-rate feedback")) {
                        showBreathing = true
                    }
                    startButton(model.loc("Freie Messung", "Free recording"), "stopwatch", model.loc("z. B. Meeting, Sauna, Arbeit", "e.g. meeting, sauna, work")) {
                        live.startSession(.free)
                    }
                    if !live.hasSignal {
                        Text(model.loc("Ohne Live-Puls wird nichts aufgezeichnet.", "Nothing is recorded without live heart rate."))
                            .font(.caption2)
                            .foregroundStyle(Theme.yellow)
                    }
                }
            }
        }
    }

    private func startButton(_ title: String, _ symbol: String, _ subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(Theme.teal)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                    Text(subtitle).font(.caption).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Image(systemName: "play.fill").foregroundStyle(Theme.teal)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.cardElevated))
        }
        .buttonStyle(.plain)
    }
}

/// mm:ss bzw. h:mm:ss
func elapsedClock(_ seconds: TimeInterval) -> String {
    let total = Int(seconds)
    let h = total / 3600, m = (total % 3600) / 60, s = total % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
}

// MARK: - Zusammenfassung der letzten Sitzung

private struct LiveFinishedCard: View {
    @Environment(AppModel.self) private var model
    let session: LiveSession

    var body: some View {
        SectionCard(model.loc("Gesichert", "Saved")) {
            VStack(alignment: .leading, spacing: 8) {
                NavigationLink {
                    LiveSessionDetailView(session: session)
                } label: {
                    HStack {
                        Image(systemName: session.kind.symbol).foregroundStyle(Theme.teal)
                        Text("\(session.title) · \(Int(session.durationMinutes.rounded())) min")
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(Theme.textSecondary)
                    }
                    .font(.subheadline)
                }
                Text(sessionSummary(session, model.language))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                Button(model.loc("Ausblenden", "Dismiss")) { model.live.clearLastFinished() }
                    .font(.caption)
            }
        }
    }
}

/// Ehrliche Kurzbilanz einer Sitzung.
func sessionSummary(_ s: LiveSession, _ lang: PulseLanguage) -> String {
    let de = lang == .de
    var parts: [String] = []
    if let avg = s.stats.averageBPM {
        parts.append(de ? "Ø \(Int(avg.rounded())) bpm" : "avg \(Int(avg.rounded())) bpm")
    }
    parts.append("\(Int(s.stats.kcal.rounded())) kcal")
    if s.kind == .workout {
        parts.append(de ? "Belastung \(decimal(s.stats.strain))" : "strain \(decimal(s.stats.strain))")
        let report = TrainingAnalytics.report(s)
        if report.distanceKm > 0.05 { parts.append("\(decimal(report.distanceKm, 2)) km") }
        if let drop = report.recovery?.drop60 {
            parts.append(de ? "Erholung −\(Int(drop.rounded()))/min" : "recovery −\(Int(drop.rounded()))/min")
        }
    }
    if s.kind == .breathing, let first = s.averageBPM(firstSeconds: 60), let last = s.averageBPM(lastSeconds: 60) {
        let delta = Int((last - first).rounded())
        parts.append(de ? "Puls erste vs. letzte Minute: \(delta >= 0 ? "+" : "")\(delta) bpm" : "HR first vs last minute: \(delta >= 0 ? "+" : "")\(delta) bpm")
    }
    if let a = s.rmssdStart, let b = s.rmssdEnd {
        parts.append(de ? "HRV \(Int(a.rounded())) → \(Int(b.rounded())) ms" : "HRV \(Int(a.rounded())) → \(Int(b.rounded())) ms")
    }
    return parts.joined(separator: " · ")
}

// MARK: - Live-Ticker

private struct LiveTickerCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let events = model.live.events
        SectionCard(model.loc("Was gerade passiert", "What's happening")) {
            if events.isEmpty {
                Text(model.loc("Hier erscheinen Verbindung, Zonenwechsel, Stresswechsel, Bewegung und Sitzungen in Echtzeit.", "Connection, zone changes, stress changes, movement and sessions appear here in real time."))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(events.prefix(12)) { event in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(Fmt.clock(event.t))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(Theme.textSecondary)
                                .frame(width: 42, alignment: .leading)
                            Image(systemName: event.symbol)
                                .font(.caption)
                                .foregroundStyle(event.kind == .alert ? Theme.red : Theme.teal)
                                .frame(width: 18)
                            Text(event.text)
                                .font(.caption)
                                .foregroundStyle(Theme.textPrimary)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Verlauf

private struct LiveHistoryCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let sessions = model.profileLiveSessions
        if !sessions.isEmpty {
            SectionCard(model.loc("Letzte Sitzungen", "Recent sessions")) {
                VStack(spacing: 10) {
                    ForEach(sessions.prefix(10)) { session in
                        NavigationLink {
                            LiveSessionDetailView(session: session)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: session.kind.symbol)
                                    .foregroundStyle(Theme.teal)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(session.title)
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.textPrimary)
                                    Text("\(Fmt.dayShort(session.dayKey)) · \(Fmt.clock(session.start)) · \(Int(session.durationMinutes.rounded())) min")
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                Spacer()
                                if let avg = session.stats.averageBPM {
                                    Text("Ø \(Int(avg.rounded()))")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}
