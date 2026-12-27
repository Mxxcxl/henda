import Foundation
import SwiftUI

/// Henda 0.5: mehrere Personen. Die aktive Person bestimmt, welche Körper-Datei (`bodyStore`) geladen ist.
/// Apple Health, Google Health und Pulsoid gehören immer zum Profil „auf diesem iPhone“.
extension AppModel {
    // MARK: - Lesen

    var activeProfile: PersonProfile {
        profiles.first { $0.id == activeProfileID }
            ?? profiles.first { $0.isThisDevice }
            ?? PersonProfile(name: loc("Ich", "Me"), isThisDevice: true)
    }

    var isDeviceProfileActive: Bool { activeProfile.isThisDevice }

    var profileJournalInsights: [FactorInsight] { isDeviceProfileActive ? journalInsights : [] }

    var deviceProfile: PersonProfile? { profiles.first { $0.isThisDevice } }

    var currentHRVIsSDNN: Bool {
        guard let own = shownStore else { return false }
        return own.sortedKeys.reversed().compactMap { own.days[$0] }.first { $0.hrvRmssd != nil }?.hrvIsSDNN == true
    }

    /// Name des Geräteprofils für ehrliche Hinweise („Schlaf stammt von …“).
    var deviceProfileName: String { deviceProfile?.name ?? loc("Ich", "Me") }

    /// Alter, Geschlecht, Größe, Gewicht der AKTIVEN Person. Beim Geräteprofil gelten die App-Einstellungen.
    var personAge: Int? { isDeviceProfileActive ? age : activeProfile.age() }
    var personSex: BiologicalSex { isDeviceProfileActive ? sex : activeProfile.sex }
    var personHeight: Double? { isDeviceProfileActive ? heightCm : activeProfile.heightCm }
    var personWeight: Double? { latestWeight ?? (isDeviceProfileActive ? weightKg : activeProfile.weightKg) }

    var labSeries: [LabSeries] { bodyPresentation.series }

    private func profileArchiveURL(_ name: String) -> URL {
        let safe = activeProfileID.addingPercentEncoding(withAllowedCharacters: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-"))) ?? activeProfileID
        return store.fileURL.deletingLastPathComponent().appendingPathComponent(name + "-" + safe + ".json")
    }

    var profileTrainingFile: TrainingFile {
        get {
            if isDeviceProfileActive { return trainingFile }
            _ = profileArchiveRevision
            if let cached = performanceCache.training[activeProfileID] { return cached }
            let loaded: TrainingFile = Self.loadJSON(profileArchiveURL("training")) ?? TrainingFile()
            performanceCache.training[activeProfileID] = loaded
            return loaded
        }
        set {
            if isDeviceProfileActive { trainingFile = newValue; saveTraining() }
            else {
                performanceCache.training[activeProfileID] = newValue
                Self.saveJSON(newValue, to: profileArchiveURL("training")); profileArchiveRevision += 1
            }
        }
    }

    var profileNutritionFile: NutritionFile {
        get {
            if isDeviceProfileActive { return nutritionFile }
            _ = profileArchiveRevision
            if let cached = performanceCache.nutrition[activeProfileID] { return cached }
            let loaded: NutritionFile = Self.loadJSON(profileArchiveURL("nutrition")) ?? NutritionFile()
            performanceCache.nutrition[activeProfileID] = loaded
            return loaded
        }
        set {
            if isDeviceProfileActive { nutritionFile = newValue; saveNutrition() }
            else {
                performanceCache.nutrition[activeProfileID] = newValue
                performanceCache.nutritionRevisions[activeProfileID, default: 0] &+= 1
                Self.saveJSON(newValue, to: profileArchiveURL("nutrition")); profileArchiveRevision += 1
            }
        }
    }

    var profileLiveSessions: [LiveSession] { isDeviceProfileActive ? liveSessions : [] }

    // MARK: - Start, Migration

    /// Beim Start: bestehende Daten werden das erste Profil (body.json bleibt, wie sie ist).
    func setupProfiles() {
        // Feste ID „ich“: dieselbe wie in der Web-App, damit der Sync die Person nicht verdoppelt.
        profileStore.migrateIfNeeded(device: PersonProfile(
            id: "ich", name: loc("Ich", "Me"), ageYears: age, sex: sex, heightCm: heightCm, weightKg: weightKg, isThisDevice: true
        ))
        profiles = profileStore.profiles
        activeProfileID = profileStore.active?.id ?? profiles.first?.id ?? ""
        loadBodyForActiveProfile()
    }

    func loadBodyForActiveProfile() {
        bodyStore = profileStore.bodyStore(for: activeProfile)
        bodyFile = bodyStore.file
        askMessages = loadAskMessages(for: activeProfileID)
        askError = nil
        mealAIText = nil
    }

    // MARK: - Ändern

    func switchProfile(to id: String) {
        guard id != activeProfileID, profiles.contains(where: { $0.id == id }) else { return }
        profileStore.setActive(id: id, persistImmediately: false)
        activeProfileID = id
        loadBodyForActiveProfile()
        settleSelectedDay()
        bodyPath = []
        Haptics.soft()
    }

    /// Speichert ein Profil. Beim Geräteprofil werden Alter/Geschlecht/Größe/Gewicht auch in die
    /// App-Einstellungen übernommen (dort rechnen Recovery, Strain und Pulse-Alter).
    func saveProfile(_ profile: PersonProfile) {
        var p = profile
        p.name = p.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if p.name.isEmpty { p.name = loc("Ohne Namen", "Unnamed") }
        profileStore.upsert(p)
        profiles = profileStore.profiles
        if p.isThisDevice {
            if let a = p.age(), (10...110).contains(a), a != age { age = a }
            if p.sex != sex { sex = p.sex }
            if let h = p.heightCm, (100...250).contains(h) { heightCm = h }
            if let w = p.weightKg, (25...300).contains(w) { weightKg = w }
        }
    }

    @discardableResult
    func addProfile(name: String) -> PersonProfile {
        let profile = PersonProfile(name: name)
        saveProfile(profile)
        switchProfile(to: profile.id)
        return profile
    }

    func deleteProfile(id: String) {
        try? FileManager.default.removeItem(at: askURL(for: id))
        guard profileStore.delete(id: id) else { return }
        performanceCache.removeProfile(id)
        removeComplaints(profileID: id, isDevice: false)
        profiles = profileStore.profiles
        if activeProfileID == id || !profiles.contains(where: { $0.id == activeProfileID }) {
            activeProfileID = profileStore.active?.id ?? deviceProfile?.id ?? ""
            loadBodyForActiveProfile()
        }
    }

    /// „Alles löschen“: andere Profile entfernen, Geräteprofil leeren.
    func resetProfiles() {
        for profile in profiles where !profile.isThisDevice { deleteProfile(id: profile.id) }
        if let device = deviceProfile {
            profileStore.setActive(id: device.id)
            activeProfileID = device.id
        }
        loadBodyForActiveProfile()
        bodyStore.reset()
        bodyFile = bodyStore.file
        try? FileManager.default.removeItem(at: askURL(for: activeProfileID))
        askMessages = []
        removeComplaints(profileID: activeProfileID, isDevice: true)
    }

    // MARK: - Import/Export

    func importProfileBundle(_ bundle: ProfileBundle) -> BodyImportFeedback {
        let summary = profileStore.importBundle(bundle)
        for id in summary.replaced {
            performanceCache.removeProfile(id)
            try? FileManager.default.removeItem(at: askURL(for: id))
        }
        profiles = profileStore.profiles
        if summary.nights > 0 { guestRevision += 1 }
        if summary.profileID == activeProfileID {
            loadBodyForActiveProfile()
            if summary.nights > 0 { settleSelectedDay() }
        } else {
            switchProfile(to: summary.profileID)
        }
        return BodyImportFeedback(ok: true, message: summary.text + loc(" Aktives Profil: \(activeProfile.name).", " Active profile: \(activeProfile.name)."))
    }

    func importLabCSV(_ result: LabCSVResult) -> BodyImportFeedback {
        let counts = bodyStore.upsertLabs(result.entries)
        bodyFile = bodyStore.file
        var text = loc("Für \(activeProfile.name): \(counts.added) Laborwerte neu, \(counts.updated) aktualisiert (\(result.markerCount) Marker, \(result.dayCount) Abnahmetage).",
                       "For \(activeProfile.name): \(counts.added) lab values added, \(counts.updated) updated (\(result.markerCount) markers, \(result.dayCount) draw days).")
        if !result.skipped.isEmpty {
            let lines = result.skipped.prefix(5).map { "Z. \($0.line): \($0.reason)" }.joined(separator: "; ")
            text += loc(" \(result.skipped.count) Zeilen übersprungen (\(lines)).", " \(result.skipped.count) rows skipped (\(lines)).")
        }
        return BodyImportFeedback(ok: true, message: text)
    }

    /// Profil-Datei der aktiven Person (enthält Gesundheitsdaten – nur bewusst teilen).
    var activeProfileExport: ShareProfile {
        let slug = LabCatalog.normalize(activeProfile.name)
        return ShareProfile(profile: activeProfile, body: bodyFile, days: shownStore.map { Array($0.days.values).sorted { $0.date < $1.date } }, fileName: "henda-profil-\(slug.isEmpty ? "person" : slug)-\(DayKey.today()).json")
    }

    /// Datei, die iOS an Henda übergibt (Dateien, AirDrop, Mail): einlesen, Ergebnis anzeigen, zum Körper-Tab.
    func openSharedFile(_ url: URL) async {
        let result = await importBodyFile(at: url)
        // Kopien im Posteingang der App aufräumen (iOS legt sie unter Documents/Inbox ab).
        if url.path.contains("/Inbox/") { try? FileManager.default.removeItem(at: url) }
        openFileFeedback = result
        if result.ok, result.showsSleep {
            selectedTab = .sleep
        } else if result.ok {
            selectedTab = .body
            bodyPath = [.profiles]
        }
    }

    /// Dateien, die `Tools/iphone.sh` vom Mac direkt in die App gelegt hat (Documents/henda-import-*).
    /// Profil-Dateien (JSON) werden eingelesen, PDFs kommen zu den Originalbefunden des Profils auf diesem iPhone.
    /// Jede wird genau einmal übernommen und danach aus dem Eingang gelöscht; das Original bleibt auf dem Mac.
    func importDeliveredFiles() async {
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
            .filter { $0.hasPrefix("henda-import-") && ($0.hasSuffix(".json") || $0.hasSuffix(".pdf")) }
            .sorted()
        guard !names.isEmpty else { return }
        let before = activeProfileID
        var messages: [String] = []
        var allOK = true
        for name in names {
            let url = folder.appendingPathComponent(name)
            let result: BodyImportFeedback
            if name.hasSuffix(".pdf") {
                let title = String(name.dropFirst("henda-import-".count))
                let ok = (try? Data(contentsOf: url)).map { addProfileDocument($0, name: title, to: deviceProfile?.id ?? activeProfileID) } ?? false
                result = BodyImportFeedback(ok: ok, message: ok
                    ? loc("\(title) liegt jetzt bei den Originalbefunden.", "\(title) is now in your original reports.")
                    : loc("\(title) ließ sich nicht ablegen.", "\(title) could not be stored."))
            } else {
                result = await importBodyFile(at: url)
            }
            try? FileManager.default.removeItem(at: url)
            allOK = allOK && result.ok
            messages.append(result.message)
        }
        // Nach Dateien für mehrere Personen wieder bei der Person stehen, die vorher offen war.
        switchProfile(to: before)
        openFileFeedback = BodyImportFeedback(ok: allOK, message: messages.joined(separator: "\n\n"))
        if allOK {
            selectedTab = .body
            bodyPath = []
        }
    }

    /// Mehrere Dateien nacheinander einlesen (z. B. alle Profil-Dateien auf einmal).
    func importFiles(_ urls: [URL]) async -> BodyImportFeedback {
        let targetProfileID = activeProfileID
        var messages: [String] = []
        var allOK = true
        for url in urls {
            // Profil-Dateien haben eine eigene ID; rohe CSV-/DNA-Dateien gehören
            // weiterhin zur Person, für die der Dateidialog geöffnet wurde.
            switchProfile(to: targetProfileID)
            let result = await importBodyFile(at: url)
            allOK = allOK && result.ok
            messages.append(urls.count > 1 ? "\(url.lastPathComponent): \(result.message)" : result.message)
        }
        return BodyImportFeedback(ok: allOK, message: messages.joined(separator: "\n\n"))
    }

    // MARK: - Demo (nur Bildschirmfotos)

    /// Synthetische zweite Person für Simulator-Bildschirmfotos (keine echten Daten).
    func addDemoProfilesIfNeeded() {
        guard !profiles.contains(where: { $0.id == DemoBody.parentProfileID }) else { return }
        let bundle = DemoBody.parentBundle()
        let previous = activeProfileID
        profileStore.upsert(bundle.profile)
        _ = profileStore.importBundle(bundle)
        profiles = profileStore.profiles
        profileStore.setActive(id: previous)
        activeProfileID = previous
        loadBodyForActiveProfile()
    }

    /// Erfundene Nächte für die zweite Person, nur mit dem Startargument „-hendaGuestNights“ (Bilder und UI-Tests).
    func setDemoGuestNights() {
        guard let person = profiles.first(where: { $0.id == DemoBody.parentProfileID }), let nights = profileStore.dayStore(for: person) else { return }
        nights.wipe()
        if ProcessInfo.processInfo.arguments.contains("-hendaGuestNights") {
            let last = DayKey.addDays(DayKey.today(), -9)
            profileStore.addDays(DemoData.generate(daysBack: 90, seed: 7).values.filter { $0.date <= last }, to: person)
        }
        guestRevision += 1
    }

    // MARK: - KI fragen (Speicher)

    func askURL(for id: String) -> URL {
        let safe = id.addingPercentEncoding(withAllowedCharacters: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-"))) ?? id
        return appDirectory.appendingPathComponent("ai-chat-\(safe).json")
    }

    func loadAskMessages(for id: String) -> [CoachMessage] {
        guard let data = try? Data(contentsOf: askURL(for: id)) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([CoachMessage].self, from: data)) ?? []
    }

    func saveAskMessages() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(Array(askMessages.suffix(60))) else { return }
        try? data.write(to: askURL(for: activeProfileID), options: [.atomic, .completeFileProtection])
    }
}

/// Profil-Umschalter oben in der App (Heute, Körper, Coach).
struct ProfileSwitcherButton: View {
    @Environment(AppModel.self) private var model
    @State private var showProfiles = false

    var body: some View {
        Menu {
            ForEach(model.profiles) { profile in
                Button {
                    model.switchProfile(to: profile.id)
                } label: {
                    if profile.id == model.activeProfileID {
                        Label(profile.name + (profile.isThisDevice ? " · iPhone" : ""), systemImage: "checkmark")
                    } else {
                        Text(profile.name + (profile.isThisDevice ? " · iPhone" : ""))
                    }
                }
            }
            Divider()
            Button {
                showProfiles = true
            } label: {
                Label(model.loc("Profile verwalten", "Manage profiles"), systemImage: "person.2")
            }
        } label: {
            HStack(spacing: 6) {
                Text(model.activeProfile.initials)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Theme.accent))
                Text(model.activeProfile.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.leading, 3)
            .padding(.trailing, 10)
            .padding(.vertical, 3)
            .background(Capsule().fill(Color.white.opacity(0.08)))
        }
        .accessibilityIdentifier("profile-switcher")
        .accessibilityLabel(model.loc("Profil: \(model.activeProfile.name). Wechseln", "Profile: \(model.activeProfile.name). Switch"))
        .sheet(isPresented: $showProfiles) {
            NavigationStack { ProfilesView(inSheet: true) }
        }
    }
}

/// Ehrlicher Hinweis, wenn eine andere Person als die des iPhones aktiv ist.
struct OtherProfileBanner: View {
    @Environment(AppModel.self) private var model
    var text: String?

    var body: some View {
        if !model.isDeviceProfileActive {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "person.crop.circle.badge.exclamationmark")
                    .foregroundStyle(Theme.yellow)
                Text(text ?? model.loc("Aktiv: \(model.activeProfile.name). Angezeigt werden nur die Daten dieser Person. Uhr- und Live-Daten dieses iPhones werden ausgeblendet.",
                                       "Active: \(model.activeProfile.name). Only this person's data is shown. This iPhone's watch and live data are hidden."))
                    .font(.footnote)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.yellow.opacity(0.10)))
        }
    }
}

/// Gerätedaten dürfen auch über direkte Links nicht im Profil einer anderen Person erscheinen.
struct DeviceProfileGate<Content: View>: View {
    @Environment(AppModel.self) private var model
    var required = true
    @ViewBuilder let content: Content

    var body: some View {
        if !required || model.isDeviceProfileActive {
            content
        } else {
            VStack(spacing: 18) {
                ProfileSwitcherButton()
                Image(systemName: "person.crop.circle.badge.clock")
                    .font(.largeTitle).foregroundStyle(Theme.textSecondary)
                Text(model.loc("Keine Uhr-Daten für \(model.activeProfile.name)", "No watch data for \(model.activeProfile.name)"))
                    .font(.headline)
                Text(model.loc("Dieses Profil hat auf diesem iPhone keine eigene Fitbit-, Apple-Health- oder Live-Verbindung. Daten anderer Personen werden hier nicht angezeigt oder für Auswertungen verwendet.",
                               "This profile has no Fitbit, Apple Health or live connection on this iPhone. Other people's data is neither shown nor used for calculations here."))
                    .font(.subheadline).foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                Button(model.loc("Persönliche Daten anzeigen", "Show personal data")) {
                    model.selectedTab = .body
                    model.bodyPath = []
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.bg)
        }
    }
}

/// Hinweis auf Einschränkungen/Erkrankungen der aktiven Person (Training, Schlaf).
struct ProfileHealthNotice: View {
    @Environment(AppModel.self) private var model
    enum Topic { case training, sleep }
    let topic: Topic

    var body: some View {
        // Schlafdaten gehören zum Profil auf diesem iPhone, Training zur aktiven Person.
        let p = model.activeProfile
        let lines: [String] = {
            switch topic {
            case .training:
                var out = p.restrictions.map { "\($0.label): \($0.avoidText)." }
                if p.conditions.contains(.atrialFibrillation) {
                    out.append(model.loc("Vorhofflimmern: Intensität mit dem Arzt abstimmen; Puls der Uhr kann bei Flimmern ungenau sein.", "Atrial fibrillation: agree intensity with your doctor; watch heart rate can be inaccurate during AF."))
                }
                return out
            case .sleep:
                return p.conditions.contains(.sleepApnea)
                    ? [model.loc("Schlafapnoe: Seitenlage, abends kein Alkohol; Therapie mit der Schlafmedizin besprechen. Henda erkennt keine Atemaussetzer – Sauerstoff- und Atemwerte der Uhr sind nur Hinweise.", "Sleep apnea: side sleeping, no alcohol in the evening; discuss therapy with sleep medicine. Henda does not detect apneas – watch oxygen/breathing values are hints only.")]
                    : []
            }
        }()
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Label(model.loc("Für \(p.name) beachten", "Note for \(p.name)"), systemImage: "cross.case")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.orange)
                ForEach(lines, id: \.self) { line in
                    Text(line).font(.footnote).foregroundStyle(Theme.textPrimary).fixedSize(horizontal: false, vertical: true)
                }
                Text(model.loc("Allgemeiner Hinweis, ersetzt keine ärztliche Freigabe.", "General note, not a medical clearance."))
                    .font(.caption2).foregroundStyle(Theme.textSecondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.orange.opacity(0.10)))
        }
    }
}
