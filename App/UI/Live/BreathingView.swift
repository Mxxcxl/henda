import SwiftUI

/// Geführte Atemübung mit Live-Puls: Der Kreis gibt den Takt vor, darunter
/// siehst du, wie dein Puls mit dem Atem schwingt (bei langsamer Atmung
/// sichtbar als Welle – respiratorische Sinusarrhythmie).
struct BreathingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var pattern: BreathingPattern = .resonance
    @State private var minutes = 3
    @State private var summary: LiveSession?
    @State private var finishedWithoutData = false

    private let ticker = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View { DeviceProfileGate { deviceContent } }

    @ViewBuilder private var deviceContent: some View {
        let live = model.live
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 18) {
                header
                if live.activeKind == .breathing {
                    running(live)
                } else if let summary {
                    summaryView(summary)
                } else {
                    setup(live)
                }
            }
            .padding(20)
        }
        .preferredColorScheme(.dark)
        .onReceive(ticker) { _ in
            if live.activeKind == .breathing, live.sessionElapsed >= Double(minutes * 60) {
                finish()
            }
        }
    }

    private var header: some View {
        HStack {
            Text(model.loc("Atemübung", "Breathing"))
                .font(.title2.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            Button {
                if model.live.activeKind == .breathing { finish() }
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Theme.textSecondary)
            }
            .accessibilityLabel(model.loc("Schließen", "Close"))
        }
    }

    // MARK: Einstellungen

    private func setup(_ live: LiveModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(BreathingPattern.all) { p in
                    Button {
                        pattern = p
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: pattern == p ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(Theme.teal)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(p.title(model.language))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(description(p))
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            Spacer()
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))
                    }
                    .buttonStyle(.plain)
                }

                Picker(model.loc("Dauer", "Duration"), selection: $minutes) {
                    Text("2 min").tag(2)
                    Text("3 min").tag(3)
                    Text("5 min").tag(5)
                    Text("10 min").tag(10)
                }
                .pickerStyle(.segmented)

                if finishedWithoutData {
                    Text(model.loc("Letzte Übung nicht gesichert: kein Live-Puls oder kürzer als 30 Sekunden.", "Last exercise not saved: no live heart rate or shorter than 30 seconds."))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                if !live.hasSignal {
                    Text(model.loc("Kein Live-Puls: Die Übung führt dich trotzdem, aufgezeichnet wird aber nichts.", "No live heart rate: the exercise still guides you, but nothing is recorded."))
                        .font(.caption)
                        .foregroundStyle(Theme.yellow)
                }

                Button {
                    summary = nil
                    finishedWithoutData = false
                    live.startSession(.breathing, title: pattern.title(model.language), pattern: pattern)
                } label: {
                    Label(model.loc("Starten", "Start"), systemImage: "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(PillButtonStyle())

                Text(model.loc("Langsames Atmen mit langer Ausatmung aktiviert den Parasympathikus. Das ist kein medizinisches Verfahren; bei Schwindel normal weiteratmen.", "Slow breathing with a long exhale activates the parasympathetic system. This is not a medical treatment; if you feel dizzy, breathe normally."))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func description(_ p: BreathingPattern) -> String {
        let rate = decimal(p.breathsPerMinute)
        switch p.id {
        case "resonance":
            return model.loc("\(decimal(p.inhale)) s ein, \(decimal(p.exhale)) s aus · \(rate) Atemzüge/min – maximale Pulsschwankung", "\(decimal(p.inhale)) s in, \(decimal(p.exhale)) s out · \(rate) breaths/min – maximal heart-rate swing")
        case "calm":
            return model.loc("4 s ein, 6 s aus · lange Ausatmung zum Runterkommen", "4 s in, 6 s out · long exhale to calm down")
        default:
            return model.loc("4 s ein, 4 halten, 4 aus, 4 halten · Fokus", "4 s in, 4 hold, 4 out, 4 hold · focus")
        }
    }

    // MARK: Laufend

    private func running(_ live: LiveModel) -> some View {
        let activePattern = live.breathingPattern
        return VStack(spacing: 20) {
            TimelineView(.animation) { context in
                let elapsed = max(0, context.date.timeIntervalSince(live.sessionStart ?? context.date))
                let state = BreathingPacer.state(pattern: activePattern, elapsed: elapsed)
                VStack(spacing: 16) {
                    ZStack {
                        Circle()
                            .stroke(Theme.teal.opacity(0.18), lineWidth: 2)
                        Circle()
                            .fill(RadialGradient(colors: [Theme.teal.opacity(0.85), Theme.teal.opacity(0.25)], center: .center, startRadius: 4, endRadius: 160))
                            .scaleEffect(0.35 + 0.65 * state.fill)
                        VStack(spacing: 4) {
                            Text(state.phase.label(model.language))
                                .font(.title.weight(.semibold))
                                .foregroundStyle(.white)
                            Text("\(Int(state.secondsLeftInPhase.rounded(.up)))")
                                .font(.title3.monospacedDigit())
                                .foregroundStyle(.white.opacity(0.8))
                        }
                    }
                    .frame(width: 280, height: 280)
                    .sensoryFeedback(.impact(weight: .light), trigger: state.phase)

                    let remaining = max(0, Double(minutes * 60) - elapsed)
                    Text(model.loc("noch \(elapsedClock(remaining)) · Atemzug \(state.cycle + 1)", "\(elapsedClock(remaining)) left · breath \(state.cycle + 1)"))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                }
            }

            VStack(spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "heart.fill").foregroundStyle(Theme.red)
                    Text(live.hasSignal ? (live.bpm.map { "\($0)" } ?? "–") : "–")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .contentTransition(.numericText())
                    Text("bpm").font(.caption).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    if let rmssd = live.liveRMSSD {
                        Text("HRV \(Int(rmssd.rounded())) ms")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Theme.sleepPurple)
                    }
                }
                LiveHRChart(samples: live.recentWindow(minutes: 2), restingHR: live.profile.restingHR, height: 90, showAxes: false)
                Text(model.loc("Steigt der Puls beim Einatmen und fällt beim Ausatmen, wirkt die Übung.", "If your heart rate rises on the inhale and falls on the exhale, the exercise is working."))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card))

            Button {
                finish()
            } label: {
                Text(model.loc("Beenden", "Finish")).frame(maxWidth: .infinity)
            }
            .buttonStyle(GhostButtonStyle(compact: true))
        }
    }

    private func finish() {
        let session = model.live.stopSession(save: true)
        summary = session
        finishedWithoutData = session == nil
    }

    // MARK: Ergebnis

    private func summaryView(_ session: LiveSession) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 44))
                .foregroundStyle(Theme.green)
            Text(model.loc("Geschafft", "Done"))
                .font(.title2.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
            Text(sessionSummary(session, model.language))
                .font(.subheadline)
                .foregroundStyle(Theme.textPrimary)
            if session.rmssdStart == nil {
                Text(model.loc("HRV-Vergleich nur mit einem Sensor, der Schlagabstände sendet (z. B. Brustgurt).", "HRV comparison needs a sensor that sends beat intervals (e.g. a chest strap)."))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Button {
                dismiss()
            } label: {
                Text(model.loc("Fertig", "Done")).frame(maxWidth: .infinity)
            }
            .buttonStyle(PillButtonStyle())
            Spacer()
        }
    }
}
