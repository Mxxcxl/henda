import Foundation
import UIKit

// Apple Health (Apple Watch) als Datenquelle – neben oder statt Google Health.

extension AppModel {
    /// Schaltet Apple Health ein: Berechtigung anfragen, dann erster Abruf.
    func enableAppleHealth() async {
        lastError = nil
        do {
            try await HealthKitSource.shared.requestAuthorization()
            appleHealthEnabled = true
            if demoMode {
                store.wipe()
                demoMode = false
            }
            onboarded = true
            await syncAppleHealth()
        } catch {
            appleHealthEnabled = false
            lastError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    func disableAppleHealth() {
        appleHealthEnabled = false
    }

    /// Liest Apple Health und führt die Tage mit den vorhandenen zusammen.
    /// Erster Abruf: ganzer Zeitraum; danach nur die letzten 10 Tage (Minutenpuls 3 Tage).
    func syncAppleHealth() async {
        guard appleHealthEnabled, !syncing else { return }
        syncing = true
        syncMessage = "Apple Health…"
        syncFraction = 0
        UIApplication.shared.isIdleTimerDisabled = true
        defer {
            syncing = false
            UIApplication.shared.isIdleTimerDisabled = false
        }
        let first = lastAppleSyncAt == nil
        let result = await HealthKitSource.shared.fetchDays(
            days: first ? daysBack : 10,
            hrDays: first ? min(hrDaysBack, 14) : 3
        ) { [weak self] message, fraction in
            Task { @MainActor in
                self?.syncMessage = "Apple Health: " + message
                self?.syncFraction = fraction
            }
        }
        for (key, record) in result {
            if let existing = store.days[key] {
                store.upsert(existing.merging(apple: record))
            } else {
                store.upsert(record)
            }
        }
        store.save()
        lastAppleSyncAt = Date()
        lastSyncAt = Date()
        recomputeAll()
        if result.isEmpty {
            lastError = loc(
                "Apple Health hat keine Daten geliefert. Prüfe in der Health-App unter Teilen → Apps und Dienste → Henda, ob alle Kategorien erlaubt sind. (iOS verrät Apps nicht, ob Lesen verweigert wurde – dann kommt einfach nichts an.)",
                "Apple Health returned no data. In the Health app check Sharing → Apps and Services → Henda and allow all categories. (iOS does not tell apps whether reading was denied – nothing just arrives.)")
        }
        rescheduleRoutineNotifications()
        maybeShowJournalPrompt()
        if webSyncEnabled { await syncHealthToWeb() }
    }

    /// Beim Öffnen: Apple Health nachladen, wenn der letzte Abruf über 30 Minuten her ist.
    func syncAppleHealthIfStale() {
        guard appleHealthEnabled, !syncing else { return }
        if let last = lastAppleSyncAt, Date().timeIntervalSince(last) < 1800 { return }
        Task { await syncAppleHealth() }
    }

    /// Ob die Daten des Tages von der Apple Watch stammen.
    var hasAppleWatchData: Bool {
        store.days.values.contains { $0.source == "apple" }
    }
}
