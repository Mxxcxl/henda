import SwiftUI

/// Seite „Körperfigur“: drehbar, vergrößerbar, alles antippbar – Befunde, Muskeln, Fett und Aufbau.
struct BodyFigureView: View {
    @Environment(AppModel.self) private var model
    @State private var mode: FigureMode = .befunde
    @State private var selected: String?
    @State private var scanID: String?
    @State private var controller = FigureController.detail

    private var scans: [BodyScan] { model.bodyFile.scans.filter { mode.needsZones ? $0.hasZones : true } }
    private var scan: BodyScan? { mode == .befunde ? nil : scans.first { $0.id == scanID } ?? scans.last }

    var body: some View {
        let map = model.bodyMap
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    stage(map)
                    panel(map)
                    Text(mode == .befunde
                         ? model.loc("Übersicht aus den eingetragenen Werten. Keine Diagnose, ersetzt keinen Arzt. Organe vereinfacht gezeichnet.", "Overview from the entered values. Not a diagnosis.")
                         : model.loc("Körperwaagen schätzen mit schwachem Strom. Vergleiche nur Messungen gleicher Art. Die Figur ist ein Modell, nicht dein Körper.", "Scales estimate using a weak current. Compare only like with like."))
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .screenshotScroll()
        }
        .navigationTitle(model.loc("Körperfigur", "Body figure"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if let wanted = model.openFigureMode {
                mode = wanted
                selected = model.openFigureZone
                model.openFigureMode = nil
                model.openFigureZone = nil
            }
        }
        .onChange(of: mode) { _, _ in selected = nil }
    }

    private func stage(_ map: BodyMap) -> some View {
        VStack(spacing: 10) {
            FigureModePicker(mode: $mode)
            ZStack(alignment: .bottomTrailing) {
                Figure3DView(controller: controller,
                             state: FigureState.json(map: map, scan: scan, mode: mode, selected: selected, sex: model.activeProfile.sex, pulse: model.figurePulse)) { id in
                    Haptics.tap()
                    withAnimation(.snappy) { selected = id }
                }
                .frame(height: 500)
                tools
            }
            Text(model.loc("Antippen zeigt mehr. Zur Seite wischen dreht, zwei Finger vergrößern und verschieben.", "Tap for details. Swipe sideways to turn, two fingers to zoom and move."))
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
                .multilineTextAlignment(.center)
            if mode != .befunde, scans.count > 1 { dates }
            if let scan, mode != .befunde {
                Text("\(Fmt.dayLong(scan.date)) · \(scan.source ?? model.loc("Waage", "Scale")) · " + (scan.hasZones ? model.loc("mit Armen und Beinen", "with arms and legs") : model.loc("einfache Messung", "simple measurement")))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            if mode == .befunde { statusKey }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(FigureBackdrop.gradient))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 1))
    }

    private var tools: some View {
        VStack(spacing: 8) {
            tool("arrow.triangle.2.circlepath", model.loc("Umdrehen", "Turn around")) { controller.flip() }
            tool("plus", model.loc("Größer", "Zoom in")) { controller.zoom(by: 1.6) }
            tool("minus", model.loc("Kleiner", "Zoom out")) { controller.zoom(by: 1 / 1.6) }
            if controller.zoomed || selected != nil {
                tool("arrow.down.right.and.arrow.up.left", model.loc("Ganz zeigen", "Show all")) {
                    withAnimation(.snappy) { selected = nil }
                    controller.reset()
                }
            }
        }
    }

    private func tool(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.select()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 42, height: 42)
                .background(Circle().fill(.ultraThinMaterial))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }

    private var dates: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(scans) { s in
                        let on = s.id == scan?.id
                        Button {
                            Haptics.select()
                            withAnimation(.snappy) { scanID = s.id }
                        } label: {
                            Text(Fmt.dayShort(s.date)).font(.system(.footnote, design: .rounded).weight(.semibold))
                                .foregroundStyle(on ? Theme.onAccent : Theme.textPrimary)
                                .padding(.horizontal, 12).frame(height: 32)
                                .background(Capsule().fill(on ? Theme.accent : Theme.cardElevated))
                        }
                        .buttonStyle(.plain)
                        .id(s.id)
                    }
                }
            }
            .onAppear { if let id = scan?.id { proxy.scrollTo(id, anchor: .center) } }
        }
    }

    private var statusKey: some View {
        HStack(spacing: 12) {
            ForEach([FindingStatus.alert, .open, .watch, .ok, .none], id: \.self) { s in
                HStack(spacing: 4) {
                    Circle().fill(Color(figureHex: s.hex)).frame(width: 8, height: 8)
                    Text(s.label).font(.system(size: 11)).foregroundStyle(Theme.textSecondary).lineLimit(1)
                }
            }
        }
        .minimumScaleFactor(0.8)
    }

    // MARK: Text zur Auswahl

    @ViewBuilder
    private func panel(_ map: BodyMap) -> some View {
        switch mode {
        case .befunde:
            if let region = selected.flatMap(BodyRegion.init(rawValue:)), let item = map.region(region) {
                RegionPanel(map: map, item: item) { next in withAnimation(.snappy) { selected = next?.rawValue } }
            } else {
                regionList(map)
            }
        case .muskeln, .fett:
            if let scan { ZonePanel(scan: scan, earlier: scans.last { $0.date < scan.date }, fat: mode == .fett, selected: $selected) } else { noScan(zones: true) }
        case .aufbau:
            if let scan { LayerPanel(scan: scan, selected: $selected) } else { noScan(zones: false) }
        }
    }

    private func noScan(zones: Bool) -> some View {
        EmptyDataHint(text: model.loc("Noch keine Körperanalyse\(zones ? " mit Armen und Beinen" : "") für \(model.activeProfile.name). Sie kommt aus einer Profil-Datei.", "No body analysis yet."))
    }

    private func regionList(_ map: BodyMap) -> some View {
        let top = map.top(5)
        return VStack(spacing: 14) {
            if !top.isEmpty {
                SectionCard(model.loc("Das Wichtigste", "Most important")) {
                    VStack(spacing: 0) {
                        ForEach(Array(top.enumerated()), id: \.element.id) { index, f in
                            Button { withAnimation(.snappy) { selected = f.region.rawValue } } label: { FindingRow(finding: f, showRegion: true) }
                                .buttonStyle(.plain)
                            if index < top.count - 1 { Divider().overlay(Theme.stroke) }
                        }
                    }
                }
            }
            SectionCard(model.loc("Alle Bereiche", "All regions")) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(map.regions) { r in
                        Button {
                            Haptics.tap()
                            withAnimation(.snappy) { selected = r.region.rawValue }
                        } label: {
                            HStack(spacing: 8) {
                                Circle().fill(Color(figureHex: r.status.hex)).frame(width: 9, height: 9)
                                Text(r.region.label).font(.footnote.weight(.semibold)).foregroundStyle(Theme.textPrimary).lineLimit(1).minimumScaleFactor(0.75)
                                Spacer(minLength: 0)
                                Text("\(r.findings.count)").font(.caption2.monospacedDigit()).foregroundStyle(Theme.textTertiary)
                            }
                            .padding(.horizontal, 10).frame(height: 42)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.cardElevated))
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
            }
        }
    }
}

enum FigureBackdrop {
    static let gradient = RadialGradient(colors: [Color(hex: 0x1B2233), Color(hex: 0x0F1015)], center: UnitPoint(x: 0.5, y: 0.35), startRadius: 10, endRadius: 420)
}

extension Color {
    /// „#ff8800“ aus der gemeinsamen Figur-Logik.
    init(figureHex: String) {
        self.init(hex: UInt32(figureHex.dropFirst(), radix: 16) ?? 0x808080)
    }
}

struct FigureModePicker: View {
    @Binding var mode: FigureMode
    var compact = false

    var body: some View {
        HStack(spacing: 4) {
            ForEach(FigureMode.allCases) { m in
                Button {
                    Haptics.select()
                    withAnimation(.snappy(duration: 0.25)) { mode = m }
                } label: {
                    Text(m.label)
                        .font(.system(compact ? .caption : .subheadline, design: .rounded).weight(.semibold))
                        .foregroundStyle(mode == m ? Theme.onAccent : Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .frame(height: compact ? 32 : 36)
                        .background(Capsule().fill(mode == m ? Theme.accent : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(mode == m ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(Color.white.opacity(0.07)))
    }
}

struct FindingRow: View {
    let finding: BodyFinding
    var showRegion = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(Color(figureHex: finding.status.hex)).frame(width: 10, height: 10).padding(.top, 5)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(finding.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                    Spacer(minLength: 8)
                    if let value = finding.value, !value.isEmpty {
                        Text(value).font(.system(.subheadline, design: .rounded).weight(.semibold)).foregroundStyle(Theme.textPrimary)
                    }
                }
                if showRegion { Text(finding.region.label).font(.caption).foregroundStyle(Theme.textSecondary) }
                if let text = finding.text, !text.isEmpty { Text(text).font(.footnote).foregroundStyle(Theme.textSecondary) }
                if let todo = finding.todo, !todo.isEmpty {
                    Label(todo, systemImage: "arrow.turn.down.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                }
                if let date = finding.date { Text(Fmt.dayShort(date) + String(date.prefix(4))).font(.caption2).foregroundStyle(Theme.textTertiary) }
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

private struct RegionPanel: View {
    @Environment(AppModel.self) private var model
    let map: BodyMap
    let item: BodyMap.Region
    let choose: (BodyRegion?) -> Void
    @State private var showAll = false

    var body: some View {
        let near = map.neighbours(of: item.region)
        let list = showAll ? item.findings : Array(item.findings.prefix(6))
        SectionCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(item.region.label).font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(Theme.textPrimary)
                    PillBadge(text: item.status.label, color: Color(figureHex: item.status.hex))
                    Spacer()
                    Button { choose(nil) } label: { Image(systemName: "xmark").font(.footnote.weight(.bold)).foregroundStyle(Theme.textSecondary).frame(width: 32, height: 32).background(Circle().fill(Theme.cardElevated)) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(model.loc("Schließen", "Close"))
                }
                if item.findings.isEmpty {
                    Text(model.loc("Hier gibt es noch keine Werte.", "No values here yet.")).font(.subheadline).foregroundStyle(Theme.textSecondary)
                }
                ForEach(list) { f in
                    if let lab = f.lab {
                        NavigationLink { LabMarkerView(markerKey: lab) } label: { FindingRow(finding: f) }.buttonStyle(.plain)
                    } else {
                        FindingRow(finding: f)
                    }
                    if f.id != list.last?.id { Divider().overlay(Theme.stroke) }
                }
                if item.findings.count > 6 {
                    Button(showAll ? model.loc("Weniger", "Less") : model.loc("Alle \(item.findings.count) zeigen", "Show all \(item.findings.count)")) { withAnimation { showAll.toggle() } }
                        .font(.footnote.weight(.semibold))
                }
                if !near.isEmpty {
                    Text(model.loc("Hängt zusammen mit", "Connected with")).font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary).padding(.top, 6)
                    ForEach(near, id: \.region) { n in
                        Button {
                            Haptics.tap()
                            choose(n.region)
                        } label: {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "link").font(.caption).foregroundStyle(Theme.textSecondary).padding(.top, 3)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(n.region.label).font(.footnote.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                                    Text(n.text).font(.caption).foregroundStyle(Theme.textSecondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct ZonePanel: View {
    @Environment(AppModel.self) private var model
    let scan: BodyScan
    let earlier: BodyScan?
    let fat: Bool
    @Binding var selected: String?

    private func values(_ z: ZoneValue) -> (kg: Double?, pct: Double?, rating: ZoneRating?) {
        fat ? (z.fatKg, z.fatPct, z.fatRating) : (z.muscleKg, z.musclePct, z.muscleRating)
    }

    var body: some View {
        SectionCard(fat ? model.loc("Fett je Körperteil", "Fat by zone") : model.loc("Muskeln je Körperteil", "Muscle by zone")) {
            VStack(spacing: 4) {
                ForEach(BodyZone.allCases) { zone in
                    if let z = scan.zone(zone) { row(zone, values(z), before: earlier?.zone(zone).flatMap { values($0).kg }) }
                }
                balance
                Text(model.loc("100 % ist der Richtwert der Waage für Größe, Alter und Geschlecht.", "100 % is the scale's reference for height, age and sex."))
                    .font(.caption2).foregroundStyle(Theme.textTertiary).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
            }
        }
    }

    private func row(_ zone: BodyZone, _ v: (kg: Double?, pct: Double?, rating: ZoneRating?), before: Double?) -> some View {
        let on = selected == zone.rawValue
        let color: Color = v.rating == .normal ? Theme.green : v.rating == nil ? Theme.textSecondary : Theme.orange
        return Button {
            Haptics.tap()
            withAnimation(.snappy) { selected = on ? nil : zone.rawValue }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(zone.label).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text(v.kg.map { "\(BodyFormat.de($0, 2)) kg" } ?? "–").font(.system(.subheadline, design: .rounded).weight(.bold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
                    Text(v.pct.map { "\(BodyFormat.de($0, 0)) %" } ?? "").font(.system(.footnote, design: .rounded).monospacedDigit()).foregroundStyle(color).frame(width: 52, alignment: .trailing)
                }
                if let pct = v.pct { RangeBar(value: pct, range: NormalRange(lower: fat ? 80 : 90, upper: fat ? 160 : 110, source: ""), height: 5) }
                if on {
                    HStack {
                        if let rating = v.rating { PillBadge(text: rating.label, color: color) }
                        if let before, let kg = v.kg {
                            Text(model.loc("\(kg >= before ? "+" : "−")\(BodyFormat.de(abs(kg - before), 2)) kg seit \(Fmt.dayShort(earlier?.date ?? ""))", "\(kg >= before ? "+" : "−")\(BodyFormat.de(abs(kg - before), 2)) kg"))
                                .font(.caption).foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(on ? Color.white.opacity(0.09) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Links und rechts im Vergleich.
    @ViewBuilder
    private var balance: some View {
        let arms = zip2(scan.zone(.armL).flatMap { values($0).kg }, scan.zone(.armR).flatMap { values($0).kg })
        let legs = zip2(scan.zone(.beinL).flatMap { values($0).kg }, scan.zone(.beinR).flatMap { values($0).kg })
        if let arms, let legs {
            HStack(spacing: 10) {
                side(model.loc("Arme", "Arms"), arms)
                side(model.loc("Beine", "Legs"), legs)
            }
            .padding(.top, 8)
        }
    }

    private func side(_ title: String, _ v: (Double, Double)) -> some View {
        let diff = abs(v.0 - v.1) / max(v.0, v.1, 0.01) * 100
        return VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(Theme.textSecondary)
            GeometryReader { geo in
                HStack(spacing: 2) {
                    Capsule().fill(Color(hex: 0x6C9DFF)).frame(width: max(4, (geo.size.width - 2) * v.0 / max(v.0 + v.1, 0.01)))
                    Capsule().fill(Color(hex: 0x7FE0F2))
                }
            }
            .frame(height: 7)
            Text(diff < 5 ? model.loc("links und rechts gleich", "balanced") : model.loc("\(v.0 > v.1 ? "links" : "rechts") \(BodyFormat.de(diff, 0)) % mehr", "\(BodyFormat.de(diff, 0)) % more on the \(v.0 > v.1 ? "left" : "right")"))
                .font(.caption2.weight(.semibold)).foregroundStyle(diff < 10 ? Theme.green : Theme.orange)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.cardElevated))
    }
}

struct LayerPanel: View {
    @Environment(AppModel.self) private var model
    let scan: BodyScan
    @Binding var selected: String?

    var body: some View {
        VStack(spacing: 14) {
            SectionCard(model.loc("Woraus der Körper besteht", "What the body is made of")) {
                VStack(spacing: 12) {
                    GeometryReader { geo in
                        HStack(spacing: 2) {
                            ForEach(BodyLayer.allCases) { l in
                                Capsule().fill(Color(figureHex: l.hex)).frame(width: max(4, geo.size.width * (l.kg(in: scan) ?? 0) / scan.weight - 2))
                            }
                        }
                    }
                    .frame(height: 12)
                    ForEach(BodyLayer.allCases) { l in
                        if let kg = l.kg(in: scan) { row(l, kg) }
                    }
                }
            }
            SectionCard(model.loc("Weitere Werte", "More values")) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 14) {
                    stat(model.loc("Gewicht", "Weight"), "\(BodyFormat.de(scan.weight, 1)) kg")
                    if let v = scan.skeletalKg { stat(model.loc("Skelettmuskeln", "Skeletal muscle"), "\(BodyFormat.de(v, 1)) kg") }
                    if let v = scan.leanKg { stat(model.loc("Fettfrei", "Lean mass"), "\(BodyFormat.de(v, 1)) kg") }
                    if let v = scan.visceralFat { stat(model.loc("Bauchfett-Stufe", "Visceral fat"), BodyFormat.de(v, 0), v <= 9 ? Theme.green : Theme.orange) }
                    if let v = scan.bmr { stat(model.loc("Grundumsatz", "BMR"), "\(BodyFormat.de(v, 0)) kcal") }
                    if let v = scan.metabolicAge { stat(model.loc("Körperalter", "Body age"), BodyFormat.de(v, 0)) }
                    if let v = scan.score { stat(model.loc("Punkte", "Score"), BodyFormat.de(v, 0)) }
                }
                Text(model.loc("Grundumsatz: So viel Energie braucht der Körper im Liegen. Weniger solltest du nicht dauerhaft essen.", "BMR: energy your body needs at rest."))
                    .font(.caption2).foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private func stat(_ label: String, _ value: String, _ color: Color = Theme.textPrimary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(.headline, design: .rounded).weight(.bold).monospacedDigit()).foregroundStyle(color)
            Text(label).font(.caption2).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ l: BodyLayer, _ kg: Double) -> some View {
        let on = selected == String(l.rawValue)
        return Button {
            Haptics.tap()
            withAnimation(.snappy) { selected = on ? nil : String(l.rawValue) }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Circle().fill(Color(figureHex: l.hex)).frame(width: 12, height: 12)
                    Text(l.label).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text("\(BodyFormat.de(kg, 1)) kg").font(.system(.subheadline, design: .rounded).weight(.bold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
                    Text("\(BodyFormat.de(kg / scan.weight * 100, 1)) %").font(.system(.footnote, design: .rounded).monospacedDigit()).foregroundStyle(Theme.textSecondary).frame(width: 58, alignment: .trailing)
                }
                if on { Text(l.text).font(.footnote).foregroundStyle(Theme.textSecondary) }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(on ? Color.white.opacity(0.09) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
