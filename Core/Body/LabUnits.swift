import Foundation

/// Rechnet Laborwerte in die Einheit des Katalogs um (z. B. Vitamin D nmol/l → ng/ml), damit feste
/// Regeln (Empfehlungen, Essensplan, DNA-Plan) mit Befunden in SI-Einheiten richtig rechnen.
/// Die Anzeige im Laborverlauf bleibt wie im Befund.
public enum LabUnits {
    /// Gleichwertige Schreibweisen (klein, ohne Leerzeichen, µ → u).
    static func norm(_ unit: String) -> String {
        var u = unit.lowercased().replacingOccurrences(of: " ", with: "")
        u = u.replacingOccurrences(of: "µ", with: "u").replacingOccurrences(of: "μ", with: "u")
        let same: [String: String] = [
            "miu/l": "mu/l", "uiu/ml": "mu/l", "uu/ml": "mu/l", "mie/l": "mu/l", "ug/l": "ng/ml", "g/l": "g/l",
            "iu/l": "u/l", "ie/l": "u/l", "mg/dl": "mg/dl", "/nl": "g/l", "giga/l": "g/l", "/pl": "t/l",
        ]
        return same[u] ?? u
    }

    /// Umrechnungsfaktor von `from` nach `to` für einen Marker; nil = unbekannt (nicht raten).
    static func factor(key: String, from: String, to: String) -> Double? {
        let f = norm(from), t = norm(to)
        if f == t { return 1 }
        switch (key, f, t) {
        case ("vitd", "nmol/l", "ng/ml"): return 1 / 2.496
        case ("b12", "pmol/l", "pg/ml"): return 1.355
        case ("holotc", "pmol/l", "pmol/l"): return 1
        case ("folat", "nmol/l", "ng/ml"): return 1 / 2.266
        // Lp(a): nmol/l ↔ mg/dl hängt von der Isoform ab; 2,5 ist die übliche grobe Näherung.
        case ("lpa", "nmol/l", "mg/dl"): return 1 / 2.5
        case ("apob", "g/l", "mg/dl"): return 100
        case ("transferrin", "g/l", "mg/dl"): return 100
        case ("albumin", "g/l", "g/dl"): return 0.1
        case ("protein", "g/l", "g/dl"): return 0.1
        case ("testo", "nmol/l", "ng/ml"): return 1 / 3.467
        case ("glucose", "mmol/l", "mg/dl"): return 18.016
        case ("chol", "mmol/l", "mg/dl"), ("ldl", "mmol/l", "mg/dl"), ("hdl", "mmol/l", "mg/dl"), ("nonhdl", "mmol/l", "mg/dl"): return 38.67
        case ("tg", "mmol/l", "mg/dl"): return 88.57
        case ("harnsaeure", "umol/l", "mg/dl"): return 1 / 59.48
        case ("krea", "umol/l", "mg/dl"): return 1 / 88.4
        case ("harnstoff", "mmol/l", "mg/dl"): return 6.006
        case ("ft3", "pmol/l", "pg/ml"): return 1 / 1.536
        case ("ft4", "pmol/l", "ng/dl"): return 1 / 12.87
        case ("cortisol", "nmol/l", "ug/dl"): return 1 / 27.59
        case ("zink", "umol/l", "ug/dl"): return 6.54
        case ("eisen", "umol/l", "ug/dl"): return 5.585
        case ("calcium", "mg/dl", "mmol/l"): return 0.2495
        case ("magnesium", "mg/dl", "mmol/l"): return 0.4114
        case ("hb", "g/l", "g/dl"): return 0.1
        case ("hb", "mmol/l", "g/dl"): return 1.611
        default: return nil
        }
    }

    /// Wert in der Katalog-Einheit; ohne Einheitsangabe wird die Katalog-Einheit angenommen.
    /// nil, wenn die Einheit nicht umrechenbar ist.
    public static func canonicalValue(_ entry: LabEntry) -> Double? {
        guard let marker = LabCatalog.marker(for: entry.key) else { return entry.value }
        guard let unit = entry.unit, !unit.trimmingCharacters(in: .whitespaces).isEmpty else { return entry.value }
        if marker.unit.isEmpty { return entry.value }
        return factor(key: entry.key, from: unit, to: marker.unit).map { entry.value * $0 }
    }

    /// Kopie in Katalog-Einheit (Wert, Referenz, Einheit) für Regeln. nil, wenn nicht umrechenbar.
    public static func canonical(_ entry: LabEntry) -> LabEntry? {
        guard let marker = LabCatalog.marker(for: entry.key), let unit = entry.unit,
              !unit.trimmingCharacters(in: .whitespaces).isEmpty, !marker.unit.isEmpty else { return entry }
        guard let k = factor(key: entry.key, from: unit, to: marker.unit) else { return nil }
        if k == 1 { return entry }
        var copy = entry
        copy.value = entry.value * k
        copy.refMin = entry.refMin.map { $0 * k }
        copy.refMax = entry.refMax.map { $0 * k }
        copy.unit = marker.unit
        copy.display = nil
        return copy
    }

    /// Neueste Werte je Marker in Katalog-Einheiten (nicht umrechenbare werden weggelassen).
    public static func latestCanonical(_ entries: [LabEntry]) -> [String: LabEntry] {
        LabEntry.latest(entries).compactMapValues { canonical($0) }
    }
}
