import SwiftUI

/// Einstellungen für Apple Health / Apple Watch (unter „Mehr“).
struct AppleHealthSettingsSection: View {
    @Environment(AppModel.self) private var model
    @State private var working = false

    var body: some View {
        @Bindable var model = model
        Section {
            if !AppleHealthSource.isAvailable {
                Text(model.loc("Apple Health ist auf diesem Gerät nicht verfügbar.", "Apple Health is not available on this device."))
                    .foregroundStyle(Theme.textSecondary)
            } else {
                Toggle(model.loc("Apple Health nutzen", "Use Apple Health"), isOn: Binding(
                    get: { model.appleHealthEnabled },
                    set: { on in
                        if on {
                            working = true
                            Task {
                                await model.enableAppleHealth()
                                working = false
                            }
                        } else {
                            model.disableAppleHealth()
                        }
                    }
                ))
                .disabled(working)

                if working {
                    HStack {
                        ProgressView()
                        Text(model.syncing ? model.syncMessage : model.loc("Frage Berechtigung an…", "Requesting permission…"))
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }

                if model.appleHealthEnabled {
                    Picker(model.loc("Vorrang bei Schlaf, Puls, Schritten", "Priority for sleep, HR, steps"), selection: $model.healthSourceMode) {
                        ForEach(HealthSourceMode.allCases, id: \.self) { mode in
                            Text(mode.label(model.language)).tag(mode)
                        }
                    }
                    if let last = model.appleHealthLastSync {
                        LabeledContent(model.loc("Zuletzt gelesen", "Last read"), value: Fmt.relative(last))
                    }
                    NavigationLink {
                        HeartView()
                    } label: {
                        Label(model.loc("Herz-Übersicht", "Heart overview"), systemImage: "waveform.path.ecg.rectangle")
                    }
                }

                if let error = model.appleHealthError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(Theme.orange)
                }
            }
        } header: {
            Text("Apple Health · Apple Watch")
        } footer: {
            Text(model.loc(
                "Henda liest nur (schreibt nichts). Wenn du den Schalter einschaltest, fragt iOS, welche Daten Henda lesen darf. Änderungen später in der Health-App unter Teilen → Apps → Henda. Achtung: Wird die App mit einem Tool installiert, das die HealthKit-Berechtigung entfernt, kommt hier eine Fehlermeldung statt der Abfrage. Nach einem Wechsel der Vorrang-Einstellung einmal „Jetzt synchronisieren“ tippen.",
                "Henda only reads (never writes). Turning this on shows the iOS permission sheet. Change it later in the Health app under Sharing → Apps → Henda. If the installer removed the HealthKit entitlement you will see an error instead. After changing the priority, tap Sync now once."
            ))
        }
    }
}
