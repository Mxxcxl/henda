import Foundation

/// Ergebnis eines CSV-Imports von Laborwerten.
public struct LabCSVResult: Sendable {
    public var entries: [LabEntry] = []
    /// Zeilen, die nicht gelesen werden konnten (Nummer + Grund).
    public var skipped: [LabCSVSkip] = []
    /// Spalten, die erkannt wurden.
    public var columns: [String] = []

    public init() {}

    public var markerCount: Int { Set(entries.map(\.key)).count }
    public var dayCount: Int { Set(entries.map(\.date)).count }
}

public struct LabCSVSkip: Sendable, Equatable {
    public let line: Int
    public let reason: String
}

public enum LabCSVError: LocalizedError, Equatable {
    case empty
    case missingColumns(String)

    public var errorDescription: String? {
        switch self {
        case .empty: return "Die CSV-Datei ist leer."
        case .missingColumns(let text): return "In der CSV fehlen Spalten: \(text). Erwartet: datum, name (oder key), wert."
        }
    }
}

/// Liest Laborwerte im Henda-CSV-Format:
/// `id,datum,key,name,gruppe,wert,anzeige,einheit,ref_min,ref_max,referenz,bewertung,labor,hinweis`.
/// Trennzeichen Komma, Semikolon oder Tab; Anführungszeichen wie in Excel; Zahlen mit Komma oder Punkt;
/// Datum als 2024-03-15 oder 15.03.2024. Nur `datum`, `wert` (oder `anzeige`) und `key` oder `name` sind Pflicht.
public enum LabCSV {
    public static func parse(_ data: Data) throws -> LabCSVResult {
        var text = String(decoding: data, as: UTF8.self)
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        let rows = splitRows(text)
        guard let headerRow = rows.first(where: { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }) else {
            throw LabCSVError.empty
        }
        let delimiter = detectDelimiter(headerRow.text)
        let header = fields(headerRow.text, delimiter: delimiter).map { LabCatalog.normalize($0) }

        func column(_ names: [String]) -> Int? {
            for name in names {
                if let index = header.firstIndex(of: name) { return index }
            }
            return nil
        }
        let cID = column(["id"])
        let cDate = column(["datum", "date", "abnahmedatum", "tag"])
        let cKey = column(["key", "schluessel", "code", "kuerzel"])
        let cName = column(["name", "parameter", "marker", "analyt", "bezeichnung", "test"])
        let cGroup = column(["gruppe", "group", "kategorie", "bereich"])
        let cValue = column(["wert", "value", "ergebnis", "messwert"])
        let cDisplay = column(["anzeige", "display", "befund", "text"])
        let cUnit = column(["einheit", "unit"])
        let cMin = column(["refmin", "referenzmin", "untergrenze", "min"])
        let cMax = column(["refmax", "referenzmax", "obergrenze", "max"])
        let cRef = column(["referenz", "reference", "referenzbereich", "normbereich", "norm"])
        let cRating = column(["bewertung", "rating", "status", "flag", "kennzeichen"])
        let cLab = column(["labor", "lab", "praxis", "quelle"])
        let cNote = column(["hinweis", "note", "notiz", "kommentar", "bemerkung"])

        var missing: [String] = []
        if cDate == nil { missing.append("datum") }
        if cKey == nil && cName == nil { missing.append("key/name") }
        if cValue == nil && cDisplay == nil { missing.append("wert") }
        guard missing.isEmpty else { throw LabCSVError.missingColumns(missing.joined(separator: ", ")) }

        var result = LabCSVResult()
        result.columns = header
        var seenIDs = Set<String>()
        for row in rows where row.number != headerRow.number && row.number > headerRow.number {
            let trimmed = row.text.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            let f = fields(row.text, delimiter: delimiter)
            func get(_ index: Int?) -> String? {
                guard let index, index < f.count else { return nil }
                let v = f[index].trimmingCharacters(in: .whitespacesAndNewlines)
                return v.isEmpty ? nil : v
            }
            guard let date = parseDate(get(cDate)) else {
                result.skipped.append(LabCSVSkip(line: row.number, reason: "Datum fehlt oder unlesbar"))
                continue
            }
            let display = get(cDisplay)
            guard let value = parseNumber(get(cValue)) ?? parseNumber(display) else {
                result.skipped.append(LabCSVSkip(line: row.number, reason: "kein Zahlenwert"))
                continue
            }
            let rawKey = get(cKey)
            let rawName = get(cName)
            let unit = get(cUnit)
            guard rawKey != nil || rawName != nil else {
                result.skipped.append(LabCSVSkip(line: row.number, reason: "Name fehlt"))
                continue
            }
            let marker = LabCatalog.match(key: rawKey, name: rawName, unit: unit)
            let key = marker?.key ?? LabCatalog.normalize(rawKey ?? rawName ?? "")
            guard !key.isEmpty else {
                result.skipped.append(LabCSVSkip(line: row.number, reason: "Name unlesbar"))
                continue
            }
            var refMin = parseNumber(get(cMin))
            var refMax = parseNumber(get(cMax))
            let refText = get(cRef)
            if refMin == nil && refMax == nil, let refText {
                let parsed = parseReference(refText)
                refMin = parsed.min
                refMax = parsed.max
            }
            var id = get(cID) ?? "csv-\(date)-\(key)"
            if seenIDs.contains(id) { id += "-\(row.number)" }
            seenIDs.insert(id)
            let shownDisplay: String? = {
                guard let display else { return nil }
                // „5,4“ als Anzeige ist überflüssig, „< 0,5“ oder „negativ“ nicht.
                return parseNumber(display) == value && display.first.map({ $0.isNumber }) == true ? nil : display
            }()
            result.entries.append(LabEntry(
                id: id, date: date, key: key, value: value,
                name: rawName ?? marker?.name, group: get(cGroup) ?? marker?.group, unit: unit ?? marker?.unit,
                refMin: refMin, refMax: refMax, refText: refText,
                rating: get(cRating), lab: get(cLab), note: get(cNote), display: shownDisplay
            ))
        }
        result.entries.sort { $0.date == $1.date ? $0.key < $1.key : $0.date < $1.date }
        return result
    }

    // MARK: - Hilfen (öffentlich für den Selbsttest)

    /// Zeilen mit Zeilennummer (1-basiert); Zeilenumbrüche in Anführungszeichen bleiben im Feld.
    static func splitRows(_ text: String) -> [(number: Int, text: String)] {
        var rows: [(number: Int, text: String)] = []
        var current = ""
        var inQuotes = false
        var line = 1
        var startLine = 1
        for ch in text {
            if ch == "\"" { inQuotes.toggle() }
            if (ch == "\n" || ch == "\r\n" || ch == "\r") && !inQuotes {
                rows.append((number: startLine, text: current))
                current = ""
                line += 1
                startLine = line
                continue
            }
            if ch == "\n" || ch == "\r\n" { line += 1 }
            current.append(ch)
        }
        if !current.isEmpty { rows.append((number: startLine, text: current)) }
        return rows
    }

    static func detectDelimiter(_ header: String) -> Character {
        let counts: [(Character, Int)] = [(";", header.filter { $0 == ";" }.count),
                                          ("\t", header.filter { $0 == "\t" }.count),
                                          (",", header.filter { $0 == "," }.count)]
        return counts.max(by: { $0.1 < $1.1 }).map { $0.1 > 0 ? $0.0 : "," } ?? ","
    }

    public static func fields(_ line: String, delimiter: Character) -> [String] {
        var out: [String] = []
        var current = ""
        var inQuotes = false
        var chars = Array(line)
        if chars.last == "\r" { chars.removeLast() }
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if inQuotes {
                if ch == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        current.append("\"")
                        i += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    current.append(ch)
                }
            } else if ch == "\"" {
                inQuotes = true
            } else if ch == delimiter {
                out.append(current)
                current = ""
            } else {
                current.append(ch)
            }
            i += 1
        }
        out.append(current)
        return out
    }

    /// „5,4“, „5.4“, „< 0,5“, „>90“, „1.234,5“ → Zahl. „negativ“ → nil.
    public static func parseNumber(_ raw: String?) -> Double? {
        guard var s = raw?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        s = s.replacingOccurrences(of: "\u{00A0}", with: "")
        for word in ["ca.", "ca ", "unter", "über", "ueber", "bis", "kleiner", "größer"] where s.lowercased().hasPrefix(word) {
            s.removeFirst(word.count)
            break
        }
        while let first = s.first, "<>≤≥=~ ".contains(first) { s.removeFirst() }
        s = s.replacingOccurrences(of: " ", with: "")
        // Nur führende Zahl nehmen („5,4 mg/dl“ → 5,4).
        var number = ""
        for ch in s {
            if ch.isNumber || ch == "," || ch == "." || (ch == "-" && number.isEmpty) { number.append(ch) } else { break }
        }
        guard !number.isEmpty else { return nil }
        if number.contains(",") && number.contains(".") {
            // 1.234,5 (deutsch) oder 1,234.5 (englisch)
            if let comma = number.lastIndex(of: ","), let dot = number.lastIndex(of: "."), comma > dot {
                number = number.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
            } else {
                number = number.replacingOccurrences(of: ",", with: "")
            }
        } else {
            number = number.replacingOccurrences(of: ",", with: ".")
        }
        guard let value = Double(number), value.isFinite else { return nil }
        return value
    }

    /// „2024-03-15“, „15.03.2024“, „15.3.24“, „2024-03-15T08:00“ → yyyy-MM-dd.
    public static func parseDate(_ raw: String?) -> String? {
        guard let s = raw?.trimmingCharacters(in: .whitespaces), s.count >= 6 else { return nil }
        if s.count >= 10, s.dropFirst(4).first == "-" {
            let key = String(s.prefix(10))
            return DayKey.date(from: key) == nil ? nil : key
        }
        let parts = s.split(whereSeparator: { $0 == "." || $0 == "/" }).map(String.init)
        guard parts.count == 3, let d = Int(parts[0]), let m = Int(parts[1]), var y = Int(parts[2].prefix(4)) else { return nil }
        if y < 100 { y += y < 50 ? 2000 : 1900 }
        guard (1...31).contains(d), (1...12).contains(m), (1900...2100).contains(y) else { return nil }
        let key = String(format: "%04d-%02d-%02d", y, m, d)
        return DayKey.date(from: key) == nil ? nil : key
    }

    /// „70–99“, „70 - 99“, „< 5,7“, „> 40“, „bis 200“ → Grenzen.
    public static func parseReference(_ text: String) -> (min: Double?, max: Double?) {
        let t = text.trimmingCharacters(in: .whitespaces).lowercased()
        if t.hasPrefix("<") || t.hasPrefix("≤") || t.hasPrefix("bis") || t.hasPrefix("unter") {
            return (nil, parseNumber(t.replacingOccurrences(of: "bis", with: "").replacingOccurrences(of: "unter", with: "")))
        }
        if t.hasPrefix(">") || t.hasPrefix("≥") || t.hasPrefix("über") || t.hasPrefix("ab") {
            return (parseNumber(t.replacingOccurrences(of: "über", with: "").replacingOccurrences(of: "ab", with: "")), nil)
        }
        for separator in ["–", "—", " - ", "-", " bis "] {
            let parts = t.components(separatedBy: separator)
            if parts.count == 2, let lo = parseNumber(parts[0]), let hi = parseNumber(parts[1]), lo <= hi {
                return (lo, hi)
            }
        }
        return (nil, nil)
    }

    /// Erzeugt eine CSV im selben Format (für Export und Tests).
    public static func export(_ entries: [LabEntry]) -> String {
        let header = "id,datum,key,name,gruppe,wert,anzeige,einheit,ref_min,ref_max,referenz,bewertung,labor,hinweis"
        func q(_ s: String?) -> String {
            guard let s, !s.isEmpty else { return "" }
            if s.contains(",") || s.contains("\"") || s.contains("\n") {
                return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            }
            return s
        }
        func n(_ v: Double?) -> String {
            guard let v else { return "" }
            return String(v)
        }
        let lines = entries.sorted { $0.date == $1.date ? $0.key < $1.key : $0.date < $1.date }.map { e in
            [q(e.id), e.date, q(e.key), q(e.displayName), q(e.displayGroup), String(e.value), q(e.display), q(e.displayUnit),
             n(e.refMin), n(e.refMax), q(e.refText), q(e.rating), q(e.lab), q(e.note)].joined(separator: ",")
        }
        return ([header] + lines).joined(separator: "\n") + "\n"
    }
}
