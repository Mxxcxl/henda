import AVFoundation
import SwiftUI

/// Geführte Intervall-Routine: großer Countdown, Zielpuls, Live-Puls vom Gurt,
/// Sprachansage und Haptik bei jedem Wechsel.
struct RoutinePlayerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let routine: CardioRoutine

    @State private var elapsed = 0
    @State private var running = false
    @State private var finished = false
    @State private var voiceOn = true
    @State private var hrSum = 0.0
    @State private var hrCount = 0
    @State private var workSeconds = 0
    @State private var workInZone = 0
    @State private var lastIndex = -1
    @State private var startedAt: Date?
    @State private var showConfetti = 0
    @State private var speaker = RoutineSpeaker()
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var position: (index: Int, remaining: Int)? { routine.position(at: elapsed) }
    private var liveBPM: Int? {
        guard let bpm = model.live.bpm, let at = model.live.lastSampleAt, Date().timeIntervalSince(at) < 6 else { return nil }
        return bpm
    }

    var body: some View { DeviceProfileGate { deviceContent } }

    @ViewBuilder private var deviceContent: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 20) {
                topBar
                Spacer(minLength: 0)
                if finished { summary } else { stepView }
                Spacer(minLength: 0)
                RoutineStripe(routine: routine, current: position?.index)
                    .frame(height: 26)
                    .padding(.horizontal, 4)
                controls
            }
            .padding(20)
            ConfettiView(trigger: showConfetti)
                .allowsHitTesting(false)
        }
        .onReceive(tick) { _ in step() }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            speaker.stop()
        }
        .preferredColorScheme(.dark)
    }

    private var topBar: some View {
        HStack {
            Button {
                if elapsed > 60 && !finished { save() }
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.white.opacity(0.08)))
                    .foregroundStyle(Theme.textPrimary)
            }
            Spacer()
            VStack(spacing: 2) {
                Text(routine.title).font(.headline).foregroundStyle(Theme.textPrimary)
                Text("\(Self.mmss(elapsed)) / \(Self.mmss(routine.totalSeconds))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Button {
                voiceOn.toggle()
                Haptics.select()
                if !voiceOn { speaker.stop() }
            } label: {
                Image(systemName: voiceOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(.headline)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.white.opacity(0.08)))
                    .foregroundStyle(Theme.textPrimary)
            }
        }
    }

    @ViewBuilder
    private var stepView: some View {
        let pos = position ?? (index: 0, remaining: routine.steps.first?.seconds ?? 0)
        let step = routine.steps[min(pos.index, routine.steps.count - 1)]
        let range = step.range(maxHR: model.maxHR)
        let fraction = step.seconds > 0 ? 1 - Double(pos.remaining) / Double(step.seconds) : 0
        VStack(spacing: 18) {
            Text(step.kind.label(model.language).uppercased())
                .font(.title3.weight(.heavy))
                .tracking(3)
                .foregroundStyle(step.kind == .work ? Theme.textPrimary : Theme.textSecondary)
                .contentTransition(.opacity)
            ZStack {
                Circle().stroke(Color.white.opacity(0.08), lineWidth: 18)
                Circle()
                    .trim(from: 0, to: max(0.002, fraction))
                    .stroke(step.kind == .work ? Color.white : Color.white.opacity(0.5), style: StrokeStyle(lineWidth: 18, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: .white.opacity(step.kind == .work ? 0.45 : 0.1), radius: 18)
                    .animation(.linear(duration: 1), value: fraction)
                VStack(spacing: 4) {
                    Text(Self.mmss(pos.remaining))
                        .font(.system(size: 66, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Theme.textPrimary)
                        .contentTransition(.numericText(countsDown: true))
                    if step.kind == .work, routine.workCount > 1 {
                        let n = routine.steps[0...pos.index].filter { $0.kind == .work }.count
                        Text(model.loc("Runde \(n) von \(routine.workCount)", "Round \(n) of \(routine.workCount)"))
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            .frame(width: 270, height: 270)
            hrPanel(range)
            if pos.index + 1 < routine.steps.count {
                let next = routine.steps[pos.index + 1]
                Text(model.loc("Danach: \(next.kind.label(.de)) · \(Self.mmss(next.seconds))", "Next: \(next.kind.label(.en)) · \(Self.mmss(next.seconds))"))
                    .font(.footnote)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private func hrPanel(_ range: ClosedRange<Int>) -> some View {
        HStack(spacing: 24) {
            VStack(spacing: 2) {
                Text("\(range.lowerBound)–\(range.upperBound)")
                    .font(.system(.title3, design: .rounded).weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.textPrimary)
                Text(model.loc("Ziel S/min", "Target bpm"))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
            }
            VStack(spacing: 2) {
                if let bpm = liveBPM {
                    let inZone = range.contains(bpm)
                    HStack(spacing: 4) {
                        Image(systemName: "heart.fill")
                            .foregroundStyle(inZone ? Theme.green : (bpm < range.lowerBound ? Theme.textSecondary : Theme.orange))
                            .symbolEffect(.pulse, options: .repeating)
                        Text("\(bpm)")
                            .font(.system(.title3, design: .rounded).weight(.bold).monospacedDigit())
                            .foregroundStyle(Theme.textPrimary)
                            .contentTransition(.numericText(value: Double(bpm)))
                    }
                    Text(inZone ? model.loc("im Bereich", "in zone") : (bpm < range.lowerBound ? model.loc("schneller", "push") : model.loc("langsamer", "ease off")))
                        .font(.caption2)
                        .foregroundStyle(inZone ? Theme.green : Theme.textSecondary)
                } else {
                    Text("–").font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(Theme.textTertiary)
                    Text(model.loc("Brustgurt im Live-Tab", "Chest strap in Live tab"))
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 12)
        .background(Capsule().fill(Color.white.opacity(0.06)))
    }

    private var summary: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 70))
                .foregroundStyle(Theme.textPrimary)
                .symbolEffect(.bounce, value: finished)
            Text(model.loc("Geschafft!", "Done!"))
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
            HStack(spacing: 24) {
                StatCell(label: model.loc("Dauer", "Time"), value: Self.mmss(elapsed))
                StatCell(label: model.loc("Ø Puls", "Avg HR"), value: hrCount > 0 ? "\(Int((hrSum / Double(hrCount)).rounded()))" : "–")
                StatCell(label: model.loc("Im Zielbereich", "In zone"), value: workSeconds > 0 && hrCount > 0 ? "\(Int((Double(workInZone) / Double(workSeconds) * 100).rounded())) %" : "–")
            }
            Text(model.loc("Gespeichert im Trainingsverlauf. Zählt für deine Erfolge.", "Saved to your history. Counts toward achievements."))
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private var controls: some View {
        HStack(spacing: 14) {
            if finished {
                Button { dismiss() } label: { Text(model.loc("Fertig", "Done")).frame(maxWidth: .infinity) }
                    .buttonStyle(PillButtonStyle())
            } else {
                Button {
                    jump(by: -1)
                } label: { Image(systemName: "backward.end.fill").frame(width: 24) }
                    .buttonStyle(GhostButtonStyle())
                Button {
                    running.toggle()
                    if running && startedAt == nil {
                        startedAt = Date()
                        announce(index: 0)
                        lastIndex = 0
                    }
                } label: {
                    Label(running ? model.loc("Pause", "Pause") : (elapsed == 0 ? model.loc("Los geht’s", "Start") : model.loc("Weiter", "Resume")),
                          systemImage: running ? "pause.fill" : "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle())
                Button {
                    jump(by: 1)
                } label: { Image(systemName: "forward.end.fill").frame(width: 24) }
                    .buttonStyle(GhostButtonStyle())
            }
        }
    }

    // MARK: Ablauf

    private func step() {
        guard running, !finished else { return }
        elapsed += 1
        guard let pos = position else {
            finish()
            return
        }
        let current = routine.steps[pos.index]
        if let bpm = liveBPM {
            hrSum += Double(bpm)
            hrCount += 1
            if current.kind == .work {
                workSeconds += 1
                if current.range(maxHR: model.maxHR).contains(bpm) { workInZone += 1 }
            }
        }
        if pos.index != lastIndex {
            lastIndex = pos.index
            Haptics.success()
            announce(index: pos.index)
        } else if pos.remaining <= 3 {
            Haptics.rigid()
            if voiceOn, pos.remaining == 3 { speaker.say(model.loc("Drei", "Three")) }
        }
    }

    private func jump(by delta: Int) {
        Haptics.tap()
        let current = position?.index ?? routine.steps.count - 1
        let target = max(0, min(routine.steps.count - 1, current + delta))
        elapsed = routine.steps.prefix(target).reduce(0) { $0 + $1.seconds }
        lastIndex = target
        if running { announce(index: target) }
    }

    private func announce(index: Int) {
        guard voiceOn, index < routine.steps.count else { return }
        let s = routine.steps[index]
        let r = s.range(maxHR: model.maxHR)
        let minutes = s.seconds >= 60 ? "\(s.seconds / 60) \(model.loc(s.seconds / 60 == 1 ? "Minute" : "Minuten", s.seconds / 60 == 1 ? "minute" : "minutes"))" : "\(s.seconds) \(model.loc("Sekunden", "seconds"))"
        speaker.say(model.loc("\(s.kind.label(.de)). \(minutes). Puls \(r.lowerBound) bis \(r.upperBound).",
                              "\(s.kind.label(.en)). \(minutes). Heart rate \(r.lowerBound) to \(r.upperBound)."),
                    language: model.language == .de ? "de-DE" : "en-US")
    }

    private func finish() {
        running = false
        finished = true
        elapsed = routine.totalSeconds
        save()
        Haptics.success()
        showConfetti += 1
        if voiceOn { speaker.say(model.loc("Geschafft. Starke Einheit!", "Done. Great session!"), language: model.language == .de ? "de-DE" : "en-US") }
    }

    private func save() {
        let avg = hrCount > 0 ? hrSum / Double(hrCount) : nil
        let zone = hrCount > 0 && workSeconds > 0 ? Double(workInZone) / Double(workSeconds) : nil
        model.logCardio(CardioLog(date: startedAt ?? Date(), routineID: routine.id, title: routine.title, seconds: elapsed, averageHR: avg, timeInZone: zone))
    }

    static func mmss(_ s: Int) -> String {
        String(format: "%d:%02d", max(0, s) / 60, max(0, s) % 60)
    }
}

/// Sprachausgabe für Intervall-Wechsel (duckt laufende Musik kurz ab).
final class RoutineSpeaker {
    private let synth = AVSpeechSynthesizer()

    func say(_ text: String, language: String = "de-DE") {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: language)
        u.rate = 0.5
        synth.speak(u)
    }

    func stop() {
        synth.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
