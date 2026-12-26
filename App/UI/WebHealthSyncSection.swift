import SwiftUI

struct WebHealthSyncSection: View {
    @Environment(AppModel.self) private var model
    @State private var password = ""
    @State private var showConnect = false
    var body: some View {
        Section("Apple Health auf der Website") {
            Text("Überträgt alle in Henda erfassten Health-Tageswerte, Schlafphasen, Pulsverläufe, Trainings, Herzereignisse und Profile verschlüsselt in deinen privaten Google-Drive-App-Ordner. Henda im Web liest sie beim Abgleich. Apple Health selbst wird dabei nicht verändert.")
                .font(.footnote).foregroundStyle(Theme.textSecondary)
            if model.webSyncEnabled {
                Button(model.webSyncing ? "Wird übertragen …" : "Jetzt an die Website übertragen") { Task { await model.syncHealthToWeb() } }.disabled(model.webSyncing)
                Text("Nach jedem Apple-Health-Abruf wird automatisch übertragen, solange die App den Abruf ausführen darf.").font(.caption).foregroundStyle(Theme.textSecondary)
                Button("Verbindung / Passwort erneuern") { showConnect.toggle() }
                Button("Übertragung ausschalten",role:.destructive) { model.stopHealthWeb() }
            } else { Button("Mit der Website verbinden") { showConnect.toggle() } }
            if showConnect {
                if !model.oauthConfig.isValid {
                    TextField("iOS-OAuth-Client-ID aus demselben Google-Projekt wie die Website",text:Binding(get:{model.clientID},set:{model.clientID=$0})).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Text("Dafür ist eine iOS-Client-ID nötig. Die Web-Client-ID reicht nicht; beide müssen zum selben Google-Cloud-Projekt gehören und dort muss die Drive-API aktiv sein.").font(.caption).foregroundStyle(Theme.textSecondary)
                }
                SecureField("Vorhandenes Web-Sync-Passwort oder neues Passwort",text:$password)
                Text("Dasselbe Google-Konto wie im Web verwenden. Wenn dort schon verschlüsselt wird, gilt dasselbe Passwort. Sonst ein neues Passwort mit mindestens 10 Zeichen festlegen und im Web beim Abgleich eingeben. Nur der abgeleitete Schlüssel bleibt in der Keychain.").font(.caption).foregroundStyle(Theme.textSecondary)
                Button("Google Drive verbinden und übertragen") { let entered=password;password="";Task { await model.connectHealthWeb(password:entered);if model.webSyncEnabled { showConnect=false } } }.disabled(password.count<10 || model.webSyncing)
            }
            if !model.webSyncStatus.isEmpty { Text(model.webSyncStatus).font(.footnote).foregroundStyle(Theme.textSecondary) }
            Link("Henda-Website öffnen",destination:URL(string:"https://mxxcxl.github.io/henda/")!)
        }
    }
}
