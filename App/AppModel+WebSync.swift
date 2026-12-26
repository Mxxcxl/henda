import Foundation

extension AppModel {
    private var webKeyService: String { "de.vitalcockpit.web-health" }
    var webSyncDevice: String {
        if let value = UserDefaults.standard.string(forKey:"webHealthSync.device") { return value }
        let value = UUID().uuidString; UserDefaults.standard.set(value,forKey:"webHealthSync.device");return value
    }
    func connectHealthWeb(password: String) async {
        guard password.count >= 10 else { webSyncStatus = "Sync-Passwort: mindestens 10 Zeichen.";return }
        guard !webSyncing else { return }; webSyncing = true
        defer { webSyncing = false }
        do {
            let config = oauthConfig, pkce = PKCE(), state = UUID().uuidString
            guard let scheme = config.reversedClientScheme, let url = webAuth.authorizationURL(config:config,pkce:pkce,state:state,scopes:DriveHealthBridge.scope) else { throw AuthError.invalidClientID }
            let callback = try await WebAuthenticator.shared.authenticate(url:url,callbackScheme:scheme)
            guard let code = GoogleAuth.extractCode(from:callback,expectedState:state) else { throw AuthError.exchangeFailed("Anmeldung abgebrochen.") }
            _ = try await webAuth.exchange(code:code,pkce:pkce,config:config)
            let token = try await webAuth.validAccessToken(config:config)
            let key = try await DriveHealthBridge().prepareKey(token:token,password:password,ownName:"henda-apple-health-\(webSyncDevice).json")
            guard Keychain.save(try JSONEncoder().encode(key),service:webKeyService,account:"key") else { throw DriveHealthBridge.BridgeError.message("Sync-Schlüssel konnte nicht sicher gespeichert werden.") }
            webSyncEnabled = true;UserDefaults.standard.set(true,forKey:"webHealthSync.enabled")
            webSyncing = false
            await syncHealthToWeb()
        } catch { webSyncStatus = "Web-Sync nicht verbunden: " + error.localizedDescription }
    }
    func stopHealthWeb() {
        webSyncEnabled = false; UserDefaults.standard.set(false,forKey:"webHealthSync.enabled")
        webAuth.disconnect();Keychain.delete(service:webKeyService,account:"key")
        webSyncStatus = "Übertragung ausgeschaltet. Bereits übertragene Daten bleiben in deinem Drive."
    }
    func syncHealthToWeb() async {
        guard webSyncEnabled, !webSyncing else { return };webSyncing = true
        defer { webSyncing = false }
        do {
            guard let data = Keychain.load(service:webKeyService,account:"key") else { throw DriveHealthBridge.BridgeError.message("Bitte Web-Sync erneut verbinden.") }
            let key = try JSONDecoder().decode(DriveHealthBridge.Key.self,from:data)
            let token = try await webAuth.validAccessToken(config:oauthConfig)
            let bundles: [ProfileBundle] = profiles.map { profile in
                let body = profileStore.bodyStore(for:profile).file
                let days = profile.isThisDevice ? Array(store.days.values) : Array(profileStore.dayStore(for:profile)?.days.values ?? Dictionary<String,DayRecord>().values)
                return ProfileBundle(profile:profile,labs:body.labs,body:body.body,dna:body.dna,herkunft:body.herkunft,genbericht:body.genbericht,
                    findings:body.findings,links:body.links,scans:body.scans,days:days.sorted { $0.date < $1.date },notes:body.notes)
            }
            var metrics: [String:[String:[String:Double]]] = [:]
            if let device = deviceProfile {
                var values: [String:[String:Double]] = [:]
                for day in store.sortedKeys {
                    var row: [String:Double] = [:]
                    if let value = recoveryResults[day] { row["recovery"] = Double(value.score) }
                    if let value = strainResults[day] { row["strain"] = value.strain }
                    if let value = sleepAnalyses[day] { row["sleepPerformance"] = value.performance }
                    if isDeviceProfileActive, let value = sleepScore(for:day) { row["sleepScore"] = Double(value.score) }
                    values[day] = row
                }
                metrics[device.id] = values
            }
            try await DriveHealthBridge().upload(token:token,key:key,device:webSyncDevice,bundles:bundles,metrics:metrics,ownerID:deviceProfile?.id)
            let at = Date(); UserDefaults.standard.set(at,forKey:"webHealthSync.last")
            webSyncStatus = "An die Website übertragen: " + at.formatted(date:.abbreviated,time:.shortened)
        } catch { webSyncStatus = "Web-Sync pausiert: " + error.localizedDescription }
    }
}
