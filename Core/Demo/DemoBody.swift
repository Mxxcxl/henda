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

    // MARK: - DNA-Übersicht (erfunden, nur für Demo und Bildschirmfotos)

    static var demoGeneReport: GeneReport? {
        let json = #"""
        {"date":"2026-01-02","source":"Demo, erfunden","headline":"Beispiel-Bericht (Demo)","summary":"Erfundenes Beispiel, keine echte Person.","limits":"Erfundenes Beispiel.",
         "sections":[{"title":"Das Wichtigste","items":[{"title":"Beispiel A: erhöht","text":"Demo-Text.","tag":"gut belegt","status":"high"},{"title":"Beispiel B: beachten","text":"Demo-Text.","status":"watch"},{"title":"Beispiel C: gut","text":"Demo-Text.","status":"good"}]},
                     {"title":"Vergleich","intro":"Demo-Text.","compare":[{"label":"Beispielgruppe 1","count":12,"of":100},{"label":"Beispielgruppe 2","count":30,"of":100},{"label":"Seltenes Beispiel","count":4,"of":1000}]},
                     {"title":"Tendenzen","scale":[{"name":"Beispiel höher","value":1.8},{"name":"Beispiel normal","value":0.2},{"name":"Beispiel niedriger","value":-2.1}],"note":"Demo-Text."}]}
        """#
        return try? JSONDecoder().decode(GeneReport.self, from: Data(json.utf8))
    }

    // MARK: - Herkunft (erfunden, nur für Demo und Bildschirmfotos)

    static var demoOrigin: OriginData? {
        let json = #"""
        {"date":"2026-01-02","source":"Demo, erfunden","headline":"Zu rund 80 % Portugal und Spanien (Demo)","summary":"Erfundenes Beispiel, keine echte Person.",
         "limits":"Erfundenes Beispiel.",
         "regions":[{"name":"Portugal","percent":55,"note":"Demo-Text.","lon":-8,"lat":39.6,"width":4,"height":6,"turn":0},
                    {"name":"Zentralspanien","percent":25,"lon":-4,"lat":40,"width":7,"height":6,"turn":0},
                    {"name":"Norditalien","percent":16,"lon":9.5,"lat":45.2,"width":7,"height":3.5,"turn":0},
                    {"name":"Bretagne","percent":4,"lon":-3,"lat":48.2,"width":3.5,"height":2,"turn":0}],
         "countries":[{"code":"PT","level":4,"note":"Demo-Text."},{"code":"ES","level":3},{"code":"IT","level":2},{"code":"FR","level":2},{"code":"MA","level":1}],
         "places":[{"name":"Lissabon","lon":-9.14,"lat":38.72}],
         "parts":[{"name":"Baustein A","percent":60,"plusMinus":4,"note":"Demo-Text."},{"name":"Baustein B","percent":40}],
         "parents":[{"name":"Elternteil 1","note":"Demo-Text.","regions":[{"name":"Portugal","percent":46},{"name":"Bretagne","percent":4}]},
                    {"name":"Elternteil 2","regions":[{"name":"Zentralspanien","percent":25},{"name":"Norditalien","percent":16},{"name":"Portugal","percent":9}]}],
         "lines":[{"side":"father","group":"X1","title":"Demo-Linie","note":"Demo-Text.","countries":[{"code":"ES","level":4},{"code":"FR","level":2}]},
                  {"side":"mother","group":"Z9","note":"Demo-Text.","countries":[{"code":"IT","level":4},{"code":"PT","level":2}]}],
         "facts":[{"from":"both","title":"Beispiel","value":"Von beiden Eltern.","note":"Demo-Text.","sure":"high"},{"from":"mother","title":"Beispiel","value":"Von der Mutter.","sure":"medium"},{"from":"father","title":"Beispiel","value":"Vom Vater.","sure":"low"}]}
        """#
        return try? JSONDecoder().decode(OriginData.self, from: Data(json.utf8))
    }

    // MARK: - Körperanalysen und Befunde für die Körperfigur (erfunden)

    /// Zwei erfundene Messungen; `scale` streckt Gewicht und Fett.
    public static func scans(prefix: String, today: String = DayKey.today(), weight: Double, fatPct: Double, female: Bool = false) -> [BodyScan] {
        [150, 20].enumerated().map { index, back in
            let w = weight + (index == 0 ? 1.8 : 0), pct = fatPct + (index == 0 ? 1.4 : 0)
            let fat = w * pct / 100, lean = w - fat, bone = lean * 0.05, protein = lean * 0.225
            func zone(_ muscle: Double, _ m: Double, _ f: Double) -> ZoneValue {
                let mp = 100 + m, fp = 100 + (pct - 18) * f
                return ZoneValue(muscleKg: lean * muscle, musclePct: mp, muscleRating: mp < 90 ? .low : mp > 110 ? .high : .normal,
                                 fatKg: fat * muscle * 1.05, fatPct: fp, fatRating: fp > 160 ? .high : fp < 80 ? .low : .normal)
            }
            return BodyScan(id: "\(prefix)-scan-\(index)", date: DayKey.addDays(today, -back), time: "08:10", source: "Demo-Waage", weight: w,
                            fatKg: fat, fatPct: pct, muscleKg: lean - bone, skeletalKg: lean * 0.56, leanKg: lean, waterKg: lean - bone - protein,
                            proteinKg: protein, boneKg: bone, visceralFat: (pct / 3).rounded(), bmr: 370 + 21.6 * lean, metabolicAge: 34, score: 78,
                            segments: ["armL": zone(0.055, -6, 9), "armR": zone(0.058, 2, 8), "rumpf": zone(0.45, 5, 10),
                                       "beinL": zone(0.155, 8, 6), "beinR": zone(0.157, 9, 6)])
        }
    }

    public static func findings(today: String = DayKey.today()) -> [BodyFinding] {
        [BodyFinding(id: "demo-f1", region: .hals, title: "Beispiel: Wert nachmessen", status: .open, kind: "labor", value: "Demo",
                     text: "Erfundener Punkt.", todo: "Beim nächsten Termin ansprechen.", date: DayKey.addDays(today, -30)),
         BodyFinding(id: "demo-f2", region: .knochen, title: "Beispiel: Vitamin D niedrig", status: .alert, kind: "labor", value: "17 ng/ml",
                     text: "Erfundener Wert.", todo: "Mit dem Arzt besprechen.", date: DayKey.addDays(today, -30))]
    }

    public static let links = [BodyLink(from: .knochen, to: .muskeln, text: "Vitamin D hilft Knochen und Muskeln."),
                               BodyLink(from: .kopf, to: .herz, text: "Schlechter Schlaf treibt den Puls hoch.")]

    // MARK: - Zweite Person (Henda 0.5, nur synthetisch)

    public static let parentProfileID = "demo-parent"

    /// Erfundene Person mit 8 Abnahmetagen über 8 Jahre – nur für Demo und Bildschirmfotos.
    public static func parentBundle(today: String = DayKey.today()) -> ProfileBundle {
        let profile = PersonProfile(
            id: parentProfileID, name: "Papa (Demo)", birthday: "1957-04-12", sex: .male, heightCm: 174, weightKg: 86,
            goals: [.bloodSugar, .cholesterol, .loseWeight], diagnoses: "Demo: Prädiabetes, Bluthochdruck (erfunden)",
            medications: "Demo: Blutdrucksenker morgens (erfunden)", allergiesNote: "Demo: Walnüsse", avoid: [.nuts],
            foodLikes: "Kartoffeln, Hähnchen, Eintopf", foodDislikes: "Tofu", notes: "Synthetisches Beispielprofil."
        )
        // (Marker, Name, Gruppe, Einheit, refMin, refMax, Werte von alt nach neu)
        let markers: [(String, String, String, String, Double?, Double?, [Double])] = [
            ("hba1c", "HbA1c", "Zucker", "%", nil, 5.6, [5.5, 5.6, 5.7, 5.8, 5.9, 6.1, 6.0, 6.2]),
            ("glucose", "Glukose nüchtern", "Zucker", "mg/dl", 70, 99, [96, 98, 101, 104, 103, 109, 106, 112]),
            ("chol", "Cholesterin gesamt", "Fette", "mg/dl", nil, 200, [248, 241, 236, 229, 224, 214, 209, 203]),
            ("ldl", "LDL-Cholesterin", "Fette", "mg/dl", nil, 116, [168, 162, 158, 151, 146, 139, 134, 128]),
            ("hdl", "HDL-Cholesterin", "Fette", "mg/dl", 40, nil, [41, 42, 40, 43, 44, 45, 44, 47]),
            ("tg", "Triglyceride", "Fette", "mg/dl", nil, 150, [196, 188, 205, 178, 170, 162, 158, 149]),
            ("alt", "GPT (ALT)", "Leber", "U/l", nil, 50, [38, 44, 52, 47, 41, 39, 36, 34]),
            ("ggt", "Gamma-GT", "Leber", "U/l", nil, 60, [58, 63, 71, 66, 54, 49, 47, 45]),
            ("krea", "Kreatinin", "Niere", "mg/dl", 0.7, 1.2, [0.98, 1.0, 1.02, 1.05, 1.08, 1.1, 1.13, 1.16]),
            ("egfr", "eGFR (CKD-EPI)", "Niere", "ml/min/1,73m²", 60, nil, [82, 80, 78, 75, 72, 70, 67, 64]),
            ("harnsaeure", "Harnsäure", "Niere", "mg/dl", nil, 7.0, [7.6, 7.4, 7.8, 7.3, 7.1, 6.9, 7.2, 6.8]),
            ("hb", "Hämoglobin", "Blutbild", "g/dl", 13.5, 17.5, [15.1, 15.0, 14.8, 14.9, 14.6, 14.5, 14.4, 14.3]),
            ("leuko", "Leukozyten", "Blutbild", "/nl", 4.0, 10.0, [6.2, 5.9, 6.5, 6.1, 6.4, 6.0, 6.3, 6.1]),
            ("thrombo", "Thrombozyten", "Blutbild", "/nl", 150, 400, [245, 238, 251, 242, 236, 240, 232, 229]),
            ("ferritin", "Ferritin", "Eisen", "ng/ml", 30, 300, [182, 175, 190, 168, 171, 160, 158, 151]),
            ("vitd", "Vitamin D (25-OH)", "Vitamine", "ng/ml", 30, 100, [16, 19, 22, 18, 26, 31, 29, 34]),
            ("b12", "Vitamin B12", "Vitamine", "pg/ml", 197, 771, [420, 405, 398, 380, 372, 365, 350, 342]),
            ("tsh", "TSH", "Schilddrüse", "mIU/l", 0.27, 4.2, [1.8, 2.0, 1.9, 2.2, 2.1, 2.4, 2.3, 2.5]),
            ("psa", "PSA", "Hormone", "ng/ml", nil, 4.0, [1.1, 1.2, 1.3, 1.5, 1.6, 1.8, 1.9, 2.1]),
            ("crp", "CRP", "Entzündung", "mg/l", nil, 5, [2.1, 1.8, 3.4, 1.6, 1.9, 1.4, 1.7, 1.3]),
        ]
        // Abnahmetage: grob jährlich, letzter vor ~6 Wochen.
        let offsets = [2900, 2540, 2170, 1820, 1450, 1080, 450, 42]
        var labs: [LabEntry] = []
        for (index, offset) in offsets.enumerated() {
            let day = DayKey.addDays(today, -offset)
            for m in markers {
                labs.append(LabEntry(id: "demo-p-\(m.0)-\(index)", date: day, key: m.0, value: m.6[index], name: m.1, group: m.2,
                                     unit: m.3, refMin: m.4, refMax: m.5, lab: "Demo-Labor"))
            }
        }
        let body = (0..<4).map { i -> BodyEntry in
            BodyEntry(id: "demo-pb\(i)", date: DayKey.addDays(today, -90 * (3 - i)), weight: 88.5 - Double(i) * 0.8,
                      systolic: 142 - Double(i) * 3, diastolic: 88 - Double(i))
        }
        return ProfileBundle(profile: profile, labs: labs, body: body, herkunft: demoOrigin, genbericht: demoGeneReport,
                             scans: scans(prefix: "demo-p", today: today, weight: 86.1, fatPct: 27.5), notes: "Demo-Notiz: Werte sind erfunden.")
    }
}

