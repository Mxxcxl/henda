import ActivityKit
import SwiftUI
import WidgetKit

/// Live-Aktivität: Puls in Echtzeit auf dem Sperrbildschirm und in der
/// Dynamic Island, solange der Sensor verbunden ist oder eine Sitzung läuft.
struct LiveHeartActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LiveHeartAttributes.self) { context in
            LiveHeartLockScreenView(context: context)
                .activityBackgroundTint(Color(red: 0.027, green: 0.027, blue: 0.031))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let state = context.state
            let shown = !context.isStale && state.connected
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Image(systemName: "heart.fill").foregroundStyle(.red)
                        Text(shown ? "\(state.bpm)" : "–")
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .contentTransition(.numericText())
                        Text("bpm").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(state.zoneLabel)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(liveZoneColor(state.zone))
                        if let stress = state.stress {
                            Text(stressText(stress, context.attributes.language))
                                .font(.caption2)
                                .foregroundStyle(liveStressColor(stress))
                        }
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(context.attributes.title)
                        Spacer()
                        Text(context.attributes.startedAt, style: .timer)
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 70)
                        if state.kcal > 0 {
                            Text("· \(state.kcal) kcal")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            } compactLeading: {
                Image(systemName: "heart.fill").foregroundStyle(.red)
            } compactTrailing: {
                Text(shown ? "\(state.bpm)" : "–")
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .foregroundStyle(liveZoneColor(state.zone))
                    .contentTransition(.numericText())
            } minimal: {
                Text(shown ? "\(state.bpm)" : "–")
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .foregroundStyle(.red)
            }
        }
    }
}

private struct LiveHeartLockScreenView: View {
    let context: ActivityViewContext<LiveHeartAttributes>

    var body: some View {
        let state = context.state
        let de = context.attributes.language == "de"
        let shown = !context.isStale && state.connected
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(.red)
                    Text(shown ? "\(state.bpm)" : "–")
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                    Text("bpm")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(shown ? state.zoneLabel : (de ? "Kein Signal" : "No signal"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(shown ? liveZoneColor(state.zone) : .yellow)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text(context.attributes.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                Text(context.attributes.startedAt, style: .timer)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
                if let stress = state.stress {
                    Text(stressText(stress, context.attributes.language))
                        .font(.caption2)
                        .foregroundStyle(liveStressColor(stress))
                }
                if state.kcal > 0 {
                    Text("\(state.kcal) kcal · \(de ? "Belastung" : "Strain") \(String(format: "%.1f", state.strain))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
    }
}

private func liveZoneColor(_ zone: Int) -> Color {
    switch zone {
    case ..<0: return Color(white: 0.6)
    case 0, 1: return Color(red: 0.21, green: 0.82, blue: 0.73)
    case 2: return Color(red: 0.18, green: 0.84, blue: 0.45)
    case 3: return Color(red: 0.96, green: 0.77, blue: 0.26)
    case 4: return Color(red: 1.0, green: 0.62, blue: 0.29)
    default: return Color(red: 0.94, green: 0.33, blue: 0.31)
    }
}

private func liveStressColor(_ value: Double) -> Color {
    if value < 1 { return Color(red: 0.18, green: 0.84, blue: 0.45) }
    if value < 2 { return Color(red: 0.96, green: 0.77, blue: 0.26) }
    return Color(red: 0.94, green: 0.33, blue: 0.31)
}

private func stressText(_ value: Double, _ language: String) -> String {
    let number = String(format: "%.1f", value)
    return language == "de" ? "Stress \(number.replacingOccurrences(of: ".", with: ","))" : "Stress \(number)"
}
