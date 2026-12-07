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
                "Claude: Den Schlüssel bekommst du in der Anthropic-Konsole; jede Frage wird über dein Anthropic-Konto abgerechnet. Der Schlüssel liegt nur im iOS-Schlüsselbund. Mit Claude gehen deine Frage und eine Zusammenfassung deiner Kennzahlen an Anthropic; serverseitige Ausweichmodelle sind aktiviert. Apple: läuft auf dem Gerät (iOS 26, Apple Intelligence). Offline-Regeln: immer verfügbar, ohne KI.",
                "Claude: get the key in the Anthropic Console; each question is billed to your Anthropic account. The key is stored only in the iOS Keychain. With Claude, your question and a summary of your metrics go to Anthropic; server-side fallback models are enabled. Apple: runs on device (iOS 26, Apple Intelligence). Offline rules: always available, no AI."
            ))
        }
    }
}
