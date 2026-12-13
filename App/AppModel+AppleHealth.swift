import Foundation

extension AppModel {
    // MARK: - Ein-/Ausschalten

    /// Schaltet Apple Health ein und fragt die Leseberechtigung an. Bei
    /// Erfolg wird sofort synchronisiert.
    func enableAppleHealth() async {
        appleHealthError = nil
        do {
            try await appleHealth.requestAuthorization()
            appleHealthEnabled = true
            if demoMode {
                store.wipe()
                demoMode = false
            }
            await syncNow()
        } catch {
            appleHealthEnabled = false
            appleHealthError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    /// Start direkt aus dem Onboarding: nur Apple Watch, ohne Google.
    func startWithAppleHealth() async {
        healthSourceMode = .appleHealth
        appleHealthError = nil
        do {
            try await appleHealth.requestAuthorization()
        } catch {
            appleHealthError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return
        }
        appleHealthEnabled = true
        if demoMode {
            store.wipe()
            demoMode = false
        }
        onboarded = true // sofort ins Dashboard, der Sync-Balken zeigt den Fortschritt
        await syncNow()
    }

    func disableAppleHealth() {
        appleHealthEnabled = false
        appleHealthError = nil
    }

    // MARK: - Sync

    /// Apple-Health-Teil des Syncs. Liefert true bei Warnungen.
    func syncAppleHealth(daysBack: Int, hrDaysBack: Int) async -> Bool {
        let result = await appleHealth.fetchDays(daysBack: daysBack, hrDaysBack: hrDaysBack) { [weak self] progress in
            Task { @MainActor in
                self?.syncMessage = progress.message
                self?.syncFraction = progress.fraction
            }
        }
        syncLog += result.log

        var days = store.days
        let mode = healthSourceMode
        var filledDays = 0
        for (key, appleDay) in result.days where !appleDay.isEmpty {
            var record = days[key] ?? DayRecord(date: key)
            AppleHealthMerge.merge(appleDay, into: &record, mode: mode)
            record.syncedAt = Date()
            days[key] = record
            filledDays += 1
        }
        store.replaceAll(days)
        store.save()
        appleHealthLastSync = Date()

        let errors = result.log.filter(\.isError)
        // Alles leer und keine Fehler: sehr wahrscheinlich keine Lesefreigabe.
        if filledDays == 0 && errors.isEmpty {
            appleHealthError = loc(
                "Apple Health hat keine Daten geliefert. Prüfe in der Health-App unter Teilen → Apps → Henda, ob alles freigegeben ist, und ob die Uhr Daten an Health schreibt.",
                "Apple Health returned no data. Check in the Health app under Sharing → Apps → Henda that reading is allowed."
            )
        } else if errors.count == result.log.count, let first = errors.first {
            appleHealthError = first.detail
        } else {
            appleHealthError = nil
        }
        return !errors.isEmpty
    }

    /// Es gibt mindestens eine echte Datenquelle (Google oder Apple Health).
    var canSync: Bool {
        isConnected || appleHealthEnabled
    }

    // MARK: - Herz-Übersicht

    /// Herz-Zusammenfassung der letzten 30 Tage bis zum ausgewählten Tag.
    var heartOverview: HeartOverview {
        HeartInsights.overview(records: store.days, endKey: selectedDayKey, days: 30)
    }

    /// HRV-Art für Verläufe der letzten 30 Tage (RMSSD bei Fitbit, sonst SDNN).
    var trendHRVKind: HRVKind {
        HRVKind.preferred(for: store.chronological(upTo: selectedDayKey, count: 30))
    }
}
