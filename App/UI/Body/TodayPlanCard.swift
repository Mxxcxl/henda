import SwiftUI

/// „Plan für heute“ im Heute-Tab: eine klare Ansage aus Recovery, Frühwarnung,
/// Trainingslast und Schlafschuld, dazu Strain-Ziel und Schlafenszeit.
struct TodayPlanCard: View {
    @Environment(AppModel.self) private var model
    @State private var showReasons = false

    var body: some View {
        if let plan = model.todayPlan {
            SectionCard(model.loc("Plan für heute", "Today's plan")) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: symbol(plan.level))
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(color(plan.level))
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(color(plan.level).opacity(0.16)))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(plan.title)
                                .font(.system(.headline, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)
                            Text(plan.detail)
                                .font(.subheadline)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    HStack(spacing: 8) {
                        if let target = plan.targetStrain {
                            PillBadge(text: model.loc("Strain-Ziel \(BodyFormat.de(target, 1))", "Strain target \(BodyFormat.de(target, 1))"), color: Theme.strainBlue)
                        }
                        if plan.stale {
                            PillBadge(text: model.loc("Daten von gestern", "Yesterday's data"), color: Theme.yellow)
                        }
                    }

                    if let bedtime = plan.bedtimeText {
                        Label(bedtime, systemImage: "bed.double.fill")
                            .font(.footnote)
                            .foregroundStyle(Theme.sleepPurple)
                    }

                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { showReasons.toggle() }
                    } label: {
                        HStack(spacing: 4) {
                            Text(model.loc("Warum?", "Why?"))
                            Image(systemName: showReasons ? "chevron.up" : "chevron.down")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.teal)
                    }
                    .buttonStyle(.plain)

                    if showReasons {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(plan.reasons, id: \.self) { reason in
                                Label(reason, systemImage: "smallcircle.filled.circle")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            Text(model.loc("Eine Faustregel aus deinen Daten, keine medizinische Beratung. Dein Körpergefühl hat Vorrang.", "A rule of thumb from your data, not medical advice. How you feel comes first."))
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary.opacity(0.8))
                                .padding(.top, 2)
                        }
                    }
                }
            }
        }
    }

    private func color(_ level: TodayPlan.Level) -> Color {
        switch level {
        case .hard: return Theme.green
        case .moderate: return Theme.yellow
        case .easy: return Theme.orange
        case .rest: return Theme.red
        }
    }

    private func symbol(_ level: TodayPlan.Level) -> String {
        switch level {
        case .hard: return "bolt.heart.fill"
        case .moderate: return "figure.run"
        case .easy: return "figure.walk"
        case .rest: return "bed.double.fill"
        }
    }
}
