import SwiftUI

// Werte mit Normalbereich: gemeinsame Beschreibung, Balken, Diagramm und Kacheln.

enum VitalKind: String, CaseIterable, Identifiable, Hashable {
    case sleep, efficiency, deep, rem
    case restingHR, hrv, respiratory, spo2, breathing, temperature
    case recovery, strain, steps
    case weight, bodyFat, muscle, systolic

    var id: String { rawValue }

    static let sleepGroup: [VitalKind] = [.sleep, .efficiency, .deep, .rem]
    static let nightGroup: [VitalKind] = [.restingHR, .hrv, .respiratory, .spo2, .breathing, .temperature]
    static let dayGroup: [VitalKind] = [.recovery, .strain, .steps]
    static let bodyGroup: [VitalKind] = [.weight, .bodyFat, .muscle, .systolic]

    /// Werte, zwischen denen man auf der Detailseite wechselt.
    var group: [VitalKind] {
        for g in [Self.sleepGroup, Self.nightGroup, Self.dayGroup, Self.bodyGroup] where g.contains(self) { return g }
        return [self]
    }

    func title(_ lang: PulseLanguage) -> String {
        let de = lang == .de
        switch self {
        case .sleep: return de ? "Schlafdauer" : "Sleep duration"
        case .efficiency: return de ? "Schlafeffizienz" : "Sleep efficiency"
        case .deep: return de ? "Tiefschlaf" : "Deep sleep"
        case .rem: return de ? "REM-Schlaf" : "REM sleep"
        case .restingHR: return de ? "Ruhepuls" : "Resting HR"
        case .hrv: return "HRV"
        case .respiratory: return de ? "Atemfrequenz" : "Respiratory rate"
        case .spo2: return de ? "Sauerstoff" : "Blood oxygen"
        case .breathing: return de ? "Atemstörungen" : "Breathing disturbances"
        case .temperature: return de ? "Temperatur" : "Temperature"
        case .recovery: return de ? "Erholung" : "Recovery"
        case .strain: return de ? "Belastung" : "Strain"
        case .steps: return de ? "Schritte" : "Steps"
        case .weight: return de ? "Gewicht" : "Weight"
        case .bodyFat: return de ? "Körperfett" : "Body fat"
        case .muscle: return de ? "Muskelmasse" : "Muscle mass"
        case .systolic: return de ? "Blutdruck (oberer Wert)" : "Systolic pressure"
        }
    }

    var symbol: String {
        switch self {
        case .sleep: return "bed.double.fill"
        case .efficiency: return "moon.stars.fill"
        case .deep: return "moon.zzz.fill"
        case .rem: return "sparkles"
        case .restingHR: return "heart.fill"
        case .hrv: return "waveform.path.ecg"
        case .respiratory: return "lungs.fill"
        case .spo2: return "drop.fill"
        case .breathing: return "wind"
        case .temperature: return "thermometer.medium"
        case .recovery: return "battery.75percent"
        case .strain: return "flame.fill"
        case .steps: return "figure.walk"
        case .weight: return "scalemass.fill"
        case .bodyFat: return "circle.lefthalf.filled"
        case .muscle: return "dumbbell.fill"
        case .systolic: return "gauge.with.dots.needle.50percent"
        }
    }

    var color: Color {
        switch self {
        case .sleep, .efficiency, .deep, .rem: return Theme.sleepPurple
        case .restingHR, .systolic: return Theme.heartRed
        case .hrv, .recovery: return Theme.green
        case .respiratory, .spo2, .breathing: return Color(hex: 0x6FD3FF)
        case .temperature: return Theme.orange
        case .strain, .steps: return Theme.strainBlue
        case .weight: return Color(hex: 0xC9C9D2)
        case .bodyFat: return Theme.yellow
        case .muscle: return Color(hex: 0xFF7A6B)
        }
    }

    var unit: String {
        switch self {
        case .sleep, .deep, .rem: return "h"
        case .efficiency, .spo2, .recovery, .bodyFat: return "%"
        case .restingHR: return "bpm"
        case .hrv: return "ms"
        case .respiratory: return "/min"
        case .temperature: return "°C"
        case .strain: return "/ 21"
        case .steps, .breathing: return ""
        case .weight, .muscle: return "kg"
        case .systolic: return "mmHg"
        }
    }

    func text(_ value: Double) -> String {
        switch self {
        case .sleep, .deep, .rem: return Fmt.hm(value)
        case .steps: return BodyFormat.de(value, 0)
        case .restingHR, .hrv, .efficiency, .recovery, .systolic: return BodyFormat.de(value, 0)
        default: return BodyFormat.de(value, 1)
        }
    }

    func withUnit(_ value: Double) -> String { unit.isEmpty ? text(value) : "\(text(value)) \(unit)" }

    /// Kurze Erklärung, was der Wert sagt.
    func about(_ lang: PulseLanguage) -> String {
        if lang != .de { return "Your values over time, compared with a normal range. Not a diagnosis." }
        switch self {
        case .sleep: return "Erwachsene brauchen meist 7 bis 9 Stunden. Eine kurze Nacht ist kein Problem, viele hintereinander schon: Dann sinken Konzentration, Laune und Erholung."
        case .efficiency: return "Anteil der Zeit im Bett, in der du wirklich schläfst. Ab etwa 85 % gilt der Schlaf als gut."
        case .deep: return "Tiefschlaf ist für die körperliche Erholung wichtig. Die Uhr schätzt ihn nur, einzelne Nächte schwanken stark."
        case .rem: return "Im REM-Schlaf träumst du und verarbeitest den Tag. Kurze Nächte kosten vor allem REM, weil er gegen Morgen liegt."
        case .restingHR: return "Steigt der Ruhepuls mehrere Tage über deinen Bereich, stecken oft wenig Schlaf, Stress, Alkohol oder ein Infekt dahinter."
        case .hrv: return "Je höher im eigenen Vergleich, desto erholter ist dein Nervensystem. Vergleiche dich nur mit dir selbst."
        case .respiratory: return "Atemzüge pro Minute im Schlaf. Sie schwankt wenig. Ein klarer Anstieg über mehrere Nächte kann ein Infekt sein."
        case .spo2: return "Sauerstoff im Blut während der Nacht. Gesunde liegen im Mittel bei etwa 96 bis 97 %, über 60 Jahre bei etwa 95 %. Die Uhr misst ungenauer als ein Gerät am Finger."
        case .breathing: return "Kurze Störungen der Atmung, geschätzt aus kleinen Bewegungen am Handgelenk. Einzelne Nächte schwanken. Apple bewertet sie erst über 30 Tage. Bleiben sie hoch, gehört das in die Schlafmedizin. Das ersetzt kein Schlaflabor."
        case .temperature: return "Temperatur in der Nacht im Vergleich zu deinen eigenen Nächten. Fieber, Alkohol und ein warmes Zimmer heben sie."
        case .recovery: return "Wie gut du dich erholt hast, geschätzt aus HRV, Ruhepuls und Schlaf. Grün beginnt bei 67."
        case .strain: return "Wie stark Herz und Kreislauf am Tag gefordert waren, geschätzt aus dem Puls. Die Skala geht bis 21."
        case .steps: return "Mehr Schritte senken das Sterberisiko. Ab etwa 8.000 am Tag wird der zusätzliche Nutzen kleiner (Paluch 2022)."
        case .weight: return "Der grüne Bereich entspricht einem BMI von 18,5 bis 25. Wichtig ist die Richtung über Wochen, nicht der einzelne Tag."
        case .bodyFat: return "Waagen schätzen Körperfett mit schwachem Strom. Vergleiche nur Messungen mit derselben Waage zur selben Tageszeit."
        case .muscle: return "Muskelmasse laut Waage. Sie sinkt beim Abnehmen, wenn Eiweiß und Krafttraining fehlen."
        case .systolic: return "Oberer Blutdruckwert. Normal ist unter 130. Zu hoch ist er ab 140, wenn mehrere Messungen das zeigen."
        }
    }

    /// Tag-Ansicht (Nacht bzw. Tagesverlauf) gibt es nur für diese.
    var minimumBand: Double {
        switch self {
        case .restingHR: return 3
        case .hrv: return 10
        case .respiratory: return 0.8
        case .spo2: return 1.5
        case .temperature: return 0.4
        case .deep, .rem: return 15
        default: return 1
        }
    }
}

extension AppModel {
    /// Tageswerte eines Verlaufs der aktiven Person.
    func vitalSamples(_ kind: VitalKind) -> [String: Double] {
        let id: String
        switch kind {
        case .sleep: id = "sleep"
        case .efficiency: id = "sleepEfficiency"
        case .deep: id = "deep"
        case .rem: id = "rem"
        case .restingHR: id = "rhr"
        case .hrv: id = currentHRVIsSDNN ? "hrvSDNN" : "hrvRMSSD"
        case .respiratory: id = "respiration"
        case .spo2: id = "spo2"
        case .breathing: id = "breathing"
        case .temperature: id = "temperature"
        case .recovery: id = "recovery"
        case .strain: id = "strain"
        case .steps: id = "steps"
        case .weight: id = "weight"
        case .bodyFat: id = "fat"
        case .muscle: id = "muscle"
        case .systolic: id = "systolic"
        }
        guard let metric = periodMetrics.first(where: { $0.id == id }) else { return [:] }
        return Dictionary(metric.samples.map { ($0.day, $0.value) }, uniquingKeysWith: { _, new in new })
    }

    /// Normalbereich: fester Richtwert, wo es einen gibt, sonst die eigene Vorgeschichte.
    func vitalRange(_ kind: VitalKind, samples: [String: Double], before day: String? = nil) -> NormalRange? {
        switch kind {
        case .sleep: return BodyNorms.sleep(age: personAge)
        case .efficiency: return NormalRange(lower: 85, upper: nil, source: "Richtwert: ab 85 %")
        case .recovery: return NormalRange(lower: 67, upper: nil, source: "Grüner Bereich ab 67")
        case .strain: return nil
        case .steps: return NormalRange(lower: (personAge ?? 30) >= 60 ? 6000 : 8000, upper: nil, source: "Richtwert für dein Alter (Paluch 2022)")
        case .weight: return BodyNorms.weight(heightCm: personHeight)
        case .bodyFat: return BodyNorms.bodyFat(sex: activeProfile.sex, age: personAge)
        case .muscle, .breathing: return nil
        case .spo2: return BodyNorms.nightOxygen(age: personAge)
        case .systolic: return NormalRange(lower: 90, upper: 129, source: "Leitlinien: unter 130")
        case .restingHR, .hrv, .respiratory, .temperature, .deep, .rem:
            let end = day ?? samples.keys.max() ?? DayKey.today()
            guard var own = VitalHistory.personalRange(samples, before: end, minimumHalfWidth: kind.minimumBand) else { return nil }
            // Grenzen so runden, wie sie angezeigt werden – sonst gilt „50“ als außerhalb von „50–58“.
            let step = kind == .restingHR || kind == .hrv || kind == .deep || kind == .rem ? 1.0 : 0.1
            if let lower = own.lower { own.lower = max(0, ((lower / step).rounded(.down) - 0.49) * step) }
            if let upper = own.upper { own.upper = ((upper / step).rounded(.up) + 0.49) * step }
            return own
        }
    }
}

enum VitalText {
    static func state(_ state: BandState, kind: VitalKind, _ lang: PulseLanguage) -> String {
        let de = lang == .de
        switch state {
        case .inRange: return de ? "Normal" : "Normal"
        case .below:
            if kind == .sleep || kind == .steps { return de ? "Unter dem Ziel" : "Below target" }
            return de ? "Unter normal" : "Below normal"
        case .above: return de ? "Über normal" : "Above normal"
        default: return "–"
        }
    }

    static func range(_ range: NormalRange, kind: VitalKind) -> String {
        switch (range.lower, range.upper) {
        case let (lower?, upper?): return "\(kind.text(lower))–\(kind.text(upper))"
        case let (lower?, nil): return "ab \(kind.text(lower))"
        case let (nil, upper?): return "bis \(kind.text(upper))"
        default: return "–"
        }
    }

    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: Fmt.language.localeIdentifier)
        f.dateFormat = format
        return f
    }

    static func month(_ day: String, short: Bool) -> String {
        guard let date = DayKey.date(from: day) else { return "" }
        return formatter(short ? "MMMMM" : "MMM").string(from: date).replacingOccurrences(of: ".", with: "")
    }

    /// „24. Nov. – 24. Dez.“
    static func span(_ first: String, _ last: String) -> String {
        guard let a = DayKey.date(from: first), let b = DayKey.date(from: last) else { return "" }
        if first == last { return Fmt.dayTitle(last) }
        let f = formatter(Fmt.language == .de ? "d. MMM" : "MMM d")
        return "\(f.string(from: a)) – \(f.string(from: b))"
    }
}

// MARK: - Balken mit Normalbereich

/// Kleiner Maßstab: grüner Bereich, Punkt = dein Wert.
struct RangeBar: View {
    let value: Double
    let range: NormalRange
    var height: CGFloat = 6

    private var scale: (lo: Double, hi: Double) {
        let lower = range.lower ?? min(value, (range.upper ?? 1) * 0.6)
        let upper = range.upper ?? max(value, (range.lower ?? 1) * 1.25)
        let width = max(upper - lower, 1e-6)
        return (min(lower - width * 0.55, value - width * 0.1), max(upper + width * 0.55, value + width * 0.1))
    }

    var body: some View {
        let s = scale
        let inside = range.state(value) == .inRange
        GeometryReader { geo in
            let w = geo.size.width
            let x: (Double) -> CGFloat = { CGFloat(($0 - s.lo) / (s.hi - s.lo)) * w }
            let left = range.lower.map(x) ?? 0, right = range.upper.map(x) ?? w
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.10)).frame(height: height)
                Capsule().fill(Theme.green.opacity(0.55)).frame(width: max(4, right - left), height: height).offset(x: left)
                Circle()
                    .fill(inside ? Theme.green : Theme.orange)
                    .overlay(Circle().strokeBorder(Theme.card, lineWidth: 2.5))
                    .frame(width: height + 9, height: height + 9)
                    .offset(x: min(max(x(value) - (height + 9) / 2, 0), w - height - 9))
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: height + 9)
        .accessibilityHidden(true)
    }
}

// MARK: - Zeitraum-Auswahl

struct SpanPicker: View {
    @Environment(AppModel.self) private var model
    let spans: [VitalSpan]
    @Binding var selection: VitalSpan
    var tint: Color = Theme.accent

    var body: some View {
        HStack(spacing: 6) {
            ForEach(spans) { span in
                Button {
                    Haptics.select()
                    withAnimation(.snappy(duration: 0.25)) { selection = span }
                } label: {
                    Text(span.label(model.language))
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .foregroundStyle(selection == span ? Theme.onAccent : Theme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(RoundedRectangle(cornerRadius: selection == span ? 19 : 11, style: .continuous).fill(selection == span ? tint : Theme.cardElevated))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == span ? .isSelected : [])
            }
        }
    }
}

// MARK: - Diagramm mit grünem Bereich

struct RangeChart: View {
    let window: VitalWindow
    let range: NormalRange?
    let kind: VitalKind
    var height: CGFloat = 230
    @Binding var selected: String?
    @State private var drag = SidewaysDrag()

    private let labelWidth: CGFloat = 52

    var body: some View {
        let scale = VitalHistory.scale(window, range: range, floor: kind == .steps || kind == .strain ? 0 : nil)
        VStack(spacing: 6) {
            GeometryReader { geo in
                let plotWidth = geo.size.width - labelWidth
                Canvas { context, size in
                    draw(&context, size: size, scale: scale)
                }
                .contentShape(Rectangle())
                .simultaneousGesture(SpatialTapGesture().onEnded { pick($0.location.x, plotWidth) })
                .simultaneousGesture(DragGesture(minimumDistance: 10).onChanged { g in
                    if drag.accepts(g) { pick(g.location.x, plotWidth) }
                })
                .animation(.snappy, value: window.lastDay)
            }
            .frame(height: height)
            axis
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(kind.title(.de))
        .accessibilityValue(window.average.map { "Durchschnitt \(kind.withUnit($0))" } ?? "Keine Daten")
    }

    private var inset: CGFloat { 10 }

    private func xOf(_ t: Double, _ width: CGFloat) -> CGFloat { inset + CGFloat(t) * (width - 2 * inset) }

    private func pick(_ x: CGFloat, _ width: CGFloat) {
        guard let point = window.points.min(by: { abs(xOf($0.x, width) - x) < abs(xOf($1.x, width) - x) }) else { return }
        if selected != point.day {
            selected = point.day
            Haptics.select()
        }
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize, scale: ClosedRange<Double>) {
        let width = size.width - labelWidth
        func y(_ v: Double) -> CGFloat {
            let t = (v - scale.lowerBound) / (scale.upperBound - scale.lowerBound)
            return size.height - 8 - CGFloat(t) * (size.height - 16)
        }
        // Normalbereich
        if let range {
            let top = range.upper.map(y) ?? 0, bottom = range.lower.map(y) ?? size.height
            let rect = CGRect(x: 0, y: max(0, top), width: width, height: max(2, min(size.height, bottom) - max(0, top)))
            context.fill(Path(roundedRect: rect, cornerRadius: 8), with: .color(Theme.green.opacity(0.15)))
        }
        // Beschriftung rechts: Grenzen zuerst, dann Rand, ohne Überlappung.
        var used: [CGFloat] = []
        func label(_ v: Double, strong: Bool) {
            let py = y(v)
            guard py > 2, py < size.height - 2, !used.contains(where: { abs($0 - py) < 15 }) else { return }
            used.append(py)
            context.draw(Text(kind.text(v)).font(.system(size: 11, design: .rounded).monospacedDigit()).foregroundStyle(strong ? Theme.textPrimary : Theme.textTertiary),
                         at: CGPoint(x: width + 8, y: py), anchor: .leading)
        }
        if let upper = range?.upper { label(upper, strong: true) }
        if let lower = range?.lower { label(lower, strong: true) }
        if let hi = window.maximum, window.span.bucketDays == 1 { label(hi, strong: false) }
        if let lo = window.minimum, window.span.bucketDays == 1 { label(lo, strong: false) }
        if let average = window.average {
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y(average)))
            line.addLine(to: CGPoint(x: width, y: y(average)))
            context.stroke(line, with: .color(.white.opacity(0.35)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
            label(average, strong: false)
        }
        let points = window.points
        let good = range == nil ? kind.color : Theme.green
        for (a, b) in zip(points, points.dropFirst()) {
            let ax = xOf(a.x, width), bx = xOf(b.x, width), ay = y(a.value), by = y(b.value)
            for piece in VitalHistory.pieces(from: a.value, to: b.value, range: range) {
                var path = Path()
                path.move(to: CGPoint(x: ax + (bx - ax) * piece.start, y: ay + (by - ay) * piece.start))
                path.addLine(to: CGPoint(x: ax + (bx - ax) * piece.end, y: ay + (by - ay) * piece.end))
                context.stroke(path, with: .color(piece.inside ? good : Theme.orange), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }
        }
        if let selected, let p = points.first(where: { $0.day == selected }) {
            var line = Path()
            line.move(to: CGPoint(x: xOf(p.x, width), y: 0))
            line.addLine(to: CGPoint(x: xOf(p.x, width), y: size.height))
            context.stroke(line, with: .color(.white.opacity(0.5)), lineWidth: 1)
        }
        let r: CGFloat = points.count > 20 ? 3.6 : 5
        for p in points {
            let on = p.day == selected
            let radius = on ? r + 2.5 : r
            let c = CGPoint(x: xOf(p.x, width), y: y(p.value))
            let color = range.map { $0.state(p.value) == .inRange ? Theme.green : Theme.orange } ?? kind.color
            context.fill(Path(ellipseIn: CGRect(x: c.x - radius - 2.5, y: c.y - radius - 2.5, width: 2 * radius + 5, height: 2 * radius + 5)), with: .color(on ? .white : Theme.card))
            context.fill(Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: 2 * radius, height: 2 * radius)), with: .color(color))
        }
    }

    private var ticks: [(x: Double, text: String, today: Bool)] {
        let today = DayKey.today()
        let n = window.span.days
        switch window.span {
        case .day: return []
        case .week:
            return (0..<n).map { i in
                let day = DayKey.addDays(window.firstDay, i)
                return (Double(i) / Double(n - 1), Fmt.weekdayLetter(day), day == today)
            }
        case .month:
            return stride(from: 0, to: n, by: 5).map { i in
                let day = DayKey.addDays(window.firstDay, i)
                return (Double(i) / Double(n - 1), Fmt.dayNumber(day), day == today)
            }
        case .quarter, .year:
            let size = window.span.bucketDays
            let count = (n + size - 1) / size
            var out: [(Double, String, Bool)] = []
            var last = ""
            for i in 0..<count {
                let day = DayKey.addDays(window.lastDay, -(count - 1 - i) * size)
                let month = String(day.prefix(7))
                if month != last, i > 0 || window.span == .year { out.append((Double(i) / Double(count - 1), VitalText.month(day, short: window.span == .year), false)) }
                last = month
            }
            return out
        }
    }

    private var axis: some View {
        GeometryReader { geo in
            let width = geo.size.width - labelWidth
            ForEach(Array(ticks.enumerated()), id: \.offset) { _, tick in
                Text(tick.text)
                    .font(.system(size: 11, design: .rounded).weight(tick.today ? .bold : .regular))
                    .foregroundStyle(tick.today ? Theme.textPrimary : Theme.textSecondary)
                    .fixedSize()
                    .position(x: xOf(tick.x, width), y: 8)
            }
        }
        .frame(height: 16)
    }
}

/// Mini-Verlauf für Kacheln (ohne Achsen).
struct MiniTrend: View {
    let values: [Double]
    let color: Color

    var body: some View {
        Canvas { context, size in
            guard values.count > 1, let lo = values.min(), let hi = values.max() else { return }
            let span = max(hi - lo, 1e-6)
            var path = Path()
            for (i, v) in values.enumerated() {
                let p = CGPoint(x: CGFloat(i) / CGFloat(values.count - 1) * (size.width - 4) + 2, y: size.height - 3 - CGFloat((v - lo) / span) * (size.height - 6))
                if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}
