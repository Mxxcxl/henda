import SwiftUI

/// Eine Nacht als Spuren (Wach, REM, Leicht, Tief) mit Puls und HRV darunter – eine gemeinsame Zeitachse.
/// Aufziehen mit zwei Fingern vergrößert genau dort, wo die Finger liegen; Wischen verschiebt; Doppeltipp springt.
struct NightTimeline: View {
    @Environment(AppModel.self) private var model
    let night: NightDetail
    var laneHeight: CGFloat = 26
    var showsCurves = true
    var interactive = true
    /// Stelle, die von außen markiert und herangeholt wird.
    var jumpTo: Date?

    @State private var zoom = ZoomWindow(minimumLength: 0.05)
    @State private var pinchBase: ZoomWindow?
    @State private var panBase: ZoomWindow?
    @State private var selected: Date?
    @State private var width: CGFloat = 1

    static let lanes: [SleepStage] = [.awake, .rem, .light, .deep]

    private var start: Date { night.session.start }
    private var total: Double { max(600, night.session.end.timeIntervalSince(night.session.start)) }

    /// Anteil 0…1 der ganzen Nacht.
    private func part(_ date: Date) -> Double { date.timeIntervalSince(start) / total }
    private func x(_ date: Date, _ w: CGFloat) -> CGFloat { CGFloat(zoom.visible(part(date))) * w }
    private func date(at visible: Double) -> Date { start.addingTimeInterval(zoom.position(Stats.clamp(visible, 0, 1)) * total) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if interactive { readout }
            plots
                .background(GeometryReader { geo in
                    Color.clear.onAppear { width = max(1, geo.size.width) }.onChange(of: geo.size.width) { _, w in width = max(1, w) }
                })
                .contentShape(Rectangle())
                .modifier(NightGestures(enabled: interactive, zoom: $zoom, pinchBase: $pinchBase, panBase: $panBase, width: width) { point in
                    selected = date(at: Double(point / width))
                })
            timeAxis
            if interactive { tools }
        }
        .onChange(of: jumpTo) { _, target in
            guard let target else { return }
            withAnimation(.snappy) {
                selected = target
                zoom.reset()
                zoom.zoom(by: 4, anchor: part(target))
            }
        }
        .onChange(of: night.session.id) { _, _ in
            zoom.reset()
            selected = nil
        }
    }

    private var plots: some View {
        VStack(alignment: .leading, spacing: 8) {
            if night.hasStages {
                lanes
            } else {
                Text(model.loc("Keine Schlafphasen für diese Nacht.", "No sleep stages for this night.")).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            if showsCurves && night.heartRate.count > 3 {
                curve(title: model.loc("Puls", "Heart rate"), unit: "bpm", color: Theme.heartRed, points: night.heartRate.map { ($0.t, $0.bpm) }, low: night.minHR)
                    .frame(height: laneHeight * 3.4)
                    .padding(.top, 6)
            }
            if showsCurves && night.hrv.count > 2 {
                curve(title: "HRV", unit: "ms", color: Theme.green, points: night.hrv.map { ($0.t, $0.v) }, low: nil)
                    .frame(height: laneHeight * 2.6)
            }
        }
    }

    // MARK: Spuren

    private var lanes: some View {
        let rowGap: CGFloat = 20
        let row = laneHeight + rowGap
        let spans = night.hypnogram.filter { $0.stage != .unknown }
        return Canvas { context, size in
            for (index, stage) in Self.lanes.enumerated() {
                let top = CGFloat(index) * row + rowGap
                let minutes = stage == .awake ? spans.filter { $0.stage == .awake }.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) / 60 } : night.stageMinutes[stage] ?? 0
                context.draw(Text("\(Theme.stageName(stage)) ").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(Theme.textPrimary)
                             + Text("· \(Self.duration(minutes))").font(.system(size: 12, design: .rounded)).foregroundStyle(Theme.textSecondary),
                             at: CGPoint(x: 0, y: top - 10), anchor: .leading)
                context.fill(Path(roundedRect: CGRect(x: 0, y: top, width: size.width, height: laneHeight), cornerRadius: laneHeight / 2), with: .color(.white.opacity(0.07)))
            }
            // Verbindungen zwischen aufeinanderfolgenden Phasen
            for (a, b) in zip(spans, spans.dropFirst()) where a.stage != b.stage {
                guard let ia = Self.lanes.firstIndex(of: a.stage), let ib = Self.lanes.firstIndex(of: b.stage), b.start.timeIntervalSince(a.end) < 300 else { continue }
                let px = x(b.start, size.width)
                guard px > 0, px < size.width else { continue }
                let upper = min(ia, ib), lower = max(ia, ib)
                let y1 = CGFloat(upper) * row + rowGap + laneHeight, y2 = CGFloat(lower) * row + rowGap
                var path = Path()
                // Unter den Beschriftungen links bleibt die Linie unterbrochen.
                var from = y1
                if px < 128 {
                    for r in (upper + 1)...lower {
                        let label = CGFloat(r) * row
                        path.move(to: CGPoint(x: px, y: from))
                        path.addLine(to: CGPoint(x: px, y: label + 1))
                        from = label + rowGap - 1
                    }
                }
                path.move(to: CGPoint(x: px, y: from))
                path.addLine(to: CGPoint(x: px, y: y2))
                context.stroke(path, with: .linearGradient(Gradient(colors: [Theme.stageColor(Self.lanes[upper]).opacity(0.75), Theme.stageColor(Self.lanes[lower]).opacity(0.75)]),
                                                           startPoint: CGPoint(x: px, y: y1), endPoint: CGPoint(x: px, y: y2)), lineWidth: 1.5)
            }
            for span in spans {
                guard let index = Self.lanes.firstIndex(of: span.stage) else { continue }
                let x1 = x(span.start, size.width), x2 = x(span.end, size.width)
                guard x2 > 0, x1 < size.width else { continue }
                let rect = CGRect(x: x1, y: CGFloat(index) * row + rowGap, width: max(2.5, x2 - x1), height: laneHeight)
                context.fill(Path(roundedRect: rect, cornerRadius: min(8, rect.width / 2.4)), with: .color(Theme.stageColor(span.stage)))
            }
            marker(&context, size)
        }
        .frame(height: CGFloat(Self.lanes.count) * row)
        .clipShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.loc("Schlafphasen", "Sleep stages"))
        .accessibilityValue(Self.lanes.map { "\(Theme.stageName($0)) \(Self.duration(night.stageMinutes[$0] ?? 0))" }.joined(separator: ", "))
    }

    static func duration(_ minutes: Double) -> String {
        let m = Int(minutes.rounded())
        return m < 60 ? "\(m) min" : "\(m / 60) h \(m % 60) min"
    }

    private func marker(_ context: inout GraphicsContext, _ size: CGSize) {
        guard let selected else { return }
        let px = x(selected, size.width)
        guard px >= 0, px <= size.width else { return }
        context.fill(Path(CGRect(x: px - 0.75, y: 0, width: 1.5, height: size.height)), with: .color(.white.opacity(0.8)))
    }

    // MARK: Kurven

    private func curve(title: String, unit: String, color: Color, points: [(Date, Double)], low: Double?) -> some View {
        let values = points.map(\.1)
        let lo = (values.min() ?? 40) - 2, hi = (values.max() ?? 100) + 2
        return Canvas { context, size in
            let top: CGFloat = 18
            func y(_ v: Double) -> CGFloat { size.height - 4 - CGFloat((v - lo) / (hi - lo)) * (size.height - top - 8) }
            var line = Path()
            var fill = Path()
            var started = false
            var lastX: CGFloat = 0
            for (t, v) in points {
                let p = CGPoint(x: x(t, size.width), y: y(v))
                if p.x < -40 || p.x > size.width + 40 { continue }
                if started { line.addLine(to: p); fill.addLine(to: p) } else {
                    line.move(to: p)
                    fill.move(to: CGPoint(x: p.x, y: size.height))
                    fill.addLine(to: p)
                    started = true
                }
                lastX = p.x
            }
            guard started else { return }
            fill.addLine(to: CGPoint(x: lastX, y: size.height))
            fill.closeSubpath()
            context.fill(fill, with: .linearGradient(Gradient(colors: [color.opacity(0.28), color.opacity(0)]), startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            context.draw(Text("\(title) ").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(Theme.textPrimary)
                         + Text("· \(BodyFormat.de(values.min(), 0))–\(BodyFormat.de(values.max(), 0)) \(unit)").font(.system(size: 12, design: .rounded)).foregroundStyle(Theme.textSecondary),
                         at: CGPoint(x: 0, y: 8), anchor: .leading)
            if let low {
                var dash = Path()
                dash.move(to: CGPoint(x: 0, y: y(low)))
                dash.addLine(to: CGPoint(x: size.width, y: y(low)))
                context.stroke(dash, with: .color(.white.opacity(0.25)), style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
            }
            marker(&context, size)
        }
        .clipShape(Rectangle())
        .accessibilityHidden(true)
    }

    // MARK: Achse, Ablesen, Knöpfe

    private var timeAxis: some View {
        HStack {
            Text(Fmt.clock(date(at: 0)))
            Spacer()
            Text(Fmt.clock(date(at: 0.5)))
            Spacer()
            Text(Fmt.clock(date(at: 1)))
        }
        .font(.system(.caption, design: .rounded).monospacedDigit())
        .foregroundStyle(Theme.textSecondary)
    }

    private var readout: some View {
        let t = selected
        let stage = t.flatMap { time in night.hypnogram.first { $0.start <= time && time < $0.end }?.stage }
        let hr = t.flatMap { time in night.heartRate.min { abs($0.t.timeIntervalSince(time)) < abs($1.t.timeIntervalSince(time)) } }
        let near = hr.flatMap { h in abs(h.t.timeIntervalSince(t ?? h.t)) <= 240 ? h.bpm : nil }
        return HStack(spacing: 16) {
            if let t {
                Text(Fmt.clock(t)).font(.system(.title3, design: .rounded).weight(.bold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
                if let stage, stage != .unknown {
                    HStack(spacing: 5) {
                        Circle().fill(Theme.stageColor(stage)).frame(width: 9, height: 9)
                        Text(Theme.stageName(stage)).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                    }
                }
                if let near {
                    Label("\(BodyFormat.de(near, 0)) bpm", systemImage: "heart.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.heartRed)
                }
            } else {
                Text(model.loc("Tippen zeigt Uhrzeit und Phase. Zwei Finger vergrößern.", "Tap for time and stage. Pinch to zoom."))
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 26)
    }

    private var tools: some View {
        HStack(spacing: 8) {
            toolButton("minus.magnifyingglass", model.loc("Kleiner", "Zoom out"), enabled: zoom.isZoomed) { zoom.zoom(by: 0.5, anchor: 0.5) }
            toolButton("plus.magnifyingglass", model.loc("Größer", "Zoom in"), enabled: zoom.length > 0.06) {
                zoom.zoom(by: 2, anchor: selected.map { Stats.clamp(zoom.visible(part($0)), 0, 1) } ?? 0.5)
            }
            if zoom.isZoomed {
                Button { withAnimation(.snappy) { zoom.reset() } } label: { Text(model.loc("Ganze Nacht", "Whole night")) }
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 14)
                    .frame(height: 38)
                    .background(Capsule().fill(Theme.cardElevated))
                    .buttonStyle(.plain)
                    .transition(.opacity)
            }
            Spacer()
            if zoom.isZoomed {
                Text("\(Fmt.hm(zoom.length * total / 60)) h").font(.caption.monospacedDigit()).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func toolButton(_ symbol: String, _ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.select()
            withAnimation(.snappy) { action() }
        } label: {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(enabled ? Theme.textPrimary : Theme.textTertiary.opacity(0.5))
                .frame(width: 44, height: 38)
                .background(Capsule().fill(Theme.cardElevated))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// Gesten getrennt vom Zeichnen, damit sich beim Zoomen nie die Ansicht unter den Fingern austauscht.
private struct NightGestures: ViewModifier {
    let enabled: Bool
    @Binding var zoom: ZoomWindow
    @Binding var pinchBase: ZoomWindow?
    @Binding var panBase: ZoomWindow?
    let width: CGFloat
    let onPick: (CGFloat) -> Void
    @State private var drag = SidewaysDrag()

    func body(content: Content) -> some View {
        if enabled {
            content
                .gesture(SpatialTapGesture(count: 2).onEnded { g in
                    Haptics.tap()
                    withAnimation(.snappy) {
                        if zoom.isZoomed { zoom.reset() } else { zoom.zoom(by: 3, anchor: Double(g.location.x / width)) }
                    }
                })
                .simultaneousGesture(SpatialTapGesture().onEnded { onPick($0.location.x) })
                .simultaneousGesture(MagnifyGesture(minimumScaleDelta: 0.01)
                    .onChanged { g in
                        let base = pinchBase ?? zoom
                        if pinchBase == nil { pinchBase = base }
                        var next = base
                        next.zoom(by: Double(g.magnification), anchor: Double(g.startAnchor.x))
                        zoom = next
                    }
                    .onEnded { _ in
                        pinchBase = nil
                        panBase = nil
                    })
                .simultaneousGesture(DragGesture(minimumDistance: 10)
                    .onChanged { g in
                        guard drag.accepts(g), pinchBase == nil else { return }
                        if zoom.isZoomed {
                            let base = panBase ?? zoom
                            if panBase == nil { panBase = base }
                            var next = base
                            next.pan(by: Double(-g.translation.width / width))
                            zoom = next
                        } else {
                            onPick(g.location.x)
                        }
                    }
                    .onEnded { _ in panBase = nil })
        } else {
            content
        }
    }
}
