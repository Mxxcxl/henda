import SwiftUI
import Charts
import UniformTypeIdentifiers

/// Ziele innerhalb des Körper-Tabs (auch per Link henda://koerper/<ziel> erreichbar).
enum BodyRoute: Hashable {
    case trends, doctor, genes, labs, measurements
    case heart, sleep, dnaPlan, training, nutrition
    case weather, achievements, share
    // Henda 0.5
    case profiles, labMarker(String), sleepNight, sleepPlan, hendaAge, mealPlan, askAI, summaries, documents, origin, geneReport, figure, vital(VitalKind)
    case complaints

    /// Kurzname für Deep-Links (henda://koerper/<slug> oder henda://<slug>).
    var slug: String {
        switch self {
        case .trends: return "trends"
        case .doctor: return "arztbericht"
        case .genes: return "gene"
        case .labs: return "blutwerte"
        case .measurements: return "messungen"
        case .heart: return "herz"
        case .sleep: return "schlaf"
        case .dnaPlan: return "dna-plan"
        case .training: return "training"
        case .nutrition: return "ernaehrung"
        case .weather: return "wetter"
        case .achievements: return "erfolge"
        case .share: return "teilen"
        case .profiles: return "profile"
        case .labMarker(let key): return "labor-\(key)"
        case .sleepNight: return "schlafnacht"
        case .sleepPlan: return "schlafplan"
        case .hendaAge: return "henda-alter"
        case .mealPlan: return "essensplan"
        case .askAI: return "ki"
        case .summaries: return "rueckblick"
        case .documents: return "dokumente"
        case .origin: return "herkunft"
        case .geneReport: return "dna-uebersicht"
        case .figure: return "figur"
        case .complaints: return "beschwerden"
        case .vital(let kind): return "verlauf-\(kind.rawValue)"
        }
    }

    static let simple: [BodyRoute] = [.trends, .doctor, .genes, .labs, .measurements, .heart, .sleep, .dnaPlan, .training, .nutrition,
                                      .weather, .achievements, .share, .profiles, .sleepNight, .sleepPlan, .hendaAge, .mealPlan, .askAI, .summaries, .documents, .origin, .geneReport, .figure, .complaints]

    init?(slug: String) {
        let s = slug.lowercased()
        if s.hasPrefix("labor-") {
            self = .labMarker(String(s.dropFirst(6)))
            return
        }
        guard let match = Self.simple.first(where: { $0.slug == s }) else { return nil }
        self = match
    }
}

extension BodyRoute {
    /// Gemeinsames Ziel für alle Navigations-Stapel (Körper-Tab und Heute-Tab).
    @MainActor @ViewBuilder
    var destination: some View {
        switch self {
        case .trends: TrendsView(embedded: true)
        case .doctor: DoctorReportView()
        case .genes: DNAListView()
        case .labs: LabTrendsView()
        case .measurements: BodyHistoryView()
        case .heart: HeartView()
        case .sleep: SleepDetailView()
        case .dnaPlan: DNAPlanView()
        case .training: TrainingView()
        case .nutrition: NutritionView()
        case .complaints: ComplaintsView()
        case .weather: WeatherView()
        case .achievements: AchievementsView()
        case .share: ShareAppView()
        case .profiles: ProfilesView()
        case .labMarker(let key): LabMarkerView(markerKey: key)
        case .sleepNight: SleepNightView()
        case .sleepPlan: SleepPlannerView()
        case .hendaAge: HendaAgeView()
        case .mealPlan: WeekMealView()
        case .askAI: AskAIView()
        case .summaries: PeriodSummaryView()
        case .documents: ProfileDocumentsView()
        case .origin: OriginView()
        case .geneReport: GeneReportView()
        case .figure: BodyFigureView()
        case .vital(let kind): VitalDetailView(kind: kind)
        }
    }
}

/// Körper-Tab: Empfehlungen, Blutwerte, Waage, Fitness, Energie, Gene, Import/Export.
struct BodyView: View {
    @Environment(AppModel.self) private var model
    @State private var showImporter = false
    @State private var importing = false
    @State private var feedback: BodyImportFeedback?
    @State private var showLabSheet = false
    @State private var showBodySheet = false
    @State private var showAllRecommendations = false

    static let importTypes: [UTType] = [.json, .plainText, .commaSeparatedText, .zip, .data]

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.bodyPath) {
            ZStack {
                Theme.bg.ignoresSafeArea()
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 14) {
                            OtherProfileBanner()
                            quickLinks
                            if importing { importingBanner }
                            if let feedback { feedbackBanner(feedback) }
                            if !model.hasBodyData { welcomeCard }
                            recommendationsCard.id("empfehlungen")
                            labsCard.id("blutwerte")
                            measurementsCard.id("messungen")
                            if model.isDeviceProfileActive { fitnessCard.id("fitness") }
                            energyCard.id("energie")
                            genesCard.id("gene")
                            dataCard.id("daten")
                            Text(model.loc("Schätzungen und Hinweise, keine Diagnose. Verbraucher-Gentests sind nicht klinisch validiert.", "Estimates and hints, not a diagnosis. Consumer gene tests are not clinically validated."))
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                    .onChange(of: model.bodyScrollTarget) { _, target in
                        guard let target else { return }
                        withAnimation { proxy.scrollTo(target, anchor: .top) }
                        model.bodyScrollTarget = nil
                    }
                    .task {
                        // Deep-Link kam, bevor der Tab sichtbar war: nach dem ersten Layout springen.
                        guard let target = model.bodyScrollTarget else { return }
                        try? await Task.sleep(nanoseconds: 300_000_000)
                        proxy.scrollTo(target, anchor: .top)
                        model.bodyScrollTarget = nil
                    }
                }
            }
            .navigationTitle(model.loc("Körper", "Body"))
            .navigationDestination(for: BodyRoute.self) { route in
                route.destination
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ProfileSwitcherButton()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { showLabSheet = true } label: { Label(model.loc("Blutwert eintragen", "Add lab value"), systemImage: "drop") }
                        Button { showBodySheet = true } label: { Label(model.loc("Messung eintragen", "Add measurement"), systemImage: "scalemass") }
                        Button { showImporter = true } label: { Label(model.loc("Datei einlesen", "Import file"), systemImage: "square.and.arrow.down") }
                    } label: {
                        Image(systemName: "plus.circle.fill")
                    }
                    .accessibilityLabel(model.loc("Hinzufügen", "Add"))
                }
            }
            .sheet(isPresented: $showLabSheet) { LabEntrySheet() }
            .sheet(isPresented: $showBodySheet) { BodyEntrySheet() }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: Self.importTypes, allowsMultipleSelection: true) { result in
                handleImport(result)
            }
        }
    }

    // MARK: - Import

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard !urls.isEmpty else { return }
            importing = true
            feedback = nil
            Task {
                let outcome = await model.importFiles(urls)
                feedback = outcome
                importing = false
            }
        case .failure(let error):
            feedback = BodyImportFeedback(ok: false, message: error.localizedDescription)
        }
    }

    private var importingBanner: some View {
        SectionCard {
            HStack(spacing: 10) {
                ProgressView()
                Text(model.loc("Lese Datei …", "Reading file …"))
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func feedbackBanner(_ fb: BodyImportFeedback) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: fb.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(fb.ok ? Theme.green : Theme.orange)
            Text(fb.message)
                .font(.footnote)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button {
                feedback = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.textSecondary)
            }
            .accessibilityLabel(model.loc("Schließen", "Close"))
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill((fb.ok ? Theme.green : Theme.orange).opacity(0.12)))
    }

    // MARK: - Schnellzugriff

    private var quickLinks: some View {
        let tiles: [(BodyRoute, String, String, String)] = [
            (.figure, model.loc("Körperfigur", "Body figure"), model.loc("Drehen, vergrößern, antippen", "Rotate, zoom, tap"), "figure.stand"),
            (.summaries, model.loc("Wochen & Monate", "Weeks & months"), model.loc("Rückblick & Normalbereiche", "Summary & reference ranges"), "calendar"),
            (.documents, model.loc("Originalbefunde", "Original reports"), model.loc("Alle Dokumente dieses Profils", "All documents for this profile"), "doc.text.magnifyingglass"),
            (.labs, model.loc("Laborverlauf", "Lab history"), model.loc("Werte über Jahre", "Values over years"), "chart.line.uptrend.xyaxis"),
            (.origin, model.loc("Herkunft", "Origins"), model.loc("Karte, Vater, Mutter", "Map, father, mother"), "globe.europe.africa.fill"),
            (.geneReport, model.loc("DNA-Übersicht", "DNA overview"), model.loc("Risiken, Medikamente", "Risks, medication"), "list.clipboard.fill"),
            (.mealPlan, model.loc("Essensplan", "Meal plan"), model.loc("Passend zu den Werten", "Fits your labs"), "takeoutbag.and.cup.and.straw.fill"),
            (.askAI, model.loc("KI fragen", "Ask AI"), model.loc("Mit allen Daten", "With all data"), "sparkles"),
            (.hendaAge, model.loc("Henda-Alter", "Henda age"), model.loc("Schätzung, 9 Werte", "Estimate, 9 factors"), "hourglass"),
            (.sleepNight, model.loc("Schlaf im Detail", "Sleep in detail"), model.loc("Phasen, Puls, HRV", "Stages, HR, HRV"), "bed.double.fill"),
            (.sleepPlan, model.loc("Schlafplaner", "Sleep planner"), model.loc("Bedarf & Zubettgehen", "Need & bedtime"), "alarm.fill"),
            (.heart, model.loc("Herz", "Heart"), model.loc("Puls, EKG, Hebel", "HR, ECG, levers"), "heart.fill"),
            (.training, "Training", model.loc("Plan & Routinen", "Plan & routines"), "figure.run"),
            (.nutrition, model.loc("Ernährung", "Nutrition"), model.loc("Essen & Ziele", "Food & goals"), "fork.knife"),
            (.complaints, model.loc("Beschwerden", "Symptoms"), model.loc("Auslöser im Essen finden", "Find food triggers"), "magnifyingglass"),
            (.dnaPlan, model.loc("DNA-Plan", "DNA plan"), model.loc("Gene → Schritte", "Genes → steps"), "allergens"),
            (.weather, model.loc("Wetter", "Weather"), model.loc("Sonne, Luft, Pollen", "Sun, air, pollen"), "cloud.sun.fill"),
            (.achievements, model.loc("Erfolge", "Achievements"), model.loc("Serien & Abzeichen", "Streaks & badges"), "trophy.fill"),
            (.trends, "Trends", model.loc("HRV, Puls, Schlaf", "HRV, HR, sleep"), "chart.xyaxis.line"),
            (.doctor, model.loc("Arztbericht", "Doctor report"), model.loc("PDF mit Fragen", "PDF with questions"), "doc.text.fill"),
        ]
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(Array(tiles.enumerated()), id: \.offset) { index, tile in
                NavigationLink(value: tile.0) {
                    HubTile(title: tile.1, subtitle: tile.2, symbol: tile.3)
                }
                .buttonStyle(PressableStyle())
                .appear(delay: Double(index) * 0.03)
            }
        }
    }

    private var welcomeCard: some View {
        SectionCard(model.loc("Daten übernehmen", "Bring your data")) {
            VStack(alignment: .leading, spacing: 10) {
                Text(model.loc("Neu: Laborwerte als CSV (Spalten datum, name, wert …) oder eine Henda-Profil-Datei über „Datei einlesen“ laden. Blutwerte, Waage und Gene aus der Henda-Web-App holst du so: dort Mehr → Daten → „Als Datei sichern“ → In Dateien sichern. Dann hier „Datei einlesen“ und die Datei wählen.", "Get lab values, scale and genes from the Henda web app: there More → Data → Save as file → Save to Files. Then tap Import file here."))
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(model.loc("Auch direkt möglich: DNA-Rohdaten (23andMe, AncestryDNA, MyHeritage – auch als ZIP) oder Werte von Hand eintragen.", "Also possible: raw DNA files (23andMe, AncestryDNA, MyHeritage – ZIP works too) or enter values by hand."))
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button {
                        showImporter = true
                    } label: {
                        Label(model.loc("Datei einlesen", "Import file"), systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle())
                    .tint(Theme.teal)
                    Button {
                        showLabSheet = true
                    } label: {
                        Label(model.loc("Blutwert", "Lab value"), systemImage: "drop")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GhostButtonStyle(compact: true))
                }
            }
        }
    }

    // MARK: - Empfehlungen

    @ViewBuilder
    private var recommendationsCard: some View {
        let recs = model.bodyRecommendations
        if !recs.isEmpty {
            SectionCard(model.loc("Was jetzt zählt", "What matters now")) {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(showAllRecommendations ? recs : Array(recs.prefix(4))) { rec in
                        RecommendationRow(rec: rec)
                    }
                    if recs.count > 4 {
                        Button(showAllRecommendations ? model.loc("Weniger anzeigen", "Show less") : model.loc("Alle \(recs.count) anzeigen", "Show all \(recs.count)")) {
                            withAnimation { showAllRecommendations.toggle() }
                        }
                        .font(.footnote.weight(.semibold))
                    }
                }
            }
        }
    }

    // MARK: - Blutwerte

    private var labsCard: some View {
        let series = model.labSeries
        let outside = series.filter { $0.latest?.status == .high || $0.latest?.status == .low }
        let known = series.filter { s in LabDefinition.find(s.key) != nil && !outside.contains(where: { $0.key == s.key }) }
        let shown = Array((outside + known).prefix(8))
        let lastDay = LabTrends.drawDays(model.bodyFile.labs).first
        return SectionCard(model.loc("Blutwerte", "Lab values")) {
            VStack(alignment: .leading, spacing: 12) {
                if series.isEmpty {
                    Text(model.loc("Noch keine Blutwerte. Trag sie vom Laborbefund ab oder lade eine CSV/Profil-Datei – die App zeigt dann den Verlauf über alle Jahre.", "No lab values yet. Copy them from your lab report or import a CSV/profile file – the app then shows the history over all years."))
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    if let lastDay {
                        Text(model.loc("\(series.count) Werte · letzte Abnahme \(Fmt.dayShort(lastDay)) · \(outside.count) außerhalb der Referenz", "\(series.count) values · last draw \(Fmt.dayShort(lastDay)) · \(outside.count) out of range"))
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    ForEach(shown) { s in
                        NavigationLink(value: BodyRoute.labMarker(s.key)) {
                            LabSeriesRow(series: s)
                        }
                        .buttonStyle(.plain)
                    }
                }
                HStack {
                    Button {
                        showLabSheet = true
                    } label: {
                        Label(model.loc("Eintragen", "Add"), systemImage: "plus")
                    }
                    Spacer()
                    if !model.bodyFile.labs.isEmpty {
                        NavigationLink(value: BodyRoute.labs) {
                            Text(model.loc("Verlauf aller \(series.count) Werte", "History of all \(series.count) values"))
                        }
                    }
                }
                .font(.footnote.weight(.semibold))
            }
        }
    }

    // MARK: - Waage & Maßband

    private var measurementsCard: some View {
        let weights = model.bodyFile.body.compactMap { entry -> (date: Date, kg: Double)? in
            guard let w = entry.weight, let d = DayKey.date(from: entry.date) else { return nil }
            return (d, w)
        }
        let whtr = BodyMath.waistToHeight(waistCm: model.latestWaist, heightCm: model.personHeight)
        return SectionCard(model.loc("Waage & Maßband", "Scale & tape")) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    StatCell(label: model.loc("Gewicht", "Weight"),
                             value: "\(BodyFormat.de(model.personWeight, 1)) kg",
                             sub: model.latestWeight == nil ? model.loc("aus dem Profil", "from profile") : nil)
                    StatCell(label: "BMI", value: BodyFormat.de(model.bmi, 1),
                             color: (model.bmi ?? 22) < 20 ? Theme.orange : Theme.textPrimary)
                    StatCell(label: model.loc("Taille", "Waist"), value: model.latestWaist.map { "\(BodyFormat.de($0, 1)) cm" } ?? "–",
                             sub: whtr.map { model.loc("Taille/Größe ", "Waist/height ") + BodyFormat.de($0, 2) })
                }
                if let fat = model.latestBodyFat {
                    Text(model.loc("Körperfett laut Waage: \(BodyFormat.de(fat, 1)) % – Heimwaagen schätzen grob, der Verlauf zählt mehr als der Wert.", "Body fat (scale): \(BodyFormat.de(fat, 1)) % – home scales are rough, the trend matters more."))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if weights.count >= 2 {
                    Chart(weights, id: \.date) { point in
                        LineMark(x: .value("Tag", point.date), y: .value("kg", point.kg))
                            .interpolationMethod(.monotone)
                            .foregroundStyle(Theme.teal)
                        PointMark(x: .value("Tag", point.date), y: .value("kg", point.kg))
                            .foregroundStyle(Theme.teal)
                            .symbolSize(20)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .interactiveChart("Gewicht", readings: weights.map { ChartReading(date: $0.date, label: "Gewicht", value: decimal($0.kg, 2) + " kg") }, height: 150)
                }
                if let trend = model.weightTrend {
                    let sign = trend.perWeek > 0 ? "+" : ""
                    Text(model.loc("Trend: \(sign)\(BodyFormat.de(trend.perWeek, 2)) kg pro Woche (≈ \(sign)\(BodyFormat.de(trend.kcalPerDay, 0)) kcal/Tag Bilanz, grobe Näherung).", "Trend: \(sign)\(BodyFormat.de(trend.perWeek, 2)) kg per week (≈ \(sign)\(BodyFormat.de(trend.kcalPerDay, 0)) kcal/day balance, rough estimate)."))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    Button {
                        showBodySheet = true
                    } label: {
                        Label(model.loc("Messung eintragen", "Add measurement"), systemImage: "plus")
                    }
                    Spacer()
                    if !model.bodyFile.body.isEmpty {
                        NavigationLink(value: BodyRoute.measurements) {
                            Text(model.loc("Alle (\(model.bodyFile.body.count))", "All (\(model.bodyFile.body.count))"))
                        }
                    }
                }
                .font(.footnote.weight(.semibold))
            }
        }
    }

    // MARK: - Fitness

    @ViewBuilder
    private var fitnessCard: some View {
        if let fitness = model.latestFitness, let vo2 = fitness.vo2max {
            let norm = AgeNorms.vo2max(age: Double(model.age), sex: model.sex)
            SectionCard(model.loc("Fitness", "Fitness")) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top) {
                        StatCell(label: "VO₂max", value: BodyFormat.de(vo2, 1),
                                 sub: fitness.vo2maxEstimated ? model.loc("geschätzt aus Puls", "estimated from HR") : model.loc("gemessen", "measured"),
                                 color: vo2 >= norm ? Theme.green : Theme.yellow)
                        StatCell(label: model.loc("Fitness-Alter", "Fitness age"), value: fitness.fitnessAge.map { BodyFormat.de($0, 0) } ?? "–",
                                 sub: model.loc("echt: \(model.age)", "actual: \(model.age)"))
                        StatCell(label: model.loc("Norm in deinem Alter", "Norm for your age"), value: BodyFormat.de(norm, 1))
                    }
                    Text(model.loc("VO₂max ist einer der stärksten Einzelwerte für Lebenserwartung. Mehr Ausdauer (2–3 Einheiten pro Woche, eine davon intensiv) hebt ihn am schnellsten.", "VO₂max is one of the strongest single predictors of lifespan. More endurance work (2–3 sessions a week, one intense) raises it fastest."))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - Energie

    @ViewBuilder
    private var energyCard: some View {
        if let energy = model.energyEstimate {
            SectionCard(model.loc("Energiebedarf", "Energy needs")) {
                VStack(alignment: .leading, spacing: 10) {
                    Picker(model.loc("Aktivität", "Activity"), selection: Binding(
                        get: { model.bodyFile.pal },
                        set: { model.setPAL($0) }
                    )) {
                        ForEach(BodyMath.palOptions, id: \.value) { option in
                            Text(option.label).tag(option.value)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(Theme.teal)
                    HStack(alignment: .top) {
                        StatCell(label: model.loc("Gesamtbedarf", "Total"), value: "\(BodyFormat.de(energy.tdee, 0)) kcal", color: Theme.orange)
                        StatCell(label: model.loc("Grundumsatz", "BMR"), value: "\(BodyFormat.de(energy.bmr, 0)) kcal")
                        StatCell(label: "Protein", value: "\(BodyFormat.de(energy.proteinLow, 0))–\(BodyFormat.de(energy.proteinHigh, 0)) g")
                    }
                    Text(model.loc("Aufbauen ≈ \(BodyFormat.de(energy.gain, 0)) kcal, Abnehmen ≈ \(BodyFormat.de(energy.cut, 0)) kcal pro Tag. Formel nach Mifflin-St Jeor – auf ±10 % genau; die Waage über 2–3 Wochen zeigt, ob es passt.", "Gain ≈ \(BodyFormat.de(energy.gain, 0)) kcal, cut ≈ \(BodyFormat.de(energy.cut, 0)) kcal per day. Mifflin-St Jeor formula – about ±10 %; the scale over 2–3 weeks tells you if it fits."))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - Gene

    private var genesCard: some View {
        SectionCard(model.loc("Gene", "Genes")) {
            VStack(alignment: .leading, spacing: 12) {
                if model.bodyFile.genbericht != nil {
                    NavigationLink(value: BodyRoute.geneReport) {
                        Label(model.loc("DNA-Übersicht öffnen", "Open DNA overview"), systemImage: "list.clipboard.fill")
                            .font(.subheadline.weight(.semibold))
                    }
                }
                if let dna = model.bodyFile.dna {
                    let findings = model.dnaFindings
                    let attention = findings.filter { $0.flag == .attention }
                    HStack {
                        StatCell(label: model.loc("beachten", "notable"), value: "\(attention.count)", color: attention.isEmpty ? Theme.textPrimary : Theme.orange)
                        StatCell(label: model.loc("günstig", "favourable"), value: "\(findings.filter { $0.flag == .good }.count)", color: Theme.green)
                        StatCell(label: model.loc("nicht auf dem Chip", "not on chip"), value: "\(findings.filter { $0.flag == .unknown }.count)")
                    }
                    ForEach(attention.prefix(4)) { finding in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(finding.variant.gene)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Text(finding.text)
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    NavigationLink(value: BodyRoute.genes) {
                        Text(model.loc("Alle \(findings.count) Varianten · \(dna.format)", "All \(findings.count) variants · \(dna.format)"))
                            .font(.footnote.weight(.semibold))
                    }
                } else {
                    Text(model.loc("DNA-Rohdaten einlesen (23andMe, AncestryDNA, MyHeritage). Ausgewertet und gespeichert werden nur \(DNAPanel.variants.count) gut belegte Varianten – nicht die ganze Datei.", "Import raw DNA (23andMe, AncestryDNA, MyHeritage). Only \(DNAPanel.variants.count) well-studied variants are read and stored – not the whole file."))
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        showImporter = true
                    } label: {
                        Label(model.loc("DNA-Datei wählen", "Choose DNA file"), systemImage: "square.and.arrow.down")
                    }
                    .font(.footnote.weight(.semibold))
                }
            }
        }
    }

    // MARK: - Daten

    private var dataCard: some View {
        SectionCard(model.loc("Daten", "Data")) {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    showImporter = true
                } label: {
                    Label(model.loc("Datei einlesen (Web-Sicherung oder DNA)", "Import file (web backup or DNA)"), systemImage: "square.and.arrow.down")
                }
                if model.hasBodyData || !model.bodyFile.notes.isEmpty {
                    ShareLink(item: model.activeProfileExport, preview: SharePreview(model.loc("Henda Profil", "Henda profile"))) {
                        Label(model.loc("Profil mit Daten sichern", "Export profile with data"), systemImage: "square.and.arrow.up")
                    }
                }
                Text(model.loc("Die Sicherung enthält nur dieses Profil mit seiner Personenkennung. Laborwerte, Körpermessungen, DNA und Notizen anderer Personen sind nicht enthalten.", "The export contains only this profile and its person identifier. Other people's labs, body measurements, DNA and notes are excluded."))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.footnote.weight(.semibold))
        }
    }
}

// MARK: - Bausteine

/// Kachel im Körper-Hub: Symbol oben, Titel, zweizeiliger Untertitel.
struct HubTile: View {
    let title: String
    let subtitle: String
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: symbol)
                    .font(.headline)
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Theme.accent))
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.textTertiary)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.cardGradient))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1))
        .contentShape(Rectangle())
    }
}

struct QuickTile: View {
    let title: String
    let subtitle: String
    let symbol: String
    let color: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(color)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(color.opacity(0.15)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
        .contentShape(Rectangle())
    }
}

struct RecommendationRow: View {
    let rec: Recommendation

    private var color: Color {
        switch rec.priority {
        case 1: return Theme.red
        case 2: return Theme.yellow
        default: return Theme.teal
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(color)
                .frame(width: 4)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    PillBadge(text: rec.kind.label, color: color)
                    Text("Evidenz \(rec.evidence.label)")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
                Text(rec.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(rec.text)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct LabRow: View {
    let definition: LabDefinition
    let entry: LabEntry

    var body: some View {
        let status = definition.status(entry.value)
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(definition.label)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                Text("\(Fmt.dayShort(entry.date)) · Ref. \(definition.reference)")
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                Text("\(BodyFormat.compact(entry.value)) \(definition.unit)")
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                PillBadge(text: status.label, color: Self.color(status))
            }
        }
    }

    static func color(_ status: LabStatus) -> Color {
        switch status {
        case .ok: return Theme.green
        case .borderline: return Theme.yellow
        case .high, .low: return Theme.red
        }
    }
}
