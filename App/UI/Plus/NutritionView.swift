import SwiftUI
import Vision
import VisionKit

/// Einfache Ernährung: Schnellwahl, Suche und Barcode (Open Food Facts), Tagesziele, Gen-Hinweise.
struct NutritionView: View {
    @Environment(AppModel.self) private var model
    @State private var dayKey = DayKey.today()
    @State private var query = ""
    @State private var results: [FoodProduct] = []
    @State private var searching = false
    @State private var searchError: String?
    @State private var pick: FoodProduct?
    @State private var showScanner = false
    @State private var showManual = false
    @State private var hints: [String] = []
    @State private var added = 0
    @State private var showPhoto = false
    @AppStorage("complaints.onFood") private var showComplaints = true

    var body: some View {
        let entries = model.foodEntries(on: dayKey)
        let totals = NutritionMath.totals(entries)
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    dayPicker
                    ringsCard(totals)
                    if !hints.isEmpty { hintsCard }
                    photoCard
                    planCard
                    if showComplaints { ComplaintsRow() }
                    quickAdd
                    searchCard
                    entriesCard(entries)
                    Text(model.loc("Produktdaten von Open Food Facts (offene Datenbank, von Nutzern gepflegt – Werte können abweichen). Gesucht wird nur der Suchbegriff bzw. Barcode, keine Gesundheitsdaten.",
                                   "Product data from Open Food Facts (open, community-maintained – values may differ). Only the search term or barcode is sent, never health data."))
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
        }
        .navigationTitle(model.loc("Ernährung", "Nutrition"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $pick) { product in
            FoodAmountSheet(product: product, dayKey: dayKey) { entry in
                hints = model.addFood(entry)
                added += 1
            }
            .environment(model)
            .presentationDetents([.medium, .large])
            .presentationBackground(Theme.bg)
        }
        .sheet(isPresented: $showScanner) {
            BarcodeScannerSheet { code in
                showScanner = false
                Task { await lookup(barcode: code) }
            }
            .environment(model)
        }
        .sheet(isPresented: $showManual) {
            ManualFoodSheet(dayKey: dayKey) { entry in
                hints = model.addFood(entry)
                added += 1
            }
            .environment(model)
            .presentationDetents([.large])
            .presentationBackground(Theme.bg)
        }
        .sheet(isPresented: $showPhoto) {
            FoodPhotoView(dayKey: dayKey, preview: demoPhoto) { found in
                hints = found
                added += 1
            }
            .environment(model)
        }
        .task {
            guard model.openFoodPhoto else { return }
            model.openFoodPhoto = false
            showPhoto = true
        }
        .sensoryFeedback(.success, trigger: added)
    }

    /// Beispielbild für automatische Bildschirmfotos (Datei „essen.jpg“ im Dokumente-Ordner des Simulators).
    private var demoPhoto: UIImage? {
        guard ProcessInfo.processInfo.arguments.contains("-hendaScreenshotDemo") else { return nil }
        return UIImage(contentsOfFile: URL.documentsDirectory.appendingPathComponent("essen.jpg").path)
    }

    /// Was der Wochenplan für diesen Tag vorschlägt.
    @ViewBuilder
    private var planCard: some View {
        let plan = model.weekPlan()
        if let day = plan.day(dayKey) {
            SectionCard(model.loc("Vorschlag für den Tag", "Suggested for the day")) {
                MealStrip(day: day, rhythm: plan.rhythm)
            }
        }
    }

    private var photoCard: some View {
        HStack(spacing: 10) {
            Button { showPhoto = true } label: { Label(model.loc("Essen fotografieren", "Photograph food"), systemImage: "camera.fill").frame(maxWidth: .infinity) }
                .buttonStyle(PillButtonStyle())
            NavigationLink { WeekMealView() } label: {
                Image(systemName: "calendar").font(.headline).foregroundStyle(Theme.textPrimary).frame(width: 54, height: 50).background(Capsule().fill(Theme.cardElevated))
            }
            .accessibilityLabel(model.loc("Essensplan der Woche", "Weekly meal plan"))
        }
    }

    private var dayPicker: some View {
        HStack {
            Button { withAnimation(.snappy) { dayKey = DayKey.addDays(dayKey, -1) } } label: { Image(systemName: "chevron.left") }
            Spacer()
            Text(dayKey == DayKey.today() ? model.loc("Heute", "Today") : Fmt.dayTitle(dayKey))
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
                .contentTransition(.opacity)
            Spacer()
            Button { withAnimation(.snappy) { dayKey = DayKey.addDays(dayKey, 1) } } label: { Image(systemName: "chevron.right") }
                .disabled(dayKey >= DayKey.today())
                .opacity(dayKey >= DayKey.today() ? 0.3 : 1)
        }
        .font(.headline)
        .foregroundStyle(Theme.textPrimary)
        .padding(.horizontal, 6)
    }

    private func ringsCard(_ t: NutritionTotals) -> some View {
        let target = model.nutritionTargets
        return SectionCard {
            VStack(spacing: 14) {
                HStack(spacing: 10) {
                    ring(t.kcal, of: target == nil ? nil : model.weekPlan().targetKcal, label: "kcal", big: true)
                    ring(t.protein, of: target?.proteinLow, label: model.loc("g Protein", "g protein"))
                    ring(t.fiber, of: target?.fiber ?? 30, label: model.loc("g Ballaststoffe", "g fibre"))
                }
                HStack(spacing: 12) {
                    StatCell(label: model.loc("Kohlenhydrate", "Carbs"), value: "\(Int(t.carbs.rounded())) g")
                    StatCell(label: model.loc("Fett", "Fat"), value: "\(Int(t.fat.rounded())) g")
                    if let target {
                        StatCell(label: model.loc("Protein-Ziel", "Protein goal"), value: "\(Int(target.proteinLow))–\(Int(target.proteinHigh)) g")
                    }
                }
                if let target {
                    Text(target.reason + model.loc(" Energiebedarf aus Profil, Schritten und Training geschätzt.", " Energy need estimated from profile, steps and training."))
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(model.loc("Für persönliche Ziele: Gewicht, Größe und Alter im Profil eintragen.", "For personal goals, add weight, height and age to your profile."))
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    private func ring(_ value: Double, of target: Double?, label: String, big: Bool = false) -> some View {
        let fraction = target.map { $0 > 0 ? value / $0 : 0 } ?? 0
        return VStack(spacing: 6) {
            RingGauge(progress: min(1, fraction), color: fraction > 1.15 && big ? Theme.yellow : (big ? Theme.foodOrange : label.contains("rotein") ? Color(hex: 0xFF7A6B) : Theme.green), lineWidth: big ? 10 : 8) {
                VStack(spacing: 0) {
                    Text("\(Int(value.rounded()))")
                        .font(.system(big ? .title3 : .headline, design: .rounded).weight(.bold).monospacedDigit())
                        .foregroundStyle(Theme.textPrimary)
                        .contentTransition(.numericText(value: value))
                    if let target {
                        Text("/ \(Int(target.rounded()))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            .frame(width: big ? 110 : 88, height: big ? 110 : 88)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var hintsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(model.loc("Hinweise für dich", "Hints for you"), systemImage: "lightbulb.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Button { withAnimation { hints = [] } } label: { Image(systemName: "xmark").font(.caption) }
                    .foregroundStyle(Theme.textSecondary)
            }
            ForEach(hints, id: \.self) { hint in
                Text(hint)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
        .transition(.scale(scale: 0.95).combined(with: .opacity))
    }

    private var quickAdd: some View {
        SectionCard(model.loc("Schnell eintragen", "Quick add")) {
            VStack(spacing: 12) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                    ForEach(NutritionMath.presets) { p in
                        Button { pick = p } label: {
                            VStack(spacing: 5) {
                                FoodImage(name: DishArt.picture(for: p.name)).frame(width: 40, height: 40)
                                Text(p.name)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .padding(.horizontal, 6)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.06)))
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                HStack(spacing: 10) {
                    Button { showScanner = true } label: { Label(model.loc("Barcode", "Barcode"), systemImage: "barcode.viewfinder").frame(maxWidth: .infinity) }
                        .buttonStyle(PillButtonStyle(compact: true))
                    Button { showManual = true } label: { Label(model.loc("Von Hand", "Manual"), systemImage: "square.and.pencil").frame(maxWidth: .infinity) }
                        .buttonStyle(GhostButtonStyle(compact: true))
                }
            }
        }
    }

    private var searchCard: some View {
        SectionCard(model.loc("Lebensmittel suchen", "Search food")) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.textSecondary)
                    TextField(model.loc("z. B. Skyr, Vollkornbrot", "e.g. skyr, rye bread"), text: $query)
                        .submitLabel(.search)
                        .onSubmit { Task { await search() } }
                        .foregroundStyle(Theme.textPrimary)
                    if searching { ProgressView().tint(.white) }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.06)))
                if let searchError {
                    Text(searchError).font(.caption).foregroundStyle(Theme.orange)
                }
                ForEach(results) { p in
                    Button { pick = p } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name).font(.subheadline).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                Text([p.brand, "\(Int(p.kcal100.rounded())) kcal · \(BodyFormat.compact(p.protein100)) g Protein / 100 g"].compactMap { $0 }.joined(separator: " · "))
                                    .font(.caption2).foregroundStyle(Theme.textSecondary).lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "plus.circle.fill").foregroundStyle(Theme.textPrimary)
                        }
                    }
                    .buttonStyle(PressableStyle())
                }
            }
        }
    }

    private func entriesCard(_ entries: [FoodEntry]) -> some View {
        SectionCard(model.loc("Eingetragen", "Logged")) {
            if entries.isEmpty {
                EmptyDataHint(text: model.loc("Noch nichts eingetragen. Ein paar Einträge pro Tag reichen – es geht um Muster, nicht um Gramm.",
                                              "Nothing logged yet. A few entries a day are enough – patterns matter, not grams."))
            } else {
                VStack(spacing: 10) {
                    ForEach(entries) { e in
                        HStack(spacing: 10) {
                            Text(Fmt.clock(e.time))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(Theme.textTertiary)
                                .frame(width: 42, alignment: .leading)
                            FoodImage(name: DishArt.picture(for: e.name)).frame(width: 30, height: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.name).font(.subheadline).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                Text((e.grams.map { "\(Int($0.rounded())) g · " } ?? "") + (ComplaintEngine.hasNoNutrition(e) ? model.loc("ohne Nährwerte", "no nutrition data") : "\(Int(e.protein.rounded())) g Protein")
                                     + (e.tags.isEmpty ? "" : " · " + e.tags.map { $0.label(model.language) }.sorted().joined(separator: ", ")))
                                    .font(.caption2).foregroundStyle(Theme.textSecondary).lineLimit(1)
                            }
                            Spacer()
                            Text(ComplaintEngine.hasNoNutrition(e) ? "–" : "\(Int(e.kcal.rounded()))")
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Button {
                                withAnimation { model.deleteFood(id: e.id) }
                                Haptics.tap()
                            } label: {
                                Image(systemName: "minus.circle").foregroundStyle(Theme.textTertiary)
                            }
                            .buttonStyle(.plain)
                        }
                        .transition(.opacity.combined(with: .move(edge: .leading)))
                    }
                }
            }
        }
    }

    // MARK: Netzwerk (Open Food Facts, ohne Schlüssel)

    static func request(_ url: URL) -> URLRequest {
        var r = URLRequest(url: url, timeoutInterval: 15)
        r.setValue("Henda/0.4 (iOS)", forHTTPHeaderField: "User-Agent")
        return r
    }

    private func search() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2, let url = OpenFoodFacts.searchURL(q) else { return }
        searching = true
        searchError = nil
        defer { searching = false }
        do {
            let (data, _) = try await URLSession.shared.data(for: Self.request(url))
            let found = OpenFoodFacts.parseSearch(data)
            withAnimation(.snappy) { results = Array(found.prefix(12)) }
            if found.isEmpty { searchError = model.loc("Nichts gefunden. Anders schreiben oder von Hand eintragen.", "Nothing found. Try another spelling or log manually.") }
        } catch {
            searchError = model.loc("Suche nicht erreichbar (offline?).", "Search unavailable (offline?).")
        }
    }

    private func lookup(barcode: String) async {
        guard let url = OpenFoodFacts.productURL(barcode: barcode) else { return }
        searching = true
        searchError = nil
        defer { searching = false }
        do {
            let (data, _) = try await URLSession.shared.data(for: Self.request(url))
            if let product = OpenFoodFacts.parseProduct(data) {
                pick = product
            } else {
                searchError = model.loc("Barcode \(barcode) nicht in Open Food Facts. Bitte von Hand eintragen.", "Barcode \(barcode) not in Open Food Facts. Please log manually.")
            }
        } catch {
            searchError = model.loc("Produktsuche nicht erreichbar (offline?).", "Lookup unavailable (offline?).")
        }
    }
}

// MARK: - Menge wählen

struct FoodAmountSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let product: FoodProduct
    let dayKey: String
    let onAdd: (FoodEntry) -> Void
    @State private var grams: Double = 100
    @State private var time = Date()

    var body: some View {
        let entry = product.entry(grams: grams, date: dayKey, time: entryTime)
        VStack(alignment: .leading, spacing: 18) {
            Capsule().fill(Color.white.opacity(0.2)).frame(width: 40, height: 5).frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 4) {
                Text(product.name).font(.title3.weight(.bold)).foregroundStyle(Theme.textPrimary)
                if let brand = product.brand { Text(brand).font(.caption).foregroundStyle(Theme.textSecondary) }
            }
            HStack(alignment: .firstTextBaseline) {
                Text("\(Int(grams.rounded())) g")
                    .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Theme.textPrimary)
                    .contentTransition(.numericText(value: grams))
                Spacer()
                Text("\(Int(entry.kcal.rounded())) kcal")
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.textPrimary)
                    .contentTransition(.numericText(value: entry.kcal))
            }
            Slider(value: $grams, in: 5...max(600, (product.servingGrams ?? 0) * 3), step: 5)
                .tint(.white)
                .sensoryFeedback(.selection, trigger: Int(grams / 25))
            if let serving = product.servingGrams, serving > 0 {
                HStack(spacing: 8) {
                    ForEach([0.5, 1, 2], id: \.self) { f in
                        Button { withAnimation(.snappy) { grams = (serving * f).rounded() } } label: {
                            Text(f == 0.5 ? model.loc("½ Portion", "½ serving") : (f == 1 ? model.loc("1 Portion", "1 serving") : model.loc("2 Portionen", "2 servings")))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GhostButtonStyle(compact: true))
                    }
                }
            }
            HStack(spacing: 12) {
                StatCell(label: "Protein", value: "\(BodyFormat.compact(entry.protein)) g")
                StatCell(label: model.loc("Kohlenh.", "Carbs"), value: "\(Int(entry.carbs.rounded())) g")
                StatCell(label: model.loc("Fett", "Fat"), value: "\(Int(entry.fat.rounded())) g")
            }
            DatePicker(model.loc("Uhrzeit", "Time"), selection: $time, displayedComponents: .hourAndMinute)
                .foregroundStyle(Theme.textPrimary)
                .tint(.white)
            Button {
                onAdd(entry)
                dismiss()
            } label: {
                Label(model.loc("Eintragen", "Add"), systemImage: "plus").frame(maxWidth: .infinity)
            }
            .buttonStyle(PillButtonStyle())
            Spacer(minLength: 0)
        }
        .padding(20)
        .onAppear { grams = product.servingGrams ?? 100 }
    }

    /// Uhrzeit auf den gewählten Tag legen.
    private var entryTime: Date {
        guard let day = DayKey.date(from: dayKey) else { return time }
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        return Calendar.current.date(bySettingHour: c.hour ?? 12, minute: c.minute ?? 0, second: 0, of: day) ?? time
    }
}

// MARK: - Von Hand

struct ManualFoodSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let dayKey: String
    let onAdd: (FoodEntry) -> Void
    @State private var name = ""
    @State private var kcal = ""
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fat = ""
    @State private var tags: Set<FoodTag> = []
    @State private var time = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(model.loc("Name", "Name"), text: $name)
                    number(model.loc("Kalorien (kcal)", "Calories (kcal)"), $kcal)
                    number(model.loc("Protein (g)", "Protein (g)"), $protein)
                    number(model.loc("Kohlenhydrate (g)", "Carbs (g)"), $carbs)
                    number(model.loc("Fett (g)", "Fat (g)"), $fat)
                    DatePicker(model.loc("Uhrzeit", "Time"), selection: $time, displayedComponents: .hourAndMinute)
                }
                Section(model.loc("Enthält", "Contains")) {
                    ForEach(FoodTag.allCases, id: \.self) { tag in
                        Toggle(tag.label(model.language), isOn: Binding(get: { tags.contains(tag) }, set: { on in
                            if on { tags.insert(tag) } else { tags.remove(tag) }
                        }))
                        .tint(.white)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle(model.loc("Von Hand", "Manual"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(model.loc("Abbrechen", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(model.loc("Eintragen", "Add")) {
                        let day = DayKey.date(from: dayKey) ?? Date()
                        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
                        let t = Calendar.current.date(bySettingHour: c.hour ?? 12, minute: c.minute ?? 0, second: 0, of: day) ?? time
                        onAdd(FoodEntry(date: dayKey, time: t, name: name.trimmingCharacters(in: .whitespaces),
                                        kcal: value(kcal), protein: value(protein), carbs: value(carbs), fat: value(fat), tags: tags))
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func number(_ label: String, _ text: Binding<String>) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("0", text: text).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
        }
    }

    private func value(_ s: String) -> Double { Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }
}

// MARK: - Barcode-Scanner (VisionKit, nur auf dem Gerät)

struct BarcodeScannerSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let onCode: (String) -> Void

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                BarcodeScanner(onCode: onCode).ignoresSafeArea()
                Text(model.loc("Barcode ins Bild halten", "Point at a barcode"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(.black.opacity(0.6)))
                    .padding(.top, 24)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "camera.fill").font(.largeTitle).foregroundStyle(.white)
                    Text(model.loc("Kamera-Scanner nicht verfügbar (Kamerazugriff erlaubt? Älteres Gerät?). Nutze die Suche oder trag von Hand ein.",
                                   "Camera scanner unavailable (camera access allowed? older device?). Use search or log manually."))
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                    Button(model.loc("Schließen", "Close")) { dismiss() }
                        .buttonStyle(PillButtonStyle(compact: true))
                }
                .padding(30)
                .frame(maxHeight: .infinity)
            }
        }
    }
}

struct BarcodeScanner: UIViewControllerRepresentable {
    let onCode: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce, .code128])],
                                           qualityLevel: .balanced, recognizesMultipleItems: false,
                                           isHighFrameRateTrackingEnabled: false, isHighlightingEnabled: true)
        vc.delegate = context.coordinator
        try? vc.startScanning()
        return vc
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ vc: DataScannerViewController, coordinator: Coordinator) {
        vc.stopScanning()
    }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        private var done = false

        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }

        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !done else { return }
            for item in items {
                if case let .barcode(code) = item, let value = code.payloadStringValue {
                    done = true
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    onCode(value)
                    return
                }
            }
        }
    }
}
