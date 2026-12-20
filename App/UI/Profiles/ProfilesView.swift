import SwiftUI
import UniformTypeIdentifiers

/// Liste der Personen: wechseln, anlegen, importieren, exportieren.
struct ProfilesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var inSheet = false
    @State private var showNew = false
    @State private var newName = ""
    @State private var showImporter = false
    @State private var feedback: BodyImportFeedback?
    @State private var importing = false
    @State private var editID: String?

    var body: some View {
        List {
            Section {
                ForEach(model.profiles) { profile in
                    HStack(spacing: 12) {
                        Button {
                            model.switchProfile(to: profile.id)
                        } label: {
                            HStack(spacing: 12) {
                                Text(profile.initials)
                                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                                    .foregroundStyle(profile.id == model.activeProfileID ? Theme.onAccent : Theme.textPrimary)
                                    .frame(width: 38, height: 38)
                                    .background(Circle().fill(profile.id == model.activeProfileID ? Theme.accent : Theme.cardElevated))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(profile.name)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text(subtitle(profile))
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                Spacer(minLength: 0)
                                if profile.id == model.activeProfileID {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green)
                                }
                            }
                        }
                        .buttonStyle(.borderless)
                        Button {
                            editID = profile.id
                        } label: {
                            Image(systemName: "pencil.circle")
                                .font(.title3)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(model.loc("\(profile.name) bearbeiten", "Edit \(profile.name)"))
                    }
                    .listRowBackground(Theme.card)
                }
                Button {
                    newName = ""
                    showNew = true
                } label: {
                    Label(model.loc("Person hinzufügen", "Add person"), systemImage: "person.badge.plus")
                }
                .listRowBackground(Theme.card)
            } header: {
                Text(model.loc("Personen", "People"))
            } footer: {
                Text(model.loc("Apple Health, Google Health und Pulsoid gelten nur für das Profil „auf diesem iPhone“ (\(model.deviceProfileName)). Für andere Personen trägst du Laborwerte, Gene und Notizen selbst ein oder lädst eine Datei.",
                               "Apple Health, Google Health and Pulsoid only apply to the profile “on this iPhone” (\(model.deviceProfileName)). For other people you enter labs, genes and notes yourself or import a file."))
            }

            Section {
                Button {
                    showImporter = true
                } label: {
                    Label(model.loc("Dateien einlesen (mehrere möglich)", "Import files (several at once)"), systemImage: "square.and.arrow.down")
                }
                ShareLink(item: model.activeProfileExport, preview: SharePreview(model.activeProfileExport.fileName)) {
                    Label(model.loc("Profil „\(model.activeProfile.name)“ als Datei exportieren", "Export profile “\(model.activeProfile.name)” as file"), systemImage: "square.and.arrow.up")
                }
                if importing {
                    HStack { ProgressView(); Text(model.loc("Lese Datei …", "Reading file …")).font(.footnote) }
                }
                if let feedback {
                    Label(feedback.message, systemImage: feedback.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(feedback.ok ? Theme.green : Theme.orange)
                }
            } header: {
                Text(model.loc("Austausch", "Exchange"))
            } footer: {
                Text(model.loc("Tipp: Profil-Dateien kannst du auch in der Dateien-App oder per AirDrop antippen → „Henda“ wählen. Eine Profil-Datei (.json) bringt eine Person mit Laborverlauf, Messungen, Gene und Notizen mit; gleiche Person (Name) wird ergänzt, nicht verdoppelt. Eine CSV landet beim aktiven Profil. Die Exportdatei enthält Gesundheitsdaten – nur bewusst teilen.",
                               "A profile file (.json) brings a person with lab history, measurements, genes and notes; the same person (name) is updated, not duplicated. A CSV goes to the active profile. The export contains health data – share consciously."))
            }
            .listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle(model.loc("Profile", "Profiles"))
        .navigationDestination(item: $editID) { id in
            ProfileEditView(profileID: id)
        }
        .toolbar {
            if inSheet {
                ToolbarItem(placement: .confirmationAction) {
                    Button(model.loc("Fertig", "Done")) { dismiss() }
                }
            }
        }
        .alert(model.loc("Neue Person", "New person"), isPresented: $showNew) {
            TextField(model.loc("Name, z. B. Papa", "Name, e.g. Dad"), text: $newName)
            Button(model.loc("Anlegen", "Create")) {
                let name = newName.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { model.addProfile(name: name) }
            }
            Button(model.loc("Abbrechen", "Cancel"), role: .cancel) {}
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json, .commaSeparatedText, .plainText, .zip, .data], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            importing = true
            feedback = nil
            Task {
                feedback = await model.importFiles(urls)
                importing = false
            }
        }
    }

    private func subtitle(_ p: PersonProfile) -> String {
        var parts: [String] = []
        if p.isThisDevice { parts.append(model.loc("auf diesem iPhone", "on this iPhone")) }
        let years = p.isThisDevice ? model.age : p.age()
        if let years { parts.append(model.loc("\(years) J.", "\(years) y")) }
        if p.id == model.activeProfileID {
            parts.append(model.loc("\(model.bodyFile.labs.count) Laborwerte", "\(model.bodyFile.labs.count) lab values"))
        }
        return parts.joined(separator: " · ")
    }
}

/// Bearbeiten einer Person: Stammdaten, Ziele, Notizen, Essen, KI-Freigabe.
struct ProfileEditView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let profileID: String
    @State private var draft = PersonProfile(name: "")
    @State private var loaded = false
    @State private var hasBirthday = false
    @State private var birthday = Date(timeIntervalSince1970: 0)
    @State private var ageText = ""
    @State private var heightText = ""
    @State private var weightText = ""
    @State private var confirmDelete = false

    var body: some View {
        Form {
            Section(model.loc("Person", "Person")) {
                TextField(model.loc("Name", "Name"), text: $draft.name)
                Toggle(model.loc("Geburtsdatum bekannt", "Birthday known"), isOn: $hasBirthday)
                if hasBirthday {
                    DatePicker(model.loc("Geburtsdatum", "Birthday"), selection: $birthday, in: ...Date(), displayedComponents: .date)
                } else {
                    TextField(model.loc("Alter in Jahren", "Age in years"), text: $ageText)
                        .keyboardType(.numberPad)
                }
                Picker(model.loc("Geschlecht", "Sex"), selection: $draft.sex) {
                    ForEach(BiologicalSex.allCases, id: \.self) { s in Text(s.label).tag(s) }
                }
                TextField(model.loc("Größe (cm)", "Height (cm)"), text: $heightText)
                    .keyboardType(.decimalPad)
                TextField(model.loc("Gewicht (kg)", "Weight (kg)"), text: $weightText)
                    .keyboardType(.decimalPad)
                if draft.isThisDevice {
                    Label(model.loc("Profil auf diesem iPhone: Apple Health, Google Health und Pulsoid gehören hierher. Alter, Geschlecht, Größe und Gewicht gelten auch für Recovery und Belastung.", "Profile on this iPhone: Apple Health, Google Health and Pulsoid belong here. Age, sex, height and weight also drive recovery and strain."), systemImage: "iphone")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                }
            }

            Section(model.loc("Ziele", "Goals")) {
                ForEach(HealthGoal.allCases) { goal in
                    Toggle(goal.label, isOn: Binding(
                        get: { draft.goals.contains(goal) },
                        set: { on in
                            if on { if !draft.goals.contains(goal) { draft.goals.append(goal) } } else { draft.goals.removeAll { $0 == goal } }
                        }
                    ))
                }
                TextField(model.loc("Eigene Ziele (frei)", "Own goals (free text)"), text: $draft.goalNote, axis: .vertical)
            }

            Section {
                ForEach(HealthCondition.allCases) { condition in
                    Toggle(condition.label, isOn: Binding(
                        get: { draft.conditions.contains(condition) },
                        set: { on in
                            if on { if !draft.conditions.contains(condition) { draft.conditions.append(condition) } } else { draft.conditions.removeAll { $0 == condition } }
                        }
                    ))
                }
            } header: {
                Text(model.loc("Erkrankungen", "Conditions"))
            } footer: {
                Text(model.loc("Diese Angaben nutzt der Essensplan direkt (z. B. Reflux → leichtes, mildes Abendessen; Gicht → keine purinreichen Gerichte), ebenso Schlaf- und Trainingshinweise.", "The meal plan uses these directly (e.g. reflux → light, mild dinner; gout → no high-purine dishes), as do sleep and training notes."))
            }

            Section {
                ForEach(BodyRestriction.allCases) { restriction in
                    Toggle(restriction.label, isOn: Binding(
                        get: { draft.restrictions.contains(restriction) },
                        set: { on in
                            if on { if !draft.restrictions.contains(restriction) { draft.restrictions.append(restriction) } } else { draft.restrictions.removeAll { $0 == restriction } }
                        }
                    ))
                }
            } header: {
                Text(model.loc("Einschränkungen beim Training", "Training restrictions"))
            }

            Section {
                ForEach($draft.medicationList) { $med in
                    VStack(alignment: .leading, spacing: 6) {
                        TextField(model.loc("Medikament", "Medication"), text: $med.name).font(.body.weight(.semibold))
                        HStack {
                            TextField(model.loc("Dosis, z. B. 40 mg", "Dose, e.g. 40 mg"), text: $med.dose)
                            TextField(model.loc("Einnahme, z. B. 1-0-0", "Schedule, e.g. 1-0-0"), text: $med.schedule)
                        }
                        .font(.footnote)
                        HStack {
                            TextField(model.loc("Datum (JJJJ-MM-TT)", "Date (YYYY-MM-DD)"), text: Binding(get: { med.since ?? "" }, set: { med.since = $0.isEmpty ? nil : $0 }))
                            TextField(model.loc("Quelle, z. B. Arztbrief", "Source, e.g. doctor's letter"), text: $med.source)
                        }
                        .font(.footnote)
                        Toggle(model.loc("nehme ich aktuell", "currently taking"), isOn: $med.active).font(.footnote)
                    }
                }
                .onDelete { draft.medicationList.remove(atOffsets: $0) }
                Button {
                    draft.medicationList.append(MedicationEntry(name: ""))
                } label: {
                    Label(model.loc("Medikament hinzufügen", "Add medication"), systemImage: "pills")
                }
            } header: {
                Text(model.loc("Medikamente", "Medications"))
            } footer: {
                Text(model.loc("Zum Löschen nach links wischen. Henda empfiehlt nie, Medikamente zu ändern.", "Swipe left to delete. Henda never recommends changing medication."))
            }

            Section {
                notesField(model.loc("Diagnosen", "Diagnoses"), text: $draft.diagnoses, prompt: model.loc("z. B. Bluthochdruck seit 2019", "e.g. high blood pressure since 2019"))
                notesField(model.loc("Medikamente (Freitext)", "Medications (free text)"), text: $draft.medications, prompt: model.loc("weitere Hinweise", "further notes"))
                notesField(model.loc("Notizen", "Notes"), text: $draft.notes, prompt: model.loc("Alles, was für Ärzte oder die KI wichtig ist", "Anything relevant for doctors or the AI"))
            } header: {
                Text(model.loc("Gesundheit", "Health"))
            } footer: {
                Text(model.loc("Henda empfiehlt nie, Medikamente zu ändern. Die Angaben erscheinen im Arztbericht und – nur mit Freigabe – im KI-Kontext.", "Henda never recommends changing medication. The entries appear in the doctor report and – only if allowed – in the AI context."))
            }

            Section(model.loc("Essen", "Food")) {
                Picker(model.loc("Ernährungsform", "Diet"), selection: $draft.diet) {
                    ForEach(DietStyle.allCases) { d in Text(d.label).tag(d) }
                }
                ForEach(Allergen.allCases) { allergen in
                    Toggle(model.loc("Meiden: ", "Avoid: ") + allergen.label, isOn: Binding(
                        get: { draft.avoid.contains(allergen) },
                        set: { on in
                            if on { if !draft.avoid.contains(allergen) { draft.avoid.append(allergen) } } else { draft.avoid.removeAll { $0 == allergen } }
                        }
                    ))
                }
                notesField(model.loc("Allergien/Unverträglichkeiten (frei)", "Allergies/intolerances (free)"), text: $draft.allergiesNote, prompt: "")
                notesField(model.loc("Isst gern", "Likes"), text: $draft.foodLikes, prompt: model.loc("kommagetrennt, z. B. Kartoffeln, Hähnchen", "comma separated"))
                notesField(model.loc("Isst nicht gern", "Dislikes"), text: $draft.foodDislikes, prompt: model.loc("kommagetrennt – solche Gerichte lässt der Plan weg", "comma separated – the plan skips these"))
            }

            Section {
                Toggle(model.loc("Profil an KI (Gemini) senden erlaubt", "Allow sending profile to AI (Gemini)"), isOn: $draft.aiSharing)
                NavigationLink(model.loc("Was wird gesendet?", "What is sent?")) {
                    AIContextPreviewView()
                }
            } header: {
                Text("KI")
            } footer: {
                Text(model.loc("Wenn eingeschaltet, schickt „KI fragen“ Laborverlauf, Gene, Notizen, Ziele und (beim iPhone-Profil) Schlaf an Google (Gemini). Ausgeschaltet geht nichts davon raus.", "When on, “Ask AI” sends lab history, genes, notes, goals and (for the iPhone profile) sleep to Google (Gemini). When off, none of it leaves the phone."))
            }

            if !draft.isThisDevice {
                Section {
                    Button(model.loc("Person löschen", "Delete person"), role: .destructive) { confirmDelete = true }
                } footer: {
                    Text(model.loc("Löscht Profil, Laborwerte, Messungen, Gene und KI-Verlauf dieser Person auf diesem iPhone.", "Deletes profile, labs, measurements, genes and AI history of this person on this iPhone."))
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle(draft.name.isEmpty ? model.loc("Profil", "Profile") : draft.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(model.loc("Sichern", "Save")) {
                    save()
                    dismiss()
                }
            }
        }
        .onAppear(perform: load)
        .onDisappear { if loaded { save() } }
        .confirmationDialog(model.loc("\(draft.name) wirklich löschen?", "Really delete \(draft.name)?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(model.loc("Löschen", "Delete"), role: .destructive) {
                loaded = false
                model.deleteProfile(id: profileID)
                dismiss()
            }
        }
    }

    private func notesField(_ title: String, text: Binding<String>, prompt: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(Theme.textSecondary)
            TextField(prompt, text: text, axis: .vertical)
                .lineLimit(1...6)
        }
    }

    private func load() {
        guard !loaded, let profile = model.profiles.first(where: { $0.id == profileID }) else { return }
        draft = profile
        if profile.isThisDevice {
            draft.sex = model.sex
            draft.heightCm = model.heightCm
            draft.weightKg = model.weightKg
            if profile.birthday == nil { draft.ageYears = model.age }
        }
        hasBirthday = draft.birthday != nil
        birthday = draft.birthday.flatMap(DayKey.date(from:)) ?? Calendar.current.date(byAdding: .year, value: -50, to: Date()) ?? Date()
        ageText = draft.ageYears.map(String.init) ?? ""
        heightText = draft.heightCm.map { BodyFormat.compact($0) } ?? ""
        weightText = draft.weightKg.map { BodyFormat.compact($0) } ?? ""
        loaded = true
    }

    private func save() {
        guard loaded else { return }
        var p = draft
        p.birthday = hasBirthday ? DayKey.string(from: birthday) : nil
        p.ageYears = hasBirthday ? nil : Int(ageText.trimmingCharacters(in: .whitespaces))
        p.heightCm = BodyFormat.parse(heightText)
        p.weightKg = BodyFormat.parse(weightText)
        p.medicationList.removeAll { $0.name.trimmingCharacters(in: .whitespaces).isEmpty }
        if let original = model.profiles.first(where: { $0.id == profileID }), original == p { return }
        model.saveProfile(p)
    }
}

/// Zeigt genau die Abschnitte, die „KI fragen“ mitsendet.
struct AIContextPreviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let sections = ProfileContext.sections(model.aiContextInput)
        List {
            Section {
                Text(model.loc("Das geht bei „KI fragen“ für \(model.activeProfile.name) an Google (Gemini) – zusammen mit deiner Frage. Gemini speichert Anfragen je nach Google-Bedingungen; kostenlose Schlüssel können zur Verbesserung genutzt werden.",
                               "This is sent to Google (Gemini) with your question in “Ask AI” for \(model.activeProfile.name). Gemini may store requests per Google's terms; free keys may be used for improvement."))
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
            ForEach(sections) { section in
                Section(section.title) {
                    Text(section.text)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(Theme.textPrimary)
                        .textSelection(.enabled)
                }
                .listRowBackground(Theme.card)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle(model.loc("Was wird gesendet?", "What is sent?"))
    }
}
