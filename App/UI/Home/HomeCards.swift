import SwiftUI

// Bausteine der Startseite: Begrüßung, Ringe, Körper, letzter Schlaf, Werte mit Normalbereich, Essen.

enum HomeStyle {
    static func card<Content: View>(_ content: Content, padding: CGFloat = 16) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.cardGradient))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1))
    }
}

struct HomeSectionTitle: View {
    let text: String
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(Theme.textPrimary)
            Spacer()
            if let trailing { Text(trailing).font(.caption).foregroundStyle(Theme.textSecondary) }
        }
        .padding(.top, 6)
        .padding(.horizontal, 2)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Begrüßung

struct HomeHeadline: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(greeting).font(.system(.title2, design: .rounded).weight(.bold)).foregroundStyle(Theme.textPrimary)
            Text(summary).font(.subheadline).foregroundStyle(Theme.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 2)
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let word = hour < 5 ? model.loc("Noch wach", "Still up") : hour < 11 ? model.loc("Guten Morgen", "Good morning") : hour < 18 ? model.loc("Hallo", "Hello") : model.loc("Guten Abend", "Good evening")
        let name = model.activeProfile.name.trimmingCharacters(in: .whitespaces)
        return ["ich", "me", ""].contains(name.lowercased()) ? word : "\(word), \(name)"
    }

    private var summary: String {
        let key = model.selectedDayKey
        var parts: [String] = []
        if let sleep = model.sleep(for: key), sleep.hasData {
            let range = BodyNorms.sleep(age: model.personAge)
            let text = NightTimeline.duration(sleep.sleptMinutes)
            switch range.state(sleep.sleptMinutes) {
            case .below:
                let missing = (range.lower ?? 420) - sleep.sleptMinutes
                parts.append(model.loc("\(text) geschlafen, \(NightTimeline.duration(missing)) zu wenig.", "Slept \(text), \(NightTimeline.duration(missing)) short."))
            case .above: parts.append(model.loc("\(text) geschlafen, länger als üblich.", "Slept \(text), longer than usual."))
            default: parts.append(model.loc("\(text) geschlafen, im grünen Bereich.", "Slept \(text), in range."))
            }
        } else {
            parts.append(model.loc("Für diesen Tag fehlt noch der Schlaf.", "No sleep yet for this day."))
        }
        let odd = model.healthStatuses.filter { HealthMonitor.isConcerning($0) }.map { $0.kind.label(model.language) }
        let known = model.healthStatuses.contains { $0.state == .inRange }
        if !odd.isEmpty {
            parts.append(model.loc("Außerhalb deines Bereichs: \(odd.joined(separator: ", ")).", "Out of range: \(odd.joined(separator: ", "))."))
        } else if known {
            parts.append(model.loc("Alle Nachtwerte sind normal.", "All overnight values are normal."))
        }
        return parts.joined(separator: " ")
    }
}

// MARK: - Drei Ringe

struct HomeRings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let key = model.selectedDayKey
        let recovery = model.recovery(for: key), strain = model.strain(for: key)
        let sleep = model.sleep(for: key).flatMap { $0.hasData ? $0 : nil }
        let target = recovery.map { StrainEngine.targetStrain(forRecovery: $0.score) }
        HStack(spacing: 10) {
            ring(model.loc("Belastung", "Strain"), strain.map { $0.strain / 21 }, strain.map { BodyFormat.de($0.strain, 1) }, target.map { model.loc("Ziel \(BodyFormat.de($0, 0))", "Target \(BodyFormat.de($0, 0))") }, Theme.strainBlue) { StrainDetailView() }
            ring(model.loc("Erholung", "Recovery"), recovery.map { Double($0.score) / 100 }, recovery.map { "\($0.score) %" }, recovery.map { zone($0.zone) }, recovery.map { Theme.recoveryColor(zone: $0.zone) } ?? Theme.green) { RecoveryDetailView() }
            ring(model.loc("Schlaf", "Sleep"), sleep.map { $0.performance / 100 }, sleep.map { "\(BodyFormat.de($0.performance, 0)) %" }, sleep.map { "\(Fmt.hm($0.sleptMinutes)) h" }, Theme.sleepPurple) { SleepDetailView() }
        }
    }

    private func zone(_ z: RecoveryZone) -> String {
        switch z {
        case .green: return model.loc("gut", "good")
        case .yellow: return model.loc("mittel", "fair")
        case .red: return model.loc("wenig", "low")
        }
    }

    private func ring<D: View>(_ title: String, _ value: Double?, _ text: String?, _ sub: String?, _ color: Color, @ViewBuilder destination: @escaping () -> D) -> some View {
        NavigationLink { destination() } label: {
            VStack(spacing: 8) {
                RingGauge(progress: value ?? 0.003, color: value == nil ? Theme.textTertiary : color, lineWidth: 9) {
                    Text(text ?? "–").font(.system(.headline, design: .rounded).weight(.bold).monospacedDigit()).foregroundStyle(Theme.textPrimary).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(width: 84, height: 84)
                VStack(spacing: 1) {
                    Text(title).font(.system(.footnote, design: .rounded).weight(.semibold)).foregroundStyle(Theme.textPrimary)
                    Text(sub ?? model.loc("keine Daten", "no data")).font(.system(size: 11, design: .rounded)).foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.cardGradient))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1))
        }
        .buttonStyle(PressableStyle())
    }
}

// MARK: - Körper

/// 3D-Figur mit den wichtigsten Körperwerten. Drehen mit dem Finger, Körperteil antippen öffnet die Details.
struct BodyHeroCard: View {
    @Environment(AppModel.self) private var model
    @State private var mode: FigureMode = .befunde
    @State private var controller = FigureController.home
    @State private var open = false

    var body: some View {
        let map = model.bodyMap
        let scans = model.bodyFile.scans
        let scan = mode.needsZones ? scans.last { $0.hasZones } : scans.last
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.isDeviceProfileActive ? model.loc("Dein Körper", "Your body") : model.loc("Körper", "Body"))
                        .font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(Theme.textPrimary)
                    Text(subtitle(scan)).font(.caption).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Button { show(nil) } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary).frame(width: 38, height: 38).background(Circle().fill(Color.white.opacity(0.09)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(model.loc("Körperfigur groß öffnen", "Open body figure"))
            }
            HStack(alignment: .center, spacing: 6) {
                Figure3DView(controller: controller, state: FigureState.json(map: map, scan: scan, mode: mode, selected: nil, sex: model.activeProfile.sex, pulse: model.figurePulse, tags: false)) { id in
                    guard let id else { return }
                    Haptics.tap()
                    show(id)
                }
                .frame(height: 350)
                .frame(maxWidth: .infinity)
                side(map, scan).frame(width: 148)
            }
            FigureModePicker(mode: $mode, compact: true)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(FigureBackdrop.gradient))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
        .navigationDestination(isPresented: $open) { BodyFigureView() }
    }

    private func show(_ zone: String?) {
        model.openFigureMode = mode
        model.openFigureZone = zone
        open = true
    }

    private func subtitle(_ scan: BodyScan?) -> String {
        if mode == .befunde { return model.loc("Antippen zeigt, was dahinter steckt", "Tap to see details") }
        guard let scan else { return model.loc("Noch keine Körperanalyse", "No body analysis yet") }
        return "\(scan.source ?? model.loc("Waage", "Scale")) · \(Fmt.dayShort(scan.date))"
    }

    @ViewBuilder
    private func side(_ map: BodyMap, _ scan: BodyScan?) -> some View {
        switch mode {
        case .befunde:
            let shown = map.regions.filter { $0.status.rank >= FindingStatus.watch.rank }.sorted { $0.status.rank > $1.status.rank }
            VStack(alignment: .leading, spacing: 8) {
                ForEach(shown.prefix(6)) { r in
                    Button { show(r.region.rawValue) } label: {
                        HStack(alignment: .top, spacing: 7) {
                            Circle().fill(Color(figureHex: r.status.hex)).frame(width: 8, height: 8).padding(.top, 4)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(r.region.label).font(.system(.caption, design: .rounded).weight(.bold)).foregroundStyle(Theme.textPrimary).lineLimit(1).minimumScaleFactor(0.75)
                                Text(r.findings.first?.title ?? "").font(.system(size: 10.5)).foregroundStyle(Theme.textSecondary).lineLimit(2)
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if shown.isEmpty { Text(model.loc("Nichts Auffälliges eingetragen.", "Nothing notable.")).font(.caption).foregroundStyle(Theme.textSecondary) }
            }
        case .muskeln, .fett:
            if let scan {
                VStack(alignment: .leading, spacing: 11) {
                    ForEach(BodyZone.allCases) { zone in
                        if let z = scan.zone(zone) {
                            let kg = mode == .fett ? z.fatKg : z.muscleKg, pct = mode == .fett ? z.fatPct : z.musclePct, rating = mode == .fett ? z.fatRating : z.muscleRating
                            Button { show(zone.rawValue) } label: {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(zone.label).font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
                                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                                        Text(kg.map { "\(BodyFormat.de($0, 2)) kg" } ?? "–").font(.system(.subheadline, design: .rounded).weight(.bold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
                                        Text(pct.map { "\(BodyFormat.de($0, 0)) %" } ?? "").font(.system(size: 11, design: .rounded).weight(.semibold)).foregroundStyle(rating == .normal ? Theme.green : rating == nil ? Theme.textSecondary : Theme.orange)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            } else { missing }
        case .aufbau:
            if let scan {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(BodyLayer.allCases) { l in
                        if let kg = l.kg(in: scan) {
                            HStack(spacing: 7) {
                                Circle().fill(Color(figureHex: l.hex)).frame(width: 9, height: 9)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(l.label).font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
                                    Text("\(BodyFormat.de(kg, 1)) kg").font(.system(.subheadline, design: .rounded).weight(.bold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
                                }
                                Spacer(minLength: 0)
                                Text("\(BodyFormat.de(kg / scan.weight * 100, 0)) %").font(.system(size: 11, design: .rounded)).foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                    Divider().overlay(Theme.stroke)
                    line(model.loc("Gewicht", "Weight"), "\(BodyFormat.de(scan.weight, 1)) kg")
                    if let bmr = scan.bmr { line(model.loc("Grundumsatz", "BMR"), "\(BodyFormat.de(bmr, 0)) kcal") }
                    if let v = scan.visceralFat { line(model.loc("Bauchfett", "Visceral"), model.loc("Stufe \(BodyFormat.de(v, 0))", "Level \(BodyFormat.de(v, 0))")) }
                }
            } else { missing }
        }
    }

    private var missing: some View {
        Text(model.loc("Dafür fehlt eine Messung der Körperwaage.", "Needs a body scale measurement.")).font(.caption).foregroundStyle(Theme.textSecondary)
    }

    private func line(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
            Spacer()
            Text(value).font(.system(.caption, design: .rounded).weight(.bold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
        }
    }
}

// MARK: - Letzter Schlaf

struct LastSleepCard: View {
    @Environment(AppModel.self) private var model

    private var nightKey: String? {
        let day = model.selectedDayKey
        return model.availableKeys.last { $0 <= day && model.sleep(for: $0)?.hasData == true }
    }

    var body: some View {
        NavigationLink { SleepDetailView() } label: {
            if let key = nightKey, let sleep = model.sleep(for: key) {
                let range = BodyNorms.sleep(age: model.personAge)
                let state = range.state(sleep.sleptMinutes)
                HomeStyle.card(VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            Label(key == model.selectedDayKey ? model.loc("Letzter Schlaf", "Last sleep") : model.loc("Letzter Schlaf · \(Fmt.dayShort(key))", "Last sleep · \(Fmt.dayShort(key))"), systemImage: "bed.double.fill")
                                .font(.system(.subheadline, design: .rounded).weight(.semibold)).foregroundStyle(Theme.sleepPurple)
                            Text(NightTimeline.duration(sleep.sleptMinutes)).font(.system(size: 32, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(Theme.textPrimary)
                            if let bed = sleep.bedTime, let wake = sleep.wakeTime {
                                Text("\(Fmt.clock(bed)) – \(Fmt.clock(wake))").font(.system(.footnote, design: .rounded).monospacedDigit()).foregroundStyle(Theme.textSecondary)
                            }
                        }
                        Spacer()
                        PillBadge(text: VitalText.state(state, kind: .sleep, model.language), color: Theme.bandColor(state))
                    }
                    RangeBar(value: sleep.sleptMinutes, range: range)
                    Text(model.loc("Normal: \(VitalText.range(range, kind: .sleep)) h", "Normal: \(VitalText.range(range, kind: .sleep)) h")).font(.caption).foregroundStyle(Theme.textSecondary)
                    if let detail = model.nightDetail(for: key, sessionID: nil), detail.hasStages {
                        NightTimeline(night: detail, laneHeight: 13, showsCurves: false, interactive: false)
                    }
                })
            } else {
                HomeStyle.card(Label(model.loc("Noch kein Schlaf aufgezeichnet", "No sleep recorded yet"), systemImage: "bed.double").font(.subheadline).foregroundStyle(Theme.textSecondary))
            }
        }
        .buttonStyle(PressableStyle())
    }
}

// MARK: - Herzfrequenz

struct HeartGlanceCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let day = model.selectedDayKey
        let samples = model.record(for: day)?.hrSamples ?? []
        let resting = model.vitalSamples(.restingHR)
        let key = resting.keys.filter { $0 <= day }.max()
        let range = key.flatMap { model.vitalRange(.restingHR, samples: resting, before: $0) }
        let live = model.live.hasSignal ? model.live.bpm : nil
        NavigationLink { VitalDetailView(kind: .restingHR) } label: {
            HomeStyle.card(VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Label(live != nil ? model.loc("Puls jetzt", "Heart rate now") : model.loc("Herzfrequenz", "Heart rate"), systemImage: "heart.fill")
                            .font(.system(.subheadline, design: .rounded).weight(.semibold)).foregroundStyle(Theme.heartRed)
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(live.map(String.init) ?? samples.last.map { BodyFormat.de($0.bpm, 0) } ?? "–").font(.system(size: 32, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(Theme.textPrimary)
                            Text("bpm").font(.footnote).foregroundStyle(Theme.textSecondary)
                        }
                        if let last = samples.last, live == nil { Text(model.loc("zuletzt \(Fmt.clock(last.t)) Uhr", "last at \(Fmt.clock(last.t))")).font(.caption).foregroundStyle(Theme.textSecondary) }
                    }
                    Spacer()
                    if let lo = samples.map(\.bpm).min(), let hi = samples.map(\.bpm).max() {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(BodyFormat.de(lo, 0))–\(BodyFormat.de(hi, 0))").font(.system(.headline, design: .rounded).monospacedDigit()).foregroundStyle(Theme.textPrimary)
                            Text(model.loc("heute", "today")).font(.caption2).foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                if samples.count > 10 {
                    let step = max(1, samples.count / 160)
                    MiniTrend(values: samples.enumerated().filter { $0.offset % step == 0 }.map(\.element.bpm), color: Theme.heartRed).frame(height: 58)
                }
                if let key, let value = resting[key] {
                    HStack {
                        Text(model.loc("Ruhepuls", "Resting")).font(.footnote.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                        Text("\(BodyFormat.de(value, 0)) bpm").font(.system(.footnote, design: .rounded).weight(.bold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
                        Spacer()
                        if let range { Text(model.loc("Normal: \(VitalText.range(range, kind: .restingHR))", "Normal: \(VitalText.range(range, kind: .restingHR))")).font(.caption).foregroundStyle(Theme.textSecondary) }
                    }
                    if let range { RangeBar(value: value, range: range) }
                }
            })
        }
        .buttonStyle(PressableStyle())
    }
}

// MARK: - Kacheln

struct VitalTile: View {
    @Environment(AppModel.self) private var model
    let kind: VitalKind

    var body: some View {
        let samples = model.vitalSamples(kind)
        let key = samples.keys.filter { $0 <= model.selectedDayKey || !model.isDeviceProfileActive }.max()
        let value = key.flatMap { samples[$0] }
        let range = key.flatMap { model.vitalRange(kind, samples: samples, before: $0) }
        NavigationLink { VitalDetailView(kind: kind) } label: {
            HomeStyle.card(VStack(alignment: .leading, spacing: 8) {
                Label(kind.title(model.language), systemImage: kind.symbol)
                    .font(.system(.footnote, design: .rounded).weight(.semibold)).foregroundStyle(kind.color).lineLimit(1).minimumScaleFactor(0.75)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value.map { kind.text($0) } ?? "–").font(.system(size: 25, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(Theme.textPrimary).lineLimit(1).minimumScaleFactor(0.7)
                    Text(kind.unit).font(.caption).foregroundStyle(Theme.textSecondary)
                    Spacer(minLength: 0)
                }
                if let value, let range {
                    RangeBar(value: value, range: range, height: 5)
                    Text(model.loc("Normal \(VitalText.range(range, kind: kind))", "Normal \(VitalText.range(range, kind: kind))")).font(.system(size: 11)).foregroundStyle(Theme.textSecondary).lineLimit(1).minimumScaleFactor(0.8)
                } else {
                    MiniTrend(values: samples.sorted { $0.key < $1.key }.suffix(14).map(\.value), color: kind.color.opacity(0.8)).frame(height: 14)
                    Text(value == nil ? model.loc("Noch kein Wert", "No value yet") : key.map { Fmt.dayShort($0) } ?? "").font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
                }
            }, padding: 14)
        }
        .buttonStyle(PressableStyle())
    }
}

struct VitalGrid: View {
    let kinds: [VitalKind]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(kinds) { VitalTile(kind: $0) }
        }
    }
}

// MARK: - Essen

struct HomeFoodCard: View {
    @Environment(AppModel.self) private var model
    @State private var showPhoto = false

    var body: some View {
        let plan = model.weekPlan()
        let day = plan.day(DayKey.today())
        let eaten = NutritionMath.totals(model.foodEntries(on: DayKey.today()))
        HomeStyle.card(VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.loc("Essen heute", "Food today")).font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(Theme.textPrimary)
                    Text(plan.rhythm.title).font(.caption).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                NavigationLink { WeekMealView() } label: {
                    Label(model.loc("Woche", "Week"), systemImage: "calendar").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textPrimary).padding(.horizontal, 12).frame(height: 34).background(Capsule().fill(Color.white.opacity(0.09)))
                }
                .buttonStyle(.plain)
            }
            NavigationLink { NutritionView() } label: {
                VStack(spacing: 7) {
                    HStack {
                        Text("\(BodyFormat.de(eaten.kcal, 0)) kcal").font(.system(.subheadline, design: .rounded).weight(.bold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
                        Text(model.loc("von \(BodyFormat.de(plan.targetKcal, 0))", "of \(BodyFormat.de(plan.targetKcal, 0))")).font(.caption).foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Text(model.loc("\(BodyFormat.de(eaten.protein, 0)) g Eiweiß", "\(BodyFormat.de(eaten.protein, 0)) g protein")).font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.09))
                            Capsule().fill(LinearGradient(colors: [Theme.foodOrange, Color(hex: 0xFF7A6B)], startPoint: .leading, endPoint: .trailing)).frame(width: max(8, geo.size.width * min(1, eaten.kcal / max(plan.targetKcal, 1))))
                        }
                    }
                    .frame(height: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let day { MealStrip(day: day, rhythm: plan.rhythm) }
            Button { showPhoto = true } label: { Label(model.loc("Essen fotografieren", "Photograph food"), systemImage: "camera.fill").frame(maxWidth: .infinity) }
                .buttonStyle(PillButtonStyle())
        })
        .sheet(isPresented: $showPhoto) { FoodPhotoView().environment(model) }
    }
}

/// Mahlzeiten eines Tages als Bilder nebeneinander.
struct MealStrip: View {
    let day: WeekDay
    let rhythm: MealRhythm

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(day.meals) { meal in
                    let slot = rhythm.slots.first { $0.slot == meal.slot }
                    NavigationLink { WeekMealView() } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            DishPicture(recipe: meal.recipe).frame(width: 152, height: 112).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            Text("\(slot?.title ?? meal.slot.label) · \(BodyFormat.clock(slot?.minutes ?? 720))").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(Theme.foodOrange).lineLimit(1)
                            Text(meal.recipe.name).font(.system(.footnote, design: .rounded).weight(.semibold)).foregroundStyle(Theme.textPrimary).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
                        }
                        .frame(width: 152, alignment: .leading)
                    }
                    .buttonStyle(PressableStyle())
                }
            }
        }
        .scrollClipDisabled()
    }
}

// MARK: - Auffällige Laborwerte

struct LabAlertsCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let rank: (LabStatus?) -> Int = { $0 == .high || $0 == .low ? 2 : $0 == .borderline ? 1 : 0 }
        let odd = model.labSeries.filter { rank($0.latest?.status) > 0 }.sorted { rank($0.latest?.status) > rank($1.latest?.status) }
        if !model.labSeries.isEmpty {
            HomeStyle.card(VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(model.loc("Blutwerte", "Blood values")).font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    NavigationLink { LabTrendsView() } label: { Text(model.loc("Alle \(model.labSeries.count)", "All \(model.labSeries.count)")).font(.footnote.weight(.semibold)).foregroundStyle(Theme.textPrimary).padding(.horizontal, 12).frame(height: 32).background(Capsule().fill(Color.white.opacity(0.09))) }
                        .buttonStyle(.plain)
                }
                if odd.isEmpty { Text(model.loc("Alle letzten Werte liegen im Referenzbereich.", "All latest values are in range.")).font(.subheadline).foregroundStyle(Theme.textSecondary) }
                ForEach(odd.prefix(5)) { s in
                    NavigationLink { LabMarkerView(markerKey: s.key) } label: { row(s) }.buttonStyle(.plain)
                }
            })
        }
    }

    @ViewBuilder
    private func row(_ s: LabSeries) -> some View {
        if let p = s.latest {
            let lo = p.refMin ?? s.refMin, hi = p.refMax ?? s.refMax
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(s.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                    Spacer()
                    Text("\(p.valueText) \(s.unit)").font(.system(.subheadline, design: .rounded).weight(.bold).monospacedDigit()).foregroundStyle(Theme.orange)
                }
                if lo != nil || hi != nil { RangeBar(value: p.value, range: NormalRange(lower: lo, upper: hi, source: ""), height: 5) }
                Text([s.referenceText.map { model.loc("Normal \($0)", "Normal \($0)") }, Fmt.dayShort(p.date) + String(p.date.prefix(4))].compactMap { $0 }.joined(separator: " · ")).font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
    }
}
