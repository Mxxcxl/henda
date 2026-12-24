import PhotosUI
import SwiftUI
import UIKit

/// Essen fotografieren → Vorschläge → antippen → eintragen.
/// Zuerst erkennt das iPhone selbst (ohne Netz). Mit eigenem KI-Schlüssel und Zustimmung wird es bei gemischten Tellern genauer.
struct FoodPhotoView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var dayKey = DayKey.today()
    /// Nur für Bildschirmfotos: fertiges Beispiel ohne Kamera.
    var preview: UIImage?
    var onDone: ([String]) -> Void = { _ in }

    @State private var image: UIImage?
    @State private var guesses: [FoodGuess] = []
    @State private var busy = false
    @State private var aiBusy = false
    @State private var fromAI = false
    @State private var note: String?
    @State private var showCamera = false
    @State private var pick: PhotosPickerItem?
    @State private var searching: SearchTarget?
    @State private var askConsent = false

    private struct SearchTarget: Identifiable {
        /// Nil = etwas dazu, sonst dieses ersetzen.
        let replace: String?
        var id: String { replace ?? "neu" }
    }

    private var cameraReady: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }
    private var chosen: [FoodGuess] { guesses.filter(\.selected) }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.bg.ignoresSafeArea()
                if let image { result(image) } else { start }
            }
            .navigationTitle(model.loc("Essen erkennen", "Recognise food"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(model.loc("Abbrechen", "Cancel")) { dismiss() } }
                if image != nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button { retake() } label: { Image(systemName: "camera.rotate") }.accessibilityLabel(model.loc("Neues Foto", "New photo"))
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { taken in
                showCamera = false
                if let taken { use(taken) }
            }
            .ignoresSafeArea()
        }
        .onChange(of: pick) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let picture = UIImage(data: data) { use(picture) } else { note = model.loc("Das Bild ließ sich nicht öffnen.", "Could not open the picture.") }
                pick = nil
            }
        }
        .sheet(item: $searching) { target in
            FoodSearchSheet(replacing: guesses.first { $0.id == target.replace }) { food in apply(food, target.replace) }
                .environment(model).presentationDetents([.medium, .large]).presentationBackground(Theme.bg)
        }
        .confirmationDialog(model.loc("Foto an deine KI schicken?", "Send photo to your AI?"), isPresented: $askConsent, titleVisibility: .visible) {
            Button(model.loc("Ja, ab jetzt automatisch", "Yes, automatically from now on")) {
                model.foodPhotoConsent = true
                Task { await askAI() }
            }
            Button(model.loc("Nein, nur auf dem iPhone", "No, on-device only"), role: .cancel) {}
        } message: {
            Text(model.loc("Es geht nur das Foto an \(model.foodAI == .claude ? "Claude (Anthropic)" : "Gemini (Google)"), mit deinem eigenen Schlüssel. Kein Name, keine Gesundheitswerte.", "Only the photo is sent, using your own key. No name, no health data."))
        }
        .task {
            if let preview { use(preview) } else if cameraReady && image == nil { showCamera = true }
        }
    }

    // MARK: Start

    private var start: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle().fill(Theme.foodOrange.opacity(0.14)).frame(width: 210, height: 210)
                FoodImage(name: "cooked-rice").frame(width: 96, height: 96).offset(x: -46, y: 26)
                FoodImage(name: "poultry-leg").frame(width: 92, height: 92).offset(x: 44, y: 20)
                FoodImage(name: "banana").frame(width: 84, height: 84).offset(y: -48)
            }
            Text(model.loc("Fotografiere dein Essen", "Photograph your food")).font(.system(.title2, design: .rounded).weight(.bold)).foregroundStyle(Theme.textPrimary)
            Text(model.loc("Henda schlägt vor, was drauf ist. Du tippst nur an, was stimmt.", "Henda suggests what it sees. You just confirm.")).font(.subheadline).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
            VStack(spacing: 10) {
                if cameraReady {
                    Button { showCamera = true } label: { Label(model.loc("Foto machen", "Take photo"), systemImage: "camera.fill").frame(maxWidth: .infinity) }.buttonStyle(PillButtonStyle())
                }
                PhotosPicker(selection: $pick, matching: .images) { Label(model.loc("Aus Fotos wählen", "Choose from Photos"), systemImage: "photo.on.rectangle").frame(maxWidth: .infinity) }
                    .buttonStyle(GhostButtonStyle())
            }
            if let note { Text(note).font(.footnote).foregroundStyle(Theme.orange) }
        }
        .padding(28)
    }

    // MARK: Ergebnis

    private func result(_ image: UIImage) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 230)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(alignment: .bottomLeading) { status.padding(12) }
                if let note { Text(note).font(.footnote).foregroundStyle(Theme.orange).frame(maxWidth: .infinity, alignment: .leading) }
                if guesses.isEmpty && !busy && !aiBusy {
                    Text(model.loc("Nichts sicher erkannt. Such das Essen einfach selbst aus.", "Nothing recognised. Pick the food yourself."))
                        .font(.subheadline).foregroundStyle(Theme.textSecondary).padding(.vertical, 10)
                }
                ForEach($guesses) { $g in
                    GuessRow(guess: $g) { food in apply(food, g.id) } search: { searching = SearchTarget(replace: g.id) }
                }
                Button { searching = SearchTarget(replace: nil) } label: { Label(model.loc("Es fehlt etwas", "Something is missing"), systemImage: "plus").frame(maxWidth: .infinity) }
                    .buttonStyle(GhostButtonStyle(compact: true))
                aiHint
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 120)
        }
        .safeAreaInset(edge: .bottom) { confirmBar }
    }

    private var status: some View {
        HStack(spacing: 6) {
            if busy || aiBusy { ProgressView().controlSize(.small).tint(.white) } else { Image(systemName: fromAI ? "sparkles" : "iphone") }
            Text(busy ? model.loc("Erkenne …", "Recognising …") : aiBusy ? model.loc("KI schaut genauer hin …", "AI is looking closer …") : fromAI ? model.loc("Von der KI geschätzt", "Estimated by AI") : model.loc("Auf dem iPhone erkannt", "Recognised on iPhone"))
        }
        .font(.system(.caption, design: .rounded).weight(.semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 12).frame(height: 30)
        .background(Capsule().fill(.black.opacity(0.55)))
    }

    @ViewBuilder
    private var aiHint: some View {
        if model.foodAI == nil {
            Text(model.loc("Das iPhone erkennt einzelne Lebensmittel gut, gemischte Teller nur grob. Mit einem Gemini-Schlüssel (Mehr → KI-Coach, kostenlos möglich) schätzt Henda auch Teller mit mehreren Sachen und die Menge.", "On-device recognition is good for single foods. With a Gemini key (More → AI coach) mixed plates work better."))
                .font(.caption).foregroundStyle(Theme.textTertiary).frame(maxWidth: .infinity, alignment: .leading)
        } else if !fromAI {
            Button {
                if model.foodPhotoConsent { Task { await askAI() } } else { askConsent = true }
            } label: { Label(model.loc("Mit KI genauer erkennen", "Recognise with AI"), systemImage: "sparkles").frame(maxWidth: .infinity) }
                .buttonStyle(GhostButtonStyle(compact: true))
                .disabled(aiBusy)
        } else {
            Text(model.loc("Mengen sind geschätzt. Prüf sie kurz.", "Amounts are estimates. Please check.")).font(.caption).foregroundStyle(Theme.textTertiary)
        }
    }

    private var confirmBar: some View {
        let kcal = chosen.reduce(0) { $0 + $1.kcal }, protein = chosen.reduce(0) { $0 + $1.protein }
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(BodyFormat.de(kcal, 0)) kcal").font(.system(.title3, design: .rounded).weight(.bold).monospacedDigit()).foregroundStyle(Theme.textPrimary).contentTransition(.numericText(value: kcal))
                Text("\(BodyFormat.de(protein, 0)) g Eiweiß").font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Button { save() } label: { Label(model.loc("Passt, eintragen", "Looks right, add"), systemImage: "checkmark").frame(maxWidth: .infinity) }
                .buttonStyle(PillButtonStyle())
                .disabled(chosen.isEmpty)
                .opacity(chosen.isEmpty ? 0.4 : 1)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
        .animation(.snappy, value: kcal)
    }

    // MARK: Ablauf

    private func use(_ picture: UIImage) {
        let small = picture.upright
        image = small
        guesses = []
        fromAI = false
        note = nil
        busy = true
        Task {
            let labels = await FoodRecognizer.labels(in: small)
            withAnimation(.snappy) {
                guesses = FoodVision.guesses(labels)
                busy = false
            }
            if !guesses.isEmpty { Haptics.success() }
            if model.foodAI != nil && model.foodPhotoConsent { await askAI() }
        }
    }

    private func askAI() async {
        guard let image, let jpeg = image.jpegData(compressionQuality: 0.7), !aiBusy else { return }
        aiBusy = true
        defer { aiBusy = false }
        do {
            let answer = try await model.askAIAboutFood(jpeg)
            guard self.image === image else { return }
            if answer.items.isEmpty {
                note = model.loc("Die KI sieht hier kein Essen.", "The AI sees no food here.")
            } else {
                withAnimation(.snappy) {
                    guesses = answer.items
                    fromAI = true
                }
                Haptics.success()
            }
        } catch {
            note = model.loc("KI nicht erreichbar: ", "AI unavailable: ") + ((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }

    private func apply(_ food: KnownFood, _ id: String?) {
        withAnimation(.snappy) {
            if let id, let index = guesses.firstIndex(where: { $0.id == id }) {
                guesses[index] = guesses[index].replaced(by: food)
            } else if let index = guesses.firstIndex(where: { $0.id == food.id }) {
                guesses[index].selected = true
            } else {
                guesses.append(FoodGuess(food: food, confidence: 1, selected: true))
            }
        }
    }

    private func save() {
        let day = DayKey.date(from: dayKey) ?? Date()
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let time = Calendar.current.date(bySettingHour: c.hour ?? 12, minute: c.minute ?? 0, second: 0, of: day) ?? Date()
        var hints: [String] = []
        for g in chosen { for h in model.addFood(g.entry(date: dayKey, time: time)) where !hints.contains(h) { hints.append(h) } }
        Haptics.success()
        onDone(hints)
        dismiss()
    }

    private func retake() {
        if cameraReady { showCamera = true } else { image = nil }
    }
}

private struct GuessRow: View {
    @Environment(AppModel.self) private var model
    @Binding var guess: FoodGuess
    let choose: (KnownFood) -> Void
    let search: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                FoodImage(name: guess.picture).frame(width: 46, height: 46).opacity(guess.selected ? 1 : 0.45)
                VStack(alignment: .leading, spacing: 2) {
                    Text(guess.name).font(.system(.headline, design: .rounded)).foregroundStyle(guess.selected ? Theme.textPrimary : Theme.textSecondary)
                    Text("\(BodyFormat.de(guess.grams, 0)) g · \(BodyFormat.de(guess.kcal, 0)) kcal").font(.system(.footnote, design: .rounded).monospacedDigit()).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Image(systemName: guess.selected ? "checkmark.circle.fill" : "circle").font(.system(size: 28)).foregroundStyle(guess.selected ? Theme.green : Theme.textTertiary)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                Haptics.select()
                withAnimation(.snappy) { guess.selected.toggle() }
            }
            .accessibilityAddTraits(guess.selected ? [.isButton, .isSelected] : .isButton)
            if guess.selected {
                HStack(spacing: 6) {
                    ForEach(FoodPortion.allCases) { p in
                        let grams = (base * p.factor / 5).rounded() * 5
                        let on = abs(guess.grams - grams) < 3
                        Button {
                            Haptics.select()
                            withAnimation(.snappy) { guess.grams = max(5, grams) }
                        } label: {
                            Text(p.label).font(.system(.footnote, design: .rounded).weight(.semibold)).foregroundStyle(on ? Theme.onAccent : Theme.textPrimary).frame(maxWidth: .infinity).frame(height: 34)
                                .background(Capsule().fill(on ? Theme.accent : Theme.cardElevated))
                        }
                        .buttonStyle(.plain)
                    }
                    step(-10, "minus")
                    step(10, "plus")
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text(model.loc("Oder:", "Or:")).font(.caption).foregroundStyle(Theme.textTertiary)
                        ForEach(guess.alternatives.compactMap { FoodVision.food($0) }) { food in
                            Button { Haptics.select(); choose(food) } label: { chip(food.name) }.buttonStyle(.plain)
                        }
                        Button { search() } label: { chip(model.loc("Etwas anderes …", "Something else …")) }.buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(guess.selected ? Theme.green.opacity(0.45) : Color.white.opacity(0.06), lineWidth: 1))
        .onAppear { if start == nil { start = guess.grams } }
        .onChange(of: guess.name) { _, _ in start = guess.grams }
    }

    @State private var start: Double?
    private var base: Double { start ?? guess.grams }

    private func step(_ delta: Double, _ symbol: String) -> some View {
        Button {
            Haptics.select()
            withAnimation(.snappy) { guess.grams = max(5, guess.grams + delta) }
        } label: { Image(systemName: symbol).font(.footnote.weight(.bold)).foregroundStyle(Theme.textPrimary).frame(width: 36, height: 34).background(Capsule().fill(Theme.cardElevated)) }
            .buttonStyle(.plain)
            .accessibilityLabel(delta > 0 ? "10 g mehr" : "10 g weniger")
    }

    private func chip(_ text: String) -> some View {
        Text(text).font(.system(.caption, design: .rounded).weight(.semibold)).foregroundStyle(Theme.textPrimary).padding(.horizontal, 11).frame(height: 30).background(Capsule().strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
    }
}

private struct FoodSearchSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let replacing: FoodGuess?
    let choose: (KnownFood) -> Void
    @State private var query = ""

    var body: some View {
        let list = query.trimmingCharacters(in: .whitespaces).count >= 2 ? FoodVision.search(query, limit: 40) : FoodVision.foods
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 10) {
                    ForEach(list) { food in
                        Button {
                            Haptics.select()
                            choose(food)
                            dismiss()
                        } label: {
                            VStack(spacing: 6) {
                                FoodImage(name: food.picture).frame(width: 46, height: 46)
                                Text(food.name).font(.caption.weight(.semibold)).foregroundStyle(Theme.textPrimary).lineLimit(2, reservesSpace: true).multilineTextAlignment(.center)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .padding(16)
            }
            .background(Theme.bg)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: model.loc("Lebensmittel suchen", "Search food"))
            .navigationTitle(replacing.map { model.loc("Statt \($0.name)", "Instead of \($0.name)") } ?? model.loc("Was fehlt?", "What is missing?"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    let done: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (UIImage?) -> Void
        init(done: @escaping (UIImage?) -> Void) { self.done = done }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            done(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { done(nil) }
    }
}
