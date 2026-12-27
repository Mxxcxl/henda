import SwiftUI

/// Beschwerden: eintragen, Rückblick auf heute, gestern und vorgestern, Vergleich, Weglass-Test.
/// Gegenstück zu web/js/beschwerdenview.js. Alles bleibt auf dem Gerät.
struct ComplaintsView: View {
    @Environment(AppModel.self) private var model
    @State private var draft: ComplaintDraft?
    @State private var opened: String?
    @State private var custom = ""
    @State private var allKinds = false
    @State private var allEntries = false
    @State private var testFor: ComplaintRow?
    @AppStorage("complaints.onFood") private var showOnFood = true
    @AppStorage("complaints.good") private var showGood = true
    private let catalog = ComplaintCatalog.shared

    var body: some View {
        let all = model.complaintFile
        let sick = all.complaints.filter { !catalog.isGood($0.kind) }
        let file = showGood ? all : ComplaintFile(complaints: sick, tests: all.tests)
        let analysis = model.complaintAnalysis
        let good = showGood ? analysis.good : []
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollViewReader { page in
                ScrollView {
                    VStack(spacing: 14) {
                        pickCard(analysis)
                        ForEach(model.activeFoodTests) { testCard($0) }
                        if !sick.isEmpty || good.isEmpty { resultCard(sick.isEmpty, analysis) }
                        if !good.isEmpty { goodCard(file, good).id("gut") }
                        if !file.complaints.isEmpty {
                            calendarCard(file, analysis)
                            if !sick.isEmpty { frequencyCard(file, analysis) }
                            entriesCard(file)
                        }
                        moreCard(analysis)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
                .scrollDismissesKeyboard(.interactively)
                .task {
                    // Deep-Link …#gross: direkt zu „Das tut dir wohl gut“ (z. B. für Bildschirmfotos).
                    guard model.expandOnOpen else { return }
                    model.expandOnOpen = false
                    try? await Task.sleep(for: .milliseconds(600))
                    page.scrollTo("gut", anchor: .top)
                }
            }
        }
        .navigationTitle(model.loc("Beschwerden", "Symptoms"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $opened) { ComplaintDetailView(id: $0) }
        .sheet(item: $draft) { d in
            ComplaintSheet(draft: d) { saved in opened = saved }
                .environment(model)
                .presentationDetents([.large])
                .presentationBackground(Theme.bg)
        }
        .alert(testFor.map { "14 Tage ohne „\(catalog.trigger($0.key)?.label ?? $0.key)“?" } ?? "", isPresented: Binding(get: { testFor != nil }, set: { if !$0 { testFor = nil } }), presenting: testFor) { row in
            Button(model.loc("Ab morgen starten", "Start tomorrow")) { model.startFoodTest(trigger: row.key, kind: row.kind); Haptics.success() }
            Button(model.loc("Abbrechen", "Cancel"), role: .cancel) {}
        } message: { row in
            Text((catalog.trigger(row.key)?.next ?? catalog.defaultNext) + "\n\nBei Untergewicht, Schwangerschaft, Kindern oder einer Krankheit vorher ärztlich besprechen.")
        }
    }

    // MARK: Eintragen

    private func pickCard(_ analysis: ComplaintAnalysis) -> some View {
        let used = analysis.kinds.map(\.kind)
        let keys = used + catalog.complaints.map(\.key).filter { !used.contains($0) }
        let shown = allKinds ? keys : Array(keys.prefix(max(8, min(used.count, 12))))
        return SectionCard(model.loc("Wie geht es dir?", "How are you?")) {
            VStack(alignment: .leading, spacing: 12) {
                if showGood {
                    note(model.loc("Gut", "Good"))
                    FlowRow { ForEach(catalog.good) { g in ChoiceChip(g.label, tint: Theme.green) { draft = ComplaintDraft(kind: g.key) } } }
                    note(model.loc("Nicht so gut", "Not so good")).padding(.top, 4)
                }
                FlowRow {
                    ForEach(shown, id: \.self) { key in
                        ChoiceChip(model.complaintKind(key).label) { draft = ComplaintDraft(kind: key, label: model.complaintKind(key).isCustom ? model.complaintKind(key).label : nil) }
                    }
                    ChoiceChip(allKinds ? model.loc("Weniger", "Less") : model.loc("Mehr …", "More …"), quiet: true) { withAnimation(.snappy) { allKinds.toggle() } }
                }
                HStack(spacing: 10) {
                    TextField(model.loc("Andere Beschwerde", "Something else"), text: $custom)
                        .submitLabel(.next)
                        .onSubmit(startCustom)
                        .foregroundStyle(Theme.textPrimary)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.06)))
                    Button(model.loc("Weiter", "Next"), action: startCustom)
                        .buttonStyle(GhostButtonStyle(compact: true))
                        .disabled(custom.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func startCustom() {
        let text = String(custom.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(60))
        guard !text.isEmpty else { return }
        if let known = (catalog.complaints + catalog.good).first(where: { $0.label.lowercased() == text.lowercased() }) {
            draft = ComplaintDraft(kind: known.key)
        } else {
            draft = ComplaintDraft(kind: ComplaintCatalog.customKey(text), label: text)
        }
        custom = ""
    }

    // MARK: Ergebnis

    private func resultCard(_ isEmpty: Bool, _ analysis: ComplaintAnalysis) -> some View {
        let suspects = analysis.suspects + analysis.foods
        let waiting = analysis.kinds.filter { !$0.ready }
        let title = isEmpty ? model.loc("So findest du deine Auslöser", "How to find your triggers")
            : suspects.isEmpty ? model.loc("Dein Vergleich", "Your comparison") : model.loc("Das verträgst du wohl nicht", "Probably not good for you")
        return SectionCard(title) {
            VStack(alignment: .leading, spacing: 14) {
                if isEmpty {
                    step(1, "Trag ein, wenn dir etwas wehtut oder nicht bekommt.")
                    step(2, "Henda zeigt dir, was du an dem Tag, gestern und vorgestern gegessen hast. Vergessenes trägst du dort nach.")
                    step(3, "Ab drei Einträgen derselben Beschwerde vergleicht Henda: Was war vorher dabei, was an Tagen ohne?")
                    if showGood { step(4, "Trag auch gute Tage ein. Dann siehst du, was dir guttut, zum Beispiel mehr Schlaf.") }
                } else {
                    if suspects.isEmpty {
                        note(analysis.kinds.contains(where: \.ready)
                             ? "Bisher sticht nichts klar heraus. Das ist auch ein Ergebnis: Es muss nicht am Essen liegen."
                             : "Noch zu wenig Einträge für einen fairen Vergleich.")
                    }
                    ForEach(Array(suspects.enumerated()), id: \.element.id) { index, row in
                        if index > 0 { Divider().overlay(Theme.stroke) }
                        suspect(row)
                    }
                    ForEach(waiting.prefix(4)) { k in
                        Text("**\(model.complaintKind(k.kind).label)**: " + (k.needCases > 0
                            ? "noch \(k.needCases) \(k.needCases == 1 ? "Eintrag" : "Einträge") mit Essen davor"
                            : "noch \(k.needControls) \(k.needControls == 1 ? "beschwerdefreier Tag" : "beschwerdefreie Tage") mit eingetragenem Essen"))
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    if !analysis.daily.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            note("Fast täglich gegessen, deshalb nicht vergleichbar:")
                            ForEach(analysis.daily.prefix(4)) { row in
                                Button { testFor = row } label: {
                                    Text("\(catalog.short(row.key)) 14 Tage weglassen (\(model.complaintKind(row.kind).label))").frame(maxWidth: .infinity)
                                }
                                .buttonStyle(GhostButtonStyle(compact: true))
                            }
                        }
                    }
                    Text(catalog.disclaimer).font(.caption2).foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    // MARK: Was dir guttut

    private func goodCard(_ file: ComplaintFile, _ good: [ComplaintKindResult]) -> some View {
        let blocks = good.map { GoodBlock($0, file.complaints, model.bodyValues) }
        return SectionCard(blocks.contains(where: \.found) ? model.loc("Das tut dir wohl gut", "Probably good for you") : model.loc("Deine guten Tage", "Your good days")) {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(blocks.enumerated()), id: \.element.id) { index, b in
                    if index > 0 { Divider().overlay(Theme.stroke) }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(catalog.kind(b.id).label).font(.headline).foregroundStyle(Theme.textPrimary)
                            Spacer(minLength: 8)
                            Text("\(b.days) \(b.days == 1 ? "Tag" : "Tage")").font(.footnote.monospacedDigit()).foregroundStyle(Theme.textSecondary)
                        }
                        ForEach(b.facts, id: \.self) { Text($0).font(.footnote).foregroundStyle(Theme.textPrimary).fixedSize(horizontal: false, vertical: true) }
                        ForEach(b.more) { row in
                            Text(row.name ?? catalog.trigger(row.key)?.label ?? row.key).font(.footnote.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                            compare("War dabei", row.rateWith, row.a, row.with, Theme.green)
                            compare("War nicht dabei", row.rateWithout, row.b, row.without, Theme.textTertiary)
                        }
                        ForEach(b.result.rare) { x in
                            Text("Seltener dabei: \(catalog.short(x.key))").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                            compare("Ohne", Double(x.b) / Double(x.without), x.b, x.without, Theme.green)
                            compare("Mit", Double(x.a) / Double(x.with), x.a, x.with, Theme.textTertiary)
                        }
                        if let status = b.status { note(status) }
                    }
                }
                Text("Verglichen mit allen Tagen, die du nicht als gut eingetragen hast. Ein Zusammenhang ist noch kein Beweis.").font(.caption2).foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private func suspect(_ row: ComplaintRow) -> some View {
        let trigger = catalog.trigger(row.key)
        let isFood = row.name != nil
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(row.name ?? trigger?.label ?? row.key).font(.headline).foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 8)
                VerdictBadge(verdict: row.verdict)
            }
            note(model.complaintKind(row.kind).label + (row.delay.map { " · meist \(ComplaintText.after($0))" } ?? ""))
            compare("War dabei", row.rateWith, row.a, row.with, Theme.red)
            compare("War nicht dabei", row.rateWithout, row.b, row.without, Theme.textTertiary)
            if !row.foods.isEmpty { note("Dabei gegessen: " + row.foods.map(\.name).joined(separator: ", ")) }
            if !row.together.isEmpty {
                Text("War fast immer gleichzeitig dabei: \(row.together.map(catalog.short).joined(separator: ", ")). Welches davon es ist, zeigt nur einzelnes Weglassen.")
                    .font(.footnote).foregroundStyle(Theme.yellow)
            }
            if !row.along.isEmpty { note("Fiel auch auf, aber nicht an Tagen ohne \(catalog.short(row.key)): \(row.along.map(catalog.short).joined(separator: ", ")).") }
            if row.key == "milk", !isFood, model.geneProfile.lactose == .maybeIntolerant {
                Text("Passt zu deinem Gentest: Er deutet auf Laktoseintoleranz hin (LCT).").font(.footnote).foregroundStyle(Theme.textPrimary)
            }
            if !isFood {
                note(trigger?.next ?? catalog.defaultNext)
                if model.activeFoodTests.contains(where: { $0.trigger == row.key && $0.kind == row.kind }) {
                    Text("Weglass-Test läuft.").font(.footnote).foregroundStyle(Theme.textPrimary)
                } else {
                    Button { testFor = row } label: { Text(model.loc("14 Tage weglassen", "Skip for 14 days")).frame(maxWidth: .infinity) }
                        .buttonStyle(GhostButtonStyle(compact: true))
                }
            }
        }
    }

    private func compare(_ label: String, _ rate: Double, _ n: Int, _ of: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).foregroundStyle(Theme.textSecondary).lineLimit(1)
                Spacer(minLength: 8)
                Text("\(n) von \(of) Tagen").fontWeight(.semibold).monospacedDigit().foregroundStyle(Theme.textPrimary)
            }
            .font(.caption)
            ShareBar(value: rate, color: color)
        }
        .accessibilityElement(children: .combine)
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)").font(.subheadline.weight(.bold).monospacedDigit()).foregroundStyle(Theme.textTertiary)
            Text(text).font(.subheadline).foregroundStyle(Theme.textPrimary)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(Theme.textSecondary).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Weglass-Test

    private func testCard(_ test: FoodTest) -> some View {
        let s = model.foodTestState(test)
        let name = catalog.short(test.trigger)
        return SectionCard("Test ohne \(name)") {
            VStack(alignment: .leading, spacing: 10) {
                if s.finished {
                    Text(ComplaintText.result(s, name)).font(.subheadline).foregroundStyle(Theme.textPrimary)
                } else {
                    Text(ComplaintText.day(s)).font(.headline).foregroundStyle(Theme.textPrimary)
                    ShareBar(value: Double(s.day) / Double(ComplaintEngine.testDays), color: Theme.textPrimary)
                    note("\(model.complaintKind(test.kind).label): bisher an \(ComplaintText.days(s.during)). In den 14 Tagen davor: \(s.before).")
                    if !s.slips.isEmpty {
                        Text("An \(ComplaintText.days(s.slips.count)) war doch \(name) dabei (\(s.slips.map(Fmt.dayShort).joined(separator: ", "))).")
                            .font(.footnote).foregroundStyle(Theme.yellow)
                    }
                    Text("Trag Essen und Beschwerden weiter ein, sonst fehlt der Vergleich.").font(.caption2).foregroundStyle(Theme.textTertiary)
                }
                Button { withAnimation { model.stopFoodTest(id: test.id) } } label: {
                    Text(s.finished ? model.loc("Abschließen", "Done") : model.loc("Test beenden", "Stop test")).frame(maxWidth: .infinity)
                }
                .buttonStyle(GhostButtonStyle(compact: true))
            }
        }
    }

    // MARK: Übersicht

    private func calendarCard(_ file: ComplaintFile, _ analysis: ComplaintAnalysis) -> some View {
        let today = DayKey.today()
        let byDay = Dictionary(grouping: file.complaints, by: \.date)
        let logged = Set(analysis.items.map(\.day))
        let keys = DayKey.keys(from: WeekPlanner.monday(of: DayKey.addDays(today, -27)), to: today)
        return SectionCard(model.loc("Letzte Wochen", "Recent weeks")) {
            VStack(alignment: .leading, spacing: 10) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    // Eigene Kennung: Mit denselben Schlüsseln wie unten verschwände die erste Woche.
                    ForEach(Array(keys.prefix(7).enumerated()), id: \.offset) { Text(Fmt.weekdayLetter($0.element)).font(.caption2).foregroundStyle(Theme.textTertiary) }
                    ForEach(keys, id: \.self) { key in
                        let list = byDay[key] ?? []
                        let level = list.map(\.level).max() ?? 0
                        let fine = list.contains { catalog.isGood($0.kind) }
                        Button { opened = (list.last { !catalog.isGood($0.kind) } ?? list.last)?.id } label: {
                            Text("\(Int(key.suffix(2)) ?? 0)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(level == 0 ? (fine ? .white : Theme.textTertiary) : level == 1 ? .white : Theme.bg)
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(level == 0 && fine ? ComplaintText.good : ComplaintText.color(level)))
                                .overlay(alignment: .topTrailing) { if fine, level > 0 { Circle().fill(Theme.green).frame(width: 7, height: 7).overlay(Circle().strokeBorder(Theme.bg, lineWidth: 1).padding(-1)).padding(4) } }
                                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .strokeBorder(key == today ? Color.white : logged.contains(key) ? Color.white.opacity(0.18) : .clear, lineWidth: key == today ? 2 : 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(list.isEmpty)
                        .accessibilityLabel(Fmt.dayLong(key) + ": " + (list.isEmpty ? "nichts eingetragen" : list.map { model.complaintKind($0.kind).label }.joined(separator: ", ")))
                    }
                }
                FlowRow(spacing: 14) {
                    if file.complaints.contains(where: { catalog.isGood($0.kind) }) { legend("gut", ComplaintText.good, false) }
                    ForEach(catalog.levels, id: \.value) { l in legend(l.label, ComplaintText.color(l.value), false) }
                    legend("Essen eingetragen", .clear, true)
                }
            }
        }
    }

    private func legend(_ text: String, _ color: Color, _ outlined: Bool) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 4).fill(color).overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(outlined ? Theme.textTertiary : .clear)).frame(width: 11, height: 11)
            Text(text).font(.caption2).foregroundStyle(Theme.textSecondary)
        }
    }

    private func frequencyCard(_ file: ComplaintFile, _ analysis: ComplaintAnalysis) -> some View {
        let today = DayKey.today()
        let sleep = model.complaintSleep
        let rows = analysis.kinds.filter { ComplaintEngine.daysWith(file.complaints, kind: $0.kind, today: today, days: 56) > 0 }
        return SectionCard(model.loc("Wie oft? Letzte 28 Tage", "How often? Last 28 days")) {
            VStack(alignment: .leading, spacing: 14) {
                if rows.isEmpty { note("In den letzten 28 Tagen nichts eingetragen.") }
                ForEach(rows) { k in
                    let now = ComplaintEngine.daysWith(file.complaints, kind: k.kind, today: today, days: 28)
                    let before = ComplaintEngine.daysWith(file.complaints, kind: k.kind, today: DayKey.addDays(today, -28), days: 28)
                    let around = ComplaintEngine.circumstances(file.complaints, kind: k.kind)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(model.complaintKind(k.kind).label).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Text("\(now) \(now == 1 ? "Tag" : "Tage")").font(.subheadline.monospacedDigit()).foregroundStyle(Theme.textPrimary)
                            Text("(davor \(before))").font(.footnote.monospacedDigit()).foregroundStyle(Theme.textTertiary)
                        }
                        if !around.isEmpty { note("Oft dabei: " + around.map { "\($0.label) (\($0.n) von \($0.of))" }.joined(separator: ", ")) }
                        if let s = ComplaintEngine.sleepBefore(k, sleep: sleep), s.clear {
                            note("In den Nächten davor hast du kürzer geschlafen: \(Fmt.hm(s.with)) statt \(Fmt.hm(s.without)) Std. Auch das kann der Grund sein.")
                        }
                        if now >= ComplaintEngine.oftenDays {
                            Text("Das ist häufig. Sprich es beim Arzt an, der Arztbericht enthält diese Übersicht.").font(.footnote).foregroundStyle(Theme.yellow)
                        }
                    }
                }
            }
        }
    }

    private func entriesCard(_ file: ComplaintFile) -> some View {
        let all = Array(file.complaints.reversed())
        return SectionCard(model.loc("Deine Einträge", "Your entries")) {
            VStack(spacing: 4) {
                ForEach(allEntries ? all : Array(all.prefix(6))) { c in
                    Button { opened = c.id } label: {
                        HStack(spacing: 12) {
                            Circle().fill(catalog.isGood(c.kind) ? ComplaintText.good : ComplaintText.color(c.level)).frame(width: 10, height: 10)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(model.complaintKind(c.kind).label).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                                Text(Fmt.dayTitle(c.date) + (catalog.isGood(c.kind) ? "" : ", \(Fmt.clock(c.time)) Uhr")).font(.caption).foregroundStyle(Theme.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.textTertiary)
                        }
                        .frame(minHeight: 46)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableStyle())
                }
                if all.count > 6 {
                    Button { withAnimation(.snappy) { allEntries.toggle() } } label: { Text(allEntries ? "Weniger zeigen" : "Alle \(all.count) zeigen").frame(maxWidth: .infinity) }
                        .buttonStyle(GhostButtonStyle(compact: true))
                        .padding(.top, 6)
                }
            }
        }
    }

    private func moreCard(_ analysis: ComplaintAnalysis) -> some View {
        SectionCard {
            VStack(alignment: .leading, spacing: 16) {
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 10) {
                        if analysis.calm.isEmpty {
                            note("Dafür braucht Henda mehr Tage. Ein Lebensmittel erscheint hier, wenn du es an mindestens acht Tagen gegessen hast und es dir danach nicht öfter schlecht ging.")
                        } else {
                            FlowRow(spacing: 6) { ForEach(analysis.calm, id: \.self) { TriggerTag(text: catalog.short($0), color: Theme.green) } }
                            note("Mindestens an acht Tagen gegessen, ohne dass Beschwerden häufiger waren.")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 10)
                } label: { Text(model.loc("Bisher unauffällig", "No sign of trouble")).font(.subheadline.weight(.semibold)) }
                Divider().overlay(Theme.stroke)
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 10) {
                        note("Zu jeder Beschwerde gehört eine Zeit, in der Essen noch nachwirken kann, bei Sodbrennen 6 Stunden, bei Kopf- und Bauchschmerzen 24. Henda zählt, was in dieser Zeit gegessen wurde, und vergleicht es mit gleich langen Zeiten an Tagen ohne die Beschwerde.")
                        note("Warum auch gestern und vorgestern? Der Magen braucht für eine Mahlzeit einige Stunden, der ganze Weg durch den Darm dauert oft ein bis drei Tage. Sodbrennen kommt deshalb meist vom letzten Essen, Blähungen oder Verstopfung können auch vom Vortag kommen.")
                        note("Gute Tage rechnet Henda genauso, nur andersherum: Was war davor öfter oder seltener dabei als an den übrigen Tagen? Dazu kommen dein Schlaf in der Nacht davor und deine Schritte vom Vortag, falls Henda sie kennt.")
                        note("Deshalb ist nicht alles verdächtig, was du sowieso ständig isst. Weil viele Lebensmittel gleichzeitig geprüft werden, können trotzdem Zufallstreffer dabei sein. Der Weglass-Test klärt das.")
                        note("Was in einem Gericht steckt, erkennt Henda am Namen oder am Rezept. Stimmt etwas nicht, tippe den Eintrag im Rückblick an.")
                        note("Alles wird auf diesem iPhone gerechnet. Es geht nichts an eine KI.")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 10)
                } label: { Text(model.loc("So rechnet Henda", "How Henda compares")).font(.subheadline.weight(.semibold)) }
                Divider().overlay(Theme.stroke)
                Toggle(model.loc("Auf der Essen-Seite zeigen", "Show on the food page"), isOn: $showOnFood).font(.subheadline)
                Toggle(model.loc("Gute Tage zeigen", "Show good days"), isOn: $showGood).font(.subheadline)
            }
            .foregroundStyle(Theme.textPrimary)
            .tint(Theme.textSecondary)
        }
    }
}

/// Ergebnis für eine Art guter Tage, fertig in Sätzen.
private struct GoodBlock: Identifiable {
    let result: ComplaintKindResult
    let days: Int
    let facts: [String]
    let more: [ComplaintRow]
    let found: Bool
    let status: String?
    var id: String { result.kind }

    init(_ k: ComplaintKindResult, _ complaints: [Complaint], _ values: BodyValues) {
        result = k
        days = Set(complaints.filter { $0.kind == k.kind }.map(\.date)).count
        more = Array((k.rows.filter(\.verdict.isFlagged) + k.foods).prefix(3))
        let body = ComplaintEngine.goodBody(complaints, kind: k.kind, values: values, today: DayKey.today())
        var measured: [String] = []
        if let s = body.sleep, s.clear { measured.append("\(s.with > s.without ? "Länger" : "Kürzer") geschlafen: \(Fmt.hm(s.with)) statt \(Fmt.hm(s.without)) Std.") }
        if let s = body.steps, s.clear { measured.append("Am Vortag \(s.with > s.without ? "mehr" : "weniger") bewegt: \(ComplaintText.steps(s.with)) statt \(ComplaintText.steps(s.without)) Schritte.") }
        let around = ComplaintEngine.circumstances(complaints, kind: k.kind)
        facts = (around.isEmpty ? [] : ["Oft dabei: " + around.map { "\($0.label) (\($0.n) von \($0.of))" }.joined(separator: ", ")]) + measured
        found = !measured.isEmpty || !more.isEmpty || !k.rare.isEmpty
        status = k.needCases > 0 ? "Noch \(k.needCases) \(k.needCases == 1 ? "Eintrag" : "Einträge") mit Essen davor, dann vergleicht Henda."
            : k.needControls > 0 ? "Noch \(k.needControls) \(k.needControls == 1 ? "anderer Tag" : "andere Tage") mit eingetragenem Essen, dann vergleicht Henda."
            : found ? nil : "Beim Essen, Schlaf und bei der Bewegung sticht bisher nichts klar heraus."
    }
}

// MARK: - Eintragen

struct ComplaintDraft: Identifiable {
    var id = UUID().uuidString
    var kind: String
    var label: String?
    var time = Date()
    var level = 2
    var around: [String] = []
    var note = ""
    var isNew = true

    init(kind: String, label: String? = nil) {
        self.kind = kind
        self.label = label
    }

    init(_ c: Complaint) {
        id = c.id
        kind = c.kind
        label = c.label
        time = c.time
        level = c.level
        around = c.around
        note = c.note
        isNew = false
    }
}

struct ComplaintSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var draft: ComplaintDraft
    let onSave: (String) -> Void
    private let catalog = ComplaintCatalog.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if isGood { goodDay } else {
                        ComplaintWarning(kind: draft.kind)
                        group(model.loc("Wie stark?", "How strong?")) {
                            Picker(model.loc("Wie stark?", "How strong?"), selection: $draft.level) {
                                ForEach(catalog.levels, id: \.value) { Text($0.label).tag($0.value) }
                            }
                            .pickerStyle(.segmented)
                        }
                        group(model.loc("Seit wann?", "Since when?")) {
                            FlowRow {
                                ForEach([0, 1, 3, 6], id: \.self) { h in
                                    ChoiceChip(h == 0 ? model.loc("Jetzt", "Now") : model.loc("Vor \(h) Std.", "\(h) h ago")) { draft.time = Date().addingTimeInterval(Double(-h) * 3600) }
                                }
                            }
                            DatePicker(model.loc("Zeitpunkt", "Time"), selection: $draft.time, in: ...Date())
                                .foregroundStyle(Theme.textPrimary)
                                .tint(.white)
                        }
                    }
                    group(isGood ? model.loc("Woran könnte es liegen? (freiwillig)", "What might have helped? (optional)") : model.loc("Was war sonst noch? (freiwillig)", "Anything else? (optional)")) {
                        FlowRow {
                            ForEach(catalog.reasons(for: draft.kind).filter { draft.kind != "gutschlaf" || $0.key != "ausgeschlafen" }, id: \.key) { c in
                                ChoiceChip(c.label, selected: draft.around.contains(c.key)) {
                                    if draft.around.contains(c.key) { draft.around.removeAll { $0 == c.key } } else { draft.around.append(c.key) }
                                }
                            }
                        }
                    }
                    group(model.loc("Notiz", "Note")) {
                        TextField(isGood ? "z. B. früh im Bett, Spaziergang am Abend" : "z. B. linke Seite, nach dem Sport", text: $draft.note, axis: .vertical)
                            .foregroundStyle(Theme.textPrimary)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.06)))
                    }
                    Button(action: save) {
                        Text(draft.isNew ? (isGood ? model.loc("Speichern und ansehen", "Save and look back") : model.loc("Speichern und Essen ansehen", "Save and see meals")) : model.loc("Speichern", "Save")).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle())
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.bg)
            .navigationTitle(catalog.kind(draft.kind, label: draft.label).label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(model.loc("Abbrechen", "Cancel")) { dismiss() } } }
        }
    }

    private func group<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            content()
        }
    }

    private var isGood: Bool { catalog.isGood(draft.kind) }

    /// Für Gutes zählt nur der Tag, keine Uhrzeit und keine Stärke.
    private var goodDay: some View {
        group(model.loc("Welcher Tag?", "Which day?")) {
            FlowRow {
                ForEach([0, 1, 2], id: \.self) { ago in
                    let key = DayKey.addDays(DayKey.today(), -ago)
                    ChoiceChip(ago == 0 ? model.loc("Heute", "Today") : ago == 1 ? model.loc("Gestern", "Yesterday") : model.loc("Vorgestern", "Two days ago"), selected: DayKey.string(from: draft.time) == key) {
                        draft.time = min(Date(), ComplaintEngine.at(key, 720))
                    }
                }
            }
            DatePicker(model.loc("Anderer Tag", "Another day"), selection: $draft.time, in: ...Date(), displayedComponents: .date)
                .foregroundStyle(Theme.textPrimary)
                .tint(.white)
        }
    }

    private func save() {
        let day = DayKey.string(from: min(draft.time, Date()))
        let time = isGood ? min(Date(), ComplaintEngine.at(day, catalog.kind(draft.kind).minute ?? 1200)) : min(draft.time, Date())
        model.saveComplaint(Complaint(id: draft.id, kind: draft.kind, label: draft.label, date: day, time: time, level: isGood ? 0 : draft.level,
                                      around: draft.around, note: String(draft.note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))))
        Haptics.success()
        let id = draft.id
        dismiss()
        onSave(id)
    }
}

/// Warnzeichen vor allem anderen: Bei Brustschmerzen steht der Notruf ganz oben.
struct ComplaintWarning: View {
    let kind: String

    var body: some View {
        if let w = ComplaintCatalog.shared.warning(for: kind) {
            VStack(alignment: .leading, spacing: 10) {
                Label(w.title, systemImage: "exclamationmark.triangle.fill").font(.subheadline.weight(.semibold)).foregroundStyle(w.emergency ? Theme.red : Theme.yellow)
                Text(w.text).font(.subheadline).foregroundStyle(Theme.textPrimary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill((w.emergency ? Theme.red : Theme.yellow).opacity(0.13)))
        }
    }
}

// MARK: - Rückblick

struct ComplaintDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let id: String
    @State private var edited: ComplaintDraft?
    @State private var missing: MissedMeal?
    @State private var openFood: String?
    @State private var confirmDelete = false
    private let catalog = ComplaintCatalog.shared

    struct MissedMeal: Identifiable {
        let day: String
        let slot: String?
        var id: String { day + (slot ?? "") }
    }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            if let c = model.complaintFile.complaints.first(where: { $0.id == id }) { content(c) }
        }
        .navigationTitle(model.loc("Rückblick", "Look back"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $edited) { ComplaintSheet(draft: $0) { _ in }.environment(model).presentationBackground(Theme.bg) }
        .sheet(item: $missing) { MissedFoodSheet(day: $0.day, slot: $0.slot).environment(model).presentationDetents([.large]).presentationBackground(Theme.bg) }
        .confirmationDialog(model.loc("Diesen Eintrag löschen?", "Delete this entry?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(model.loc("Löschen", "Delete"), role: .destructive) {
                model.deleteComplaint(id: id)
                dismiss()
            }
        }
    }

    private func content(_ c: Complaint) -> some View {
        let analysis = model.complaintAnalysis
        let info = model.complaintKind(c.kind)
        let isGood = catalog.isGood(c.kind)
        let likely = ComplaintEngine.likely(analysis, c)
        let helped = isGood ? (analysis.good.first { $0.kind == c.kind }?.rows.filter(\.verdict.isFlagged) ?? []) : []
        let days = ComplaintEngine.lookback(analysis.items, c)
        return ScrollView {
            VStack(spacing: 14) {
                headCard(c, info)
                ComplaintWarning(kind: c.kind)
                if isGood { helpedCard(c, analysis, helped, days) } else { likelyCard(likely, hasFood: days.contains { !$0.eaten.isEmpty }) }
                ForEach(days) { dayCard($0, c, hot: Set(isGood ? helped.map(\.key) : likely.map(\.key))) }
                Text("Hervorgehoben ist, was in den letzten \(Int(info.hours)) Stunden davor lag. \(isGood ? "Mit dieser Zeit vergleicht Henda gute und andere Tage." : "So lange kann Essen grob nachwirken.") \(catalog.disclaimer)")
                    .font(.caption2).foregroundStyle(Theme.textTertiary).padding(.horizontal, 4)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
    }

    private func headCard(_ c: Complaint, _ info: ComplaintCatalog.Kind) -> some View {
        let isGood = catalog.isGood(c.kind)
        let around = catalog.reasons(for: c.kind).filter { c.around.contains($0.key) }.map(\.label)
        return SectionCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(info.label).font(.title3.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    if !isGood { TriggerTag(text: catalog.levels.first { $0.value == c.level }?.label ?? "", color: ComplaintText.color(max(2, c.level))) }
                }
                Text(([Fmt.dayTitle(c.date) + (isGood ? "" : ", " + Fmt.clock(c.time) + " Uhr")] + around).joined(separator: " · ")).font(.subheadline).foregroundStyle(Theme.textSecondary)
                if !c.note.isEmpty { Text(c.note).font(.subheadline).foregroundStyle(Theme.textPrimary) }
                HStack(spacing: 10) {
                    Button { edited = ComplaintDraft(c) } label: { Text(model.loc("Ändern", "Edit")).frame(maxWidth: .infinity) }.buttonStyle(GhostButtonStyle(compact: true))
                    Button { confirmDelete = true } label: { Text(model.loc("Löschen", "Delete")).foregroundStyle(Theme.red).frame(maxWidth: .infinity) }.buttonStyle(GhostButtonStyle(compact: true))
                }
            }
        }
    }

    /// Was bei diesem guten Tag geholfen haben könnte: nur Gemessenes und eigene Auffälligkeiten.
    private func helpedCard(_ c: Complaint, _ analysis: ComplaintAnalysis, _ helped: [ComplaintRow], _ days: [ComplaintDay]) -> some View {
        let body = ComplaintEngine.goodDay(c.date, values: model.bodyValues)
        let eaten = Set(days.flatMap(\.eaten).filter(\.inWindow).flatMap(\.item.set))
        let without = ComplaintEngine.avoided(analysis, c)
        var lines: [(title: String, text: String)] = []
        // Nur was wirklich über dem eigenen Schnitt lag, kann geholfen haben.
        if let s = body.sleep, s.value - s.usual >= 15 { lines.append(("Schlaf davor", "\(Fmt.hm(s.value)) Std. Dein Schnitt in den vier Wochen davor: \(Fmt.hm(s.usual)) Std.")) }
        if let s = body.steps, s.value - s.usual >= 1000 { lines.append(("Bewegung am Vortag", "\(ComplaintText.steps(s.value)) Schritte. Dein Schnitt: \(ComplaintText.steps(s.usual)).")) }
        for r in helped where eaten.contains(r.key) {
            lines.append((catalog.trigger(r.key)?.label ?? r.key, "War dabei. An \(r.a) von \(r.with) Tagen damit ging es dir gut, sonst an \(r.b) von \(r.without)."))
        }
        if !without.isEmpty { lines.append(("Ohne " + without.map(catalog.short).joined(separator: ", "), "Danach hattest du sonst öfter Beschwerden.")) }
        return SectionCard(model.loc("Was geholfen haben könnte", "What may have helped")) {
            VStack(alignment: .leading, spacing: 14) {
                if lines.isEmpty {
                    Text("Dazu weiß Henda noch zu wenig. Trag unten nach, was du gegessen hast. Ab drei guten Tagen vergleicht Henda sie mit den anderen.")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
                ForEach(lines, id: \.title) { line in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(line.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                        Text(line.text).font(.footnote).foregroundStyle(Theme.textSecondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func likelyCard(_ list: [ComplaintLikely], hasFood: Bool) -> some View {
        SectionCard(model.loc("Kommt am ehesten infrage", "Most likely")) {
            VStack(alignment: .leading, spacing: 14) {
                if list.isEmpty {
                    Text(hasFood ? "Im passenden Zeitraum ist nichts Typisches dabei. Mit jedem weiteren Eintrag wird der Vergleich besser."
                         : "Für die Zeit davor ist noch kein Essen eingetragen. Trag unten nach, woran du dich erinnerst.")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
                ForEach(list) { x in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(catalog.trigger(x.key)?.label ?? x.key).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                            Spacer(minLength: 8)
                            VerdictBadge(verdict: x.verdict)
                        }
                        Text("\(x.foods.joined(separator: ", ")) · \(ComplaintText.before(x.hours))").font(.footnote).foregroundStyle(Theme.textPrimary)
                        Text(why(x)).font(.footnote).foregroundStyle(Theme.textSecondary)
                    }
                }
            }
        }
    }

    private func why(_ x: ComplaintLikely) -> String {
        if x.verdict.isFlagged, let r = x.row {
            return "Bei dir auffällig: War es dabei, folgte die Beschwerde an \(r.a) von \(r.with) Tagen, sonst an \(r.b) von \(r.without)."
        }
        return [x.typical ? "Allgemein ein bekannter Auslöser." : nil, x.cases >= 2 ? "Kam vor \(x.before) von \(x.cases) deiner Einträge vor." : nil].compactMap { $0 }.joined(separator: " ")
    }

    private func dayName(_ day: ComplaintDay, _ c: Complaint) -> String {
        let isToday = c.date == DayKey.today()
        switch day.ago {
        case 0: return isToday ? model.loc("Heute", "Today") : Fmt.dayTitle(c.date)
        case 1: return isToday ? model.loc("Gestern", "Yesterday") : model.loc("Am Tag davor", "The day before")
        default: return isToday ? model.loc("Vorgestern", "Two days ago") : model.loc("Zwei Tage davor", "Two days before")
        }
    }

    private func dayCard(_ day: ComplaintDay, _ c: Complaint, hot: Set<String>) -> some View {
        SectionCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(dayName(day, c)).font(.headline).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Button { missing = MissedMeal(day: day.key, slot: nil) } label: { Label(model.loc("Nachtragen", "Add"), systemImage: "plus").font(.subheadline.weight(.semibold)) }
                        .foregroundStyle(Theme.textPrimary)
                        .frame(minHeight: 44)
                }
                ForEach(day.eaten) { foodRow($0, hot: hot, mark: catalog.isGood(c.kind) ? Theme.green : Theme.yellow) }
                ForEach(day.missing, id: \.self) { slot in
                    Button { missing = MissedMeal(day: day.key, slot: slot) } label: {
                        HStack {
                            Text("\(catalog.slot(slot)?.label ?? slot): nichts eingetragen").foregroundStyle(Theme.textSecondary)
                            Spacer(minLength: 8)
                            Text(model.loc("Nachtragen", "Add")).fontWeight(.semibold).foregroundStyle(Theme.textPrimary)
                        }
                        .font(.footnote)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 46)
                        .background(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.white.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
                    }
                    .buttonStyle(PressableStyle())
                }
                if day.eaten.isEmpty, day.missing.isEmpty { Text("Nichts eingetragen.").font(.footnote).foregroundStyle(Theme.textSecondary) }
            }
        }
    }

    private func foodRow(_ x: ComplaintDay.Eaten, hot: Set<String>, mark: Color) -> some View {
        let open = openFood == x.id
        return VStack(alignment: .leading, spacing: 12) {
            Button { withAnimation(.snappy) { openFood = open ? nil : x.id } } label: {
                HStack(alignment: .top, spacing: 10) {
                    RoundedRectangle(cornerRadius: 2).fill(x.inWindow ? Color.white : Theme.stroke).frame(width: 3)
                    Text(Fmt.clock(x.item.time)).font(.footnote.monospacedDigit()).foregroundStyle(Theme.textSecondary).frame(width: 44, alignment: .leading)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(x.item.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary).multilineTextAlignment(.leading)
                        Text(ComplaintText.before(x.hours)).font(.caption2).foregroundStyle(Theme.textTertiary)
                        FlowRow(spacing: 5) {
                            ForEach(x.item.triggers, id: \.self) { TriggerTag(text: catalog.short($0), color: x.inWindow && hot.contains($0) ? mark : Theme.textSecondary) }
                        }
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(Theme.textTertiary).rotationEffect(.degrees(open ? 180 : 0)).padding(.top, 3)
                }
                .frame(minHeight: 44)
                .fixedSize(horizontal: false, vertical: true)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Was war drin? Antippen zum Ändern.").font(.footnote).foregroundStyle(Theme.textSecondary)
                    FlowRow {
                        ForEach(catalog.triggers.filter { !$0.isPattern }, id: \.key) { t in
                            ChoiceChip(t.short, selected: x.item.set.contains(t.key)) { model.toggleTrigger(t.key, foodID: x.id) }
                        }
                    }
                    Button(role: .destructive) { withAnimation { openFood = nil; model.deleteFood(id: x.id) } } label: { Text(model.loc("Eintrag löschen", "Delete entry")).foregroundStyle(Theme.red).frame(maxWidth: .infinity) }
                        .buttonStyle(GhostButtonStyle(compact: true))
                }
                .transition(.opacity)
            }
        }
    }
}

// MARK: - Nachtragen

struct MissedFoodSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let day: String
    let slot: String?
    @State private var name = ""
    @State private var time = Date()
    @State private var planned: [(meal: PlannedMeal, minutes: Int)] = []
    @State private var known: [String] = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if !planned.isEmpty {
                        group(model.loc("Stand im Essensplan. Gegessen?", "Was planned. Eaten?")) {
                            FlowRow { ForEach(planned, id: \.meal.id) { p in ChoiceChip(p.meal.recipe.name) { add(p.meal.recipe.name, p.minutes, p.meal) } } }
                        }
                    }
                    if !known.isEmpty {
                        group(model.loc("Isst du oft", "You often eat")) {
                            FlowRow { ForEach(known, id: \.self) { n in ChoiceChip(n) { add(n, minutes) } } }
                        }
                    }
                    group(model.loc("Was war es?", "What was it?")) {
                        TextField("z. B. Döner mit Knoblauchsoße, Cola", text: $name)
                            .submitLabel(.done)
                            .onSubmit { add(name, minutes) }
                            .foregroundStyle(Theme.textPrimary)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.06)))
                        DatePicker(model.loc("Ungefähre Uhrzeit", "Approximate time"), selection: $time, displayedComponents: .hourAndMinute).foregroundStyle(Theme.textPrimary).tint(.white)
                    }
                    Button { add(name, minutes) } label: { Text(model.loc("Nachtragen", "Add")).frame(maxWidth: .infinity) }
                        .buttonStyle(PillButtonStyle())
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                        .opacity(name.trimmingCharacters(in: .whitespaces).isEmpty ? 0.4 : 1)
                    Text("Je genauer der Name, desto besser erkennt Henda, was drin war. Kalorien brauchst du hier nicht.").font(.caption2).foregroundStyle(Theme.textTertiary)
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.bg)
            .navigationTitle((ComplaintCatalog.shared.slot(slot ?? "")?.label ?? model.loc("Nachtragen", "Add")) + ", " + Fmt.dayShort(day))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(model.loc("Abbrechen", "Cancel")) { dismiss() } } }
        }
        .onAppear(perform: prepare)
    }

    private var minutes: Int { ComplaintEngine.minuteOfDay(time) }

    private func prepare() {
        time = ComplaintEngine.at(day, ComplaintCatalog.shared.slot(slot ?? "snack")?.minutes ?? 900)
        let eaten = Set(model.foodEntries(on: day).map { $0.name.lowercased() })
        planned = model.plannedMeals(on: day).filter { p in !eaten.contains(p.meal.recipe.name.lowercased()) && (slot == nil || slot == p.meal.slot.rawValue) }
        known = ComplaintEngine.frequentFoods(model.profileNutritionFile.entries).filter { n in !planned.contains { $0.meal.recipe.name == n } }
    }

    private func add(_ text: String, _ minutes: Int, _ meal: PlannedMeal? = nil) {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        model.addForgottenFood(text, day: day, minutes: minutes, meal: meal)
        Haptics.success()
        dismiss()
    }

    private func group<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            content()
        }
    }
}

// MARK: - Bausteine

/// Eine Zeile auf der Essen-Seite (abschaltbar).
struct ComplaintsRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationLink { ComplaintsView() } label: {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").font(.headline).foregroundStyle(Theme.onAccent).frame(width: 36, height: 36).background(Circle().fill(Theme.accent))
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.loc("Beschwerden", "Symptoms")).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                    Text(subtitle).font(.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.textTertiary)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.cardGradient)
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1)))
        }
        .buttonStyle(PressableStyle())
    }

    private var subtitle: String {
        let catalog = ComplaintCatalog.shared
        if let test = model.activeFoodTests.first {
            let s = model.foodTestState(test)
            return "Test ohne \(catalog.short(test.trigger))" + (s.finished ? " ist fertig" : ": \(ComplaintText.day(s))")
        }
        var names: [String] = []
        for key in model.complaintAnalysis.suspects.map(\.key) where !names.contains(catalog.short(key)) { names.append(catalog.short(key)) }
        return names.isEmpty ? model.loc("Eintragen und Auslöser im Essen finden", "Log and find food triggers") : "Verdacht: " + names.prefix(3).joined(separator: ", ")
    }
}

enum ComplaintText {
    static func before(_ hours: Double) -> String {
        if hours < 0.75 { return "kurz vorher" }
        return hours < 36 ? "\(Int(hours.rounded())) Std. vorher" : "\(Int((hours / 24).rounded())) Tage vorher"
    }
    static func after(_ hours: Double) -> String { before(hours).replacingOccurrences(of: "vorher", with: "danach") }
    static func days(_ n: Int) -> String { "\(n) \(n == 1 ? "Tag" : "Tagen")" }
    static func day(_ s: FoodTestState) -> String { s.day < 1 ? "startet morgen" : "Tag \(s.day) von \(ComplaintEngine.testDays)" }
    static func steps(_ n: Double) -> String { Int(n.rounded()).formatted(.number.locale(Locale(identifier: "de_DE"))) }
    static let good = Color(hex: 0x1F7A47)
    static func color(_ level: Int) -> Color {
        switch level {
        case 1: return Color(hex: 0x7A6420)
        case 2: return Color(hex: 0xD98A2B)
        case 3: return Theme.red
        default: return Color.white.opacity(0.035)
        }
    }
    static func result(_ s: FoodTestState, _ name: String) -> String {
        switch s.verdict {
        case .running: return ""
        case .better: return "Ohne \(name) hattest du an \(s.during) statt \(s.before) Tagen Beschwerden. Iss es jetzt bewusst wieder: Kommt die Beschwerde zurück, ist der Verdacht gut begründet."
        case .same: return "Kein klarer Unterschied: vorher an \(s.before) Tagen, ohne \(name) an \(s.during). Es liegt wohl nicht oder nicht allein daran. Du musst es nicht meiden."
        case .rare: return "Die Beschwerde kam vorher nur an \(days(s.before)) vor. Das ist zu selten für einen Vergleich."
        case .gaps: return "Zu wenige Tage mit Einträgen, deshalb kein Ergebnis. Trag beim nächsten Versuch an den meisten Tagen etwas ein."
        case .broken: return "An \(s.slips.count) Tagen war doch \(name) dabei. So lässt sich nichts ablesen."
        }
    }
}

struct VerdictBadge: View {
    let verdict: ComplaintVerdict
    var body: some View {
        if verdict.isFlagged {
            TriggerTag(text: verdict == .strong ? "Starker Verdacht" : "Verdacht", color: verdict == .strong ? Theme.red : Theme.yellow).fixedSize()
        }
    }
}

struct TriggerTag: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text).font(.caption2.weight(.semibold)).foregroundStyle(color).padding(.horizontal, 8).padding(.vertical, 4).background(Capsule().fill(color.opacity(0.15)))
    }
}

struct ShareBar: View {
    let value: Double
    let color: Color
    var body: some View {
        GeometryReader { g in
            Capsule().fill(Color.white.opacity(0.08))
                .overlay(alignment: .leading) { Capsule().fill(color).frame(width: max(4, g.size.width * min(1, max(0, value)))) }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

struct ChoiceChip: View {
    let title: String
    let selected: Bool
    let quiet: Bool
    let tint: Color?
    let action: () -> Void

    init(_ title: String, selected: Bool = false, quiet: Bool = false, tint: Color? = nil, action: @escaping () -> Void) {
        self.title = title
        self.selected = selected
        self.quiet = quiet
        self.tint = tint
        self.action = action
    }

    var body: some View {
        Button { Haptics.select(); action() } label: {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(selected ? Theme.onAccent : quiet ? Theme.textSecondary : Theme.textPrimary)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Capsule().fill(selected ? Theme.accent : Color.white.opacity(0.05)))
                .overlay(Capsule().strokeBorder(selected ? .clear : tint?.opacity(0.4) ?? Color.white.opacity(0.14), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Legt Elemente nebeneinander und bricht um, wenn die Zeile voll ist.
struct FlowRow: Layout {
    var spacing: CGFloat = 8

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = [], x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            // Halber Punkt Luft: Die gemeldete Breite kommt gerundet zurück und bräche sonst neu um.
            if x > 0, x + size.width > width + 0.5 {
                x = 0
                y += row + spacing
                row = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            row = max(row, size.height)
            widest = max(widest, x - spacing)
        }
        return (frames, CGSize(width: widest, height: y + row))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (frame, view) in zip(arrange(bounds.width, subviews).frames, subviews) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }
}
