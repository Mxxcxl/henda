import SwiftUI

/// Verlauf eines Werts: Zeitraum, Durchschnitt, Normalbereich, Tage im Bereich, Trend, Wochentage, Liste.
struct VitalDetailView: View {
    @State var kind: VitalKind

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VitalHistoryContent(kind: $kind, kinds: kind.group)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
            }
        }
        .navigationTitle(kind.title(Fmt.language))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct VitalHistoryContent: View {
    @Environment(AppModel.self) private var model
    @Binding var kind: VitalKind
    let kinds: [VitalKind]
    /// Von außen gesteuert (Schlafseite) oder eigener Zeitraum.
    var span: Binding<VitalSpan>?
    @State private var ownSpan: VitalSpan = .month
    @State private var offset = 0
    @State private var selected: String?
    @State private var showBig = false

    private var activeSpan: VitalSpan { span?.wrappedValue ?? ownSpan }

    var body: some View {
        let samples = model.vitalSamples(kind)
        let range = model.vitalRange(kind, samples: samples)
        let window = VitalHistory.window(samples, span: activeSpan, offset: offset, today: model.lastShownDay(samples), range: range)
        VStack(alignment: .leading, spacing: 18) {
            if span == nil {
                SpanPicker(spans: [.week, .month, .quarter, .year], selection: $ownSpan, tint: kind.color)
            }
            HStack {
                Text(VitalText.span(window.firstDay, window.lastDay))
                    .font(.system(.headline, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                stepButton("chevron.left", enabled: samples.keys.contains { $0 < window.firstDay }) { offset += 1 }
                stepButton("chevron.right", enabled: offset > 0) { offset -= 1 }
            }
            headline(window, range: range)
            if window.points.isEmpty {
                EmptyDataHint(text: samples.isEmpty ? model.loc("Noch keine Werte für \(kind.title(.de)).", "No values yet.") : model.loc("In diesem Zeitraum gibt es keine Werte.", "No values in this period."))
            } else {
                RangeChart(window: window, range: range, kind: kind, selected: $selected)
                legend(range)
            }
            if kinds.count > 1 { chips }
            if !window.points.isEmpty {
                trendCard(samples, range: range)
                if kind.group != VitalKind.bodyGroup { weekdayCard(samples, range: range) }
                listCard(samples, window: window, range: range)
            }
            aboutCard(range)
        }
        .onChange(of: activeSpan) { _, _ in
            offset = 0
            selected = nil
        }
        .onChange(of: kind) { _, _ in selected = nil }
        .fullScreenCover(isPresented: $showBig) {
            ExpandedPanel(title: kind.title(model.language), subtitle: VitalText.span(window.firstDay, window.lastDay)) {
                headline(window, range: range, big: true)
                RangeChart(window: window, range: range, kind: kind, height: 470, selected: $selected)
                legend(range)
            }
            .environment(model)
        }
        .task {
            guard model.expandOnOpen else { return }
            model.expandOnOpen = false
            try? await Task.sleep(nanoseconds: 700_000_000)
            showBig = true
        }
    }

    private func stepButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.select()
            withAnimation(.snappy) { action() }
            selected = nil
        } label: {
            Image(systemName: symbol)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(enabled ? Theme.textPrimary : Theme.textTertiary.opacity(0.5))
                .frame(width: 40, height: 40)
                .background(Circle().fill(Theme.cardElevated))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(symbol == "chevron.left" ? model.loc("Früher", "Earlier") : model.loc("Später", "Later"))
    }

    private func headline(_ window: VitalWindow, range: NormalRange?, big: Bool = false) -> some View {
        let point = window.points.first { $0.day == selected }
        let value = point?.value ?? window.average
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(value.map { kind.text($0) } ?? "–")
                        .font(.system(size: 46, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Theme.textPrimary)
                        .contentTransition(.numericText())
                    Text(kind.unit)
                        .font(.system(.title3, design: .rounded).weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                }
                Text(point.map { $0.firstDay == $0.day ? Fmt.dayLong($0.day) : VitalText.span($0.firstDay, $0.day) } ?? model.loc("Durchschnitt pro Tag", "Average per day"))
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                if let range, window.measuredDays > 0 {
                    Text(model.loc("An \(window.daysInRange) von \(window.measuredDays) Tagen im grünen Bereich", "In range on \(window.daysInRange) of \(window.measuredDays) days") + " (\(VitalText.range(range, kind: kind)))")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 10) {
                if let value, let range {
                    let state = range.state(value)
                    PillBadge(text: VitalText.state(state, kind: kind, model.language), color: Theme.bandColor(state))
                }
                if !big && !window.points.isEmpty { ExpandButton { showBig = true } }
            }
        }
        .animation(.snappy(duration: 0.2), value: selected)
    }

    private func legend(_ range: NormalRange?) -> some View {
        HStack(spacing: 14) {
            if range != nil {
                legendItem(Theme.green.opacity(0.35), model.loc("Normalbereich", "Normal range"), square: true)
                legendItem(Theme.green, model.loc("drin", "inside"))
                legendItem(Theme.orange, model.loc("außerhalb", "outside"))
            }
            HStack(spacing: 5) {
                Text("- -").font(.caption2.weight(.bold)).foregroundStyle(Theme.textSecondary)
                Text(model.loc("Schnitt", "Average")).font(.caption2).foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
        }
    }

    private func legendItem(_ color: Color, _ text: String, square: Bool = false) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: square ? 2 : 5).fill(color).frame(width: square ? 14 : 9, height: 9)
            Text(text).font(.caption2).foregroundStyle(Theme.textSecondary)
        }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(kinds) { k in
                    Button {
                        Haptics.select()
                        withAnimation(.snappy) { kind = k }
                    } label: {
                        Label(k.title(model.language), systemImage: k.symbol)
                            .font(.system(.subheadline, design: .rounded).weight(.semibold))
                            .foregroundStyle(k == kind ? Theme.onAccent : Theme.textPrimary)
                            .padding(.horizontal, 14)
                            .frame(height: 38)
                            .background(Capsule().fill(k == kind ? k.color : Theme.cardElevated))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollClipDisabled()
    }

    private func trendCard(_ samples: [String: Double], range: NormalRange?) -> some View {
        let last = samples.keys.max() ?? DayKey.today()
        let trends = [3, 7, 30].compactMap { VitalHistory.trend(samples, days: $0, until: last) }
        return Group {
            if !trends.isEmpty {
                SectionCard(model.loc("Trend", "Trend")) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(trends, id: \.days) { t in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(model.loc("\(t.days) Tage", "\(t.days) days")).font(.caption).foregroundStyle(Theme.textSecondary)
                                HStack(spacing: 4) {
                                    Image(systemName: abs(t.delta) < 0.02 * max(abs(t.before), 0.1) ? "arrow.right" : t.delta > 0 ? "arrow.up.right" : "arrow.down.right")
                                        .font(.caption.weight(.bold))
                                    Text((t.delta >= 0 ? "+" : "−") + kind.text(abs(t.delta)))
                                        .font(.system(.title3, design: .rounded).weight(.bold).monospacedDigit())
                                }
                                .foregroundStyle(Theme.textPrimary)
                                Text("\(kind.text(t.before)) → \(kind.text(t.recent))").font(.caption2.monospacedDigit()).foregroundStyle(Theme.textTertiary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
    }

    private func weekdayCard(_ samples: [String: Double], range: NormalRange?) -> some View {
        let values = VitalHistory.weekdays(samples)
        let known = values.compactMap { $0 }
        let hi = max(known.max() ?? 1, range?.lower ?? 0) * 1.05
        let lo = kind == .sleep || kind == .steps || kind == .strain || kind == .deep || kind == .rem ? 0 : (known.min() ?? 0) - max(1, ((known.max() ?? 1) - (known.min() ?? 0)) * 0.6)
        let names = model.language == .de ? ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"] : ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
        return Group {
            if known.count >= 5 {
                SectionCard(model.loc("Typische Woche", "Typical week")) {
                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(0..<7, id: \.self) { i in
                            VStack(spacing: 6) {
                                Text(values[i].map { kind.text($0) } ?? "–")
                                    .font(.system(size: 10, design: .rounded).monospacedDigit())
                                    .foregroundStyle(Theme.textSecondary)
                                    .minimumScaleFactor(0.7)
                                    .lineLimit(1)
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(values[i].map { v in range.map { $0.state(v) == .inRange ? Theme.green : Theme.orange } ?? kind.color } ?? Theme.stroke)
                                    .frame(height: values[i].map { max(6, CGFloat(($0 - lo) / max(hi - lo, 1e-6)) * 84) } ?? 6)
                                Text(names[i]).font(.caption2.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: 124, alignment: .bottom)
                }
            }
        }
    }

    private func listCard(_ samples: [String: Double], window: VitalWindow, range: NormalRange?) -> some View {
        let rows = Array(window.points.reversed().prefix(window.span == .week ? 7 : window.span == .month ? 10 : 13))
        return SectionCard(window.span.bucketDays == 1 ? model.loc("Tage", "Days") : window.span == .quarter ? model.loc("Wochendurchschnitt", "Weekly average") : model.loc("Monatsdurchschnitt", "Monthly average")) {
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, p in
                    let state = range?.state(p.value)
                    Button {
                        Haptics.select()
                        selected = selected == p.day ? nil : p.day
                    } label: {
                        HStack(spacing: 10) {
                            Circle().fill(state.map { Theme.bandColor($0) } ?? kind.color).frame(width: 8, height: 8)
                            Text(p.firstDay == p.day ? Fmt.dayTitle(p.day) : VitalText.span(p.firstDay, p.day))
                                .font(.subheadline)
                                .foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Text(kind.withUnit(p.value))
                                .font(.system(.body, design: .rounded).weight(.semibold).monospacedDigit())
                                .foregroundStyle(Theme.textPrimary)
                            if state == .inRange { Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(Theme.green) }
                        }
                        .padding(.vertical, 11)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if index < rows.count - 1 { Divider().overlay(Theme.stroke) }
                }
            }
        }
    }

    private func aboutCard(_ range: NormalRange?) -> some View {
        SectionCard(model.loc("Was das heißt", "What it means")) {
            VStack(alignment: .leading, spacing: 8) {
                Text(kind.about(model.language)).font(.subheadline).foregroundStyle(Theme.textPrimary)
                if let range {
                    Text(model.loc("Normalbereich \(VitalText.range(range, kind: kind)) \(kind.unit): \(range.source).", "Normal range \(VitalText.range(range, kind: kind)) \(kind.unit)."))
                        .font(.caption).foregroundStyle(Theme.textSecondary)
                } else if VitalKind.nightGroup.contains(kind), kind != .breathing {
                    Text(model.loc("Dein eigener Bereich erscheint nach 5 Messtagen.", "Your own range appears after 5 measured days.")).font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }
}
