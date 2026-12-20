import Foundation
import VitalCore

func runPeriodSummaryTests() {
    section("Wochen-/Monatsrückblicke und Profiltrennung")
    let day = DayKey.date(from: "2026-03-29")!
    let week = SummaryWindow(period: .week, anchor: day)
    check(week.firstKey == "2026-03-23" && week.lastKey == "2026-03-29" && week.days == 7, "Kalenderwoche beginnt Montag, auch beim Sommerzeitwechsel")
    let leap = SummaryWindow(period: .month, anchor: DayKey.date(from: "2024-02-20")!)
    check(leap.firstKey == "2024-02-01" && leap.lastKey == "2024-02-29" && leap.days == 29, "Schaltjahr-Monat vollständig")
    let year = SummaryWindow(period: .week, anchor: DayKey.date(from: "2026-01-01")!)
    check(year.firstKey == "2025-12-29" && year.lastKey == "2026-01-04", "Wochenvergleich über Jahreswechsel")
    let metric = SummaryMetric(id: "test", label: "Test", unit: "", samples: [
        SummarySample("2026-03-23", 10), SummarySample("2026-03-29", 20),
        SummarySample("2026-03-16", 5), SummarySample("2026-03-30", 999), SummarySample("2026-03-24", .nan)
    ])
    let summary = PeriodSummaries.summarize(metric, in: week)
    check(summary.mean == 15 && summary.measuredDays == 2 && summary.delta == 10, "Fehlende Tage bleiben fehlend; Mittelwert, Datenabdeckung und Vorperiodenvergleich korrekt")
    let before = (1...6).map { SummarySample(DayKey.addDays("2026-03-23", -$0), Double($0 + 50)) }
    let baselineMetric = SummaryMetric(id: "rhr", label: "Ruhepuls", unit: "bpm", samples: before + [SummarySample("2026-03-23", 1000)], personalBaseline: true)
    let range = PeriodSummaries.summarize(baselineMetric, in: week).baseline
    check(range != nil && range!.upperBound < 60, "Persönlicher Normalbereich verwendet ausschließlich frühere Messungen")
    var body = BodyFile()
    body.labs = [LabEntry(date: "2026-03-24", key: "vitd", value: 62.4, unit: "nmol/l", refMin: 49.92)]
    body.body = [BodyEntry(date: "2026-03-24", weight: 80)]
    var record = DayRecord(date: "2026-03-24")
    record.hrvRmssd = 50; record.steps = 9999; record.restingHR = 61
    var apple = DayRecord(date: "2026-03-25")
    apple.hrvRmssd = 100; apple.hrvIsSDNN = true
    let parent = PersonProfile(id: "synthetic-parent", name: "Testperson P")
    let parentMetrics = PeriodSummaries.metrics(profile: parent, body: body, days: [record, apple])
    check(!parentMetrics.contains { ["rhr", "steps", "hrvSDNN", "hrvRMSSD", "sleep", "recovery"].contains($0.id) }, "Elternprofil bekommt keine Uhrdaten eines anderen Geräteprofils")
    check(parentMetrics.contains { $0.id == "weight" } && parentMetrics.contains { $0.id.hasPrefix("lab/") }, "Eigene Körper- und Laborwerte bleiben im Eltern-Rückblick verfügbar")
    let lab = parentMetrics.first { $0.id.hasPrefix("lab/") }!
    check(abs(lab.samples[0].value - 25) < 0.01 && abs(lab.samples[0].lower! - 20) < 0.01 && lab.unit == "ng/ml", "Laborwert und Normalbereich gemeinsam von SI in Katalog-Einheit umgerechnet")
    let device = PersonProfile(id: "synthetic-device", name: "Testperson D", isThisDevice: true)
    let deviceMetrics = PeriodSummaries.metrics(profile: device, body: BodyFile(), days: [record, apple])
    check(deviceMetrics.first { $0.id == "hrvRMSSD" }?.samples.first?.value == 50 && deviceMetrics.first { $0.id == "hrvSDNN" }?.samples.first?.value == 100, "SDNN und RMSSD werden in Rückblicken nicht miteinander gemittelt")
    let sameA = PersonProfile(id: "one/two", name: "A")
    let sameB = PersonProfile(id: "onetwo", name: "B")
    check(ProfileStore.bodyFileName(for: sameA) != ProfileStore.bodyFileName(for: sameB), "Unterschiedliche Profil-IDs teilen keine Körper-Datei")
    var currentApple = DayRecord(date: "2026-03-26")
    currentApple.hrvRmssd = 102; currentApple.hrvIsSDNN = true
    let history = (0..<10).map { i -> DayRecord in
        var d = DayRecord(date: DayKey.addDays("2026-03-25", -i))
        d.hrvRmssd = i < 5 ? 100 : 50
        d.hrvIsSDNN = i < 5
        return d
    }
    let health = HealthMonitor.evaluate(today: currentApple, history: history).first { $0.kind == .hrv }
    check(health?.baseline?.mean == 100 && health?.baseline?.count == 5, "Health-Monitor mischt SDNN und RMSSD auch im Normalbereich nicht")

    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let store = BodyStore(directory: folder)
    let a = LabEntry(id: "first", date: "2026-03-01", key: "vitd", value: 62.4, unit: "nmol/l", refMin: 49.92)
    let b = LabEntry(id: "second", date: "2026-03-01", key: "vitd", value: 30, unit: "ng/ml")
    check(store.upsertLabs([a, b]).added == 2 && store.upsertLabs([a, b]).added == 0, "Getrennte Befunde desselben Tages bleiben erhalten; Reimport ist idempotent")
    let labSeries = LabTrends.series(store.file.labs)
    check(labSeries.count == 1 && labSeries[0].points.count == 2 && abs(labSeries[0].points[0].value - 25) < 0.01 && abs(labSeries[0].points[0].refMin! - 20) < 0.01, "Laborverlauf erhält alle Befunde und rechnet Einheit und Referenz zusammen um")
    try? FileManager.default.removeItem(at: folder)
    let profileDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let profiles = ProfileStore(directory: profileDirectory)
    let first = PersonProfile(id: "cache-a", name: "Synthetic A")
    let second = PersonProfile(id: "cache-b", name: "Synthetic B")
    profiles.upsert(first); profiles.upsert(second)
    let firstStore = profiles.bodyStore(for: first)
    let revisionBefore = firstStore.revision
    firstStore.addLab(LabEntry(id: "cached-reading", date: "2026-03-01", key: "ldl", value: 100))
    check(profiles.bodyStore(for: first) === firstStore, "Profilwechsel verwendet denselben geladenen BodyStore statt erneut JSON zu lesen")
    check(firstStore.revision > revisionBefore && profiles.bodyStore(for: first).file.labs.count == 1, "Neue Messungen verändern den Cache-Datenstand sofort")
    check(profiles.bodyStore(for: second) !== firstStore && profiles.bodyStore(for: second).file.labs.isEmpty, "Profil-Caches bleiben vollständig voneinander getrennt")
    profiles.setActive(id: first.id, persistImmediately: false)
    profiles.setActive(id: second.id, persistImmediately: false)
    var edited = second; edited.notes = "Synthetic edit after selection"
    profiles.upsert(edited)
    profiles.flushPendingSaves()
    let reopened = ProfileStore(directory: profileDirectory)
    check(reopened.active?.id == second.id && reopened.active?.notes == edited.notes, "Asynchrones Speichern der Auswahl überschreibt spätere Profiländerungen nicht")
    _ = profiles.delete(id: first.id); profiles.upsert(first)
    check(profiles.bodyStore(for: first) !== firstStore && profiles.bodyStore(for: first).file.labs.isEmpty, "Gelöschte Profile behalten keine alten Messungen im Cache")
    try? FileManager.default.removeItem(at: profileDirectory)

}
