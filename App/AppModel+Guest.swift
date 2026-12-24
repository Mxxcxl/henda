import Foundation

/// Nächte und Tageswerte einer Person ohne eigene Verbindung auf diesem iPhone (z. B. Eltern),
/// aus ihrem eigenen Apple-Health-Export. Sie liegen in einer eigenen Datei und mischen sich nie mit der Uhr dieses iPhones.
struct GuestDays {
    let revision: UInt64
    let store: MetricsStore
    let sleep: [String: SleepAnalysis]

    var lastNight: String? { sleep.values.filter(\.hasData).map(\.dateKey).max() }
    var firstNight: String? { sleep.values.filter(\.hasData).map(\.dateKey).min() }
    var nightCount: Int { sleep.values.filter(\.hasData).count }
    /// Stand des jüngsten Exports.
    var exportedAt: Date? { store.days.values.compactMap(\.syncedAt).max() }
}

extension AppModel {
    /// nil beim Profil dieses iPhones und solange für die Person nichts eingelesen ist.
    var guestDays: GuestDays? {
        _ = guestRevision
        guard !isDeviceProfileActive, let own = profileStore.dayStore(for: activeProfile), !own.days.isEmpty else { return nil }
        if let cached = performanceCache.guests[activeProfileID], cached.store === own, cached.revision == own.revision { return cached }
        let value = GuestDays(revision: own.revision, store: own, sleep: SleepEngine.analyze(days: own.days))
        performanceCache.guests[activeProfileID] = value
        return value
    }

    /// Tageswerte der angezeigten Person: Uhr dieses iPhones oder ihr eigener Export.
    var shownStore: MetricsStore? { isDeviceProfileActive ? store : guestDays?.store }
    var shownSleep: [String: SleepAnalysis] { isDeviceProfileActive ? sleepAnalyses : (guestDays?.sleep ?? [:]) }
    var hasNights: Bool { isDeviceProfileActive || guestDays != nil }

    /// Letzter Tag, bis zu dem Verläufe reichen: heute, bei einem Export dessen letzter Tag.
    func lastShownDay(_ samples: [String: Double]) -> String {
        isDeviceProfileActive ? DayKey.today() : (samples.keys.max() ?? DayKey.today())
    }

    /// Nach einem Profilwechsel: heute bzw. die jüngste Nacht dieser Person.
    func settleSelectedDay() {
        let today = DayKey.today()
        if isDeviceProfileActive {
            selectedDayKey = store.days[today] != nil ? today : (store.sortedKeys.last ?? today)
        } else {
            selectedDayKey = guestDays?.lastNight ?? guestDays?.store.sortedKeys.last ?? today
        }
    }

    // MARK: - Apple-Health-Export einlesen

    /// nil, wenn die Datei kein Apple-Health-Export ist.
    func importHealthExport(at url: URL) async -> BodyImportFeedback? {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let zip = try? Data(contentsOf: url, options: .mappedIfSafe), HealthExport.isExport(zip) else { return nil }
        importingExport = true
        defer { importingExport = false }
        let parsed = await Task.detached(priority: .userInitiated) { HealthExport.read(zip: zip) }.value
        guard let parsed else {
            return BodyImportFeedback(ok: false, message: loc("Der Export ließ sich nicht entpacken. Bitte neu exportieren und die ZIP-Datei unverändert auswählen.", "The export could not be unpacked. Please export again and pick the unchanged ZIP file."))
        }
        guard !parsed.nights.isEmpty else {
            return BodyImportFeedback(ok: false, message: loc("In diesem Export sind keine Schlafphasen. Sie entstehen, wenn die Uhr nachts getragen wird.", "This export contains no sleep stages. They are recorded when the watch is worn at night."))
        }
        // Zu wem gehört die Datei? Das Geburtsdatum im Export entscheidet, nicht das gerade offene Profil.
        let owner: PersonProfile
        if let birthday = parsed.birthday, deviceProfile?.birthday == birthday {
            return BodyImportFeedback(ok: false, message: loc("Das ist der Export zu „\(deviceProfileName)“. Diese Uhr-Daten liest Henda direkt aus Apple Health.", "This export belongs to “\(deviceProfileName)”. Henda reads that data directly from Apple Health."))
        }
        let same = parsed.birthday.map { birthday in profiles.filter { !$0.isThisDevice && $0.birthday == birthday } } ?? []
        if let hit = same.first(where: { $0.id == activeProfileID }) ?? (same.count == 1 ? same.first : nil) {
            owner = hit
        } else if same.isEmpty, !isDeviceProfileActive, activeProfile.birthday == nil || parsed.birthday == nil {
            var profile = activeProfile
            if profile.birthday == nil { profile.birthday = parsed.birthday }
            saveProfile(profile)
            owner = profile
        } else {
            return BodyImportFeedback(ok: false, message: loc("Das Geburtsdatum im Export passt zu keinem Profil. Damit nichts bei der falschen Person landet, wurde nichts übernommen. Bitte zuerst das Geburtsdatum im Profil prüfen.", "The birth date in the export matches no profile. Nothing was imported. Please check the birth date in the profile first."))
        }
        let added = profileStore.addDays(parsed.days, to: owner)
        guestRevision += 1
        switchProfile(to: owner.id)
        settleSelectedDay()
        let span = "\(parsed.nights.first.map(Fmt.dayLong) ?? "") – \(parsed.nights.last.map(Fmt.dayLong) ?? "")"
        return BodyImportFeedback(ok: true, message: loc("\(owner.name): \(parsed.nights.count) Nächte gelesen (\(span)), davon \(added) neu. Du findest sie unter „Schlaf“.", "\(owner.name): \(parsed.nights.count) nights read (\(span)), \(added) new. See “Sleep”."), showsSleep: true)
    }
}
