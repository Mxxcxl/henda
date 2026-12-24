import Foundation

// Apple-Health-Export einer anderen Person (Health → Profilbild → „Alle Gesundheitsdaten exportieren“).
// Die XML-Datei ist oft mehrere hundert MB groß. Sie wird in Stücken gelesen und nie ganz im Speicher gehalten.
// Übernommen werden Nächte und Tageswerte, keine Einzelwerte vom Tag.

public struct HealthExportResult: Sendable {
    /// Aus dem Export: Geburtsdatum und Geschlecht (zum Prüfen, zu wem die Datei gehört).
    public var birthday: String?
    public var sex: BiologicalSex = .unspecified
    public var exportedAt: Date?
    public var days: [DayRecord] = []

    public var nights: [String] { days.filter { !$0.sleepSessions.isEmpty }.map(\.date) }
}

public final class HealthExportParser {
    private struct Value { let t: Date; let v: Double; let watch: Bool }
    private struct Span { let span: StageSpan; let source: String; let watch: Bool }
    private enum Kind { case heart, resting, walking, hrv, respiratory, spo2, temperature, breathing, vo2, recovery, afib, steps, sleep }

    private static let kinds: [String: Kind] = [
        "HKQuantityTypeIdentifierHeartRate": .heart, "HKQuantityTypeIdentifierRestingHeartRate": .resting,
        "HKQuantityTypeIdentifierWalkingHeartRateAverage": .walking, "HKQuantityTypeIdentifierHeartRateVariabilitySDNN": .hrv,
        "HKQuantityTypeIdentifierRespiratoryRate": .respiratory, "HKQuantityTypeIdentifierOxygenSaturation": .spo2,
        "HKQuantityTypeIdentifierAppleSleepingWristTemperature": .temperature, "HKQuantityTypeIdentifierAppleSleepingBreathingDisturbances": .breathing,
        "HKQuantityTypeIdentifierVO2Max": .vo2, "HKQuantityTypeIdentifierHeartRateRecoveryOneMinute": .recovery,
        "HKQuantityTypeIdentifierAtrialFibrillationBurden": .afib, "HKQuantityTypeIdentifierStepCount": .steps,
        "HKCategoryTypeIdentifierSleepAnalysis": .sleep,
    ]

    private var rest: [UInt8] = []
    private var values: [Kind: [Value]] = [:]
    private var spans: [Span] = []
    /// Schritte je Quelle und Stunde: iPhone und Uhr zählen dieselben Schritte doppelt.
    private var steps: [Int: [String: Double]] = [:]
    private var result = HealthExportResult()

    public init() {}

    // MARK: - Lesen

    public func feed(_ bytes: UnsafeRawBufferPointer) {
        guard let base = bytes.baseAddress, bytes.count > 0 else { return }
        var start = 0
        while start < bytes.count {
            guard let hit = memchr(base + start, 0x0A, bytes.count - start) else {
                rest.append(contentsOf: bytes[start...])
                return
            }
            let end = base.distance(to: UnsafeRawPointer(hit))
            if rest.isEmpty {
                line(UnsafeRawBufferPointer(rebasing: bytes[start..<end]))
            } else {
                rest.append(contentsOf: bytes[start..<end])
                rest.withUnsafeBytes { line($0) }
                rest.removeAll(keepingCapacity: true)
            }
            start = end + 1
        }
    }

    private static let record = Array("<Record type=\"".utf8)
    private static let me = Array("<Me ".utf8)
    private static let stamp = Array("<ExportDate value".utf8)

    private func line(_ raw: UnsafeRawBufferPointer) {
        var i = 0
        while i < raw.count, raw[i] == 0x20 || raw[i] == 0x09 { i += 1 }
        guard i < raw.count, raw[i] == 0x3C else { return }
        func starts(_ word: [UInt8]) -> Bool {
            guard raw.count - i >= word.count else { return false }
            for (n, byte) in word.enumerated() where raw[i + n] != byte { return false }
            return true
        }
        if starts(Self.record) {
            let from = i + Self.record.count
            var to = from
            while to < raw.count, raw[to] != 0x22 { to += 1 }
            guard let kind = Self.kinds[String(decoding: raw[from..<to], as: UTF8.self)] else { return }
            read(kind, String(decoding: raw[to...], as: UTF8.self))
        } else if starts(Self.me) {
            let text = String(decoding: raw, as: UTF8.self)
            let day = Self.attribute("HKCharacteristicTypeIdentifierDateOfBirth", in: text) ?? ""
            result.birthday = DayKey.date(from: day) == nil ? nil : day
            let sex = Self.attribute("HKCharacteristicTypeIdentifierBiologicalSex", in: text) ?? ""
            result.sex = sex.hasSuffix("SexMale") ? .male : (sex.hasSuffix("SexFemale") ? .female : .unspecified)
        } else if starts(Self.stamp) {
            result.exportedAt = Self.attribute("value", in: String(decoding: raw, as: UTF8.self)).flatMap(Self.date)
        }
    }

    private static func attribute(_ name: String, in text: String) -> String? {
        guard let hit = text.range(of: " \(name)=\"") else { return nil }
        guard let end = text[hit.upperBound...].firstIndex(of: "\"") else { return nil }
        return String(text[hit.upperBound..<end])
    }

    private func read(_ kind: Kind, _ text: String) {
        guard let start = Self.attribute("startDate", in: text).flatMap(Self.date), let raw = Self.attribute("value", in: text) else { return }
        let source = Self.attribute("sourceName", in: text) ?? ""
        let watch = source.contains("Watch") || (Self.attribute("device", in: text)?.contains("model:Watch") ?? false)
        if kind == .sleep {
            guard let end = Self.attribute("endDate", in: text).flatMap(Self.date), end > start else { return }
            let stage: SleepStage
            switch raw.replacingOccurrences(of: "HKCategoryValueSleepAnalysis", with: "") {
            case "Awake": stage = .awake
            case "AsleepCore": stage = .light
            case "AsleepDeep": stage = .deep
            case "AsleepREM": stage = .rem
            case "AsleepUnspecified", "Asleep": stage = .unknown
            default: return // „Im Bett“ ist kein Schlaf
            }
            spans.append(Span(span: StageSpan(stage: stage, start: start, end: end), source: source, watch: watch))
            return
        }
        guard let number = Double(raw), number.isFinite else { return }
        if kind == .steps {
            steps[Int(start.timeIntervalSince1970 / 3600), default: [:]][source, default: 0] += number
            return
        }
        let percent = kind == .spo2 || kind == .afib
        values[kind, default: []].append(Value(t: start, v: percent ? number * 100 : number, watch: watch))
    }

    /// „2026-10-02 23:16:18 +0100“ ohne DateFormatter (der wäre bei Hunderttausenden Zeilen zu langsam).
    static func date(_ text: String) -> Date? {
        let b = Array(text.utf8)
        guard b.count >= 25 else { return nil }
        func n(_ from: Int, _ count: Int) -> Int? {
            var out = 0
            for i in from..<(from + count) {
                guard b[i] >= 0x30, b[i] <= 0x39 else { return nil }
                out = out * 10 + Int(b[i] - 0x30)
            }
            return out
        }
        guard let y = n(0, 4), let m = n(5, 2), let d = n(8, 2), let hh = n(11, 2), let mm = n(14, 2), let ss = n(17, 2),
              let oh = n(21, 2), let om = n(23, 2), (1...12).contains(m), (1...31).contains(d) else { return nil }
        // Tage seit 1970 (gregorianisch).
        let yy = m <= 2 ? y - 1 : y
        let era = yy / 400
        let yoe = yy - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let days = era * 146_097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719_468
        let offset = (oh * 60 + om) * 60 * (b[20] == 0x2D ? -1 : 1)
        return Date(timeIntervalSince1970: TimeInterval(days * 86_400 + hh * 3600 + mm * 60 + ss - offset))
    }

    // MARK: - Auswerten

    public func finish() -> HealthExportResult {
        if !rest.isEmpty {
            rest.withUnsafeBytes { line($0) }
            rest = []
        }
        var records: [String: DayRecord] = [:]
        func edit(_ key: String, _ change: (inout DayRecord) -> Void) {
            var r = records[key] ?? DayRecord(date: key)
            change(&r)
            records[key] = r
        }

        let sessions = nights()
        for s in sessions { edit(DayKey.string(from: s.end)) { $0.sleepSessions.append(s) } }

        /// Je Schlüssel die Werte der Uhr, sonst die anderer Geräte.
        func grouped(_ kind: Kind, _ key: (Value) -> String?) -> [String: [Value]] {
            var out: [String: [Value]] = [:]
            for v in values[kind] ?? [] { if let k = key(v) { out[k, default: []].append(v) } }
            return out.mapValues { list in
                let watch = list.filter(\.watch)
                return (watch.isEmpty ? list : watch).sorted { $0.t < $1.t }
            }
        }
        let byDay: (Value) -> String? = { DayKey.string(from: $0.t) }
        let byNight = nightLookup(sessions)
        func mean(_ list: [Value]) -> Double { Stats.mean(list.map(\.v)) }

        for (key, list) in grouped(.resting, byDay) { edit(key) { $0.restingHR = mean(list) } }
        for (key, list) in grouped(.walking, byDay) { edit(key) { $0.walkingHR = mean(list) } }
        for (key, list) in grouped(.vo2, byDay) { edit(key) { $0.vo2max = mean(list) } }
        for (key, list) in grouped(.recovery, byDay) { edit(key) { $0.hrRecovery1Min = mean(list) } }
        for (key, list) in grouped(.afib, byDay) { edit(key) { $0.afibBurden = list.last?.v } }

        let hrv = grouped(.hrv, byNight), breath = grouped(.respiratory, byNight), oxygen = grouped(.spo2, byNight)
        for (key, list) in hrv { edit(key) { $0.hrvRmssd = mean(list); $0.hrvIsSDNN = true } }
        for (key, list) in breath { edit(key) { $0.respiratoryRate = mean(list) } }
        for (key, list) in oxygen { edit(key) { $0.spo2Avg = mean(list); $0.spo2Min = list.map(\.v).min() } }
        for (key, list) in grouped(.temperature, byNight) { edit(key) { $0.bodyTemp = mean(list) } }
        for (key, list) in grouped(.breathing, byNight) { edit(key) { $0.breathingDisturbances = list.last?.v } }
        func timed(_ list: [Value]?) -> [TimedValue] { (list ?? []).map { TimedValue(t: $0.t, v: $0.v) } }
        for key in Set(hrv.keys).union(breath.keys).union(oxygen.keys) {
            edit(key) { $0.night = NightSeries(hrv: timed(hrv[key]), respiratory: timed(breath[key]), spo2: timed(oxygen[key])) }
        }

        // Puls nur für die Zeit im Schlaf (± 30 min), je Minute ein Mittelwert.
        let windows = sessions.map { (from: $0.start.addingTimeInterval(-1800), to: $0.end.addingTimeInterval(1800)) }.sorted { $0.from < $1.from }
        var w = 0
        var minutes: [Int: [Double]] = [:]
        for v in (values[.heart] ?? []).sorted(by: { $0.t < $1.t }) {
            while w < windows.count, windows[w].to < v.t { w += 1 }
            guard w < windows.count else { break }
            if v.t >= windows[w].from { minutes[Int(v.t.timeIntervalSince1970 / 60), default: []].append(v.v) }
        }
        for minute in minutes.keys.sorted() {
            let t = Date(timeIntervalSince1970: TimeInterval(minute * 60))
            edit(DayKey.string(from: t)) { $0.hrSamples.append(HRSample(t: t, bpm: Stats.mean(minutes[minute] ?? []))) }
        }

        var walked: [String: Double] = [:]
        for (hour, sources) in steps { walked[DayKey.string(from: Date(timeIntervalSince1970: TimeInterval(hour * 3600))), default: 0] += sources.values.max() ?? 0 }
        // Schritte allein machen keinen Tag: Sonst entstünden Jahre leerer Tage aus der Zeit vor der Uhr.
        for (key, count) in walked where records[key] != nil { edit(key) { $0.steps = Int(count.rounded()) } }

        result.days = records.values.map { r in
            var r = r
            r.source = "apple-export"
            r.syncedAt = result.exportedAt
            return r
        }.sorted { $0.date < $1.date }
        return result
    }

    /// Nächte der Uhr zuerst. Andere Quellen (Fitbit, Schlaf-Apps) füllen nur Nächte, die die Uhr nicht hat.
    private func nights() -> [SleepSession] {
        var bySource: [String: [StageSpan]] = [:]
        for s in spans { bySource[s.watch ? "" : s.source, default: []].append(s.span) }
        let order = bySource.keys.sorted { a, b in
            if a.isEmpty != b.isEmpty { return a.isEmpty }
            let x = bySource[a]?.count ?? 0, y = bySource[b]?.count ?? 0
            return x == y ? a < b : x > y
        }
        var kept: [SleepSession] = []
        for source in order {
            for s in SleepSessionBuilder.sessions(bySource[source] ?? []) where !kept.contains(where: { $0.start < s.end && s.start < $0.end }) { kept.append(s) }
        }
        kept.sort { $0.start < $1.start }
        // Hauptschlaf je Aufwachtag über alle Quellen neu bestimmen.
        let longest = Dictionary(grouping: kept, by: { DayKey.string(from: $0.end) }).compactMapValues { $0.max { $0.minutesAsleep < $1.minutesAsleep }?.id }
        return kept.map { s in
            var s = s
            s.isMainSleep = longest[DayKey.string(from: s.end)] == s.id
            return s
        }
    }

    /// Wie `SleepSessionBuilder.nightKey`, aber mit binärer Suche (Zehntausende Werte).
    private func nightLookup(_ sessions: [SleepSession]) -> (Value) -> String? {
        let main = sessions.filter(\.isMainSleep)
        return { value in
            var lo = 0, hi = main.count
            while lo < hi {
                let mid = (lo + hi) / 2
                if main[mid].end.addingTimeInterval(1800) < value.t { lo = mid + 1 } else { hi = mid }
            }
            let near = lo < main.count ? [main[lo]] : []
            return SleepSessionBuilder.nightKey(for: value.t, sessions: near)
        }
    }
}

public enum HealthExport {
    /// Ist das ein Export aus Apple Health? (Ordner „apple_health_export“ mit einer großen XML-Datei)
    static func isRecordFile(_ name: String) -> Bool {
        let n = name.lowercased()
        return n.contains("apple_health_export/") && n.hasSuffix(".xml") && !n.contains("cda") && !n.contains("__macosx")
    }

    public static func isExport(_ zip: Data) -> Bool { ZipReader.names(zip).contains(where: isRecordFile) }

    public static func read(zip: Data) -> HealthExportResult? {
        let parser = HealthExportParser()
        guard ZipReader.stream(zip, matching: isRecordFile, chunk: { parser.feed($0) }) else { return nil }
        return parser.finish()
    }
}
