import SwiftUI

/// Krafteinheit eintragen: Vorschlag fürs Gewicht (progressive Überlastung), Sätze abhaken, Notizen.
struct StrengthLogView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let routine: StrengthRoutine

    @State private var rows: [String: [SetDraft]] = [:]
    @State private var notes: [String: String] = [:]
    @State private var sessionNote = ""
    @State private var saved = 0

    struct SetDraft: Hashable {
        var weight: String
        var reps: String
        var done = false
    }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    if !routine.note.isEmpty {
                        Text(routine.note)
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(routine.exercises) { plan in
                        exerciseCard(plan)
                    }
                    SectionCard(model.loc("Notiz zur Einheit", "Session note")) {
                        TextField(model.loc("z. B. gut geschlafen, Schulter zwickt", "e.g. slept well, shoulder twinge"), text: $sessionNote, axis: .vertical)
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1...4)
                    }
                    Button { save() } label: {
                        Label(model.loc("Einheit speichern", "Save session"), systemImage: "checkmark").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle())
                    .disabled(doneCount == 0)
                    .opacity(doneCount == 0 ? 0.5 : 1)
                    Text(model.loc("Nur abgehakte Sätze werden gespeichert. Bei Unterarmstütz/Seitstütz zählen Wiederholungen als Sekunden.",
                                   "Only ticked sets are saved. For planks, reps count as seconds."))
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
                .padding(16)
            }
        }
        .navigationTitle(routine.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(model.loc("Abbrechen", "Cancel")) { dismiss() }
            }
        }
        .onAppear(perform: prepare)
        .sensoryFeedback(.success, trigger: saved)
    }

    private var doneCount: Int { rows.values.flatMap { $0 }.filter(\.done).count }

    private func prepare() {
        guard rows.isEmpty else { return }
        for plan in routine.exercises {
            let suggestion = StrengthCoach.suggestion(for: plan, sessions: model.profileTrainingFile.sessions)
            let w = suggestion.map { BodyFormat.compact($0.weight) } ?? ""
            rows[plan.id] = (0..<plan.sets).map { _ in SetDraft(weight: w, reps: "\(plan.reps)") }
            notes[plan.id] = plan.note
        }
    }

    private func exerciseCard(_ plan: ExercisePlan) -> some View {
        SectionCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(plan.name)
                            .font(.headline)
                            .foregroundStyle(Theme.textPrimary)
                        Text("\(plan.sets) × \(plan.reps)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    if let last = StrengthCoach.last(plan.id, in: model.profileTrainingFile.sessions) {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(model.loc("Letztes Mal", "Last time"))
                                .font(.caption2)
                                .foregroundStyle(Theme.textTertiary)
                            Text(last.sets.map { "\(BodyFormat.compact($0.weight))×\($0.reps)" }.joined(separator: " "))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                }
                if let s = StrengthCoach.suggestion(for: plan, sessions: model.profileTrainingFile.sessions) {
                    Label(s.reason, systemImage: "arrow.up.right.circle.fill")
                        .font(.caption)
                        .foregroundStyle(Theme.textPrimary)
                }
                ForEach(Array((rows[plan.id] ?? []).enumerated()), id: \.offset) { index, _ in
                    setRow(plan.id, index)
                }
                TextField(model.loc("Technik-Notiz (bleibt gespeichert)", "Technique note (kept)"), text: Binding(get: { notes[plan.id] ?? "" }, set: { notes[plan.id] = $0 }), axis: .vertical)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1...3)
            }
        }
    }

    private func setRow(_ id: String, _ index: Int) -> some View {
        let binding = Binding<SetDraft>(
            get: { rows[id]?[safe: index] ?? SetDraft(weight: "", reps: "") },
            set: { new in
                if rows[id] != nil, index < rows[id]!.count { rows[id]![index] = new }
            })
        return HStack(spacing: 10) {
            Text("\(index + 1)")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 18)
            field(binding.weight, "kg")
            Text("×").foregroundStyle(Theme.textTertiary)
            field(binding.reps, model.loc("Wdh.", "reps"))
            Spacer()
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { binding.wrappedValue.done.toggle() }
                if binding.wrappedValue.done { Haptics.success() } else { Haptics.tap() }
            } label: {
                Image(systemName: binding.wrappedValue.done ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(binding.wrappedValue.done ? Theme.textPrimary : Theme.textTertiary)
                    .symbolEffect(.bounce, value: binding.wrappedValue.done)
            }
            .buttonStyle(.plain)
        }
    }

    private func field(_ text: Binding<String>, _ unit: String) -> some View {
        HStack(spacing: 4) {
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.system(.body, design: .rounded).weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 52)
            Text(unit)
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
    }

    private func save() {
        var logs: [ExerciseLog] = []
        for plan in routine.exercises {
            let sets = (rows[plan.id] ?? []).filter(\.done).compactMap { d -> SetLog? in
                let w = Double(d.weight.replacingOccurrences(of: ",", with: ".")) ?? 0
                guard let r = Int(d.reps), r > 0 else { return nil }
                return SetLog(weight: w, reps: r)
            }
            if !sets.isEmpty { logs.append(ExerciseLog(exerciseID: plan.id, name: plan.name, sets: sets)) }
        }
        guard !logs.isEmpty else { return }
        model.logStrength(StrengthSession(date: Date(), routineID: routine.id, routineName: routine.name, exercises: logs,
                                          note: sessionNote.trimmingCharacters(in: .whitespacesAndNewlines)))
        var updated = routine
        var changed = false
        for i in updated.exercises.indices {
            let n = notes[updated.exercises[i].id] ?? updated.exercises[i].note
            if n != updated.exercises[i].note { updated.exercises[i].note = n; changed = true }
        }
        if changed { model.updateRoutine(updated) }
        saved += 1
        dismiss()
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
