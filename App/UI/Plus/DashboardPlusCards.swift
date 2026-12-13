import SwiftUI

// Kompakte Karten für den Heute-Tab. Antippen öffnet die jeweilige Seite.

struct TrainingTodayCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        SectionCard(model.loc("Training heute", "Training today")) {
            if let day = model.todaysSession {
                HStack(spacing: 14) {
                    Image(systemName: day.kind.symbol)
                        .font(.title2)
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: 50, height: 50)
                        .background(Circle().fill(Theme.accent))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(day.kind.title(model.language))
                            .font(.headline)
                            .foregroundStyle(Theme.textPrimary)
                        HStack(spacing: 6) {
                            if day.minutes > 0 { Text("\(day.minutes) min") }
                            if let r = day.hrRange { Text("· \(r.lowerBound)–\(r.upperBound) \(model.loc("S/min", "bpm"))") }
                        }
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                        if let note = day.notes.first {
                            Text(note)
                                .font(.caption2)
                                .foregroundStyle(Theme.textTertiary)
                                .lineLimit(2)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Theme.textTertiary)
                }
            } else {
                Text(model.loc("Wochenplan ansehen", "See weekly plan"))
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

struct HeartMiniCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let report = model.heartReport()
        let shown = report.metrics.filter { $0.value != nil }.prefix(3)
        SectionCard(model.loc("Herz", "Heart")) {
            VStack(alignment: .leading, spacing: 10) {
                if let alert = report.alerts.first {
                    Label(alert, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(Theme.red)
                        .lineLimit(2)
                }
                if shown.isEmpty {
                    Text(model.loc("Noch keine Herzdaten – Apple Watch oder Fitbit verbinden.", "No heart data yet – connect an Apple Watch or Fitbit."))
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                } else {
                    HStack(spacing: 12) {
                        ForEach(Array(shown)) { m in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(alignment: .firstTextBaseline, spacing: 2) {
                                    Text(m.valueText)
                                        .font(.system(.title3, design: .rounded).weight(.bold).monospacedDigit())
                                        .foregroundStyle(Theme.textPrimary)
                                    Text(m.unit).font(.caption2).foregroundStyle(Theme.textSecondary)
                                }
                                HStack(spacing: 4) {
                                    Circle().fill(HeartView.color(m.rating)).frame(width: 6, height: 6)
                                    Text(m.title).font(.caption2).foregroundStyle(Theme.textSecondary).lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                if let ecg = report.ecgs.first {
                    Text(model.loc("Letztes EKG: \(ecg.classification.label(.de)) · \(Fmt.relative(ecg.date))", "Last ECG: \(ecg.classification.label(.en)) · \(Fmt.relative(ecg.date))"))
                        .font(.caption2)
                        .foregroundStyle(ecg.classification.isConcerning ? Theme.red : Theme.textTertiary)
                }
            }
        }
    }
}

struct NutritionMiniCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let t = NutritionMath.totals(model.foodEntries(on: DayKey.today()))
        let target = model.nutritionTargets
        SectionCard(model.loc("Ernährung heute", "Nutrition today")) {
            HStack(spacing: 16) {
                bar("kcal", t.kcal, target?.kcal)
                bar("Protein", t.protein, target?.proteinLow)
                bar(model.loc("Ballastst.", "Fibre"), t.fiber, target?.fiber ?? 30)
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Theme.textPrimary)
            }
        }
    }

    private func bar(_ label: String, _ value: Double, _ target: Double?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("\(Int(value.rounded()))")
                    .font(.system(.headline, design: .rounded).monospacedDigit())
                    .foregroundStyle(Theme.textPrimary)
                if let target { Text("/\(Int(target.rounded()))").font(.caption2.monospacedDigit()).foregroundStyle(Theme.textTertiary) }
            }
            MiniBar(fraction: target.map { $0 > 0 ? value / $0 : 0 } ?? 0)
            Text(label).font(.caption2).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct StreaksMiniCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let streaks = model.streaks
        let unlocked = model.badges.filter(\.unlocked).count
        SectionCard(model.loc("Erfolge", "Achievements")) {
            HStack(spacing: 10) {
                ForEach(streaks.prefix(4)) { s in
                    VStack(spacing: 4) {
                        Image(systemName: s.symbol)
                            .font(.subheadline)
                            .foregroundStyle(s.current > 0 ? Theme.onAccent : Theme.textTertiary)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(s.current > 0 ? Theme.accent : Color.white.opacity(0.06)))
                        Text("\(s.current)")
                            .font(.system(.subheadline, design: .rounded).weight(.bold).monospacedDigit())
                            .foregroundStyle(Theme.textPrimary)
                    }
                    .frame(maxWidth: .infinity)
                }
                VStack(spacing: 4) {
                    Image(systemName: "trophy.fill")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 34, height: 34)
                        .background(Circle().strokeBorder(Color.white.opacity(0.3)))
                    Text("\(unlocked)")
                        .font(.system(.subheadline, design: .rounded).weight(.bold).monospacedDigit())
                        .foregroundStyle(Theme.textPrimary)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}
