import SwiftUI

// MARK: - Live-Sensor

struct LiveSettingsSection: View {
    @Environment(AppModel.self) private var model
    @State private var showDevices = false
    @State private var confirmWipe = false

    var body: some View {
        @Bindable var live = model.live
        Section {
            LabeledContent(model.loc("Sensor", "Sensor")) {
                HStack(spacing: 6) {
                    Circle().fill(live.monitor.state.color).frame(width: 8, height: 8)
                    Text(live.monitor.savedDeviceName ?? model.loc("keiner", "none"))
                }
            }
            Button(model.loc("Sensor verbinden / verwalten", "Connect / manage sensor")) { showDevices = true }
            Toggle(model.loc("Automatisch verbinden", "Connect automatically"), isOn: $live.autoConnect)
            Toggle(model.loc("Puls auf Sperrbildschirm & Dynamic Island", "Heart rate on Lock Screen & Dynamic Island"), isOn: $live.liveActivityEnabled)
            if MotionContext.isAvailable {
                Toggle(model.loc("iPhone-Bewegung berücksichtigen", "Use iPhone motion"), isOn: $live.useMotion)
            }
            Toggle(model.loc("Hinweis bei hohem Puls in Ruhe", "Alert on high resting heart rate"), isOn: Binding(
                get: { live.highHRAlertEnabled },
                set: { on in
                    live.highHRAlertEnabled = on
                    if on { Task { await PulseNotifications.requestAuthorization() } }
                }
            ))
            if live.highHRAlertEnabled {
                Stepper(value: $live.highHRThreshold, in: 90...180, step: 5) {
                    LabeledContent(model.loc("Schwelle", "Threshold"), value: "\(live.highHRThreshold) bpm")
                }
            }
            Toggle(model.loc("Hinweis bei anhaltendem Stress", "Alert on sustained stress"), isOn: Binding(
                get: { live.stressAlertEnabled },
                set: { on in
                    live.stressAlertEnabled = on
                    if on { Task { await PulseNotifications.requestAuthorization() } }
                }
            ))
            Button(model.loc("Live-Daten löschen", "Delete live data"), role: .destructive) { confirmWipe = true }
                .confirmationDialog(model.loc("Alle Live-Sitzungen und Live-Minutenwerte löschen?", "Delete all live sessions and live minute values?"), isPresented: $confirmWipe, titleVisibility: .visible) {
                    Button(model.loc("Löschen", "Delete"), role: .destructive) { model.wipeLiveData() }
                }
        } header: {
            Text(model.loc("Live-Puls", "Live heart rate"))
        } footer: {
            Text(model.loc(
                "Bluetooth bleibt im Hintergrund verbunden, auch bei gesperrtem iPhone. Wischst du die App im App-Umschalter weg, stoppt der Live-Empfang, bis du sie wieder öffnest. iOS beendet Live-Aktivitäten nach spätestens 8 Stunden. Hinweise auf hohen Puls sind keine medizinische Überwachung.",
                "Bluetooth stays connected in the background, even with the iPhone locked. If you swipe the app away in the app switcher, live reception stops until you open it again. iOS ends Live Activities after 8 hours at most. High heart-rate alerts are not medical monitoring."
            ))
        }
        .sheet(isPresented: $showDevices) { DevicePickerSheet() }
    }
}

// MARK: - Coach

struct CoachSettingsSection: View {
    @Environment(AppModel.self) private var model
    @State private var keyInput = ""
    @State private var hasKey = CoachCredentials.hasKey
    @State private var saveFailed = false

    var body: some View {
        @Bindable var model = model
        Section {
            Picker(model.loc("Engine", "Engine"), selection: $model.coachEngine) {
                ForEach(CoachEngine.allCases) { engine in
                    Text(engine.label(model.language)).tag(engine)
                }
            }
            LabeledContent(model.loc("Aktiv", "Active"), value: model.effectiveCoachEngine.label(model.language))
            LabeledContent("Apple Intelligence", value: AppleCoach.unavailableReason(model.language))
                .font(.footnote)
            if hasKey {
                LabeledContent(model.loc("Claude-Schlüssel", "Claude key"), value: model.loc("hinterlegt (Schlüsselbund)", "stored (Keychain)"))
                Button(model.loc("Schlüssel entfernen", "Remove key"), role: .destructive) {
                    CoachCredentials.clear()
                    hasKey = false
                }
            } else {
                SecureField(model.loc("Anthropic-API-Schlüssel (sk-ant-…)", "Anthropic API key (sk-ant-…)"), text: $keyInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button(model.loc("Schlüssel sichern", "Save key")) {
                    let trimmed = keyInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    if CoachCredentials.save(trimmed) {
                        hasKey = true
                        keyInput = ""
                        saveFailed = false
                    } else {
                        saveFailed = true
                    }
                }
                .disabled(keyInput.trimmingCharacters(in: .whitespacesAndNewlines).count < 20)
                if saveFailed {
                    Text(model.loc("Speichern im Schlüsselbund fehlgeschlagen.", "Saving to the Keychain failed."))
                        .font(.caption)
                        .foregroundStyle(Theme.red)
                }
            }
        } header: {
            Text("Coach")
        } footer: {
            Text(model.loc(
                "Automatisch: Claude, sonst Gemini, sonst Apple, sonst Offline-Regeln. Claude: Den Schlüssel bekommst du in der Anthropic-Konsole; jede Frage wird über dein Anthropic-Konto abgerechnet. Der Schlüssel liegt nur im iOS-Schlüsselbund. Mit Claude gehen deine Frage und eine Zusammenfassung deiner Kennzahlen an Anthropic; serverseitige Ausweichmodelle sind aktiviert. Apple: läuft auf dem Gerät (iOS 26, Apple Intelligence). Offline-Regeln: immer verfügbar, ohne KI.",
                "Automatic: Claude, else Gemini, else Apple, else offline rules. Claude: get the key in the Anthropic Console; each question is billed to your Anthropic account. The key is stored only in the iOS Keychain. With Claude, your question and a summary of your metrics go to Anthropic; server-side fallback models are enabled. Apple: runs on device (iOS 26, Apple Intelligence). Offline rules: always available, no AI."
            ))
        }
    }
}

// MARK: - Gemini

/// Eigener Google-AI-Studio-Schlüssel für Gemini (Gratisstufe). Der Schlüssel
/// liegt nur im iOS-Schlüsselbund; das Modell ist änderbar, weil Google
/// Gratis-Modelle regelmäßig austauscht.
struct GeminiSettingsSection: View {
    @Environment(AppModel.self) private var model
    @State private var keyInput = ""
    @State private var hasKey = GeminiCredentials.hasKey
    @State private var saveFailed = false

    var body: some View {
        @Bindable var model = model
        Section {
            if hasKey {
                LabeledContent(model.loc("Gemini-Schlüssel", "Gemini key"), value: model.loc("hinterlegt (Schlüsselbund)", "stored (Keychain)"))
                Button(model.loc("Schlüssel entfernen", "Remove key"), role: .destructive) {
                    GeminiCredentials.clear()
                    hasKey = false
                }
            } else {
                SecureField(model.loc("Google-AI-Studio-Schlüssel", "Google AI Studio key"), text: $keyInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button(model.loc("Schlüssel sichern", "Save key")) {
                    let trimmed = keyInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    if GeminiCredentials.save(trimmed) {
                        hasKey = true
                        keyInput = ""
                        saveFailed = false
                    } else {
                        saveFailed = true
                    }
                }
                .disabled(keyInput.trimmingCharacters(in: .whitespacesAndNewlines).count < 20)
                if saveFailed {
                    Text(model.loc("Speichern im Schlüsselbund fehlgeschlagen.", "Saving to the Keychain failed."))
                        .font(.caption)
                        .foregroundStyle(Theme.red)
                }
                Link(model.loc("Schlüssel in Google AI Studio erstellen", "Create a key in Google AI Studio"),
                     destination: URL(string: "https://aistudio.google.com/apikey")!)
            }
            HStack {
                TextField(model.loc("Modell", "Model"), text: $model.geminiModel)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if model.geminiModel != GeminiClient.defaultModel {
                    Button(model.loc("Standard", "Default")) { model.geminiModel = GeminiClient.defaultModel }
                        .font(.caption)
                }
            }
        } header: {
            Text("Gemini (Google)")
        } footer: {
            Text(model.loc(
                "Kostenlos ist nur die Gratisstufe von Google AI Studio: Sie hat Limits pro Minute und pro Tag (aktuell unter aistudio.google.com/rate-limit), danach kommt Fehler 429 statt einer Antwort, und Google kann Gratis-Modelle oder Limits jederzeit ändern. Mit Gemini gehen deine Frage und eine Zusammenfassung deiner Kennzahlen an Google. Laut Googles Bedingungen darf Google Gratis-Anfragen zum Verbessern seiner Modelle nutzen und von Menschen lesen lassen; für Nutzer in EU/EWR, Schweiz und UK gelten auch gratis die strengeren Regeln der bezahlten Stufe. Die Bedingungen verbieten die Nutzung als medizinische Beratung und für unter 18-Jährige. Der Schlüssel liegt nur im iOS-Schlüsselbund.",
                "Only Google AI Studio's free tier is free: it has per-minute and per-day limits (see aistudio.google.com/rate-limit); beyond them you get error 429 instead of an answer, and Google can change free models or limits at any time. With Gemini, your question and a summary of your metrics go to Google. Under Google's terms, free-tier requests may be used to improve its models and read by humans; for users in the EU/EEA, Switzerland and the UK the stricter paid-tier rules apply even for free use. The terms forbid use as medical advice and by anyone under 18. The key is stored only in the iOS Keychain."
            ))
        }
    }
}
