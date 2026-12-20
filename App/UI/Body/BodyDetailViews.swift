import SwiftUI

// MARK: - Blutwert eintragen

struct LabEntrySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var key = "ldl"
    @State private var valueText = ""
    @State private var date = Date()
    @State private var targetProfileID: String?
    @FocusState private var focused: Bool

    private var definition: LabDefinition? { LabDefinition.find(key) }
    private var value: Double? { BodyFormat.parse(valueText) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(model.loc("Wert", "Value"), selection: $key) {
                        ForEach(LabDefinition.all) { def in
                            Text(def.label).tag(def.key)
                        }
                    }
                    HStack {
                        TextField(model.loc("Ergebnis", "Result"), text: $valueText)
                            .keyboardType(.decimalPad)
                            .focused($focused)
                        Text(definition?.unit ?? "")
                            .foregroundStyle(Theme.textSecondary)
                    }
                    DatePicker(model.loc("Datum der Blutabnahme", "Date of blood draw"), selection: $date, in: ...Date(), displayedComponents: .date)
                } footer: {
                    if let definition {
                        if let value {
                            Text("Referenz \(definition.reference) – Bewertung: \(definition.status(value).label). Achte auf die Einheit des Labors (z. B. mg/dl statt mmol/l).")
                        } else {
                            Text("Referenz \(definition.reference). Achte auf die Einheit des Labors (z. B. mg/dl statt mmol/l).")
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle(model.loc("Blutwert", "Lab value"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(model.loc("Abbrechen", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(model.loc("Sichern", "Save")) {
                        guard let value else { return }
                        model.addLab(LabEntry(date: DayKey.string(from: date), key: key, value: value))
                        dismiss()
                    }
                    .disabled(value == nil || targetProfileID != model.activeProfileID)
                }
            }
            .onAppear { targetProfileID = model.activeProfileID; focused = true }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Messung eintragen

struct BodyEntrySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var weightText = ""
    @State private var waistText = ""
    @State private var fatText = ""
    @State private var date = Date()
    @State private var targetProfileID: String?

    private var entry: BodyEntry {
        BodyEntry(date: DayKey.string(from: date), weight: BodyFormat.parse(weightText).flatMap { (25...300).contains($0) ? $0 : nil },
                  waist: BodyFormat.parse(waistText).flatMap { (40...200).contains($0) ? $0 : nil },
                  bodyFat: BodyFormat.parse(fatText).flatMap { (2...70).contains($0) ? $0 : nil })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    field(model.loc("Gewicht", "Weight"), "kg", $weightText)
                    field(model.loc("Taille (Nabelhöhe)", "Waist (navel height)"), "cm", $waistText)
                    field(model.loc("Körperfett (Waage)", "Body fat (scale)"), "%", $fatText)
                    DatePicker(model.loc("Datum", "Date"), selection: $date, in: ...Date(), displayedComponents: .date)
                } footer: {
                    Text(model.loc("Morgens nach dem Aufstehen wiegen, immer gleich. Ein Feld reicht.", "Weigh in the morning after getting up, always the same way. One field is enough."))
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle(model.loc("Messung", "Measurement"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(model.loc("Abbrechen", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(model.loc("Sichern", "Save")) {
                        model.addBodyEntry(entry)
                        dismiss()
                    }
                    .disabled(entry.isEmpty || targetProfileID != model.activeProfileID)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { targetProfileID = model.activeProfileID }
    }

    private func field(_ label: String, _ unit: String, _ text: Binding<String>) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("–", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 90)
            Text(unit)
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 28, alignment: .leading)
        }
    }
}

// MARK: - Verläufe

struct LabHistoryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            ForEach(LabDefinition.all) { def in
                let entries = model.bodyFile.labs.filter { $0.key == def.key }.sorted { $0.date > $1.date }
                if !entries.isEmpty {
                    Section(def.label) {
                        ForEach(entries) { entry in
                            HStack {
                                Text(Fmt.dayShort(entry.date))
                                    .foregroundStyle(Theme.textSecondary)
                                Spacer()
                                Text("\(BodyFormat.compact(entry.value)) \(def.unit)")
                                    .font(.system(.body, design: .rounded).weight(.semibold))
                                PillBadge(text: def.status(entry.value).label, color: LabRow.color(def.status(entry.value)))
                            }
                            .swipeActions {
                                Button(role: .destructive) {
                                    model.deleteLab(id: entry.id)
                                } label: {
                                    Label(model.loc("Löschen", "Delete"), systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle(model.loc("Blutwerte", "Lab values"))
    }
}

struct BodyHistoryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            ForEach(model.bodyFile.body.reversed()) { entry in
                VStack(alignment: .leading, spacing: 4) {
                    Text(Fmt.dayShort(entry.date))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    Text(describe(entry))
                        .font(.system(.body, design: .rounded))
                }
                .swipeActions {
                    Button(role: .destructive) {
                        model.deleteBodyEntry(id: entry.id)
                    } label: {
                        Label(model.loc("Löschen", "Delete"), systemImage: "trash")
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle(model.loc("Messungen", "Measurements"))
    }

    private func describe(_ entry: BodyEntry) -> String {
        var parts: [String] = []
        if let w = entry.weight { parts.append("\(BodyFormat.de(w, 1)) kg") }
        if let w = entry.waist { parts.append("Taille \(BodyFormat.de(w, 1)) cm") }
        if let f = entry.bodyFat { parts.append("Fett \(BodyFormat.de(f, 1)) %") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Gene

struct DNAListView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmRemove = false

    var body: some View {
        let findings = model.dnaFindings
        List {
            if let dna = model.bodyFile.dna {
                Section {
                    Text(model.loc("Quelle: \(dna.format) · eingelesen \(Fmt.dayShort(DayKey.string(from: dna.importedAt)))\nGespeichert sind nur diese \(DNAPanel.variants.count) Varianten. Ein Verbraucherchip ist kein klinischer Test – Auffälliges ärztlich bestätigen lassen.", "Source: \(dna.format) · imported \(Fmt.dayShort(DayKey.string(from: dna.importedAt)))\nOnly these \(DNAPanel.variants.count) variants are stored. A consumer chip is not a clinical test – confirm anything notable with a doctor."))
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            ForEach(DNAPanel.categories, id: \.self) { category in
                Section(category) {
                    ForEach(findings.filter { $0.variant.category == category }.sorted { rank($0.flag) < rank($1.flag) }) { finding in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(finding.variant.gene)
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                PillBadge(text: finding.flag.label, color: color(finding.flag))
                            }
                            Text(finding.text)
                                .font(.caption)
                                .foregroundStyle(Theme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("\(finding.variant.rs) · \(finding.genotype ?? "–") · Evidenz \(finding.variant.evidence.label)")
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            if model.bodyFile.dna != nil {
                Section {
                    Button(model.loc("Gendaten entfernen", "Remove gene data"), role: .destructive) {
                        confirmRemove = true
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle(model.loc("Gene", "Genes"))
        .confirmationDialog(model.loc("Gendaten von diesem iPhone entfernen?", "Remove gene data from this iPhone?"), isPresented: $confirmRemove, titleVisibility: .visible) {
            Button(model.loc("Entfernen", "Remove"), role: .destructive) { model.removeDNA() }
            Button(model.loc("Abbrechen", "Cancel"), role: .cancel) {}
        }
    }

    /// Reihenfolge in der Liste: Auffälliges zuerst, nicht Gelesenes zuletzt.
    private func rank(_ flag: DNAFlag) -> Int {
        switch flag {
        case .attention: return 0
        case .good: return 1
        case .neutral: return 2
        case .unknown: return 3
        }
    }

    private func color(_ flag: DNAFlag) -> Color {
        switch flag {
        case .good: return Theme.green
        case .attention: return Theme.orange
        case .neutral: return Theme.strainBlue
        case .unknown: return Theme.textSecondary
        }
    }
}
