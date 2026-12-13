import SwiftUI

// Einstellungen für Apple Health (Apple Watch), Gemini und den Datenschutz des Coaches.

struct AppleHealthSection: View {
    @Environment(AppModel.self) private var model
    @State private var working = false

    var body: some View {
        Section {
            LabeledContent("Status") {
                HStack(spacing: 6) {
                    Circle()
                        .fill(model.appleHealthEnabled ? Theme.green : Theme.textSecondary)
                        .frame(width: 8, height: 8)
                    Text(model.appleHealthEnabled ? model.loc("Verbunden", "Connected") : model.loc("Aus", "Off"))
                }
            }
            if let last = model.lastAppleSyncAt {
                LabeledContent(model.loc("Zuletzt gelesen", "Last read"), value: Fmt.relative(last))
            }
            if model.appleHealthEnabled {
                Button(model.loc("Jetzt aus Apple Health lesen", "Read Apple Health now")) {
                    Task { await model.syncAppleHealth() }
                }
                .disabled(model.syncing)
                Button(model.loc("Apple Health trennen", "Disconnect Apple Health"), role: .destructive) {
                    model.disableAppleHealth()
                }
            } else {
                Button {
                    working = true
                    Task {
                        await model.enableAppleHealth()
                        working = false
                    }
                } label: {
                    HStack {
                        if working { ProgressView().padding(.trailing, 6) }
                        Label(model.loc("Mit Apple Health verbinden", "Connect Apple Health"), systemImage: "applewatch")
                    }
                }
                .disabled(working || !HealthKitSource.isAvailable)
            }
            if let error = model.lastError, !model.appleHealthEnabled, error.contains("Apple Health") || error.contains("HealthKit") {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(Theme.orange)
            }
        } header: {
            Text("Apple Health · Apple Watch")
        } footer: {
            Text(model.loc(
                "Liest Schlafphasen, Puls (minütlich), HRV, Ruhe- und Gehpuls, Pulserholung, VO₂max, SpO₂, Atemfrequenz, Handgelenkstemperatur, Atemaussetzer, EKG-Ergebnisse, Herz-Meldungen, Vorhofflimmern-Last und Trainings. Henda schreibt nichts in Apple Health. Hinweis: Die Apple Watch misst HRV als SDNN – Henda vergleicht das nur mit deiner eigenen Apple-Basis, nie mit RMSSD-Werten. Braucht die Variante „VitalCockpit-AppleHealth.ipa“.",
                "Reads sleep stages, heart rate (per minute), HRV, resting and walking HR, HR recovery, VO₂max, SpO₂, respiratory rate, wrist temperature, breathing disturbances, ECG results, heart notifications, AFib burden and workouts. Henda writes nothing to Apple Health. Apple Watch measures HRV as SDNN – Henda compares it only with your own Apple baseline. Requires the “VitalCockpit-AppleHealth.ipa” build."))
        }
    }
}

struct GeminiSettingsSection: View {
    @Environment(AppModel.self) private var model
    @State private var keyInput = ""
    @State private var hasKey = GeminiCredentials.hasKey
    @State private var models: [String] = []
    @State private var loadingModels = false
    @State private var info: String?
    @AppStorage(AppModel.geminiModelKey) private var geminiModel = GeminiClient.defaultModel

    var body: some View {
        Section {
            if hasKey {
                LabeledContent(model.loc("Gemini-Schlüssel", "Gemini key"), value: model.loc("hinterlegt (Schlüsselbund)", "stored (Keychain)"))
                Picker(model.loc("Modell", "Model"), selection: $geminiModel) {
                    ForEach(modelOptions, id: \.self) { name in
                        Text(name).tag(name)
                    }
                }
                Button {
                    Task { await loadModels() }
                } label: {
                    HStack {
                        if loadingModels { ProgressView().padding(.trailing, 6) }
                        Text(model.loc("Modelle laden und Schlüssel prüfen", "Load models and test key"))
                    }
                }
                .disabled(loadingModels)
                Button(model.loc("Schlüssel entfernen", "Remove key"), role: .destructive) {
                    GeminiCredentials.clear()
                    hasKey = false
                    models = []
                }
            } else {
                SecureField(model.loc("Google-AI-Studio-Schlüssel (AIza…)", "Google AI Studio key (AIza…)"), text: $keyInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button(model.loc("Schlüssel sichern", "Save key")) {
                    if GeminiCredentials.save(keyInput) {
                        hasKey = true
                        keyInput = ""
                        info = nil
                        if model.coachEngine == .rules || model.coachEngine == .apple { model.coachEngine = .automatic }
                        Task { await loadModels() }
                    } else {
                        info = model.loc("Speichern im Schlüsselbund fehlgeschlagen.", "Saving to the Keychain failed.")
                    }
                }
                .disabled(keyInput.trimmingCharacters(in: .whitespacesAndNewlines).count < 20)
                Link(destination: URL(string: "https://aistudio.google.com/api-keys")!) {
                    Label(model.loc("Kostenlosen Schlüssel holen (AI Studio)", "Get a free key (AI Studio)"), systemImage: "key.fill")
                }
            }
            if let info {
                Text(info)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        } header: {
            Text("Gemini (Google AI Studio)")
        } footer: {
            Text(model.loc(
                "Kostenlos mit eigenem Schlüssel, aber mit Tageslimit (bei Überschreitung kommt Fehler 429). Der Schlüssel liegt nur im iOS-Schlüsselbund und geht nur an Google. Datenschutz laut Googles Bedingungen (Stand Nov. 2025): Für Nutzer im EWR gelten auch im kostenlosen Kontingent die Regeln der bezahlten Stufe – keine Nutzung zum Training, aber zeitlich begrenzte Speicherung zur Missbrauchserkennung. Prüfe die aktuelle Fassung selbst.",
                "Free with your own key, but with a daily limit (error 429 when exceeded). The key stays in the iOS Keychain and is only sent to Google. Per Google's terms (Nov 2025): for users in the EEA the paid-tier rules apply even on the free tier – no training on your data, but limited-time logging for abuse detection. Check the current terms yourself."))
        }
    }

    private var modelOptions: [String] {
        var list = models.isEmpty ? [GeminiClient.defaultModel, "gemini-2.5-pro", "gemini-2.5-flash-lite"] : models
        if !list.contains(geminiModel) { list.insert(geminiModel, at: 0) }
        return list
    }

    private func loadModels() async {
        guard let key = GeminiCredentials.apiKey else { return }
        loadingModels = true
        defer { loadingModels = false }
        do {
            let list = try await GeminiClient(apiKey: key).listModels()
            models = list
            info = list.isEmpty
                ? model.loc("Schlüssel ok, aber keine Text-Modelle gefunden.", "Key ok, but no text models found.")
                : model.loc("Schlüssel funktioniert – \(list.count) Modelle verfügbar.", "Key works – \(list.count) models available.")
        } catch {
            info = model.loc("Schlüssel-Test fehlgeschlagen: ", "Key test failed: ") + ((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }
}

struct CoachPrivacySection: View {
    @Environment(AppModel.self) private var model
    @AppStorage(AppModel.sharePersonalKey) private var sharePersonal = false

    var body: some View {
        Section {
            Toggle(model.loc("Gene & Blutwerte mit Cloud-KI teilen", "Share genes & labs with cloud AI"), isOn: $sharePersonal)
        } header: {
            Text(model.loc("Coach · Datenschutz", "Coach · Privacy"))
        } footer: {
            Text(model.loc(
                "Aus: Claude und Gemini sehen nur Wearable-Werte (Schlaf, Puls, HRV, Training …), keine Gene, Blutwerte, Blutdruck oder Körpermaße. An: Der Coach kann Gene und Blutwerte verbinden und dir gezieltere Antworten geben – diese Angaben gehen dann an Anthropic bzw. Google. Apple Intelligence und die Offline-Regeln laufen auf dem Gerät und nutzen sie immer.",
                "Off: Claude and Gemini only see wearable values (sleep, HR, HRV, training …), no genes, lab values, blood pressure or body measurements. On: the coach can connect genes and labs for more targeted answers – this data is then sent to Anthropic or Google. Apple Intelligence and offline rules run on device and always use it."))
        }
    }
}
