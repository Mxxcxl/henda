import SwiftUI
import UIKit

// MARK: - Live-Monitor (Vollbild während des Trainings)

/// Großer Trainingsbildschirm: Puls mit Zonenfarbe, Laufband-Tempo per
/// Knopf, Anlaufzeit, Herz-Drift, Meter pro Herzschlag, Erholungsmessung
/// nach dem Stoppen und die Auswertung am Ende.
struct TrainingMonitorView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDiscard = false

    var body: some View { DeviceProfileGate { deviceContent } }

    @ViewBuilder private var deviceContent: some View {
        let live = model.live
        ZStack {
            Theme.bg.ignoresSafeArea()
            RadialGradient(
                colors: [Theme.zoneColor(live.zone).opacity(live.hasSignal ? 0.28 : 0.08), Theme.bg],
                center: .top, startRadius: 20, endRadius: 520
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.8), value: live.zone)

            ScrollView {
                VStack(spacing: 14) {
                    header
                    if live.activeKind == .workout {
                        MonitorHero()
                        if live.isRecovering {
                            RecoveryPanel()
                        } else {
                            if live.treadmill { TreadmillControls() }
                            MonitorMetricsGrid()
                        }
                        SectionCard(model.loc("Puls · letzte 10 min", "Heart rate · last 10 min")) {
                            LiveHRChart(samples: live.recentWindow(minutes: 10), restingHR: live.profile.restingHR, height: 140)
                        }
                        controls
                    } else if let finished = live.lastFinished, finished.kind == .workout {
                        TrainingReportCard(session: finished, showHeader: true)
                        Button {
                            dismiss()
                        } label: {
                            Text(model.loc("Fertig", "Done")).frame(maxWidth: .infinity).padding(.vertical, 6)
                        }
                        .buttonStyle(PillButtonStyle())
                        .tint(Theme.teal)
                    } else {
                        EmptyDataHint(text: model.loc("Kein Training aktiv. Starte im Live-Tab ein Laufband-Training.", "No workout running. Start a treadmill workout in the Live tab."))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .confirmationDialog(model.loc("Training verwerfen?", "Discard workout?"), isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button(model.loc("Verwerfen", "Discard"), role: .destructive) {
                live.stopSession(save: false)
                dismiss()
            }
        }
    }

    private var header: some View {
        let live = model.live
        return HStack(alignment: .center) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.headline)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.cardElevated))
            }
            .accessibilityLabel(model.loc("Monitor minimieren", "Minimize monitor"))
            VStack(alignment: .leading, spacing: 2) {
                Text(live.activeKind == nil ? model.loc("Auswertung", "Summary") : live.activeTitle)
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                if live.activeKind != nil {
                    Text(elapsedClock(live.workEnd.map { $0.timeIntervalSince(live.sessionStart ?? $0) } ?? live.sessionElapsed))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer()
            if live.simulating { PillBadge(text: "Simulation", color: Theme.yellow) }
            if live.activeKind != nil && !live.hasSignal {
                PillBadge(text: model.loc("Kein Signal", "No signal"), color: Theme.red)
            }
        }
        .padding(.top, 8)
    }

    private var controls: some View {
        let live = model.live
        return VStack(spacing: 10) {
            if live.isRecovering {
                Button {
                    live.skipRecovery()
                } label: {
                    Text(model.loc("Erholung überspringen & sichern", "Skip recovery & save")).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(GhostButtonStyle(compact: true))
            } else {
                Button {
                    live.finishWorkout()
                } label: {
                    Label(model.loc("Belastung beenden", "Finish effort"), systemImage: "stop.fill")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .font(.headline)
                }
                .buttonStyle(PillButtonStyle(fill: Theme.red, text: .white))
                Text(model.loc(
                    "Danach misst die App 2 Minuten lang deinen Erholungspuls. Bleib dafür stehen oder geh ganz langsam.",
                    "Afterwards the app measures your recovery heart rate for 2 minutes. Stand still or walk very slowly."
                ))
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button(role: .destructive) {
                confirmDiscard = true
            } label: {
                Text(model.loc("Verwerfen", "Discard")).font(.caption)
            }
        }
    }
}

// MARK: - Puls groß

private struct MonitorHero: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let live = model.live
        let profile = live.profile
        let color = Theme.zoneColor(live.zone)
        let fraction = live.bpm.map { Stats.clamp(HeartZones.fraction(bpm: Double($0), profile: profile), 0, 1) } ?? 0
        VStack(spacing: 10) {
            ZStack {
                Circle().stroke(Theme.cardElevated, lineWidth: 14)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(color, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.6), value: fraction)
                VStack(spacing: 0) {
                    Text(live.bpm.map(String.init) ?? "–")
                        .font(.system(size: 88, weight: .heavy, design: .rounded).monospacedDigit())
                        .foregroundStyle(live.hasSignal ? Theme.textPrimary : Theme.textSecondary)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: live.bpm)
                    Text("bpm").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(width: 230, height: 230)
            HStack(spacing: 8) {
                PillBadge(text: HeartZones.label(zone: live.zone, model.language), color: color)
                if let bpm = live.bpm {
                    let pctMax = Int((Double(bpm) / profile.maxHR * 100).rounded())
                    PillBadge(text: "\(pctMax) % HFmax", color: Theme.textSecondary)
                }
            }
            ZoneStrip(zone: live.zone, profile: profile)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }
}

// MARK: - Laufband-Steuerung

private struct TreadmillControls: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let live = model.live
        SectionCard(model.loc("Laufband", "Treadmill")) {
            VStack(spacing: 12) {
                stepper(
                    label: model.loc("Tempo", "Speed"),
                    value: "\(decimal(live.speedKmh)) km/h",
                    sub: pace(live.speedKmh),
                    minus: { live.setTreadmill(kmh: live.speedKmh - 0.5, incline: live.incline) },
                    plus: { live.setTreadmill(kmh: live.speedKmh + 0.5, incline: live.incline) }
                )
                Divider().overlay(Theme.stroke)
                stepper(
                    label: model.loc("Steigung", "Incline"),
                    value: "\(decimal(live.incline)) %",
                    sub: live.incline > 0
                        ? model.loc("≈ \(decimal(TrainingAnalytics.flatEquivalentKmh(kmh: live.speedKmh, incline: live.incline))) km/h flach", "≈ \(decimal(TrainingAnalytics.flatEquivalentKmh(kmh: live.speedKmh, incline: live.incline))) km/h flat")
                        : model.loc("flach", "flat"),
                    minus: { live.setTreadmill(kmh: live.speedKmh, incline: live.incline - 0.5) },
                    plus: { live.setTreadmill(kmh: live.speedKmh, incline: live.incline + 0.5) }
                )
                Text(model.loc(
                    "Stell hier ein, was das Laufband zeigt – die Uhr kennt dein Tempo nicht. Jeder Wechsel wird mit Uhrzeit gespeichert.",
                    "Enter what the treadmill shows – the watch doesn't know your speed. Every change is saved with its time."
                ))
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func pace(_ kmh: Double) -> String {
        guard kmh > 0.5 else { return model.loc("Stillstand", "Stopped") }
        let secondsPerKm = 3600 / kmh
        return String(format: "%d:%02d /km", Int(secondsPerKm) / 60, Int(secondsPerKm) % 60)
    }

    private func stepper(label: String, value: String, sub: String, minus: @escaping () -> Void, plus: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            roundButton("minus", action: minus)
            VStack(spacing: 2) {
                Text(label.uppercased()).font(.caption2.weight(.semibold)).kerning(1).foregroundStyle(Theme.textSecondary)
                Text(value).font(.system(.title2, design: .rounded).weight(.bold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
                Text(sub).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            roundButton("plus", action: plus)
        }
    }

    private func roundButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.title2.weight(.bold))
                .foregroundStyle(Theme.bg)
                .frame(width: 58, height: 58)
                .background(Circle().fill(Theme.teal))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Kennzahlen live

private struct MonitorMetricsGrid: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let live = model.live
        let report = live.liveReport
        let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        LazyVGrid(columns: columns, spacing: 10) {
            if live.treadmill {
                tile(model.loc("Anlaufzeit", "Response time"), responseValue(report), responseSub(report), Theme.teal, "bolt.heart")
                tile(model.loc("Herz-Drift", "Cardiac drift"), driftValue(report), driftSub(report), driftColor(report), "arrow.up.right")
                tile(model.loc("Meter / Schlag", "Meters / beat"), efficiencyValue, model.loc("Effizienz jetzt", "Efficiency now"), Theme.strainBlue, "figure.run")
                tile(model.loc("Strecke", "Distance"), "\(decimal(live.distanceKm, 2)) km", live.treadmill ? model.loc("aus Laufband-Tempo", "from treadmill speed") : "", Theme.textPrimary, "point.topleft.down.to.point.bottomright.curvepath")
            }
            let acc = live.accumulator
            tile("kcal", "\(Int(acc.kcal.rounded()))", model.loc("geschätzt aus Puls", "estimated from HR"), Theme.orange, "flame.fill")
            tile(model.loc("Belastung", "Strain"), decimal(acc.strain), model.loc("Ø \(acc.averageBPM.map { "\(Int($0.rounded()))" } ?? "–") · max \(acc.peakBPM > 0 ? "\(Int(acc.peakBPM))" : "–")", "avg \(acc.averageBPM.map { "\(Int($0.rounded()))" } ?? "–") · max \(acc.peakBPM > 0 ? "\(Int(acc.peakBPM))" : "–")"), Theme.strainBlue, "chart.bar.fill")
        }
    }

    private func tile(_ title: String, _ value: String, _ sub: String, _ color: Color, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.caption).foregroundStyle(color)
                Text(title.uppercased()).font(.caption2.weight(.semibold)).kerning(0.8).foregroundStyle(Theme.textSecondary)
            }
            Text(value)
                .font(.system(.title2, design: .rounded).weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(sub).font(.caption2).foregroundStyle(Theme.textSecondary).lineLimit(2)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
    }

    // Anlaufzeit
    private func responseValue(_ r: TrainingAnalytics.Report?) -> String {
        guard let k = r?.kinetics.last else { return "–" }
        return (k.provisional ? "~" : "") + "\(Int(k.tauSeconds.rounded())) s"
    }

    private func responseSub(_ r: TrainingAnalytics.Report?) -> String {
        if let k = r?.kinetics.last {
            let step = "\(decimal(k.fromKmh)) → \(decimal(k.toKmh)) km/h"
            return k.provisional ? model.loc("misst noch · \(step)", "still measuring · \(step)") : step
        }
        return model.loc("nach dem nächsten schnelleren Tempo", "after your next speed increase")
    }

    // Drift
    private func driftValue(_ r: TrainingAnalytics.Report?) -> String {
        guard let d = r?.drift else { return "–" }
        return "\(d.percent >= 0 ? "+" : "")\(decimal(d.percent)) %"
    }

    private func driftSub(_ r: TrainingAnalytics.Report?) -> String {
        if let d = r?.drift { return d.rating.label(model.language) }
        let live = model.live
        guard let seg = live.currentSegment, seg.kmh > 0.5 else { return model.loc("bei gleichem Tempo", "at constant speed") }
        let ready = seg.start.addingTimeInterval(13 * 60)
        let left = ready.timeIntervalSince(live.now)
        return left > 0
            ? model.loc("in \(elapsedClock(left)) bei gleichem Tempo", "in \(elapsedClock(left)) at constant speed")
            : model.loc("wird berechnet …", "calculating …")
    }

    private func driftColor(_ r: TrainingAnalytics.Report?) -> Color {
        switch r?.drift?.rating {
        case .stable?: return Theme.green
        case .moderate?: return Theme.yellow
        case .high?: return Theme.red
        case nil: return Theme.textSecondary
        }
    }

    // Effizienz aus den letzten 30 s
    private var efficiencyValue: String {
        let live = model.live
        let recent = live.recentWindow(minutes: 0.5).map(\.bpm)
        guard !recent.isEmpty,
              let mpb = TrainingAnalytics.metersPerBeat(kmh: live.speedKmh, incline: live.incline, bpm: Stats.mean(recent)) else { return "–" }
        return "\(decimal(mpb, 2)) m"
    }
}

// MARK: - Erholungsmessung

private struct RecoveryPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let live = model.live
        let elapsed = live.recoveryElapsed ?? 0
        SectionCard(model.loc("Erholungspuls wird gemessen", "Measuring recovery")) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text(live.currentRecoveryDrop.map { "−\(max(0, $0))" } ?? "–")
                        .font(.system(size: 56, weight: .heavy, design: .rounded).monospacedDigit())
                        .foregroundStyle(Theme.green)
                    Text(model.loc("Schläge seit dem Stopp", "beats since stopping"))
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                ProgressView(value: min(1, elapsed / 120))
                    .tint(Theme.green)
                HStack {
                    Text(elapsed < 60
                         ? model.loc("60-s-Wert in \(Int(60 - elapsed)) s", "60 s value in \(Int(60 - elapsed)) s")
                         : model.loc("60-s-Wert erfasst", "60 s value captured"))
                    Spacer()
                    Text(model.loc("noch \(live.recoverySecondsLeft ?? 0) s", "\(live.recoverySecondsLeft ?? 0) s left"))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                Text(model.loc(
                    "Bleib stehen oder geh ganz langsam und halte das Band ruhig. Je schneller der Puls fällt, desto besser erholt sich dein Herz-Kreislauf-System.",
                    "Stand still or walk very slowly and keep the band steady. The faster your heart rate drops, the better your cardiovascular recovery."
                ))
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

// MARK: - Auswertung (Monitor-Ende, Live-Tab, Sitzungsdetail)

struct TrainingReportCard: View {
    @Environment(AppModel.self) private var model
    let session: LiveSession
    var showHeader = false

    var body: some View {
        let report = TrainingAnalytics.report(session)
        let form = TrainingAnalytics.formCheck(session, history: model.profileLiveSessions)
        SectionCard(model.loc("Herz-Analyse", "Heart analysis")) {
            VStack(alignment: .leading, spacing: 14) {
                if showHeader {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(session.title) · \(Int(activeMinutes.rounded())) min")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(sessionSummary(session, model.language))
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                if !report.hasContent && form == nil {
                    Text(model.loc(
                        "Für die Herz-Analyse fehlen Daten: Starte ein Laufband-Training, trag das Tempo ein und lass nach dem Stoppen die Erholung messen.",
                        "Not enough data for the heart analysis: start a treadmill workout, enter your speed and let the app measure your recovery after stopping."
                    ))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                }
                if report.distanceKm > 0.05 {
                    row("point.topleft.down.to.point.bottomright.curvepath", Theme.textPrimary,
                        model.loc("Strecke", "Distance"), "\(decimal(report.distanceKm, 2)) km", nil)
                }
                if let rec = report.recovery, let drop = rec.drop60, let rating = rec.rating {
                    let after120 = rec.drop120.map { model.loc(" · nach 2 min −\(Int($0.rounded()))", " · after 2 min −\(Int($0.rounded()))") } ?? ""
                    row("heart.text.square", recoveryColor(rating),
                        model.loc("Erholungspuls (60 s)", "Recovery (60 s)"),
                        "−\(Int(drop.rounded())) bpm",
                        rating.label(model.language).capitalized + model.loc(" · von \(Int(rec.peakBPM.rounded())) bpm", " · from \(Int(rec.peakBPM.rounded())) bpm") + after120)
                } else if session.workEnd != nil {
                    row("heart.text.square", Theme.textSecondary, model.loc("Erholungspuls", "Recovery"), "–",
                        model.loc("Messung zu kurz oder Signal fehlte.", "Measurement too short or signal missing."))
                }
                if let d = report.drift {
                    row("arrow.up.right", driftColor(d.rating), model.loc("Herz-Drift", "Cardiac drift"),
                        "\(d.percent >= 0 ? "+" : "")\(decimal(d.percent)) %",
                        model.loc("\(d.rating.label(model.language)) · \(Int(d.firstHalfBPM.rounded())) → \(Int(d.secondHalfBPM.rounded())) bpm bei \(decimal(d.kmh)) km/h über \(Int(d.minutes.rounded())) min",
                                  "\(d.rating.label(model.language)) · \(Int(d.firstHalfBPM.rounded())) → \(Int(d.secondHalfBPM.rounded())) bpm at \(decimal(d.kmh)) km/h over \(Int(d.minutes.rounded())) min"))
                }
                ForEach(Array(report.kinetics.enumerated()), id: \.offset) { _, k in
                    row("bolt.heart", Theme.teal, model.loc("Anlaufzeit", "Response time"),
                        "\(Int(k.tauSeconds.rounded())) s",
                        model.loc("\(decimal(k.fromKmh)) → \(decimal(k.toKmh)) km/h · Puls \(Int(k.baseBPM.rounded())) → \(Int(k.steadyBPM.rounded()))",
                                  "\(decimal(k.fromKmh)) → \(decimal(k.toKmh)) km/h · HR \(Int(k.baseBPM.rounded())) → \(Int(k.steadyBPM.rounded()))"))
                }
                ForEach(Array(report.efficiency.enumerated()), id: \.offset) { _, e in
                    row("figure.run", Theme.strainBlue, model.loc("Effizienz", "Efficiency"),
                        "\(decimal(e.metersPerBeat, 2)) m/Schlag",
                        model.loc("\(decimal(e.kmh)) km/h · \(decimal(e.incline)) % · Ø \(Int(e.bpm.rounded())) bpm",
                                  "\(decimal(e.kmh)) km/h · \(decimal(e.incline)) % · avg \(Int(e.bpm.rounded())) bpm"))
                }
                if let form {
                    row("gauge.with.needle", formColor(form), model.loc("Form-Check", "Form check"),
                        form.delta.map { "\($0 >= 0 ? "+" : "")\(Int($0.rounded())) bpm" } ?? "\(Int(form.bpm.rounded())) bpm",
                        form.verdict(model.language))
                }
                DisclosureGroup(model.loc("Was bedeuten die Werte?", "What do these values mean?")) {
                    Text(explanation)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.top, 6)
                }
                .font(.caption.weight(.semibold))
                .tint(Theme.textSecondary)
            }
        }
    }

    private var activeMinutes: Double {
        (session.workEnd ?? session.end).timeIntervalSince(session.start) / 60
    }

    private var explanation: String {
        model.loc(
            """
            Erholungspuls: wie viele Schläge dein Puls in der ersten Minute nach dem Stoppen fällt. Mehr ist besser; unter 12 gilt in Studien (Cole et al., NEJM 1999) als auffällig niedrig. Vergleiche ihn mit dir selbst.
            Herz-Drift: Anstieg des Pulses bei gleichem Tempo (nach 5 min Einschwingen). Unter 5 % spricht für eine gute Grundlagenausdauer bei diesem Tempo. Hitze, wenig Trinken oder Müdigkeit erhöhen sie.
            Anlaufzeit: Sekunden, bis dein Puls 63 % des Anstiegs nach einem schnelleren Tempo erreicht hat. Mit besserer Fitness wird sie meist kürzer.
            Effizienz: Meter pro Herzschlag, Steigung nach der ACSM-Laufformel umgerechnet. Steigt sie bei gleichem Tempo über Wochen, wirst du fitter.
            Form-Check: Puls in Minute 4–5, wenn du mit deinem üblichen Starttempo beginnst, verglichen mit deinen letzten Läufen.
            Alles sind Schätzungen aus dem Puls des Fitbit Air, keine medizinischen Werte.
            """,
            """
            Recovery: how many beats your heart rate drops in the first minute after stopping. More is better; below 12 is considered abnormally low in studies (Cole et al., NEJM 1999). Compare it with yourself.
            Cardiac drift: rise in heart rate at constant speed (after 5 min settling). Below 5 % suggests good aerobic endurance at that speed. Heat, little fluid or fatigue raise it.
            Response time: seconds until your heart rate reaches 63 % of the rise after a faster speed. It usually gets shorter as you get fitter.
            Efficiency: meters per heartbeat, incline converted with the ACSM running equation. If it rises at the same speed over weeks, you're getting fitter.
            Form check: heart rate in minutes 4–5 when you start at your usual speed, compared with your recent runs.
            All values are estimates from the Fitbit Air's heart rate, not medical values.
            """
        )
    }

    private func row(_ symbol: String, _ color: Color, _ title: String, _ value: String, _ sub: String?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.subheadline)
                .foregroundStyle(color)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).font(.subheadline).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text(value).font(.system(.headline, design: .rounded).monospacedDigit()).foregroundStyle(color)
                }
                if let sub {
                    Text(sub).font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    private func recoveryColor(_ r: TrainingAnalytics.RecoveryRating) -> Color {
        switch r {
        case .low: return Theme.red
        case .fair: return Theme.yellow
        case .good, .veryGood: return Theme.green
        }
    }

    private func driftColor(_ r: TrainingAnalytics.DriftRating) -> Color {
        switch r {
        case .stable: return Theme.green
        case .moderate: return Theme.yellow
        case .high: return Theme.red
        }
    }

    private func formColor(_ f: TrainingAnalytics.FormCheck) -> Color {
        guard let d = f.delta else { return Theme.textSecondary }
        if d >= 5 { return Theme.orange }
        if d <= -4 { return Theme.green }
        return Theme.teal
    }
}
