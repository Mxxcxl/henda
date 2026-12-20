import Foundation

/// In welche Richtung ein Laborwert „besser“ wird – für die Übersicht
/// „verbessert/verschlechtert“.
public enum LabBetter: String, Sendable {
    /// Niedriger ist besser (z. B. LDL, HbA1c, CRP).
    case lower
    /// Höher ist besser (z. B. HDL, eGFR).
    case higher
    /// Im Referenzbereich ist gut; Richtung hängt davon ab, wo der Wert liegt.
    case range
}

/// Ein bekannter Laborwert: Name, Gruppe, Einheit, übliche Referenz und Schreibweisen.
/// Die Referenzen sind allgemeine Erwachsenen-Werte (Laborbefunde haben Vorrang).
public struct LabMarker: Sendable, Identifiable {
    public let key: String
    public let name: String
    public let group: String
    public let unit: String
    public let refMin: Double?
    public let refMax: Double?
    public let better: LabBetter
    public let aliases: [String]

    public var id: String { key }

    public var referenceText: String? {
        switch (refMin, refMax) {
        case let (lo?, hi?): return "\(BodyFormat.compact(lo))–\(BodyFormat.compact(hi))"
        case let (nil, hi?): return "< \(BodyFormat.compact(hi))"
        case let (lo?, nil): return "> \(BodyFormat.compact(lo))"
        default: return nil
        }
    }
}

public enum LabCatalog {
    public static let otherGroup = "Sonstige"

    /// Reihenfolge der Gruppen in der Übersicht.
    public static let groupOrder: [String] = [
        "Zucker", "Fette", "Leber", "Niere", "Blutbild", "Eisen", "Vitamine", "Mineralstoffe",
        "Schilddrüse", "Entzündung", "Hormone", "Herz & Muskel", "Gerinnung", "Stoffwechsel", otherGroup,
    ]

    private static func m(_ key: String, _ name: String, _ group: String, _ unit: String, _ lo: Double?, _ hi: Double?,
                          _ better: LabBetter, _ aliases: [String]) -> LabMarker {
        LabMarker(key: key, name: name, group: group, unit: unit, refMin: lo, refMax: hi, better: better, aliases: aliases)
    }

    // Schlüssel der bestehenden App-Regeln (LabDefinition) bleiben gleich: glucose, hba1c, ldl, hdl, tg, lpa, apob,
    // vitd, b12, ferritin, tsh, testo, crp, homocystein, folat, holotc, tsat, hb, insulin, omega3, alt, harnsaeure, magnesium.
    public static let markers: [LabMarker] = [
        // Zucker
        m("glucose", "Nüchternzucker", "Zucker", "mg/dl", 70, 99, .lower, ["glucose", "glukose", "blutzucker", "nuechternzucker", "nuechternglukose", "glucosenuechtern", "glukosenuechtern", "bz", "gluc", "glu", "glucoseserum", "glukoseimserum"]),
        m("hba1c", "HbA1c", "Zucker", "%", nil, 5.6, .lower, ["hba1c", "hba1", "glykohaemoglobin", "glykohb", "langzeitzucker", "haemoglobina1c", "hba1cngsp", "hba1cdcct"]),
        m("hba1c_mmol", "HbA1c (IFCC)", "Zucker", "mmol/mol", nil, 39, .lower, ["hba1cifcc", "hba1cmmolmol"]),
        m("insulin", "Nüchtern-Insulin", "Zucker", "µU/ml", nil, 10, .lower, ["insulin", "nuechterninsulin", "insulinnuechtern"]),
        m("homa", "HOMA-Index", "Zucker", "", nil, 2.5, .lower, ["homa", "homair", "homaindex"]),
        // Fette
        m("chol", "Gesamtcholesterin", "Fette", "mg/dl", nil, 200, .lower, ["chol", "cholesterin", "gesamtcholesterin", "cholesteringesamt", "cholesterol", "totalcholesterol", "tc"]),
        m("ldl", "LDL-Cholesterin", "Fette", "mg/dl", nil, 116, .lower, ["ldl", "ldlc", "ldlcholesterin", "ldlchol", "ldlcholesterol"]),
        m("hdl", "HDL-Cholesterin", "Fette", "mg/dl", 40, nil, .higher, ["hdl", "hdlc", "hdlcholesterin", "hdlchol", "hdlcholesterol"]),
        m("nonhdl", "Non-HDL-Cholesterin", "Fette", "mg/dl", nil, 130, .lower, ["nonhdl", "nonhdlc", "nonhdlcholesterin"]),
        m("tg", "Triglyceride", "Fette", "mg/dl", nil, 150, .lower, ["tg", "triglyceride", "triglyzeride", "trig", "triglyceridenuechtern"]),
        m("ldlhdl", "LDL/HDL-Quotient", "Fette", "", nil, 3, .lower, ["ldlhdl", "ldlhdlquotient", "ldlhdlratio"]),
        m("lpa", "Lipoprotein(a)", "Fette", "mg/dl", nil, 30, .lower, ["lpa", "lipoproteina", "lipoprotein a"]),
        m("apob", "ApoB", "Fette", "mg/dl", nil, 100, .lower, ["apob", "apolipoproteinb", "apob100"]),
        // Leber
        m("alt", "GPT (ALT)", "Leber", "U/l", nil, 45, .lower, ["alt", "gpt", "alat", "altgpt", "gptalt", "alaninaminotransferase"]),
        m("ast", "GOT (AST)", "Leber", "U/l", nil, 50, .lower, ["ast", "got", "asat", "astgot", "gotast", "aspartataminotransferase"]),
        m("ggt", "Gamma-GT", "Leber", "U/l", nil, 60, .lower, ["ggt", "gammagt", "ggammagt", "gammaglutamyltransferase", "ygt"]),
        m("ap", "Alkalische Phosphatase", "Leber", "U/l", 40, 130, .range, ["ap", "alkalischephosphatase", "alp", "aph"]),
        m("bili", "Bilirubin gesamt", "Leber", "mg/dl", nil, 1.2, .lower, ["bili", "bilirubin", "bilirubingesamt", "gesamtbilirubin", "tbil"]),
        m("albumin", "Albumin", "Leber", "g/dl", 3.5, 5.2, .range, ["albumin", "alb"]),
        m("che", "Cholinesterase", "Leber", "kU/l", 5.3, 12.9, .range, ["che", "cholinesterase", "pseudocholinesterase"]),
        m("ldh", "LDH", "Leber", "U/l", nil, 250, .lower, ["ldh", "laktatdehydrogenase", "lactatdehydrogenase"]),
        m("protein", "Gesamteiweiß", "Leber", "g/dl", 6.4, 8.3, .range, ["protein", "gesamteiweiss", "gesamtprotein", "eiweiss", "totalprotein"]),
        // Niere
        m("krea", "Kreatinin", "Niere", "mg/dl", 0.7, 1.2, .range, ["krea", "kreatinin", "creatinin", "creatinine", "crea", "kreatininserum"]),
        m("egfr", "eGFR", "Niere", "ml/min/1,73m²", 60, nil, .higher, ["egfr", "gfr", "egfrckdepi", "gfrckdepi", "ckdepi", "egfrmdrd", "glomerulaerefiltrationsrate", "kreatininclearance"]),
        m("harnstoff", "Harnstoff", "Niere", "mg/dl", 17, 43, .range, ["harnstoff", "urea", "bun", "harnstoffn", "harnstoffstickstoff"]),
        m("cystatin", "Cystatin C", "Niere", "mg/l", 0.6, 1.0, .range, ["cystatin", "cystatinc", "cysc"]),
        m("harnsaeure", "Harnsäure", "Niere", "mg/dl", nil, 7.0, .lower, ["harnsaeure", "harnsure", "urat", "uricacid", "urate", "hs"]),
        m("albkrea", "Albumin/Kreatinin (Urin)", "Niere", "mg/g", nil, 30, .lower, ["albkrea", "albuminkreatininquotient", "uacr", "acr", "mikroalbumin"]),
        // Blutbild
        m("hb", "Hämoglobin", "Blutbild", "g/dl", 12, 17.5, .range, ["hb", "haemoglobin", "hemoglobin", "hgb"]),
        m("hkt", "Hämatokrit", "Blutbild", "%", 37, 52, .range, ["hkt", "haematokrit", "hematocrit", "hct", "hk"]),
        m("ery", "Erythrozyten", "Blutbild", "/pl", 4.1, 5.9, .range, ["ery", "erys", "erythrozyten", "rbc", "erythrocytes"]),
        m("leuko", "Leukozyten", "Blutbild", "/nl", 4.0, 10.0, .range, ["leuko", "leukos", "leukozyten", "wbc", "leukocytes"]),
        m("thrombo", "Thrombozyten", "Blutbild", "/nl", 150, 400, .range, ["thrombo", "thrombos", "thrombozyten", "plt", "platelets", "blutplaettchen"]),
        m("mcv", "MCV", "Blutbild", "fl", 80, 96, .range, ["mcv"]),
        m("mch", "MCH", "Blutbild", "pg", 27, 33, .range, ["mch", "hbe"]),
        m("mchc", "MCHC", "Blutbild", "g/dl", 32, 36, .range, ["mchc"]),
        m("rdw", "RDW", "Blutbild", "%", 11.5, 14.5, .range, ["rdw", "rdwcv", "ery verteilungsbreite", "erythrozytenverteilungsbreite"]),
        m("neutro", "Neutrophile", "Blutbild", "%", 40, 75, .range, ["neutro", "neutrophile", "neutrophilegranulozyten", "neutrophil"]),
        m("lympho", "Lymphozyten", "Blutbild", "%", 20, 45, .range, ["lympho", "lymphozyten", "lymphocytes"]),
        // Eisen
        m("ferritin", "Ferritin", "Eisen", "ng/ml", 30, 300, .range, ["ferritin", "ferr"]),
        m("eisen", "Eisen", "Eisen", "µg/dl", 60, 170, .range, ["eisen", "fe", "iron", "serumeisen", "eisenserum"]),
        m("transferrin", "Transferrin", "Eisen", "mg/dl", 200, 360, .range, ["transferrin", "trf"]),
        m("tsat", "Transferrinsättigung", "Eisen", "%", 20, 45, .range, ["tsat", "transferrinsaettigung", "transferrinsattigung"]),
        // Vitamine
        m("vitd", "Vitamin D (25-OH)", "Vitamine", "ng/ml", 30, 80, .range, ["vitd", "vitamind", "25ohd", "25ohvitamind", "25hydroxyvitamind", "vitd3", "vitamind3", "25ohd3", "calcidiol", "25ohvitd"]),
        m("b12", "Vitamin B12", "Vitamine", "pg/ml", 300, nil, .higher, ["b12", "vitb12", "vitaminb12", "cobalamin", "cobalamine"]),
        m("holotc", "Holo-Transcobalamin", "Vitamine", "pmol/l", 50, nil, .higher, ["holotc", "holotranscobalamin", "aktivesb12", "aktivesvitaminb12"]),
        m("folat", "Folsäure", "Vitamine", "ng/ml", 5.4, nil, .higher, ["folat", "folsaeure", "folsure", "folate", "folicacid", "folsaeureserum"]),
        m("b6", "Vitamin B6", "Vitamine", "µg/l", 5, 50, .range, ["b6", "vitb6", "vitaminb6", "pyridoxal", "pyridoxalphosphat"]),
        m("omega3", "Omega-3-Index", "Vitamine", "%", 8, nil, .higher, ["omega3", "omega3index", "o3index"]),
        // Mineralstoffe
        m("natrium", "Natrium", "Mineralstoffe", "mmol/l", 136, 145, .range, ["natrium", "na", "sodium"]),
        m("kalium", "Kalium", "Mineralstoffe", "mmol/l", 3.5, 5.1, .range, ["kalium", "k", "potassium"]),
        m("calcium", "Calcium", "Mineralstoffe", "mmol/l", 2.2, 2.6, .range, ["calcium", "kalzium", "ca", "calciumgesamt"]),
        m("magnesium", "Magnesium", "Mineralstoffe", "mmol/l", 0.75, 1.05, .range, ["magnesium", "mg"]),
        m("phosphat", "Phosphat", "Mineralstoffe", "mmol/l", 0.8, 1.5, .range, ["phosphat", "phosphor", "anorganischesphosphat", "po4"]),
        m("zink", "Zink", "Mineralstoffe", "µg/dl", 70, 120, .range, ["zink", "zn", "zinc"]),
        m("selen", "Selen", "Mineralstoffe", "µg/l", 70, 140, .range, ["selen", "se", "selenium"]),
        // Schilddrüse
        m("tsh", "TSH", "Schilddrüse", "mIU/l", 0.27, 4.2, .range, ["tsh", "tshbasal", "thyreotropin", "basalestsh"]),
        m("ft3", "fT3", "Schilddrüse", "pg/ml", 2.0, 4.4, .range, ["ft3", "freiest3", "freiestrijodthyronin", "trijodthyroninfrei"]),
        m("ft4", "fT4", "Schilddrüse", "ng/dl", 0.93, 1.7, .range, ["ft4", "freiest4", "freiesthyroxin", "thyroxinfrei"]),
        // Entzündung
        m("crp", "CRP", "Entzündung", "mg/l", nil, 5, .lower, ["crp", "creaktivesprotein", "hscrp", "crphs", "crphochsensitiv", "hochsensitivescrp"]),
        m("homocystein", "Homocystein", "Entzündung", "µmol/l", nil, 10, .lower, ["homocystein", "homocystein", "hcy", "homocysteine"]),
        m("bsg", "Blutsenkung (BSG)", "Entzündung", "mm/h", nil, 20, .lower, ["bsg", "blutsenkung", "esr", "blutkoerperchensenkung"]),
        // Hormone
        m("testo", "Testosteron", "Hormone", "ng/ml", 2.5, 9.5, .range, ["testo", "testosteron", "testosterone", "testosterongesamt"]),
        m("psa", "PSA", "Hormone", "ng/ml", nil, 4, .lower, ["psa", "psagesamt", "prostataspezifischesantigen", "tpsa"]),
        m("cortisol", "Cortisol", "Hormone", "µg/dl", 6.2, 19.4, .range, ["cortisol", "kortisol"]),
        m("shbg", "SHBG", "Hormone", "nmol/l", 18, 54, .range, ["shbg"]),
        // Herz & Muskel
        m("ntprobnp", "NT-proBNP", "Herz & Muskel", "pg/ml", nil, 125, .lower, ["ntprobnp", "probnp", "bnp", "ntprobnpserum"]),
        m("ck", "CK", "Herz & Muskel", "U/l", nil, 190, .lower, ["ck", "kreatinkinase", "creatinkinase", "cpk"]),
        m("troponin", "Troponin", "Herz & Muskel", "ng/l", nil, 14, .lower, ["troponin", "troponint", "hstnt", "troponini", "hstni"]),
        // Gerinnung
        m("quick", "Quick", "Gerinnung", "%", 70, 120, .range, ["quick", "tpz", "thromboplastinzeit", "quickwert"]),
        m("inr", "INR", "Gerinnung", "", 0.85, 1.15, .range, ["inr"]),
        m("ptt", "PTT", "Gerinnung", "s", 25, 37, .range, ["ptt", "aptt"]),
    ]

    private static let byKey: [String: LabMarker] = {
        var out: [String: LabMarker] = [:]
        for marker in markers { out[marker.key] = marker }
        return out
    }()

    private static let byAlias: [String: LabMarker] = {
        var out: [String: LabMarker] = [:]
        for marker in markers {
            for alias in marker.aliases + [marker.key, marker.name] {
                let n = normalize(alias)
                if !n.isEmpty, out[n] == nil { out[n] = marker }
            }
        }
        return out
    }()

    public static func marker(for key: String) -> LabMarker? {
        byKey[key]
    }

    /// Kleinbuchstaben, Umlaute ausgeschrieben, nur Buchstaben/Ziffern.
    public static func normalize(_ text: String) -> String {
        var s = text.lowercased()
        for (a, b) in [("ä", "ae"), ("ö", "oe"), ("ü", "ue"), ("ß", "ss"), ("γ", "g"), ("µ", "u")] {
            s = s.replacingOccurrences(of: a, with: b)
        }
        return String(s.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) && $0.isASCII })
    }

    /// Findet den Katalog-Eintrag zu Schlüssel und/oder Name aus einem Befund. nil = unbekannter Wert.
    /// Kurze Kürzel (≤ 2 Zeichen wie „k“, „na“) zählen nur, wenn die Einheit passt.
    public static func match(key: String?, name: String?, unit: String? = nil) -> LabMarker? {
        var candidates: [String] = []
        if let key { candidates.append(key) }
        if let name {
            candidates.append(name)
            // „GPT (ALT)“ → „GPT“, „ALT“; „Cholesterin, LDL“ → Teile.
            let parts = name.components(separatedBy: CharacterSet(charactersIn: "()[],;/"))
            candidates.append(contentsOf: parts)
        }
        for candidate in candidates {
            let n = normalize(candidate)
            guard !n.isEmpty, let marker = byAlias[n] else { continue }
            if n.count <= 2, let unit, !unit.isEmpty, !marker.unit.isEmpty,
               normalize(unit) != normalize(marker.unit) {
                continue
            }
            return marker
        }
        return nil
    }

    /// Sortierschlüssel einer Gruppe (unbekannte Gruppen vor „Sonstige“).
    public static func groupRank(_ group: String) -> Int {
        if let index = groupOrder.firstIndex(where: { normalize($0) == normalize(group) }) { return index }
        return groupOrder.count - 1
    }
}
