import SwiftUI

/// Serien und Abzeichen – kleine Belohnungen für Gewohnheiten, die messbar helfen.
struct AchievementsView: View {
    @Environment(AppModel.self) private var model
    @State private var selected: String?

    var body: some View {
        let streaks = model.streaks
        let badges = model.badges
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    header(badges)
                    SectionCard(model.loc("Serien", "Streaks")) {
                        VStack(spacing: 12) {
                            ForEach(Array(streaks.enumerated()), id: \.element.id) { index, s in
                                streakRow(s).appear(delay: Double(index) * 0.05)
                            }
                            Text(model.loc("Eine Serie zählt bis gestern weiter, solange heute noch nichts eingetragen ist.",
                                           "A streak keeps counting through yesterday until today is logged."))
                                .font(.caption2)
                                .foregroundStyle(Theme.textTertiary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    SectionCard(model.loc("Abzeichen", "Badges")) {
                        VStack(spacing: 12) {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12)], spacing: 14) {
                                ForEach(Array(badges.enumerated()), id: \.element.id) { index, b in
                                    Button {
                                        Haptics.select()
                                        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { selected = selected == b.id ? nil : b.id }
                                    } label: { badgeTile(b, isSelected: selected == b.id) }
                                        .buttonStyle(PressableStyle())
                                        .appear(delay: Double(index) * 0.04)
                                }
                            }
                            if let id = selected, let b = badges.first(where: { $0.id == id }) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(b.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                                    Text(b.detail).font(.caption).foregroundStyle(Theme.textSecondary)
                                    if !b.unlocked {
                                        Text(model.loc("Fortschritt \(Int((b.progress * 100).rounded())) %", "Progress \(Int((b.progress * 100).rounded())) %"))
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(Theme.textTertiary)
                                    }
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.05)))
                                .transition(.opacity.combined(with: .move(edge: .top)))
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
        }
        .navigationTitle(model.loc("Erfolge", "Achievements"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { model.checkNewBadges() }
    }

    private func header(_ badges: [Badge]) -> some View {
        let unlocked = badges.filter(\.unlocked).count
        return SectionCard {
            VStack(spacing: 10) {
                RingGauge(progress: badges.isEmpty ? 0 : Double(unlocked) / Double(badges.count), color: Theme.textPrimary, lineWidth: 12) {
                    VStack(spacing: 0) {
                        CountUpText(value: Double(unlocked), font: .system(size: 44, weight: .bold, design: .rounded))
                        Text(model.loc("von \(badges.count)", "of \(badges.count)"))
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .frame(width: 150, height: 150)
                Text(model.loc("Abzeichen freigeschaltet", "badges unlocked"))
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func streakRow(_ s: Streak) -> some View {
        HStack(spacing: 14) {
            Image(systemName: s.symbol)
                .font(.title3)
                .foregroundStyle(s.current > 0 ? Theme.onAccent : Theme.textSecondary)
                .frame(width: 44, height: 44)
                .background(Circle().fill(s.current > 0 ? Theme.accent : Color.white.opacity(0.06)))
                .shadow(color: .white.opacity(s.current >= 3 ? 0.35 : 0), radius: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(s.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                Text(model.loc("Rekord: \(s.best) \(Self.unit(s.unit, s.best))", "Best: \(s.best) \(Self.unit(s.unit, s.best))"))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                if s.current >= 3 {
                    Image(systemName: "flame.fill")
                        .foregroundStyle(Theme.orange)
                        .symbolEffect(.bounce, options: .repeating.speed(0.5))
                }
                Text("\(s.current)")
                    .font(.system(.title2, design: .rounded).weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.textPrimary)
                Text(Self.unit(s.unit, s.current)).font(.caption2).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    /// „1 Tage“ → „1 Tag“.
    static func unit(_ plural: String, _ n: Int) -> String {
        guard n == 1 else { return plural }
        switch plural {
        case "Tage": return "Tag"
        case "Nächte": return "Nacht"
        case "days": return "day"
        case "nights": return "night"
        default: return plural
        }
    }

    private func badgeTile(_ b: Badge, isSelected: Bool) -> some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.08), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: b.unlocked ? 1 : max(0.02, b.progress))
                    .stroke(Color.white.opacity(b.unlocked ? 1 : 0.5), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: b.symbol)
                    .font(.title2)
                    .foregroundStyle(b.unlocked ? Theme.textPrimary : Theme.textTertiary)
                    .symbolEffect(.bounce, value: isSelected)
            }
            .frame(width: 64, height: 64)
            .shadow(color: .white.opacity(b.unlocked ? 0.3 : 0), radius: 12)
            Text(b.title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(b.unlocked ? Theme.textPrimary : Theme.textSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(height: 30, alignment: .top)
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(isSelected ? 0.08 : 0)))
    }
}
