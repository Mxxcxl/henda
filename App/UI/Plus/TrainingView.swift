import SwiftUI

/// Trainingsplan (Woche nach Ziel, Recovery und Genen), geführte Cardio-Routinen und Kraft-Log.
struct TrainingView: View {
    @Environment(AppModel.self) private var model
    @State private var player: CardioRoutine?
    @State private var strength: StrengthRoutine?
    @State private var selectedDay: String?

    var body: some View {
        let week = model.trainingWeek
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    ProfileHealthNotice(topic: .training)
                    if let today = model.todaysSession { todayCard(today) }
                    settingsCard
                    weekCard(week)
                    routinesCard
                    strengthCard
                    historyCard
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
        }
        .navigationTitle("Training")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $player) { routine in
            RoutinePlayerView(routine: routine)
                .environment(model)
        }
        .sheet(item: $strength) { routine in
            NavigationStack { StrengthLogView(routine: routine) }
                .environment(model)
                .presentationBackground(Theme.bg)
        }
    }

    private func todayCard(_ day: PlanDay) -> some View {
        SectionCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(model.loc("HEUTE", "TODAY"))
                        .font(.caption.weight(.bold))
                        .tracking(1.5)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    if day.adjusted {
                        PillBadge(text: model.loc("angepasst", "adjusted"), color: Theme.yellow)
                    }
                }
                HStack(spacing: 14) {
                    Image(systemName: day.kind.symbol)
                        .font(.system(size: 30))
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: 62, height: 62)
                        .background(Circle().fill(Theme.accent))
                        .shadow(color: .white.opacity(0.25), radius: 14)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(day.kind.title(model.language))
                            .font(.title3.weight(.bold))
                            .foregroundStyle(Theme.textPrimary)
                        HStack(spacing: 8) {
                            if day.minutes > 0 { Text("\(day.minutes) min") }
                            if let r = day.hrRange { Text("· \(r.lowerBound)–\(r.upperBound) \(model.loc("S/min", "bpm"))") }
                        }
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                    }
                }
                ForEach(day.notes, id: \.self) { note in
                    Label(note, systemImage: "sparkle")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                if let id = day.kind.routineID, let routine = CardioRoutine.find(id) {
                    Button { player = routine } label: {
                        Label(model.loc("Geführt starten", "Start guided"), systemImage: "play.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle())
                } else if day.kind.isStrength {
                    let routine = model.profileTrainingFile.routines.first { $0.id == (day.kind == .strengthA ? "full-a" : "full-b") } ?? model.profileTrainingFile.routines.first
                    if let routine {
                        Button { strength = routine } label: {
                            Label(model.loc("\(routine.name) eintragen", "Log \(routine.name)"), systemImage: "dumbbell.fill").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PillButtonStyle())
                    }
                }
            }
        }
    }

    private var settingsCard: some View {
        SectionCard(model.loc("Dein Ziel", "Your goal")) {
            VStack(spacing: 14) {
                PillPicker(options: TrainingGoal.allCases.map { (value: $0, label: $0.label(model.language)) },
                           selection: Binding(get: { model.profileTrainingFile.goal }, set: { model.setTrainingGoal($0) }))
                    .frame(maxWidth: .infinity)
                HStack {
                    Text(model.loc("Trainingstage pro Woche", "Training days per week"))
                        .font(.subheadline)
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    HStack(spacing: 14) {
                        stepButton("minus", enabled: model.profileTrainingFile.daysPerWeek > 2) { model.setTrainingDays(model.profileTrainingFile.daysPerWeek - 1) }
                        Text("\(model.profileTrainingFile.daysPerWeek)")
                            .font(.system(.title3, design: .rounded).weight(.bold).monospacedDigit())
                            .foregroundStyle(Theme.textPrimary)
                            .contentTransition(.numericText(value: Double(model.profileTrainingFile.daysPerWeek)))
                            .frame(minWidth: 22)
                        stepButton("plus", enabled: model.profileTrainingFile.daysPerWeek < 6) { model.setTrainingDays(model.profileTrainingFile.daysPerWeek + 1) }
                    }
                }
            }
        }
    }

    private func stepButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy) { action() }
        } label: {
            Image(systemName: symbol)
                .font(.subheadline.weight(.bold))
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color.white.opacity(0.08)))
                .foregroundStyle(enabled ? Theme.textPrimary : Theme.textTertiary)
        }
        .buttonStyle(PressableStyle())
        .disabled(!enabled)
    }

    private func weekCard(_ week: [PlanDay]) -> some View {
        SectionCard(model.loc("Deine Woche", "Your week")) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                        ForEach(week) { day in
                            let isToday = day.dateKey == DayKey.today()
                            let isSelected = (selectedDay ?? DayKey.today()) == day.dateKey
                            Button {
                                Haptics.select()
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { selectedDay = day.dateKey }
                            } label: {
                                VStack(spacing: 8) {
                                    Text(Fmt.weekdayLetter(day.dateKey))
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(isSelected ? Theme.onAccent : Theme.textSecondary)
                                    Image(systemName: day.kind.symbol)
                                        .font(.system(size: 17))
                                        .foregroundStyle(isSelected ? Theme.onAccent : (day.kind == .rest ? Theme.textTertiary : Theme.textPrimary))
                                    Text(day.minutes > 0 ? "\(day.minutes)′" : "–")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(isSelected ? Theme.onAccent : Theme.textSecondary)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 92)
                                .background(RoundedRectangle(cornerRadius: 16).fill(isSelected ? Theme.accent : Color.white.opacity(0.05)))
                                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(isToday && !isSelected ? Color.white.opacity(0.5) : .clear, lineWidth: 1))
                            }
                            .buttonStyle(PressableStyle())
                        }
                }
                if let day = week.first(where: { $0.dateKey == (selectedDay ?? DayKey.today()) }) ?? week.first {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(Fmt.dayShort(day.dateKey)) · \(day.kind.title(model.language))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        if let r = day.hrRange {
                            Text(model.loc("Puls \(r.lowerBound)–\(r.upperBound) S/min · \(day.minutes) min", "HR \(r.lowerBound)–\(r.upperBound) bpm · \(day.minutes) min"))
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        ForEach(day.notes, id: \.self) { note in
                            Text("• " + note)
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .id(day.dateKey)
                    .transition(.opacity)
                }
                Text(model.loc("Der Plan passt sich täglich an Recovery, Belastung, VO₂max und Gene an. Pulsbereiche aus deinem Maximalpuls (\(Int(model.maxHR)) S/min).",
                               "The plan adapts daily to recovery, load, VO₂max and genes. HR ranges from your max HR (\(Int(model.maxHR)) bpm)."))
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private var routinesCard: some View {
        SectionCard(model.loc("Cardio-Routinen", "Cardio routines")) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(Array(CardioRoutine.library.enumerated()), id: \.element.id) { index, routine in
                    Button { player = routine } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            Image(systemName: routine.symbol)
                                .font(.title3)
                                .foregroundStyle(Theme.textPrimary)
                            Text(routine.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Text(routine.subtitle)
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            RoutineStripe(routine: routine)
                                .frame(height: 14)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.04)))
                    }
                    .buttonStyle(PressableStyle())
                    .appear(delay: Double(index) * 0.04)
                }
            }
        }
    }

    private var strengthCard: some View {
        SectionCard(model.loc("Krafttraining", "Strength")) {
            VStack(spacing: 10) {
                ForEach(model.profileTrainingFile.routines) { routine in
                    Button { strength = routine } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "dumbbell.fill")
                                .foregroundStyle(Theme.onAccent)
                                .frame(width: 34, height: 34)
                                .background(Circle().fill(Theme.accent))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(routine.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(routine.exercises.map(\.name).joined(separator: " · "))
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Theme.textTertiary)
                        }
                    }
                    .buttonStyle(PressableStyle())
                }
            }
        }
    }

    @ViewBuilder
    private var historyCard: some View {
        let cardio = model.profileTrainingFile.cardio.sorted { $0.date > $1.date }.prefix(5)
        let sessions = model.profileTrainingFile.sessions.sorted { $0.date > $1.date }.prefix(5)
        if !cardio.isEmpty || !sessions.isEmpty {
            SectionCard(model.loc("Zuletzt", "Recent")) {
                VStack(spacing: 10) {
                    ForEach(Array(cardio)) { log in
                        HStack {
                            Image(systemName: "heart.circle").foregroundStyle(Theme.textSecondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(log.title).font(.subheadline).foregroundStyle(Theme.textPrimary)
                                Text(Fmt.relative(log.date)).font(.caption2).foregroundStyle(Theme.textSecondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(log.seconds / 60) min").font(.subheadline.monospacedDigit()).foregroundStyle(Theme.textPrimary)
                                if let z = log.timeInZone {
                                    Text(model.loc("\(Int((z * 100).rounded())) % im Zielbereich", "\(Int((z * 100).rounded())) % in zone"))
                                        .font(.caption2).foregroundStyle(Theme.textSecondary)
                                }
                            }
                        }
                    }
                    ForEach(Array(sessions)) { s in
                        HStack {
                            Image(systemName: "dumbbell").foregroundStyle(Theme.textSecondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.routineName).font(.subheadline).foregroundStyle(Theme.textPrimary)
                                Text(Fmt.relative(s.date) + (s.note.isEmpty ? "" : " · " + s.note))
                                    .font(.caption2).foregroundStyle(Theme.textSecondary).lineLimit(1)
                            }
                            Spacer()
                            Text("\(BodyFormat.compact(s.volume)) kg")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(Theme.textPrimary)
                        }
                        .contextMenu {
                            Button(role: .destructive) { model.deleteStrength(id: s.id) } label: {
                                Label(model.loc("Löschen", "Delete"), systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
    }
}

/// Mini-Balken der Routine: Breite = Dauer, Helligkeit = Intensität.
struct RoutineStripe: View {
    let routine: CardioRoutine
    var current: Int? = nil

    var body: some View {
        GeometryReader { geo in
            let total = max(1, Double(routine.totalSeconds))
            HStack(spacing: 1.5) {
                ForEach(routine.steps.indices, id: \.self) { i in
                    let step = routine.steps[i]
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.white.opacity(step.kind == .work ? 0.95 : (step.kind == .recover ? 0.35 : 0.2)))
                        .frame(width: max(2, (geo.size.width - Double(routine.steps.count) * 1.5) * Double(step.seconds) / total),
                               height: geo.size.height * (step.kind == .work ? 1 : 0.55))
                        .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(current == i ? Theme.green : .clear, lineWidth: 1.5))
                        .frame(height: geo.size.height, alignment: .bottom)
                }
            }
        }
    }
}
