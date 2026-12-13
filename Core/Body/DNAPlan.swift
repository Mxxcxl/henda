import Foundation

// DNA-Plan: übersetzt die Gen-Varianten in konkrete Einstellungen und Hinweise,
// die die App an anderer Stelle nutzt (Koffein-Stopp, Trainingsplan, Ernährung,
// Medikamenten-Check, welche Blutwerte sich lohnen). Jede Aussage trägt ihre
// Evidenzstufe. Wo Gene nur schwach wirken, schlägt die App ein Selbst-Experiment
// mit deinen eigenen Messwerten vor – dein Körper entscheidet, nicht der Chip.

public enum CaffeineSpeed: Sendable { case fast, medium, slow, unknown }
public enum ACTN3Type: Sendable { case rr, rx, xx, unknown }
public enum LactoseStatus: Sendable { case tolerant, maybeIntolerant, unknown }

/// Kompakte Sicht auf die Gene, die irgendwo in der App eine Entscheidung ändern.
public struct GeneProfile: Sendable, Equatable {
    public var hasData = false
    public var caffeine: CaffeineSpeed = .unknown
    public var eveningTendency = false
    public var actn3: ACTN3Type = .unknown
    public var ampd1Deficiency = false
    public var omega3Conversion: Int? // Kopien FADS1-Risiko (0–2)
    public var lactose: LactoseStatus = .unknown
    public var alcoholFlush = false
    public var vitDLowCopies: Int?
    public var ironOverload = false
    public var ironCarrier = false
    public var mthfrTT = false
    public var b12LowerTendency = false
    public var diabetesCopies: Int?
    public var appetiteCopies: Int? // MC4R
    public var ftoCopies: Int?
    public var lpaVariant: Bool?
    public var heart9p21Copies: Int?
    public var thrombophilia = false
    public var slco1b1Copies: Int?
    public var cyp2c19Copies: Int?
    public var celiacPossible: Bool?
    public var apoa5Copies: Int?
    public var ldlLoweringCopies: Int?
    public var betaCaroteneLow = false

    public init() {}

    public static func from(_ findings: [DNAFinding]) -> GeneProfile {
        var p = GeneProfile()
        func c(_ rs: String) -> Int? { findings.first { $0.variant.rs == rs }?.copies }
        p.hasData = findings.contains { $0.copies != nil }
        if let v = c("rs762551") { p.caffeine = v == 0 ? .fast : (v == 1 ? .medium : .slow) }
        p.eveningTendency = (c("rs1801260") ?? 0) >= 1
        if let v = c("rs1815739") { p.actn3 = v == 0 ? .rr : (v == 1 ? .rx : .xx) }
        p.ampd1Deficiency = c("rs17602729") == 2
        p.omega3Conversion = c("rs174537")
        if let v = c("rs4988235") { p.lactose = v >= 1 ? .tolerant : .maybeIntolerant }
        p.alcoholFlush = (c("rs671") ?? 0) >= 1
        p.vitDLowCopies = c("rs2282679")
        p.ironOverload = c("rs1800562") == 2
        p.ironCarrier = c("rs1800562") == 1
        p.mthfrTT = c("rs1801133") == 2
        p.b12LowerTendency = c("rs601338") == 0
        p.diabetesCopies = c("rs7903146")
        p.appetiteCopies = c("rs17782313")
        p.ftoCopies = c("rs9939609")
        let lpa1 = c("rs10455872"), lpa2 = c("rs3798220")
        if lpa1 != nil || lpa2 != nil { p.lpaVariant = (lpa1 ?? 0) + (lpa2 ?? 0) >= 1 }
        p.heart9p21Copies = c("rs10757274")
        p.thrombophilia = (c("rs6025") ?? 0) >= 1 || (c("rs1799963") ?? 0) >= 1
        p.slco1b1Copies = c("rs4149056")
        p.cyp2c19Copies = c("rs4244285")
        let dq2 = c("rs2187668"), dq8 = c("rs7454108")
        if let dq2, let dq8 { p.celiacPossible = dq2 + dq8 >= 1 } else if (dq2 ?? 0) + (dq8 ?? 0) >= 1 { p.celiacPossible = true }
        p.apoa5Copies = c("rs662799")
        let sort1 = c("rs12740374"), ldlr = c("rs6511720")
        if sort1 != nil || ldlr != nil { p.ldlLoweringCopies = (sort1 ?? 0) + (ldlr ?? 0) }
        p.betaCaroteneLow = c("rs12934922") == 2
        return p
    }

    /// Stunden vor dem Schlafengehen, ab denen kein Koffein mehr (Faustregel 8 h,
    /// bei langsamem Abbau länger). Schwache Evidenz – deshalb das Koffein-Experiment.
    public var caffeineHoursBeforeBed: Double {
        switch caffeine {
        case .fast, .unknown: return 8
        case .medium: return 10
        case .slow: return 11
        }
    }

    /// Erhöhtes erbliches Herzrisiko (Lp(a)-Variante oder 9p21 doppelt).
    public var heartGeneRisk: Bool {
        (lpaVariant ?? false) || heart9p21Copies == 2
    }

    /// Stoffwechsel-Veranlagung (Diabetes/Gewicht) – Kraft und Gehen nach dem Essen lohnen sich besonders.
    public var metabolicRisk: Bool {
        (diabetesCopies ?? 0) >= 1 || (ftoCopies ?? 0) == 2
    }
}

// MARK: - Aktionen

public enum GeneArea: String, CaseIterable, Sendable {
    case sleep, training, nutrition, heart, meds

    public func label(_ lang: PulseLanguage) -> String {
        let de = lang == .de
        switch self {
        case .sleep: return de ? "Schlaf" : "Sleep"
        case .training: return "Training"
        case .nutrition: return de ? "Ernährung" : "Nutrition"
        case .heart: return de ? "Herz & Gefäße" : "Heart"
        case .meds: return de ? "Medikamente" : "Medication"
        }
    }

    public var symbol: String {
        switch self {
        case .sleep: return "moon.stars.fill"
        case .training: return "figure.run"
        case .nutrition: return "fork.knife"
        case .heart: return "heart.fill"
        case .meds: return "pills.fill"
        }
    }
}

public struct GeneAction: Sendable, Identifiable {
    public let id: String
    public let area: GeneArea
    public let title: String
    public let text: String
    public let evidence: DNAEvidence
    public let genes: String
    /// Wo Henda das automatisch berücksichtigt.
    public let applied: String?
    /// Wie du es mit eigenen Daten prüfst.
    public let check: String?
}

public enum DNAPlan {
    public static func actions(_ p: GeneProfile) -> [GeneAction] {
        guard p.hasData else { return [] }
        var out: [GeneAction] = []
        func add(_ id: String, _ area: GeneArea, _ ev: DNAEvidence, _ genes: String, _ title: String, _ text: String,
                 applied: String? = nil, check: String? = nil) {
            out.append(GeneAction(id: id, area: area, title: title, text: text, evidence: ev, genes: genes, applied: applied, check: check))
        }

        // Schlaf
        switch p.caffeine {
        case .slow:
            add("caffeine", .sleep, .weak, "CYP1A2", "Koffein nur morgens",
                "Du baust Koffein wahrscheinlich langsam ab. Letzter Kaffee etwa 11 Stunden vor dem Schlafengehen.",
                applied: "„Plan für heute“ zeigt deine Koffein-Uhrzeit; die Ernährung warnt bei Kaffee danach.",
                check: "Experiment „Koffein spät“: vergleicht deinen Tiefschlaf und Puls-Abfall nach Tagen mit und ohne späten Kaffee.")
        case .medium:
            add("caffeine", .sleep, .weak, "CYP1A2", "Koffein bis mittags",
                "Mittlerer Koffeinabbau. Letzter Kaffee etwa 10 Stunden vor dem Schlafengehen.",
                applied: "„Plan für heute“ zeigt deine Koffein-Uhrzeit.",
                check: "Experiment „Koffein spät“ prüft, ob dein Schlaf darauf reagiert.")
        case .fast:
            add("caffeine", .sleep, .weak, "CYP1A2", "Schneller Koffeinabbau",
                "Für dich gilt die normale Regel: kein Koffein in den 8 Stunden vor dem Schlafen. Auch schnelle Abbauer schlafen mit Abendkaffee messbar schlechter.",
                applied: "„Plan für heute“ zeigt die Uhrzeit.", check: "Experiment „Koffein spät“.")
        case .unknown: break
        }
        if p.eveningTendency {
            add("chronotype", .sleep, .weak, "CLOCK", "Neigung zum Abendtyp",
                "Schwacher Effekt. Hilft trotzdem: jeden Morgen 10–20 Minuten Tageslicht, feste Aufstehzeit, abends gedimmtes Licht.",
                applied: "Experiment „Morgenlicht“ ist für dich vorgeschlagen.",
                check: "Experiment „Morgenlicht“: vergleicht, wie schnell du einschläfst.")
        }

        // Training
        switch p.actn3 {
        case .xx:
            add("actn3", .training, .weak, "ACTN3 XX", "Ausdauer-Typ: Erholung nach Kraft einplanen",
                "Ohne Alpha-Actinin-3 reagieren Muskeln stärker auf exzentrische Last (bergab, langsame Negative). Muskelaufbau klappt trotzdem.",
                applied: "Der Wochenplan legt nach Krafttagen keinen Intervalltag direkt dahinter.")
        case .rr:
            add("actn3", .training, .weak, "ACTN3 RR", "Kraft- und Sprint-Variante",
                "Du verträgst kurze, harte Reize gut. Zwei Krafteinheiten pro Woche nutzen das.",
                applied: "Der Wochenplan setzt bei Ziel „Gesundheit“ zwei Krafttage.")
        default: break
        }
        if p.ampd1Deficiency {
            add("ampd1", .training, .medium, "AMPD1", "Längere Pausen bei harten Sätzen",
                "Mögliches AMPD1-Defizit: früher müde, Krämpfe bei harter Dauerbelastung. 2–3 Minuten Satzpause, Intervalle eher kurz.",
                applied: "Intervall-Routinen zeigen dir den Hinweis.")
        }
        if p.metabolicRisk {
            add("metabolic", .training, .medium, "TCF7L2 / FTO", "Muskeln sind dein Zuckerspeicher",
                "Deine Veranlagung lässt sich gut ausgleichen: zwei Krafteinheiten pro Woche und 10 Minuten Gehen nach größeren Mahlzeiten senken den Blutzucker messbar.",
                applied: "Der Wochenplan hält zwei Krafttage fest.")
        }

        // Herz
        if p.heartGeneRisk {
            add("heartgenes", .heart, .medium, (p.lpaVariant ?? false) ? "LPA" : "9p21", "Ausdauer zählt für dein Herz doppelt",
                "Bei erblichem Herzrisiko sind die beeinflussbaren Faktoren wichtiger: LDL, Blutdruck, Nichtrauchen und Fitness (VO₂max).",
                applied: "Der Wochenplan setzt jede Woche eine 4×4-Intervall-Einheit für die VO₂max.",
                check: "Herz-Cockpit: Lp(a), LDL und VO₂max im Blick.")
        }
        if p.thrombophilia {
            add("thrombo", .heart, .strong, "F5 / F2", "Thrombose-Neigung",
                "Bei langen Flügen oder Fahrten stündlich bewegen und viel trinken; vor Operationen und vor Hormonpräparaten (Pille, Hormonersatz) dem Arzt sagen.",
                applied: "Der Medikamenten-Check warnt bei Östrogen-Präparaten.")
        }

        // Ernährung
        if (p.omega3Conversion ?? 0) >= 1 {
            add("omega3", .nutrition, .medium, "FADS1", "Omega-3 direkt essen",
                "Pflanzliches Omega-3 (Lein, Walnuss) wird bei dir schlechter umgewandelt. Zweimal pro Woche fetter Fisch (Lachs, Hering, Makrele) oder Algenöl.",
                applied: "Die Ernährung zählt deine Fisch-Mahlzeiten pro Woche.")
        }
        switch p.lactose {
        case .maybeIntolerant:
            add("lactose", .nutrition, .medium, "LCT", "Laktose testen",
                "Dir fehlt die europäische Variante für Laktose-Verträglichkeit.",
                applied: "Milchprodukte in der Ernährung markieren den Tag im Journal.",
                check: "Experiment „Milch“: vergleicht, wie oft du an Milch-Tagen „Blähbauch“ einträgst.")
        case .tolerant:
            add("lactose", .nutrition, .medium, "LCT", "Laktose wird wahrscheinlich vertragen",
                "Milchprodukte sind für dich eine gute Proteinquelle (Skyr, Quark, Milch).")
        case .unknown: break
        }
        if p.alcoholFlush {
            add("alcohol", .nutrition, .strong, "ALDH2", "Alkohol meiden",
                "Du baust Acetaldehyd schlecht ab: rotes Gesicht, und schon kleine Mengen erhöhen das Speiseröhrenkrebs-Risiko deutlich.",
                applied: "Die Ernährung warnt bei jedem alkoholischen Eintrag.")
        }
        if (p.appetiteCopies ?? 0) == 2 || (p.ftoCopies ?? 0) >= 1 {
            add("appetite", .nutrition, .weak, "MC4R / FTO", "Sattmacher zuerst",
                "Etwas mehr Appetit möglich. Feste Mahlzeiten mit Protein und Ballaststoffen; Bewegung hebt den FTO-Effekt großteils auf.")
        }
        if (p.apoa5Copies ?? 0) >= 1 {
            add("apoa5", .nutrition, .medium, "APOA5", "Triglyceride: Zucker und Alkohol knapp",
                "Deine Variante hebt die Triglyceride. Süße Getränke und Alkohol wirken bei dir stärker.",
                check: "Triglyceride beim nächsten Bluttest mitmessen.")
        }
        if p.mthfrTT {
            add("mthfr", .nutrition, .medium, "MTHFR 677TT", "Folat im Blick",
                "Blattgemüse, Hülsenfrüchte und Vollkorn täglich; B12 nicht vernachlässigen. Methylfolat nur bei erhöhtem Homocystein.",
                check: "Homocystein messen lassen.")
        }
        if p.betaCaroteneLow {
            add("bco1", .nutrition, .weak, "BCO1", "Vitamin A auch fertig essen",
                "Beta-Carotin (Karotten) wird schlechter zu Vitamin A. Eier und Milchprodukte liefern es fertig.")
        }
        if p.celiacPossible == false {
            add("celiac", .nutrition, .medium, "HLA-DQ2.5 / DQ8", "Gluten musst du nicht meiden",
                "Beide Zöliakie-Marker negativ – Zöliakie ist damit sehr unwahrscheinlich. Glutenfrei bringt dir keinen Vorteil.")
        }

        // Medikamente
        if (p.slco1b1Copies ?? 0) >= 1 {
            add("slco1b1", .meds, .strong, "SLCO1B1*5", "Statine: nicht Simvastatin hoch dosiert",
                "Falls je ein Statin nötig wird: dem Arzt die Variante nennen (CPIC: Simvastatin höchstens 20 mg oder ein anderes Statin).",
                applied: "Medikamenten-Check.")
        }
        if (p.cyp2c19Copies ?? 0) >= 1 {
            add("cyp2c19", .meds, .strong, "CYP2C19*2", "Clopidogrel wirkt schwächer",
                "Wichtig nach Stent oder Herzinfarkt. Säureblocker und einige Antidepressiva wirken bei dir stärker.",
                applied: "Medikamenten-Check.")
        }
        return out
    }
}

// MARK: - Gene ↔ Blut

public enum GeneTendency: Sendable { case higher, lower, neutral }

public struct GeneLabCheck: Sendable, Identifiable {
    public let labKey: String
    public let labLabel: String
    public let genes: String
    public let tendency: GeneTendency
    public let measured: LabEntry?
    public let verdict: String
    /// true = lohnt sich zu messen (Gene deuten auf Risiko, noch kein Wert).
    public let worthMeasuring: Bool
    public var id: String { labKey }
}

public enum GeneLabMatch {
    public static func checks(_ p: GeneProfile, labs: [String: LabEntry]) -> [GeneLabCheck] {
        guard p.hasData else { return [] }
        var out: [GeneLabCheck] = []
        func add(_ key: String, _ genes: String, _ tendency: GeneTendency, high: String, normal: String, missing: String) {
            let label = LabDefinition.find(key)?.label ?? key
            let entry = labs[key]
            let verdict: String
            var worth = false
            if let entry, let status = entry.status {
                let abnormal = status != .ok
                verdict = abnormal ? high : normal
            } else {
                verdict = missing
                worth = tendency != .neutral
            }
            out.append(GeneLabCheck(labKey: key, labLabel: label, genes: genes, tendency: tendency, measured: entry, verdict: verdict, worthMeasuring: worth))
        }
        if let lpa = p.lpaVariant {
            add("lpa", "LPA", lpa ? .higher : .neutral,
                high: lpa ? "Gene und Blutwert passen zusammen: dein Lp(a) ist erblich erhöht. Es ändert sich kaum – LDL und Blutdruck niedrig halten." : "Erhöht trotz unauffälliger Chip-Varianten: Die meisten Lp(a)-Ursachen (KIV-2-Wiederholungen) sieht kein Chip. Der Blutwert zählt.",
                normal: "Blutwert im Rahmen – der zählt mehr als die Gene.",
                missing: lpa ? "Deine Gene deuten auf höheres Lp(a). Einmal messen lassen – der Wert ist lebenslang fast gleich." : "Keine Chip-Variante – Lp(a) kann trotzdem hoch sein. Einmal im Leben messen lohnt sich.")
        }
        if let v = p.vitDLowCopies {
            add("vitd", "GC", v >= 1 ? .lower : .neutral,
                high: v >= 1 ? "Gene und Blutwert zeigen in dieselbe Richtung – Vitamin D gezielt mit dem Arzt einstellen." : "Auffällig ohne Gen-Hinweis – Lebensstil (Sonne, Jahreszeit, Ergänzung) erklärt mehr als Gene.",
                normal: "Blutwert im Rahmen – deine Gene spielen gerade keine Rolle.",
                missing: v >= 1 ? "Deine Gene senken Vitamin D eher. Im Spätwinter messen lassen." : "Neutrale Gene – im Spätwinter trotzdem einmal messen.")
        }
        if p.ironOverload || p.ironCarrier {
            add("ferritin", "HFE C282Y", p.ironOverload ? .higher : .neutral,
                high: p.ironOverload ? "Passt zur Veranlagung (C282Y doppelt) – Transferrinsättigung mitbestimmen und mit dem Arzt besprechen." : "Ferritin auffällig – mit dem Arzt klären.",
                normal: "Ferritin im Rahmen – gut. Bei C282Y doppelt trotzdem alle 1–2 Jahre kontrollieren.",
                missing: p.ironOverload ? "C282Y doppelt: Ferritin und Transferrinsättigung messen lassen." : "Träger von C282Y: Ferritin gelegentlich mitmessen.")
        }
        if p.b12LowerTendency {
            add("b12", "FUT2", .lower,
                high: "Passt zur Veranlagung – B12-reiche Lebensmittel oder Ergänzung mit dem Arzt besprechen.",
                normal: "B12 im Rahmen – deine Gene machen sich nicht bemerkbar.",
                missing: "Deine Gene senken B12 leicht. Bei der nächsten Blutabnahme mitmessen.")
        }
        if p.mthfrTT {
            add("homocystein", "MTHFR 677TT", .higher,
                high: "Erhöhtes Homocystein passt zu MTHFR TT – Folat, B12 und B6 prüfen.",
                normal: "Homocystein im Rahmen – MTHFR macht dir gerade keine Probleme.",
                missing: "Bei MTHFR TT ist Homocystein der eine Wert, der zählt: messen lassen.")
        }
        if let d = p.diabetesCopies {
            add("hba1c", "TCF7L2", d >= 1 ? .higher : .neutral,
                high: "Erhöhter Zuckerwert bei passender Veranlagung – Bewegung nach dem Essen und Krafttraining wirken stark.",
                normal: "HbA1c im Rahmen – deine Muskeln halten die Veranlagung in Schach.",
                missing: d >= 1 ? "Veranlagung zu Typ-2-Diabetes: HbA1c alle 1–2 Jahre messen." : "Kein Gen-Hinweis; HbA1c bei Gelegenheit.")
        }
        if let a = p.apoa5Copies {
            add("tg", "APOA5", a >= 1 ? .higher : .neutral,
                high: "Triglyceride hoch – passt zur Variante; Zucker und Alkohol wirken bei dir stärker.",
                normal: "Triglyceride im Rahmen.",
                missing: a >= 1 ? "Variante hebt Triglyceride – beim nächsten Bluttest mitmessen (nüchtern)." : "Kein Gen-Hinweis.")
        }
        if let l = p.ldlLoweringCopies {
            add("ldl", "SORT1 / LDLR", l >= 1 ? .lower : .neutral,
                high: l >= 1 ? "LDL erhöht obwohl deine Gene es eher senken – Ernährung und Lebensstil sind der Hebel." : "LDL erhöht – Ernährung umstellen, mit dem Arzt das Ziel festlegen.",
                normal: "LDL im Rahmen.",
                missing: "LDL beim nächsten Bluttest mitmessen.")
        }
        // Wichtigste zuerst: auffällig gemessen, dann messenswert, dann Rest.
        return out.sorted { a, b in
            func rank(_ c: GeneLabCheck) -> Int {
                if let s = c.measured?.status, s != .ok { return 0 }
                if c.worthMeasuring { return 1 }
                return 2
            }
            return rank(a) < rank(b)
        }
    }
}

// MARK: - Medikamenten-Check (nur die Gene, die der Chip kennt)

public enum DrugSeverity: Int, Sendable { case info = 0, adjust, avoid }

public struct DrugGeneHit: Sendable, Identifiable {
    public let drug: String
    public let genes: String
    public let severity: DrugSeverity
    public let text: String
    public var id: String { drug + genes }
}

public enum PharmacoCheck {
    struct Rule {
        let drug: String
        let names: [String]
        let genes: String
        let evaluate: (GeneProfile) -> (DrugSeverity, String)?
    }

    static let rules: [Rule] = [
        Rule(drug: "Clopidogrel", names: ["clopidogrel", "plavix", "iscover"], genes: "CYP2C19") { p in
            guard let c = p.cyp2c19Copies else { return nil }
            if c == 2 { return (.avoid, "CYP2C19*2 doppelt: Clopidogrel wird kaum aktiviert. Laut CPIC ein anderes Mittel (z. B. Prasugrel, Ticagrelor) – unbedingt dem Arzt sagen.") }
            if c == 1 { return (.adjust, "CYP2C19*2 einfach: Clopidogrel wirkt schwächer. Laut CPIC nach Stent/Herzinfarkt ein anderes Mittel erwägen – dem Arzt sagen.") }
            return (.info, "Kein *2 gefunden. Seltene Varianten (*3, *17) misst dein Chip nicht.")
        },
        Rule(drug: "Säureblocker (PPI)", names: ["omeprazol", "esomeprazol", "pantoprazol", "lansoprazol", "nexium", "pantozol", "antra"], genes: "CYP2C19") { p in
            guard let c = p.cyp2c19Copies else { return nil }
            if c >= 1 { return (.info, "CYP2C19*2: PPI wirken bei dir eher stärker und länger. Bei Dauergebrauch reicht oft eine niedrigere Dosis (CPIC).") }
            return (.info, "Normale Verarbeitung (soweit der Chip es sieht).")
        },
        Rule(drug: "Citalopram / Escitalopram / Sertralin", names: ["citalopram", "escitalopram", "sertralin", "sertraline", "cipralex", "zoloft"], genes: "CYP2C19") { p in
            guard let c = p.cyp2c19Copies else { return nil }
            if c == 2 { return (.adjust, "CYP2C19*2 doppelt: höhere Spiegel – laut CPIC niedriger starten oder anderes Mittel. Dem Arzt sagen.") }
            if c == 1 { return (.info, "CYP2C19*2 einfach: Spiegel eher etwas höher; meist normal dosierbar.") }
            return (.info, "Kein *2 gefunden.")
        },
        Rule(drug: "Simvastatin", names: ["simvastatin", "zocor"], genes: "SLCO1B1") { p in
            guard let c = p.slco1b1Copies else { return nil }
            if c == 2 { return (.avoid, "SLCO1B1*5 doppelt: hohes Risiko für Muskelschäden. Laut CPIC ein anderes Statin.") }
            if c == 1 { return (.adjust, "SLCO1B1*5 einfach: mehr Muskelbeschwerden. Laut CPIC höchstens 20 mg oder anderes Statin.") }
            return (.info, "Normale Statin-Verträglichkeit (SLCO1B1).")
        },
        Rule(drug: "Atorvastatin / Rosuvastatin", names: ["atorvastatin", "rosuvastatin", "sortis", "crestor", "pravastatin", "pitavastatin", "lovastatin"], genes: "SLCO1B1") { p in
            guard let c = p.slco1b1Copies else { return nil }
            if c == 2 { return (.adjust, "SLCO1B1*5 doppelt: laut CPIC niedrigere Dosis (z. B. Atorvastatin ≤ 20 mg, Rosuvastatin ≤ 20 mg).") }
            if c == 1 { return (.info, "SLCO1B1*5 einfach: Atorvastatin laut CPIC bis 40 mg; Rosuvastatin normal.") }
            return (.info, "Normale Statin-Verträglichkeit.")
        },
        Rule(drug: "Östrogen (Pille, Hormonersatz)", names: ["pille", "östrogen", "oestrogen", "estradiol", "ethinylestradiol", "hormonersatz", "verhütung"], genes: "F5 / F2") { p in
            if p.thrombophilia { return (.avoid, "Faktor-V-Leiden oder Prothrombin-Variante: Östrogen erhöht das Thromboserisiko stark. Unbedingt dem Arzt sagen.") }
            return (.info, "Keine F5/F2-Variante gefunden.")
        },
        Rule(drug: "Alkohol", names: ["alkohol", "bier", "wein", "schnaps"], genes: "ALDH2") { p in
            if p.alcoholFlush { return (.avoid, "ALDH2-Variante: Acetaldehyd bleibt länger im Körper – deutlich höheres Krebsrisiko schon bei kleinen Mengen.") }
            return (.info, "Normaler Abbau – die allgemeinen Grenzen gelten trotzdem.")
        },
        Rule(drug: "Marcumar / Warfarin", names: ["marcumar", "phenprocoumon", "warfarin", "falithrom"], genes: "CYP2C9 / VKORC1") { _ in
            (.info, "Die zuständigen Gene (CYP2C9, VKORC1) sind nicht in deinem Panel – nicht prüfbar.")
        },
        Rule(drug: "Codein / Tramadol", names: ["codein", "tramadol", "tramal"], genes: "CYP2D6") { _ in
            (.info, "CYP2D6 kann ein Verbraucher-Chip nicht zuverlässig bestimmen – nicht prüfbar.")
        },
    ]

    /// Treffer für eine Sucheingabe (Wirkstoff oder Handelsname).
    public static func check(_ query: String, profile: GeneProfile) -> [DrugGeneHit] {
        let q = query.lowercased().trimmingCharacters(in: .whitespaces)
        guard q.count >= 3 else { return [] }
        return rules.compactMap { rule in
            guard rule.names.contains(where: { $0.hasPrefix(q) || q.hasPrefix($0) }),
                  let result = rule.evaluate(profile) else { return nil }
            return DrugGeneHit(drug: rule.drug, genes: rule.genes, severity: result.0, text: result.1)
        }
    }

    /// Alle Wirkstoffe, bei denen deine Gene etwas ändern (für die Übersicht).
    public static func relevant(_ profile: GeneProfile) -> [DrugGeneHit] {
        rules.compactMap { rule in
            guard let result = rule.evaluate(profile), result.0 != .info else { return nil }
            return DrugGeneHit(drug: rule.drug, genes: rule.genes, severity: result.0, text: result.1)
        }.sorted { $0.severity.rawValue > $1.severity.rawValue }
    }
}
