import SwiftUI

/// Herkunft aus der DNA: Karte zum Antippen (Regionen, Länder, Vater- und Mutterlinie), Mischung und Merkmale der Eltern.
/// Zeigt nur, was in der Profil-Datei steht. Die Karte liegt in der App und lädt nichts nach.
struct OriginView: View {
    @Environment(AppModel.self) private var model
    @State private var layer: OriginLayer?
    @State private var selected: String?
    @State private var parent: String?
    @State private var wide = false
    @State private var confirmRemove = false

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 14) {
                        if let data = model.bodyFile.herkunft, !data.isEmpty {
                            content(data, proxy: proxy)
                        } else {
                            empty
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
            }
        }
        .navigationTitle(model.loc("Herkunft", "Origins"))
        .onChange(of: model.activeProfileID) { _, _ in
            layer = nil
            selected = nil
            parent = nil
            wide = false
        }
        .confirmationDialog(model.loc("Herkunft von diesem iPhone entfernen?", "Remove origins from this iPhone?"), isPresented: $confirmRemove, titleVisibility: .visible) {
            Button(model.loc("Entfernen", "Remove"), role: .destructive) { model.removeOrigin() }
            Button(model.loc("Abbrechen", "Cancel"), role: .cancel) {}
        }
    }

    private var empty: some View {
        SectionCard(model.loc("Noch keine Herkunftsdaten", "No origins yet")) {
            VStack(alignment: .leading, spacing: 8) {
                Text(model.loc("Für \(model.activeProfile.name) ist noch nichts da. Lies unter Körper → „+“ → „Datei einlesen“ eine Profil-Datei mit Herkunft ein.", "Nothing here for \(model.activeProfile.name) yet. Import a profile file with origins under Body → + → Import file."))
                    .font(.subheadline)
                Text(model.loc("Die Rohdatei eines DNA-Tests wird hier nicht ausgewertet. Henda zeigt nur ein fertiges Ergebnis.", "Raw DNA files are not analysed here. Henda only shows a finished result."))
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func content(_ data: OriginData, proxy: ScrollViewProxy) -> some View {
        let layers = OriginLayer.available(in: data)
        let current = layer.flatMap { layers.contains($0) ? $0 : nil } ?? layers.first
        if let current {
            mapCard(data, layers: layers, current: current).id("karte")
        }
        if !data.summary.isEmpty {
            SectionCard { Text(data.summary).font(.subheadline).fixedSize(horizontal: false, vertical: true) }
        }
        if !data.regions.isEmpty { regionsCard(data) }
        if !data.parents.isEmpty { parentsCard(data, proxy: proxy) }
        if !data.parts.isEmpty { partsCard(data) }
        ForEach(data.lines) { line in lineCard(line, proxy: proxy) }
        ForEach(OriginData.Parent.allCases, id: \.self) { parent in
            let facts = data.facts.filter { $0.from == parent }
            if !facts.isEmpty { factsCard(parent, facts) }
        }
        SectionCard(model.loc("Wie genau ist das?", "How accurate is this?")) {
            VStack(alignment: .leading, spacing: 8) {
                Text(data.limits.isEmpty ? model.loc("Eine Schätzung. Die DNA zeigt, welchen heutigen Gruppen jemand ähnelt. Ein genaues Land kann sie nicht nennen.", "An estimate. DNA shows which groups of today someone resembles. It cannot name an exact country.") : data.limits)
                    .font(.footnote)
                Text([data.source, data.date.map { model.loc("Stand \($0)", "As of \($0)") } ?? "", model.loc("Grenzen vereinfacht (Natural Earth)", "Borders simplified (Natural Earth)")].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                Button(model.loc("Herkunft entfernen", "Remove origins"), role: .destructive) { confirmRemove = true }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.red)
                    .padding(.top, 4)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Karte

    private func mapCard(_ data: OriginData, layers: [OriginLayer], current: OriginLayer) -> some View {
        let countries = current.countries(in: data)
        let half = current == .regions ? parent.flatMap { name in data.parents.first { $0.name == name }?.name } : nil
        let regions = current == .regions ? data.shown(for: half) : []
        return SectionCard {
            VStack(alignment: .leading, spacing: 12) {
                if !data.headline.isEmpty {
                    Text(data.headline)
                        .font(.title3.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if layers.count > 1 {
                    Picker(model.loc("Karte zeigt", "Map shows"), selection: Binding(get: { current }, set: { layer = $0; selected = nil })) {
                        ForEach(layers) { Text($0.title(model)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                if current == .regions, !data.parents.isEmpty {
                    Picker(model.loc("Regionen von", "Regions from"), selection: Binding(get: { half }, set: { parent = $0; selected = nil })) {
                        Text(model.loc("Beide", "Both")).tag(String?.none)
                        ForEach(data.parents) { Text($0.name).tag(String?.some($0.name)) }
                    }
                    .pickerStyle(.segmented)
                }
                OriginMap(data: data, layer: current, countries: countries, regions: regions, selected: selected, wide: wide) { hit in
                    selected = selected == hit ? nil : hit
                }
                .overlay(alignment: .bottomTrailing) {
                    Button(wide ? model.loc("Näher", "Closer") : model.loc("Ganze Welt", "Whole world")) { wide.toggle() }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 36)
                        .background(Capsule().fill(Theme.card.opacity(0.9)))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                        .padding(8)
                }
                if current != .regions { legend(current) }
                info(regions, current: current, countries: countries)
                chips(regions, current: current, countries: countries)
            }
        }
    }

    private func legend(_ current: OriginLayer) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 4) {
            ForEach([4, 3, 2, 1], id: \.self) { level in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 3).fill(current.color(level)).frame(width: 12, height: 12)
                    Text(current.word(level, model))
                }
            }
        }
        .font(.caption)
        .foregroundStyle(Theme.textSecondary)
    }

    @ViewBuilder
    private func info(_ regions: [OriginData.Shown], current: OriginLayer, countries: [OriginData.Country]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if current == .regions, let region = regions.first(where: { $0.id == selected })?.region {
                Text("**\(region.name)** · \(OriginFormat.percent(region.percent))")
                if let note = region.note, !note.isEmpty { Text(note).font(.footnote).foregroundStyle(Theme.textSecondary) }
            } else if let country = countries.first(where: { $0.code == selected }) {
                Text("**\(OriginFormat.country(country.code))** · \(current.word(country.level, model))")
                if let note = country.note, !note.isEmpty { Text(note).font(.footnote).foregroundStyle(Theme.textSecondary) }
            } else {
                Text(current == .regions ? model.loc("Tippe auf eine Region.", "Tap a region.") : model.loc("Tippe auf ein Land.", "Tap a country."))
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .font(.subheadline)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, minHeight: 40, alignment: .topLeading)
    }

    private func chips(_ regions: [OriginData.Shown], current: OriginLayer, countries: [OriginData.Country]) -> some View {
        let items: [(id: String, title: String)] = current == .regions
            ? regions.map { ($0.id, $0.id) }
            : countries.map { ($0.code, OriginFormat.country($0.code)) }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(items, id: \.id) { item in
                    let on = item.id == selected
                    Button(item.title) { selected = on ? nil : item.id }
                        .font(.footnote.weight(on ? .semibold : .regular))
                        .foregroundStyle(on ? Theme.onAccent : Theme.textPrimary)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 36)
                        .background(Capsule().fill(on ? Theme.accent : Theme.card))
                        .overlay(Capsule().strokeBorder(Theme.stroke, lineWidth: 1))
                        .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    // MARK: - Mischung

    private func regionsCard(_ data: OriginData) -> some View {
        SectionCard(model.loc("Heutige Regionen", "Regions of today")) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(data.regions.enumerated()), id: \.element.id) { index, region in
                    row(name: region.name, percent: region.percent, plusMinus: nil, note: region.note, color: OriginLayer.regionColor(index))
                }
            }
        }
    }

    private func partsCard(_ data: OriginData) -> some View {
        SectionCard(model.loc("Alte Bausteine", "Ancient components")) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(data.parts) { part in
                    row(name: part.name, percent: part.percent, plusMinus: part.plusMinus, note: part.note, color: Theme.accent)
                }
                Text(model.loc("Das sind sehr alte Bausteine, keine Länder und keine einzelnen Großeltern.", "These are very old components, not countries and not single grandparents."))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func row(name: String, percent: Double, plusMinus: Double?, note: String?, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(name).font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                Text(OriginFormat.percent(percent)).font(.subheadline.weight(.semibold).monospacedDigit())
                if let plusMinus, plusMinus > 0 {
                    Text("± \(OriginFormat.number(plusMinus))").font(.caption2).foregroundStyle(Theme.textSecondary)
                }
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.stroke)
                    Capsule().fill(color).frame(width: max(4, geo.size.width * percent / 100))
                }
            }
            .frame(height: 6)
            .accessibilityHidden(true)
            if let note, !note.isEmpty {
                Text(note).font(.footnote).foregroundStyle(Theme.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Eltern

    private func parentsCard(_ data: OriginData, proxy: ScrollViewProxy) -> some View {
        SectionCard(model.loc("Nach Eltern getrennt", "Split by parent")) {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(data.parents) { half in
                    halfRow(half, shown: data.shown(for: half.name).sorted { $0.region.percent > $1.region.percent }) {
                        layer = .regions
                        parent = half.name
                        selected = nil
                        withAnimation { proxy.scrollTo("karte", anchor: .top) }
                    }
                }
                Text(model.loc("Anteile an deiner ganzen DNA. Jeder Elternteil gibt etwa die Hälfte.", "Shares of your whole DNA. Each parent gives about half."))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func halfRow(_ half: OriginData.Half, shown: [OriginData.Shown], onMap: @escaping () -> Void) -> some View {
        let sum = max(0.1, shown.reduce(0) { $0 + $1.region.percent })
        let side: String
        switch half.side {
        case .father: side = model.loc("Vater", "Father")
        case .mother: side = model.loc("Mutter", "Mother")
        case nil: side = model.loc("Vater oder Mutter: unklar", "Father or mother: unknown")
        }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(half.name).font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                Text(side).font(.caption2).foregroundStyle(Theme.textSecondary)
            }
            GeometryReader { geo in
                let free = max(0, geo.size.width - 2 * CGFloat(max(0, shown.count - 1)))
                HStack(spacing: 2) {
                    ForEach(shown) { item in
                        Rectangle()
                            .fill(OriginLayer.regionColor(item.index))
                            .frame(width: free * CGFloat(item.region.percent / sum))
                    }
                }
            }
            .frame(height: 10)
            .clipShape(Capsule())
            .accessibilityHidden(true)
            ForEach(shown) { item in
                HStack(spacing: 8) {
                    Circle().fill(OriginLayer.regionColor(item.index)).frame(width: 9, height: 9)
                    Text(item.region.name)
                    Spacer(minLength: 8)
                    Text(OriginFormat.percent(item.region.percent)).monospacedDigit()
                }
                .font(.footnote)
                .accessibilityElement(children: .combine)
            }
            if let note = half.note, !note.isEmpty {
                Text(note).font(.footnote).foregroundStyle(Theme.textSecondary)
            }
            Button(model.loc("Auf der Karte", "On the map"), action: onMap)
                .buttonStyle(GhostButtonStyle(compact: true))
                .padding(.top, 2)
        }
    }

    private func lineCard(_ line: OriginData.Line, proxy: ScrollViewProxy) -> some View {
        SectionCard(line.side == .father ? model.loc("Vaterlinie", "Father's line") : model.loc("Mutterlinie", "Mother's line")) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(line.group).font(.title2.weight(.bold))
                    Spacer()
                    if !line.countries.isEmpty {
                        Button(model.loc("Auf der Karte", "On the map")) {
                            layer = line.side == .father ? .father : .mother
                            selected = nil
                            withAnimation { proxy.scrollTo("karte", anchor: .top) }
                        }
                        .buttonStyle(GhostButtonStyle(compact: true))
                    }
                }
                if let title = line.title, !title.isEmpty { Text(title).font(.subheadline.weight(.semibold)) }
                if let note = line.note, !note.isEmpty { Text(note).font(.footnote).foregroundStyle(Theme.textSecondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func factsCard(_ parent: OriginData.Parent, _ facts: [OriginData.Fact]) -> some View {
        let title: String
        switch parent {
        case .both: title = model.loc("Von beiden Eltern", "From both parents")
        case .mother: title = model.loc("Von der Mutter", "From your mother")
        case .father: title = model.loc("Vom Vater", "From your father")
        }
        return SectionCard(title) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(facts) { fact in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(fact.title).font(.subheadline.weight(.semibold))
                            Spacer(minLength: 8)
                            Text(certainty(fact.sure)).font(.caption2).foregroundStyle(Theme.textSecondary)
                        }
                        if let value = fact.value, !value.isEmpty { Text(value).font(.subheadline) }
                        if let note = fact.note, !note.isEmpty { Text(note).font(.footnote).foregroundStyle(Theme.textSecondary) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if fact.id != facts.last?.id { Divider().overlay(Theme.stroke) }
                }
            }
        }
    }

    private func certainty(_ sure: OriginData.Certainty) -> String {
        switch sure {
        case .high: return model.loc("sicher", "certain")
        case .medium: return model.loc("wahrscheinlich", "likely")
        case .low: return model.loc("unsicher", "uncertain")
        }
    }
}

enum OriginFormat {
    static func number(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
    }
    static func percent(_ value: Double) -> String { (value > 0 && value < 1 ? "< 1" : number(value)) + " %" }
    static func country(_ code: String) -> String {
        Locale(identifier: Fmt.language.localeIdentifier).localizedString(forRegionCode: code) ?? code
    }
}

/// Was die Karte zeigt.
enum OriginLayer: String, CaseIterable, Identifiable {
    case regions, countries, father, mother
    var id: String { rawValue }

    static func available(in data: OriginData) -> [OriginLayer] {
        allCases.filter { layer in layer == .regions ? !data.regions.isEmpty : !layer.countries(in: data).isEmpty }
    }

    func countries(in data: OriginData) -> [OriginData.Country] {
        switch self {
        case .regions: return []
        case .countries: return data.countries
        case .father: return data.line(.father)?.countries ?? []
        case .mother: return data.line(.mother)?.countries ?? []
        }
    }

    @MainActor func title(_ model: AppModel) -> String {
        switch self {
        case .regions: return model.loc("Regionen", "Regions")
        case .countries: return model.loc("Länder", "Countries")
        case .father: return model.loc("Vater", "Father")
        case .mother: return model.loc("Mutter", "Mother")
        }
    }

    @MainActor func word(_ level: Int, _ model: AppModel) -> String {
        if self == .countries {
            switch level {
            case 4: return model.loc("am ähnlichsten", "most similar")
            case 3: return model.loc("sehr ähnlich", "very similar")
            case 2: return model.loc("verwandt", "related")
            default: return model.loc("kleine, alte Spur", "small, old trace")
            }
        }
        switch level {
        case 4: return model.loc("besonders häufig", "very common")
        case 3: return model.loc("häufig", "common")
        case 2: return model.loc("kommt vor", "present")
        default: return model.loc("selten", "rare")
        }
    }

    /// Eine Farbe je Ebene, heller = mehr (Schwarz-Weiß-Design, Farbe nur für die Karte).
    func color(_ level: Int) -> Color {
        let ramp: [UInt32]
        switch self {
        case .regions, .countries: ramp = [0x28425F, 0x2F5F9A, 0x4A8FE0, 0x8CC0FF]
        case .father: ramp = [0x5C4226, 0x96602C, 0xDC8A3C, 0xFFC07F]
        case .mother: ramp = [0x423C6C, 0x6055A6, 0x8F80EA, 0xC4BAFF]
        }
        return Color(hex: ramp[min(4, max(1, level)) - 1])
    }

    /// Die drei größten Regionen farbig, der Rest grau.
    static func regionColor(_ index: Int) -> Color {
        let colors: [UInt32] = [0x338CED, 0xE76624, 0x00A888]
        return index < colors.count ? Color(hex: colors[index]) : Color(hex: 0x9A9AA3)
    }
}

/// Die Karte selbst: zeichnet Länder oder Regionen, erkennt Antippen.
private struct OriginMap: View {
    let data: OriginData
    let layer: OriginLayer
    let countries: [OriginData.Country]
    let regions: [OriginData.Shown]
    let selected: String?
    let wide: Bool
    let onTap: (String) -> Void

    private var box: WorldMap.Box {
        if wide { return WorldMap.world }
        return layer == .regions ? WorldMap.window(for: data.regions) : WorldMap.window(for: countries)
    }

    var body: some View {
        let box = box
        GeometryReader { geo in
            let scale = geo.size.width / box.width
            let transform = CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: -box.x * scale, ty: -box.y * scale)
            Canvas { context, size in
                draw(&context, size: size, transform: transform)
            }
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { location in
                let p = location.applying(transform.inverted())
                if let hit = hit(p) { onTap(hit) }
            }
        }
        .aspectRatio(box.width / box.height, contentMode: .fit)
        .background(Color(hex: 0x0B0B0D))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement()
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let names = layer == .regions
            ? regions.map { "\($0.region.name) \(OriginFormat.percent($0.region.percent))" }
            : countries.map { OriginFormat.country($0.code) }
        return (Fmt.language == .de ? "Karte: " : "Map: ") + names.joined(separator: ", ")
    }

    private func hit(_ p: CGPoint) -> String? {
        if layer == .regions {
            // Kleinste Fläche zuerst, damit überdeckte Regionen erreichbar bleiben.
            return regions.map(\.region).sorted { $0.width * $0.height < $1.width * $1.height }
                .first { OriginPaths.region($0).contains(p) }?.name
        }
        return countries.first { OriginPaths.country($0.code)?.contains(p, eoFill: true) ?? false }?.code
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize, transform: CGAffineTransform) {
        let border = Color(hex: 0x0B0B0D)
        let land = OriginPaths.land.applying(transform)
        context.fill(land, with: .color(Color(hex: 0x242428)), style: FillStyle(eoFill: true))
        context.stroke(land, with: .color(layer == .regions ? Color(hex: 0x4A4A52) : border), lineWidth: 0.6)

        var taken: [CGRect] = []
        @discardableResult
        func label(_ text: String, at point: CGPoint, size fontSize: CGFloat, color: Color = .white, tries: [CGFloat] = [0, 13, -13, 26, -26]) -> Bool {
            let resolved = context.resolve(Text(text).font(.system(size: fontSize, weight: .semibold)).foregroundStyle(color))
            let shadow = context.resolve(Text(text).font(.system(size: fontSize, weight: .semibold)).foregroundStyle(border))
            let m = resolved.measure(in: size)
            for dy in tries {
                let r = CGRect(x: point.x - m.width / 2, y: point.y + dy - m.height / 2, width: m.width, height: m.height)
                guard CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2).contains(r), !taken.contains(where: { $0.intersects(r) }) else { continue }
                taken.append(r)
                let center = CGPoint(x: r.midX, y: r.midY)
                for (sx, sy) in [(-1.2, 0.0), (1.2, 0), (0, -1.2), (0, 1.2), (-0.9, -0.9), (0.9, 0.9), (-0.9, 0.9), (0.9, -0.9)] {
                    context.draw(shadow, at: CGPoint(x: center.x + sx, y: center.y + sy))
                }
                context.draw(resolved, at: center)
                return true
            }
            return false
        }
        func point(_ p: WorldMap.Point) -> CGPoint { CGPoint(x: p.x, y: p.y).applying(transform) }

        if layer == .regions {
            let areas = regions.map { (index: $0.index, region: $0.region, path: OriginPaths.region($0.region).applying(transform)) }
            for area in areas.sorted(by: { $0.region.width * $0.region.height > $1.region.width * $1.region.height }) {
                let color = OriginLayer.regionColor(area.index)
                let on = area.region.name == selected
                context.fill(area.path, with: .color(color.opacity(on ? 0.8 : 0.5)))
                context.stroke(area.path, with: .color(on ? .white : color), lineWidth: on ? 2 : 1.2)
            }
            guard !wide else { return }
            for area in areas where area.index < 3 || area.region.name == selected {
                // Passt der Name nicht, steht nur der Anteil in der Fläche.
                let center = point(WorldMap.project(lon: area.region.lon, lat: area.region.lat))
                let percent = OriginFormat.percent(area.region.percent)
                if !label("\(area.region.name) \(percent)", at: center, size: 12, tries: [0, 13, -13]) {
                    label(percent, at: center, size: 12, tries: [0, 13, -13])
                }
            }
            // Ländernamen blass zur Orientierung.
            for country in data.countries where !data.regions.contains(where: { $0.name == OriginFormat.country(country.code) }) {
                guard let shape = WorldMap.shapes[country.code] else { continue }
                label(OriginFormat.country(country.code), at: point(shape.center), size: 10, color: Theme.textTertiary, tries: [0, 18, -18, 32, -32])
            }
            return
        }

        for country in countries {
            guard let path = OriginPaths.country(country.code)?.applying(transform) else { continue }
            context.fill(path, with: .color(layer.color(country.level)), style: FillStyle(eoFill: true))
            context.stroke(path, with: .color(border), lineWidth: 0.8)
        }
        if let selected, countries.contains(where: { $0.code == selected }), let path = OriginPaths.country(selected)?.applying(transform) {
            context.stroke(path, with: .color(.white), lineWidth: 2)
        }
        guard !wide else { return }
        if layer == .countries {
            for place in data.places {
                let p = point(WorldMap.project(lon: place.lon, lat: place.lat))
                let dot = Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6))
                context.fill(dot, with: .color(Theme.bg))
                context.stroke(dot, with: .color(.white), lineWidth: 1.5)
                let width = context.resolve(Text(place.name).font(.system(size: 10, weight: .semibold))).measure(in: size).width
                label(place.name, at: CGPoint(x: p.x + 7 + width / 2, y: p.y), size: 10, tries: [0])
            }
        }
        for country in countries.sorted(by: { ($0.code == selected ? 5 : $0.level) > ($1.code == selected ? 5 : $1.level) }) {
            guard let shape = WorldMap.shapes[country.code] else { continue }
            label(OriginFormat.country(country.code), at: point(shape.center), size: country.level >= 3 ? 12 : 10)
        }
    }
}

/// Fertige Pfade in Karteneinheiten (einmal berechnet).
@MainActor
private enum OriginPaths {
    static let land: Path = {
        var path = Path()
        for shape in WorldMap.shapes.values { add(shape.rings, to: &path) }
        add(WorldMap.otherRings, to: &path)
        return path
    }()
    private static var cache: [String: Path] = [:]

    static func country(_ code: String) -> Path? {
        if let cached = cache[code] { return cached }
        guard let shape = WorldMap.shapes[code] else { return nil }
        var path = Path()
        add(shape.rings, to: &path)
        cache[code] = path
        return path
    }

    static func region(_ region: OriginData.Region) -> Path {
        let c = WorldMap.project(lon: region.lon, lat: region.lat)
        let w = region.width / 360 * WorldMap.width, h = region.height / 360 * WorldMap.width
        let turn = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: (region.turn ?? 0) * .pi / 180)
        return Path(ellipseIn: CGRect(x: -w / 2, y: -h / 2, width: w, height: h)).applying(turn)
    }

    private static func add(_ rings: [[WorldMap.Point]], to path: inout Path) {
        for ring in rings {
            path.addLines(ring.map { CGPoint(x: $0.x, y: $0.y) })
            path.closeSubpath()
        }
    }
}
