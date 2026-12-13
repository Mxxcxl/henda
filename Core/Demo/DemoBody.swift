import Foundation

/// Synthetische Körper-Daten für den Demo-Modus und Bildschirmfotos.
/// Keine echten Personendaten.
public enum DemoBody {
    public static func content(today: String = DayKey.today()) -> WebBackupContent {
        var content = WebBackupContent()
        let labDay = DayKey.addDays(today, -40)
        let values: [(String, Double)] = [
            ("lpa", 64), ("ldl", 128), ("hdl", 52), ("tg", 96), ("vitd", 34), ("tsh", 2.1), ("ferritin", 88), ("glucose", 88),
            ("homocystein", 11.2), ("holotc", 62), ("omega3", 5.1),
        ]
        content.labs = values.map { LabEntry(id: "demo-\($0.0)", date: labDay, key: $0.0, value: $0.1) }
        content.body = (0..<6).map { week in
            let day = DayKey.addDays(today, -7 * (5 - week))
            return BodyEntry(id: "demo-b\(week)", date: day, weight: 72.4 - Double(week) * 0.25,
                             waist: week % 2 == 0 ? 81.5 - Double(week) * 0.2 : nil, bodyFat: week == 5 ? 15.5 : nil,
                             systolic: week >= 4 ? 126 - Double(week - 4) * 3 : nil, diastolic: week >= 4 ? 79 - Double(week - 4) * 2 : nil)
        }
        content.dna = DNAImport(format: "Demo", total: 650_000, importedAt: Date(),
                                genotypes: ["rs10455872": "AG", "rs4149056": "TC", "rs174537": "GT", "rs762551": "AC",
                                            "rs4988235": "AG", "rs1815739": "CT", "rs9939609": "TT", "rs1801133": "GA"])
        content.notes = "Demo: Seit zwei Wochen abends schlechter eingeschlafen."
        return content
    }
}
