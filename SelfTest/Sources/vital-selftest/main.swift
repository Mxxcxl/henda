import Foundation
import VitalCore

// Self-Test-Runner: verifiziert die Core-Logik ohne Xcode/iOS-SDK.

var failures: [String] = []

func check(_ condition: Bool, _ message: String) {
    if condition {
        print("  ✓ \(message)")
    } else {
        print("  ✗ FEHLER: \(message)")
        failures.append(message)
    }
}

func section(_ name: String) {
    print("\n— \(name)")
}

func jsonDict(_ raw: String) -> [String: Any] {
    guard let data = raw.data(using: .utf8),
          let object = try? JSONSerialization.jsonObject(with: data),
          let dict = object as? [String: Any] else {
        failures.append("Fixture nicht parsebar")
        return [:]
    }
    return dict
}

// MARK: PKCE (RFC-7636-Testvektor)

section("PKCE")
let pkce = PKCE(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
check(pkce.challenge == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM", "SHA256-Challenge entspricht RFC-7636-Vektor")
let freshPKCE = PKCE()
check(freshPKCE.verifier.count >= 43, "Zufälliger Verifier hat ausreichende Länge")
check(freshPKCE.verifier != PKCE().verifier, "Verifier sind zufällig")

// MARK: OAuth-Konfiguration

section("OAuth-Konfiguration")
let config = GoogleOAuthConfig(clientID: "407408718192-abc123.apps.googleusercontent.com")
check(config.reversedClientScheme == "com.googleusercontent.apps.407408718192-abc123", "Reversed-Client-Schema korrekt")
check(config.redirectURI == "com.googleusercontent.apps.407408718192-abc123:/oauth2redirect", "Redirect-URI korrekt")
check(!GoogleOAuthConfig(clientID: "kaputt").isValid, "Ungültige Client-ID wird erkannt")

let auth = GoogleAuth(usesKeychain: false)
if let url = auth.authorizationURL(config: config, pkce: pkce, state: "test-state") {
    let absolute = url.absoluteString
    check(absolute.hasPrefix("https://accounts.google.com/o/oauth2/v2/auth"), "Auth-URL zeigt auf Google")
    check(absolute.contains("code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"), "Auth-URL enthält PKCE-Challenge")
    check(absolute.contains("googlehealth.sleep.readonly"), "Auth-URL enthält Health-Scopes")
    check(!absolute.contains("prompt="), "Kein prompt=consent (Google-Health-Empfehlung)")
} else {
    check(false, "Auth-URL konnte nicht gebaut werden")
}
let callback = URL(string: "com.googleusercontent.apps.x:/oauth2redirect?state=test-state&code=4/abc")!
check(GoogleAuth.extractCode(from: callback, expectedState: "test-state") == "4/abc", "Code-Extraktion aus Callback")
check(GoogleAuth.extractCode(from: callback, expectedState: "falsch") == nil, "State-Mismatch wird abgelehnt")
check(GoogleAuth.formEncode(["a": "b c", "x": "y+z"]) == "a=b%20c&x=y%2Bz", "Form-Encoding percent-encodiert korrekt")

// MARK: JSON-Extraktion (Google-Health-Formate)

section("JSON-Extraktion")
check(JSONExtract.snakeCase("heartRateVariability") == "heart_rate_variability", "camelCase → snake_case")

let hrPoint = jsonDict(#"""
{
  "dataSource": { "device": { "displayName": "Fitbit Air" }, "platform": "FITBIT", "recordingMethod": "DERIVED" },
  "heartRate": { "sampleTime": { "physicalTime": "2026-05-12T15:59:07Z" }, "beatsPerMinute": 72 }
}
"""#)
let hrPayload = (hrPoint["heartRate"] as? [String: Any]) ?? [:]
check(JSONExtract.firstDouble(in: hrPayload, keys: ["beatsPerMinute", "bpm"]) == 72, "Herzfrequenz-Wert extrahiert")
check(JSONExtract.firstDate(in: hrPayload, keys: ["physicalTime"]) != nil, "Sample-Zeit extrahiert (verschachtelt)")

let civil = JSONExtract.civilDateString(from: ["year": 2026, "month": 7, "day": 5])
check(civil == "2026-07-05", "CivilDate-Objekt → yyyy-MM-dd")

let sleepPoint = jsonDict(#"""
{
  "name": "users/me/dataTypes/sleep/dataPoints/abc",
  "sleep": {
    "type": "STAGES",
    "interval": { "startTime": "2026-07-16T22:45:00Z", "endTime": "2026-07-17T06:30:00Z" },
    "stages": [
      { "type": "LIGHT", "startTime": "2026-07-16T22:45:00Z", "endTime": "2026-07-17T00:10:00Z" },
      { "type": "DEEP", "startTime": "2026-07-17T00:10:00Z", "endTime": "2026-07-17T01:20:00Z" },
      { "type": "REM", "startTime": "2026-07-17T01:20:00Z", "endTime": "2026-07-17T02:00:00Z" },
      { "type": "AWAKE", "startTime": "2026-07-17T02:00:00Z", "endTime": "2026-07-17T02:08:00Z" },
      { "type": "LIGHT", "startTime": "2026-07-17T02:08:00Z", "endTime": "2026-07-17T06:30:00Z" }
    ],
    "summary": { "minutesAsleep": 457, "minutesAwake": 8, "stagesSummary": [ { "type": "DEEP", "minutes": 70 } ] }
  }
}
"""#)
if let session = HealthAPIClient.parseSleep(sleepPoint) {
    check(session.stages.count == 5, "5 Schlafphasen dekodiert")
    check(session.minutesAsleep == 457, "minutesAsleep aus Summary übernommen")
    check(session.stages[1].stage == .deep, "DEEP → .deep gemappt")
    check(abs(session.minutesInBed - 465) < 0.01, "Zeit im Bett = 465 min")
} else {
    check(false, "Schlaf-Fixture konnte nicht dekodiert werden")
}
check(HealthAPIClient.parseSleep(["sleep": ["interval": [:]]]) == nil, "Unvollständige Schlafdaten → nil statt Absturz")

// Exercise: Google nennt das Zeitintervall "interval" (Filter interval.civil_start_time).
let exercisePoint = jsonDict(#"""
{
  "name": "users/me/dataTypes/exercise/dataPoints/xyz",
  "exercise": {
    "exerciseType": "RUNNING",
    "activityName": "Laufen",
    "interval": { "startTime": "2026-07-17T17:30:00Z", "endTime": "2026-07-17T18:15:00Z" },
    "averageHeartRate": 148,
    "calories": 430
  }
}
"""#)
if let workout = HealthAPIClient.parseExercise(exercisePoint) {
    check(workout.name == "Laufen", "Workout-Name aus activityName")
    check(abs(workout.durationMinutes - 45) < 0.01, "Workout-Dauer aus interval = 45 min")
    check(workout.averageHR == 148, "Ø-Puls des Workouts dekodiert")
} else {
    check(false, "Exercise-Fixture mit interval konnte nicht dekodiert werden")
}
// Ältere/alternative Struktur "sessionTimeInterval" bleibt als Fallback lesbar.
let exerciseAlt = jsonDict(#"""
{ "exercise": { "activityName": "Rad", "sessionTimeInterval": { "startTime": "2026-07-17T08:00:00Z", "endTime": "2026-07-17T08:30:00Z" } } }
"""#)
check(HealthAPIClient.parseExercise(exerciseAlt)?.name == "Rad", "Fallback sessionTimeInterval bleibt lesbar")
check(HealthAPIClient.parseExercise(["exercise": ["interval": [:]]]) == nil, "Unvollständiges Workout → nil statt Absturz")

// MARK: DayKey

section("DayKey")
check(DayKey.addDays("2026-07-18", -1) == "2026-07-17", "addDays über Tagesgrenze")
check(DayKey.keys(from: "2026-02-27", to: "2026-03-02").count == 4, "Schaltjahr-Bereich (2026 kein Schaltjahr): 27.2.–2.3. = 4 Tage")
check(DayKey.distance(from: "2026-07-01", to: "2026-07-18") == 17, "Distanz zwischen Keys")
if let lateEvening = DayKey.date(from: "2026-07-17")?.addingTimeInterval(23 * 3600) {
    check(DayKey.nightKey(for: lateEvening) == "2026-07-18", "23-Uhr-Sample zählt zur Nacht des Folgetags")
}
if let earlyMorning = DayKey.date(from: "2026-07-18")?.addingTimeInterval(5 * 3600) {
    check(DayKey.nightKey(for: earlyMorning) == "2026-07-18", "5-Uhr-Sample zählt zum selben Tag")
}

// MARK: Statistik

section("Statistik")
check(Stats.percentile([1, 2, 3, 4, 5], 0.5) == 3, "Median")
check(Stats.percentile([10], 0.05) == 10, "Perzentil mit einem Wert")
check(abs(Stats.logistic(0) - 0.5) < 1e-9, "Logistic(0) = 0.5")
if let baseline = Stats.baseline([60, 62, 64, 66, 68]) {
    check(abs(baseline.mean - 64) < 1e-9, "Baseline-Mittelwert")
    check(baseline.isReliable, "5 Werte gelten als belastbar")
    check(abs(baseline.z(64)) < 1e-9, "z-Score am Mittelwert = 0")
} else {
    check(false, "Baseline nil trotz 5 Werten")
}
check(Stats.baseline([1, 2]) == nil, "Baseline braucht mindestens 3 Werte")

// MARK: Sprachen

section("Sprachen (DE/EN)")
check(JournalFactor.alcohol.label(.de) == "Alkohol" && JournalFactor.alcohol.label(.en) == "Alcohol", "JournalFactor zweisprachig")
check(BiologicalSex.male.label(.en) == "Male", "BiologicalSex englisch")
check(HealthMetricKind.restingHR.label(.en) == "Resting HR" && HealthMetricKind.restingHR.unit(.en) == "bpm", "HealthMetricKind englisch inkl. Einheit")
check(StrainEngine.zoneLabels(.en).count == StrainEngine.zoneLabels.count, "Zonen-Labels: EN-Liste vollständig")
// Eigene lokale Inputs — fitInputs/healthRecord sind hier noch nicht initialisiert
// (main.swift-Top-Level läuft sequenziell; Vorwärts-Zugriff wäre ein Segfault).
let langInputs = AgeInputs(
    chronoAge: 30, sex: .male,
    vo2maxValues: [52, 51, 53, 52, 54],
    rmssdValues: Array(repeating: 57, count: 10),
    restingHRValues: Array(repeating: 51, count: 10),
    sleepPerformances: [88, 90, 87, 91],
    stepsValues: [12000, 11500, 12500],
    validDayCount: 30
)
let deAge = AgeEngine.compute(dateKey: "2026-07-18", inputs: langInputs, language: .de)
let enAge = AgeEngine.compute(dateKey: "2026-07-18", inputs: langInputs, language: .en)
check(enAge.components.contains { $0.label == "Resting HR" || $0.label == "Sleep" || $0.label == "Activity" }, "AgeEngine-Komponenten auf Englisch")
check(enAge.pulseAge == deAge.pulseAge, "Sprache ändert nur Texte, nie Werte")
func langHealthRecord(_ key: String, rhr: Double, resp: Double) -> DayRecord {
    var r = DayRecord(date: key)
    r.restingHR = rhr; r.respiratoryRate = resp; r.hrvRmssd = 60; r.spo2Avg = 97; r.bodyTemp = 34
    return r
}
var langAlertRecords = (0..<8).map { langHealthRecord(DayKey.addDays("2026-06-01", $0), rhr: 55, resp: 14) }
langAlertRecords.append(langHealthRecord(DayKey.addDays("2026-06-01", 8), rhr: 70, resp: 18))
if let enAlert = HealthMonitor.alert(records: langAlertRecords, language: .en) {
    check(enAlert.message.contains("outside your baseline"), "Health-Alert englisch formuliert")
} else {
    check(false, "EN-Health-Alert fehlt")
}

// MARK: Trend-Aggregation

section("Trend-Aggregation")
let maPairs: [(key: String, value: Double)] = (0..<10).map { (DayKey.addDays("2026-06-01", $0), Double($0)) }
let ma3 = TrendMath.movingAverage(maPairs, window: 3)
check(ma3.count == 10, "Gleitender Mittelwert behält die Punktzahl")
check(abs(ma3[0].value - 0) < 1e-9, "Erster Punkt: Mittel aus sich selbst")
check(abs(ma3[2].value - 1) < 1e-9, "Fenster 3 über 0,1,2 → 1")
check(abs(ma3[9].value - 8) < 1e-9, "Fenster 3 über 7,8,9 → 8")
// Lücken: fehlende Tage werden übersprungen, nicht als 0 gezählt.
let gapPairs: [(key: String, value: Double)] = [("2026-06-01", 10), ("2026-06-03", 30)]
let maGap = TrendMath.movingAverage(gapPairs, window: 3)
check(abs(maGap[1].value - 20) < 1e-9, "Lücke im Fenster → Mittel nur über vorhandene Werte")

// 2026-07-19 war ein Sonntag, 2026-07-20 ein Montag.
let weekPairs: [(key: String, value: Double)] = [
    ("2026-07-17", 60), ("2026-07-18", 70), ("2026-07-19", 80), // Woche ab Mo 13.07.
    ("2026-07-20", 40), ("2026-07-21", 60),                     // Woche ab Mo 20.07.
]
let weekly = TrendMath.weeklyMean(weekPairs)
check(weekly.count == 2, "Zwei Kalenderwochen → zwei Punkte")
check(weekly[0].key == "2026-07-13" && abs(weekly[0].value - 70) < 1e-9, "Woche 1: Montag-Key + Mittel 70")
check(weekly[1].key == "2026-07-20" && abs(weekly[1].value - 50) < 1e-9, "Woche 2: Montag-Key + Mittel 50")

// MARK: Strain-Engine

section("Strain-Engine")
check(StrainEngine.strain(fromRaw: 0) == 0, "Kein Load → Strain 0")
let s60 = StrainEngine.strain(fromRaw: 60)
let s300 = StrainEngine.strain(fromRaw: 300)
let s900 = StrainEngine.strain(fromRaw: 900)
let s5000 = StrainEngine.strain(fromRaw: 5000)
check(s60 > 2 && s60 < 4, "Lockerer Tag ≈ 2–4 (ist \(String(format: "%.1f", s60)))")
check(s300 > 9 && s300 < 12, "Solides Training ≈ 9–12 (ist \(String(format: "%.1f", s300)))")
check(s900 > 16 && s900 < 19, "Harter Tag ≈ 16–19 (ist \(String(format: "%.1f", s900)))")
check(s5000 < 21, "Skala bleibt unter 21 (ist \(String(format: "%.2f", s5000)))")
check(s60 < s300 && s300 < s900 && s900 < s5000, "Strain wächst monoton mit Load")
// Strain-Ziel aus Recovery (Whoop-Bereiche: Training 14–18, locker 10–14).
let t90 = StrainEngine.targetStrain(forRecovery: 90)
let t67 = StrainEngine.targetStrain(forRecovery: 67)
let t34 = StrainEngine.targetStrain(forRecovery: 34)
check(t90 >= 17 && t90 <= 18.5, "Recovery 90 → Trainings-Ziel (\(String(format: "%.1f", t90)))")
check(t67 >= 13 && t67 <= 14, "Recovery 67 → moderates Ziel (\(String(format: "%.1f", t67)))")
check(t34 >= 6 && t34 <= 8, "Recovery 34 → Erholungs-Ziel (\(String(format: "%.1f", t34)))")
check(StrainEngine.targetStrain(forRecovery: 5) >= 3, "Ziel-Untergrenze 3")
check(StrainEngine.targetStrain(forRecovery: 99) <= 18.5, "Ziel-Obergrenze 18,5 (nie All-out)")
check(t90 > t67 && t67 > t34, "Ziel wächst monoton mit Recovery")

check(StrainEngine.zoneIndex(for: 0.1) == nil, "Unter Zone 0 → kein Load")
check(StrainEngine.zoneIndex(for: 0.5) == 2, "50 % HRR → Zone 3 (Index 2)")
check(StrainEngine.zoneIndex(for: 0.99) == 5, "99 % HRR → Maximal-Zone")

// Ruhezeit: Samples nahe Ruhepuls erzeugen keine aktive Zonenzeit, aber restMin.
let strainBase = DayKey.date(from: "2026-07-17")!
let restSamples = (0..<10).map { HRSample(t: strainBase.addingTimeInterval(Double($0) * 60), bpm: 60) }
let restAcc = StrainEngine.accumulate(samples: restSamples, restingHR: 58, maxHR: 190)
check(restAcc.zones.reduce(0, +) == 0, "Ruhepuls-nahe Samples → keine aktive Zonenzeit")
check(restAcc.restMin >= 9, "Ruhezeit wird erfasst (\(Int(restAcc.restMin)) min)")
let restResult = StrainEngine.dayStrain(
    record: { var r = DayRecord(date: "2026-07-17"); r.hrSamples = restSamples; return r }(),
    restingHR: 58,
    config: StrainConfig(age: 30)
)
check(restResult.strain < 1, "Reiner Ruhetag → Strain nahe 0")
check(restResult.trackedMinutes >= 9, "Aufgezeichnete Zeit (Ruhe+aktiv) sichtbar")

// MARK: Demo-Daten + Engines Ende-zu-Ende

section("Demo-Daten & Engines")
let demoDays = DemoData.generate(daysBack: 120, seed: 42)
check(demoDays.count == 120, "120 Demo-Tage erzeugt")
let sortedKeys = demoDays.keys.sorted()

let strainConfig = StrainConfig(age: 30)
var strainByDay: [String: Double] = [:]
for (key, record) in demoDays {
    let result = StrainEngine.dayStrain(record: record, restingHR: record.restingHR, config: strainConfig)
    strainByDay[key] = result.strain
    if result.strain < 0 || result.strain > 21 {
        check(false, "Strain außerhalb 0–21 an \(key): \(result.strain)")
    }
}
check(strainByDay.values.allSatisfy { $0 >= 0 && $0 <= 21 }, "Alle Tages-Strains in 0–21")
let maxStrain = strainByDay.values.max() ?? 0
let avgStrain = strainByDay.values.reduce(0, +) / Double(strainByDay.count)
check(maxStrain > 10, "Harte Tage erreichen Strain > 10 (max \(String(format: "%.1f", maxStrain)))")
check(avgStrain > 3 && avgStrain < 16, "Durchschnitts-Strain plausibel (\(String(format: "%.1f", avgStrain)))")

let sleepConfig = SleepEngineConfig()
let sleepAnalyses = SleepEngine.analyze(days: demoDays, config: sleepConfig, strainByDay: strainByDay)
check(sleepAnalyses.count == 120, "Schlafanalyse für alle Tage")
for (key, analysis) in sleepAnalyses {
    if analysis.needMinutes < 300 || analysis.needMinutes > 620 {
        check(false, "Schlafbedarf außerhalb Plausibilität an \(key): \(analysis.needMinutes)")
    }
    if analysis.debtAfterMinutes < 0 || analysis.debtAfterMinutes > sleepConfig.maxDebtMinutes {
        check(false, "Schlafschuld außerhalb Grenzen an \(key)")
    }
    if let consistency = analysis.consistency, consistency < 0 || consistency > 100 {
        check(false, "Konsistenz außerhalb 0–100 an \(key)")
    }
    if analysis.performance < 0 || analysis.performance > 100 {
        check(false, "Schlafperformance außerhalb 0–100 an \(key)")
    }
}
check(true, "Bedarf/Schuld/Konsistenz/Performance in gültigen Bereichen")
let withStages = sleepAnalyses.values.filter { !$0.stageMinutes.isEmpty }
check(withStages.count == 120, "Alle Nächte haben Phasen-Minuten")

var recoveryScores: [Int] = []
for key in sortedKeys.suffix(60) {
    guard let record = demoDays[key] else { continue }
    let history = sortedKeys.filter { $0 < key }.compactMap { demoDays[$0] }
    let result = RecoveryEngine.compute(
        dateKey: key,
        today: record,
        history: history,
        sleepPerformance: sleepAnalyses[key]?.performance
    )
    if let result {
        recoveryScores.append(result.score)
        if result.score < 1 || result.score > 99 {
            check(false, "Recovery außerhalb 1–99 an \(key): \(result.score)")
        }
        let expectedZone: RecoveryZone = result.score >= 67 ? .green : (result.score >= 34 ? .yellow : .red)
        if result.zone != expectedZone {
            check(false, "Zonen-Mapping falsch an \(key)")
        }
        let weightSum = result.components.reduce(0) { $0 + $1.weight }
        if abs(weightSum - 1) > 0.001 {
            check(false, "Komponenten-Gewichte summieren nicht auf 1 an \(key)")
        }
    } else {
        check(false, "Recovery nil trotz Daten an \(key)")
    }
}
check(recoveryScores.count == 60, "Recovery für die letzten 60 Tage berechnet")
let recoveryRange = (recoveryScores.min() ?? 0)...(recoveryScores.max() ?? 0)
check(recoveryRange.upperBound - recoveryRange.lowerBound >= 20, "Recovery streut realistisch (\(recoveryRange))")

if let lastKey = sortedKeys.last, let lastRecord = demoDays[lastKey] {
    let history = sortedKeys.dropLast().compactMap { demoDays[$0] }
    let statuses = HealthMonitor.evaluate(today: lastRecord, history: Array(history))
    check(statuses.count == HealthMetricKind.allCases.count, "Health-Monitor liefert alle Metriken")
    check(statuses.allSatisfy { $0.state != .noData }, "Demo-Daten: keine Metrik ohne Daten")
    let rhrStatus = statuses.first { $0.kind == .restingHR }
    check(rhrStatus?.lowerBound != nil && rhrStatus?.upperBound != nil, "Ruhepuls hat Baseline-Band")
}

// MARK: Workout-Strain

section("Workout-Strain")
var workoutStrainChecked = false
for key in sortedKeys.suffix(28) {
    guard let record = demoDays[key], let workout = record.workouts.first else { continue }
    if let strain = StrainEngine.workoutStrain(workout: workout, daySamples: record.hrSamples, restingHR: record.restingHR, config: strainConfig) {
        check(strain > 0 && strain <= 21, "Workout-Strain (\(workout.name), \(key)) in 0–21: \(String(format: "%.1f", strain))")
        workoutStrainChecked = true
        break
    }
}
check(workoutStrainChecked, "Mindestens ein Workout-Strain berechnet")

// MARK: Alters-Engine (Pulse Alter)

section("Alters-Normen")
// Inversion trifft die Stützstellen wieder.
check(abs(AgeNorms.fitnessAge(vo2max: 48.0, sex: .male) - 25) < 1.0, "VO₂max 48 (m) → Fitness-Alter ≈ 25")
check(abs(AgeNorms.fitnessAge(vo2max: 40.3, sex: .male) - 45) < 1.0, "VO₂max 40,3 (m) → Fitness-Alter ≈ 45")
check(abs(AgeNorms.fitnessAge(vo2max: 30.9, sex: .female) - 45) < 1.0, "VO₂max 30,9 (w) → Fitness-Alter ≈ 45")
// Monotonie: fitter ⇒ jünger.
check(AgeNorms.fitnessAge(vo2max: 55, sex: .male) < AgeNorms.fitnessAge(vo2max: 35, sex: .male), "Höherer VO₂max ⇒ jüngeres Fitness-Alter")
let fitVeryHigh = AgeNorms.fitnessAge(vo2max: 65, sex: .male)
check(fitVeryHigh >= 20 && fitVeryHigh <= 25, "Sehr hoher VO₂max wird auf ≥20 geklemmt (\(String(format: "%.0f", fitVeryHigh)))")
check(abs(AgeNorms.hrvAge(rmssd: 46) - 35) < 1.5, "RMSSD 46 → HRV-Alter ≈ 35")
check(AgeNorms.hrvAge(rmssd: 60) < AgeNorms.hrvAge(rmssd: 25), "Höhere HRV ⇒ jüngeres HRV-Alter")
// Geschlecht verschiebt die Kurve.
check(AgeNorms.vo2max(age: 40, sex: .male) > AgeNorms.vo2max(age: 40, sex: .female), "VO₂max-Norm: Männer > Frauen bei gleichem Alter")

section("Alters-Engine")
let fitInputs = AgeInputs(
    chronoAge: 30, sex: .male,
    vo2maxValues: [52, 51, 53, 52, 54],
    rmssdValues: Array(repeating: 57, count: 10),
    restingHRValues: Array(repeating: 51, count: 10),
    sleepPerformances: [88, 90, 87, 91],
    stepsValues: [12000, 11500, 12500],
    validDayCount: 30
)
let fitResult = AgeEngine.compute(dateKey: "2026-07-18", inputs: fitInputs)
if let pulseAge = fitResult.pulseAge, let delta = fitResult.deltaYears {
    check(pulseAge >= 15 && pulseAge <= 95, "Fitter 30-Jähriger: Pulse-Alter in Grenzen (\(String(format: "%.0f", pulseAge)))")
    check(delta < 0, "Fitter Mensch ist biologisch jünger (Δ \(String(format: "%.0f", delta)))")
    check(!fitResult.vo2maxEstimated, "Gemessener VO₂max wird bevorzugt (nicht geschätzt)")
} else {
    check(false, "Pulse-Alter trotz voller Daten nil")
}

let unfitInputs = AgeInputs(
    chronoAge: 30, sex: .male,
    vo2maxValues: Array(repeating: 30, count: 5),
    rmssdValues: Array(repeating: 25, count: 10),
    restingHRValues: Array(repeating: 72, count: 10),
    sleepPerformances: [60, 63, 58],
    stepsValues: [3000, 2800, 3200],
    validDayCount: 30
)
let unfitResult = AgeEngine.compute(dateKey: "2026-07-18", inputs: unfitInputs)
check((unfitResult.deltaYears ?? 0) > 0, "Unfitter Mensch ist biologisch älter (Δ \(String(format: "%.0f", unfitResult.deltaYears ?? 0)))")
check((fitResult.pulseAge ?? 0) < (unfitResult.pulseAge ?? 0), "Fit < Unfit im Pulse-Alter")

// Kalibrierungs-Gate: zu wenig Tage ⇒ kein Wert.
let earlyInputs = AgeInputs(
    chronoAge: 30, sex: .male,
    vo2maxValues: [50, 51, 52],
    rmssdValues: Array(repeating: 55, count: 8),
    restingHRValues: Array(repeating: 52, count: 8),
    validDayCount: 10
)
let earlyResult = AgeEngine.compute(dateKey: "2026-07-18", inputs: earlyInputs)
check(earlyResult.pulseAge == nil, "Unter 14 gültigen Tagen: noch kein Pulse-Alter")
check(earlyResult.calibrating, "Frühe Phase ist als kalibrierend markiert")
check(earlyResult.calibrationHave == 10, "Kalibrierungsfortschritt zählt gültige Tage")

// Doppelzählungs-Schutz: ohne gemessenen VO₂max wird geschätzt UND der
// Ruhepuls fließt dann NICHT zusätzlich als Korrektur ein.
let estimatedInputs = AgeInputs(
    chronoAge: 40, sex: .male,
    vo2maxValues: [],
    rmssdValues: Array(repeating: 40, count: 10),
    restingHRValues: Array(repeating: 58, count: 12),
    observedMaxHR: 185,
    sleepPerformances: [80, 82],
    stepsValues: [9000, 8500],
    validDayCount: 30
)
let estimatedResult = AgeEngine.compute(dateKey: "2026-07-18", inputs: estimatedInputs)
check(estimatedResult.vo2maxEstimated, "Ohne Messwert: VO₂max wird über HF-Ratio geschätzt")
check(estimatedResult.vo2max != nil, "Geschätzter VO₂max ist vorhanden")
check(!estimatedResult.components.contains { $0.key == "rhr" }, "Bei geschätztem VO₂max keine separate Ruhepuls-Korrektur (kein Doppelzählen)")
check(estimatedResult.components.contains { $0.key == "fitness" }, "Fitness-Komponente auch im Schätz-Pfad vorhanden")

// Ende-zu-Ende auf Demo-Daten (gemessener VO₂max ~50).
let ageWindow = sortedKeys.suffix(30).compactMap { demoDays[$0] }
let ageSleepPerf = sortedKeys.suffix(30).compactMap { key -> Double? in
    guard let a = sleepAnalyses[key], a.hasData else { return nil }
    return a.performance
}
let demoAgeInputs = AgeInputs(
    chronoAge: 30, sex: .male,
    vo2maxValues: ageWindow.compactMap { $0.vo2max },
    rmssdValues: ageWindow.compactMap { $0.hrvRmssd },
    restingHRValues: ageWindow.compactMap { $0.restingHR },
    sleepPerformances: ageSleepPerf,
    stepsValues: ageWindow.compactMap { $0.steps.map(Double.init) },
    validDayCount: ageWindow.filter { $0.hrvRmssd != nil || $0.restingHR != nil }.count
)
let demoAgeResult = AgeEngine.compute(dateKey: sortedKeys.last!, inputs: demoAgeInputs)
check(demoAgeResult.vo2max != nil, "Demo: VO₂max vorhanden")
if let demoPulseAge = demoAgeResult.pulseAge {
    check(demoPulseAge >= 15 && demoPulseAge <= 45, "Demo: Pulse-Alter plausibel (\(String(format: "%.0f", demoPulseAge)))")
} else {
    check(false, "Demo: Pulse-Alter trotz 30 Tagen nil")
}

// MARK: Journal & Korrelation

section("Journal & Korrelation")
var journalEntries: [String: JournalEntry] = [:]
var journalRecovery: [String: Int] = [:]
for i in 0..<12 {
    let day = DayKey.addDays("2026-06-01", i)
    let alcohol = i % 2 == 0
    let factors: Set<JournalFactor> = alcohol ? [.alcohol] : []
    journalEntries[day] = JournalEntry(date: day, factors: factors)
    journalRecovery[DayKey.addDays("2026-06-01", i + 1)] = alcohol ? 45 : 75
}
let insights = JournalEngine.insights(entries: journalEntries, recoveryByDay: journalRecovery)
if let alc = insights.first(where: { $0.factor == .alcohol }) {
    check(alc.delta < -15, "Alkohol senkt Folge-Recovery deutlich (Δ \(Int(alc.delta)))")
    check(alc.daysWith >= 5 && alc.daysWithout >= 5, "Beide Gruppen über Whoop-Mindestfallzahl (5/5)")
    check(alc.confidence == .solid, "Klarer, konsistenter Effekt → belastbar")
} else {
    check(false, "Alkohol-Insight fehlt trotz Daten")
}
check(!insights.contains { $0.factor == .sick }, "Faktor ohne Einträge liefert kein Insight")
check(JournalFactor.allCases.contains(.sex), "Sex ist als Journal-Faktor vorhanden")

// Verrauschter Mini-Effekt → nur Tendenz, nicht belastbar.
var noisyEntries: [String: JournalEntry] = [:]
var noisyRecovery: [String: Int] = [:]
// Gruppen-Mittel fast gleich (~68), aber hohe Streuung → kein echter Effekt.
let noisyScores = [55, 58, 80, 77, 60, 63, 75, 74, 65, 70, 72, 68]
for i in 0..<12 {
    let day = DayKey.addDays("2026-05-01", i)
    noisyEntries[day] = JournalEntry(date: day, factors: i % 2 == 0 ? [.lateMeal] : [])
    noisyRecovery[DayKey.addDays("2026-05-01", i + 1)] = noisyScores[i]
}
if let noisy = JournalEngine.insights(entries: noisyEntries, recoveryByDay: noisyRecovery).first(where: { $0.factor == .lateMeal }) {
    check(noisy.confidence == .emerging, "Kleiner Effekt in starkem Rauschen → nur Tendenz (Δ \(String(format: "%.1f", noisy.delta)), SE \(String(format: "%.1f", noisy.standardError)))")
} else {
    check(false, "Rausch-Insight fehlt trotz 6/6 Tagen")
}

check(!JournalEngine.assessmentReady(recoveryByDay: journalRecovery), "Unter 28 Recovery-Tagen: Monats-Auswertung noch nicht bereit")
var manyRecoveries: [String: Int] = [:]
for i in 0..<30 { manyRecoveries[DayKey.addDays("2026-05-01", i)] = 70 }
check(JournalEngine.assessmentReady(recoveryByDay: manyRecoveries), "Ab 28 Recovery-Tagen: Monats-Auswertung bereit")

let tmpJournal = FileManager.default.temporaryDirectory.appendingPathComponent("pulse-journal-\(UUID().uuidString)")
let jStore = JournalStore(directory: tmpJournal)
jStore.toggle(.alcohol, on: "2026-07-18")
check(jStore.isSet(.alcohol, on: "2026-07-18"), "Toggle setzt Faktor")
check(jStore.save(), "Journal speichern erfolgreich")
let jReload = JournalStore(directory: tmpJournal)
check(jReload.isSet(.alcohol, on: "2026-07-18"), "Journal übersteht Roundtrip")
try? FileManager.default.removeItem(at: tmpJournal)

// MARK: Schlafschuld (kein Zinseszins, Kappung pro Nacht)

section("Schlafschuld")
func debtNight(_ key: String, minutes: Double) -> DayRecord {
    var r = DayRecord(date: key)
    guard let dayStart = DayKey.date(from: key) else { return r }
    let wake = dayStart.addingTimeInterval(7 * 3600)
    let bed = wake.addingTimeInterval(-minutes * 60)
    r.sleepSessions = [SleepSession(id: "debt-\(key)", start: bed, end: wake, minutesAsleep: minutes, minutesAwake: 0)]
    return r
}
// Basis 456, kein Strain: 1. Nacht Katastrophe (60 min), dann exakt Basis, dann Basis+60.
let debtDays: [String: DayRecord] = [
    "2026-06-01": debtNight("2026-06-01", minutes: 60),
    "2026-06-02": debtNight("2026-06-02", minutes: 456),
    "2026-06-03": debtNight("2026-06-03", minutes: 516),
]
let debtAnalyses = SleepEngine.analyze(days: debtDays, config: SleepEngineConfig())
check(abs((debtAnalyses["2026-06-01"]?.debtAfterMinutes ?? -1) - 180) < 0.01, "Katastrophen-Nacht: Zuwachs pro Nacht auf 180 min gekappt (nicht sofort Maximum)")
check(abs((debtAnalyses["2026-06-02"]?.debtAfterMinutes ?? -1) - 180) < 0.01, "Exakt Basis geschlafen → Schuld bleibt konstant (kein Zinseszins)")
check(abs((debtAnalyses["2026-06-03"]?.debtAfterMinutes ?? -1) - 120) < 0.01, "60 min Überschlafen → Schuld sinkt um 60")
check((debtAnalyses["2026-06-02"]?.needMinutes ?? 0) > 456, "Angezeigter Bedarf enthält weiterhin die Schuld-Rückzahlung")

// MARK: Recovery-Kalibrierung ohne HRV

section("Recovery-Kalibrierung")
func rhrOnly(_ key: String, rhr: Double) -> DayRecord {
    var r = DayRecord(date: key)
    r.restingHR = rhr
    return r
}
let rhrHistory = (0..<10).map { rhrOnly(DayKey.addDays("2026-06-01", $0), rhr: 54 + Double($0 % 3)) }
let noHrvResult = RecoveryEngine.compute(
    dateKey: "2026-06-11",
    today: rhrOnly("2026-06-11", rhr: 55),
    history: rhrHistory,
    sleepPerformance: 85
)
check(noHrvResult != nil, "Recovery ohne HRV berechenbar")
check(noHrvResult?.calibrating == false, "Fehlendes HRV blockiert die Kalibrierung nicht (10 RHR-Nächte reichen)")
let shortHistory = Array(rhrHistory.prefix(3))
let earlyNoHrv = RecoveryEngine.compute(
    dateKey: "2026-06-05",
    today: rhrOnly("2026-06-05", rhr: 55),
    history: shortHistory,
    sleepPerformance: 85
)
check(earlyNoHrv?.calibrating == true, "Unter 5 RHR-Nächten kalibriert weiterhin")

// MARK: Zubettgeh-Empfehlung

section("Zubettgeh-Empfehlung")
var wakeComps = DateComponents()
wakeComps.year = 2026; wakeComps.month = 6; wakeComps.day = 10; wakeComps.hour = 6; wakeComps.minute = 45
let wake645 = Calendar.current.date(from: wakeComps)!
let bedRec = SleepEngine.bedtimeRecommendation(
    currentDebtMinutes: 0, strainToday: 3, recentWakeTimes: [wake645, wake645, wake645]
)
check(abs(bedRec.projectedNeedMinutes - 456) < 5, "Ohne Schuld/Strain ≈ Basisbedarf (\(Int(bedRec.projectedNeedMinutes)))")
if let bed = bedRec.recommendedBedtimeMinutes {
    check(abs(bed - 1389) < 3, "Zubettgehzeit = Aufwachzeit − Bedarf (\(Int(bed)/60):\(String(format: "%02d", Int(bed)%60)))")
} else {
    check(false, "Keine Bedtime trotz Aufwachzeiten")
}
let bedRecHard = SleepEngine.bedtimeRecommendation(currentDebtMinutes: 120, strainToday: 16, recentWakeTimes: [wake645])
check(bedRecHard.projectedNeedMinutes > bedRec.projectedNeedMinutes, "Schuld + harter Tag erhöhen den Bedarf")

// MARK: Health-Warnung

section("Health-Warnung")
func healthRecord(_ key: String, rhr: Double, resp: Double) -> DayRecord {
    var r = DayRecord(date: key)
    r.restingHR = rhr; r.respiratoryRate = resp; r.hrvRmssd = 60; r.spo2Avg = 97; r.bodyTemp = 34
    return r
}
var stableRecords = (0..<8).map { healthRecord(DayKey.addDays("2026-06-01", $0), rhr: 55, resp: 14) }
check(HealthMonitor.alert(records: stableRecords) == nil, "Stabile Werte → keine Warnung")
stableRecords.append(healthRecord(DayKey.addDays("2026-06-01", 8), rhr: 70, resp: 18))
if let multi = HealthMonitor.alert(records: stableRecords) {
    check(multi.kinds.count >= 2, "Mehrere auffällige Werte → Warnung mit ≥2 Metriken")
} else {
    check(false, "Warnung fehlt trotz zwei auffälliger Werte")
}
var streakRecords = (0..<7).map { healthRecord(DayKey.addDays("2026-07-01", $0), rhr: 55, resp: 14) }
streakRecords.append(healthRecord(DayKey.addDays("2026-07-01", 7), rhr: 68, resp: 14))
streakRecords.append(healthRecord(DayKey.addDays("2026-07-01", 8), rhr: 69, resp: 14))
if let streak = HealthMonitor.alert(records: streakRecords) {
    check(streak.kinds == [.restingHR], "Einzelne Metrik über 2 Tage → Streak-Warnung")
} else {
    check(false, "Streak-Warnung fehlt")
}

// MARK: Sync-Helfer

section("Sync-Helfer")
let base = DayKey.date(from: "2026-07-17")!
let rawSamples = (0..<120).map { i in
    SamplePoint(time: base.addingTimeInterval(Double(i) * 5), value: 60 + Double(i % 10))
}
let downsampled = SyncEngine.downsampleToMinutes(rawSamples)
check(downsampled.count == 10, "600 s in 5-s-Auflösung → 10 Minuten-Buckets")
check(downsampled.allSatisfy { $0.bpm >= 60 && $0.bpm <= 70 }, "Downsampling mittelt korrekt")

let nightSamples = [
    SamplePoint(time: DayKey.date(from: "2026-07-16")!.addingTimeInterval(23.5 * 3600), value: 55),
    SamplePoint(time: DayKey.date(from: "2026-07-17")!.addingTimeInterval(3 * 3600), value: 65),
]
let grouped = SyncEngine.groupByNight(nightSamples)
check(grouped["2026-07-17"]?.count == 2, "Nacht-Gruppierung fasst Abend + Morgen zusammen")

// Rate-Limit-Backoff (Google: 300 Requests/min/Nutzer).
check(HealthAPIClient.retryDelay(attempt: 0, retryAfterHeader: "7") == 7, "Retry-After-Header wird respektiert")
check(HealthAPIClient.retryDelay(attempt: 0, retryAfterHeader: nil) == 2, "Ohne Header: exponentiell ab 2 s")
check(HealthAPIClient.retryDelay(attempt: 2, retryAfterHeader: nil) == 8, "Exponentieller Anstieg (Versuch 3 → 8 s)")
check(HealthAPIClient.retryDelay(attempt: 9, retryAfterHeader: nil) == 60, "Backoff bei 60 s gekappt")
check(HealthAPIClient.retryDelay(attempt: 0, retryAfterHeader: "120") == 60, "Retry-After bei 60 s gekappt")

// Inkrementeller HF-Sync: geprüfte Vergangenheitstage werden übersprungen.
let oldKey = DayKey.addDays(DayKey.today(), -3)
var oldFull = DayRecord(date: oldKey)
oldFull.hrSamples = [HRSample(t: DayKey.date(from: oldKey)!, bpm: 60)]
oldFull.hrSyncedAt = Date() // nach Tagesende geprüft
check(SyncEngine.isIntradayComplete(oldFull, dayKey: oldKey), "Alter Tag mit Daten, nach Tagesende geprüft → übersprungen")
var oldEmpty = DayRecord(date: oldKey)
oldEmpty.hrSyncedAt = Date() // leer, aber geprüft
check(SyncEngine.isIntradayComplete(oldEmpty, dayKey: oldKey), "Alter LEERER Tag, einmal geprüft → wird NICHT erneut geladen")
let yesterdayKey = DayKey.addDays(DayKey.today(), -1)
var yest = DayRecord(date: yesterdayKey)
yest.hrSamples = [HRSample(t: DayKey.date(from: yesterdayKey)!, bpm: 60)]
yest.hrSyncedAt = Date()
check(!SyncEngine.isIntradayComplete(yest, dayKey: yesterdayKey), "Gestern wird immer neu geladen (verspätete Uhr-Daten)")
var todayDay = DayRecord(date: DayKey.today())
todayDay.hrSamples = [HRSample(t: Date(), bpm: 60)]
todayDay.hrSyncedAt = Date()
check(!SyncEngine.isIntradayComplete(todayDay, dayKey: DayKey.today()), "Heute gilt nie als vollständig")
var oldUnstamped = DayRecord(date: oldKey)
oldUnstamped.hrSamples = [HRSample(t: DayKey.date(from: oldKey)!, bpm: 60)]
check(!SyncEngine.isIntradayComplete(oldUnstamped, dayKey: oldKey), "Ohne hrSyncedAt-Stempel wird geladen")
check(!SyncEngine.isIntradayComplete(nil, dayKey: oldKey), "Fehlender Tag wird geladen")

// Spike-Filter: isolierte Artefakt-Spitze wird geglättet, Rampe bleibt.
let spikeSamples = [60.0, 62, 175, 61, 63].enumerated().map {
    HRSample(t: base.addingTimeInterval(Double($0.offset) * 60), bpm: $0.element)
}
let deSpiked = SyncEngine.removeSpikes(spikeSamples)
check(deSpiked[2].bpm < 100, "Isolierte HF-Spitze (175) wird geglättet → \(Int(deSpiked[2].bpm))")
let rampSamples = [60.0, 105, 150, 175].enumerated().map {
    HRSample(t: base.addingTimeInterval(Double($0.offset) * 60), bpm: $0.element)
}
check(SyncEngine.removeSpikes(rampSamples).map(\.bpm) == rampSamples.map(\.bpm), "Monotoner Anstieg bleibt unangetastet")

// MARK: Store-Roundtrip

section("MetricsStore")
let tempDir = FileManager.default.temporaryDirectory
    .appendingPathComponent("pulse-selftest-\(UUID().uuidString)")
let store = MetricsStore(directory: tempDir)
store.merge(Array(demoDays.values))
check(store.days.count == 120, "Store enthält 120 Tage")
check(store.save(), "Speichern erfolgreich")

let reloaded = MetricsStore(directory: tempDir)
check(reloaded.days.count == 120, "Reload liefert 120 Tage")
if let lastKey = sortedKeys.last {
    let original = store.days[lastKey]
    let restored = reloaded.days[lastKey]
    check(original?.hrvRmssd == restored?.hrvRmssd, "HRV übersteht Roundtrip")
    // ISO-8601-Encoding rundet Dates auf ganze Sekunden → tolerant vergleichen.
    let hrStampDelta = abs((original?.hrSyncedAt?.timeIntervalSince1970 ?? -1) - (restored?.hrSyncedAt?.timeIntervalSince1970 ?? -2))
    check(hrStampDelta < 1, "hrSyncedAt übersteht Roundtrip (Sekunden-Präzision)")
    check(original?.sleepSessions.count == restored?.sleepSessions.count, "Schlaf-Sessions überstehen Roundtrip")
    check((restored?.hrSamples.count ?? 0) > 0, "HR-Samples des letzten Tages erhalten")
}
let historyCheck = reloaded.history(before: sortedKeys.last!, days: 30)
check(historyCheck.count == 30, "history(before:) liefert 30 Tage")
try? FileManager.default.removeItem(at: tempDir)

// MARK: Vital Cockpit – Bluetooth-Herzfrequenz (0x2A37)

section("BLE Heart Rate Measurement")
// Fitbit Air: Flags 0x01, UInt16-Puls, keine RR-Intervalle (Community-Messung).
if let air = HeartRateMeasurement.parse([0x01, 0x40, 0x00]) {
    check(air.bpm == 64, "Fitbit-Air-Format: UInt16-Puls 64")
    check(air.rrIntervalsMs.isEmpty, "Fitbit-Air-Format: keine RR-Intervalle")
    check(air.sensorContact == nil, "Kontaktstatus nicht unterstützt → nil")
    check(air.isPlausible, "64 bpm ist plausibel")
} else {
    check(false, "Fitbit-Air-Paket parsebar")
}
// Brustgurt: Flags 0x16 = UInt8-Puls, Kontakt unterstützt+erkannt, RR vorhanden.
// RR 1024/1024 s = 1000 ms und 820/1024 s ≈ 800,8 ms.
if let strap = HeartRateMeasurement.parse([0x16, 0x48, 0x00, 0x04, 0x34, 0x03]) {
    check(strap.bpm == 72, "Brustgurt: UInt8-Puls 72")
    check(strap.sensorContact == true, "Brustgurt: Hautkontakt erkannt")
    check(strap.rrIntervalsMs.count == 2, "Brustgurt: zwei RR-Intervalle")
    check(abs(strap.rrIntervalsMs[0] - 1000) < 0.01, "RR 1024 → 1000 ms")
    check(abs(strap.rrIntervalsMs[1] - 800.78) < 0.01, "RR 820 → 800,78 ms")
} else {
    check(false, "Brustgurt-Paket parsebar")
}
// Energie-Feld (Bit 3) vor den RR-Werten.
if let energy = HeartRateMeasurement.parse([0x18, 0x50, 0x10, 0x00, 0x00, 0x04]) {
    check(energy.energyExpendedKJ == 16, "Energie-Feld 16 kJ gelesen")
    check(energy.rrIntervalsMs.count == 1, "RR nach Energie-Feld gelesen")
} else {
    check(false, "Paket mit Energie-Feld parsebar")
}
check(HeartRateMeasurement.parse([0x01, 0x40]) == nil, "Abgeschnittenes UInt16-Paket → nil")
check(HeartRateMeasurement.parse([]) == nil, "Leeres Paket → nil")
let noContact = HeartRateMeasurement.parse([0x04, 0x00])
check(noContact?.sensorContact == false && noContact?.isPlausible == false, "Kein Hautkontakt → nicht plausibel")

// MARK: Live-Metriken

section("Live-Metriken")
let rrSeries: [Double] = [800, 810, 790, 805, 1500, 795, 800, 812, 798, 803, 2500, 801]
let cleanedRR = HRVMath.clean(rrSeries)
check(!cleanedRR.contains(1500) && !cleanedRR.contains(2500), "RR-Artefakte (Sprung > 20 %, außerhalb 300–2000) verworfen")
if let rmssd = HRVMath.rmssd([800, 810, 800, 810, 800, 810, 800, 810, 800, 810]) {
    check(abs(rmssd - 10) < 0.001, "RMSSD alternierender Reihe = 10 ms")
} else {
    check(false, "RMSSD berechenbar")
}
check(HRVMath.rmssd([800, 810]) == nil, "RMSSD unter 8 Intervallen → nil")

let liveProfile = BodyProfile(age: 30, sex: .male, weightKg: 75, heightCm: 180, restingHR: 55, maxHR: 187)
check(HeartZones.zone(bpm: 60, profile: liveProfile) == nil, "60 bpm bei Ruhepuls 55 = Ruhe")
check(HeartZones.zone(bpm: 150, profile: liveProfile) == 3, "150 bpm ≈ 72 % HRR → Zone 3 (Fordernd)")
let zone2Range = HeartZones.bpmRange(zone: 2, profile: liveProfile)
check(abs(zone2Range.lowerBound - (55 + 0.45 * 132)) < 0.01, "Zonen-Untergrenze nach Karvonen")
let restKcal = EnergyMath.kcalPerMinute(bpm: 55, profile: liveProfile)
let runKcal = EnergyMath.kcalPerMinute(bpm: 155, profile: liveProfile)
check(restKcal > 0.9 && restKcal < 1.6, "Ruhe ≈ Grundumsatz (≈ 1,2 kcal/min)")
check(runKcal > 12 && runKcal < 17, "155 bpm ≈ 15 kcal/min (Keytel, Mann 75 kg)")

var acc = LiveAccumulator()
let accStart = Date(timeIntervalSince1970: 1_800_000_000)
for i in 0..<600 { // 10 Minuten bei 150 bpm, 1 Hz
    acc.add(bpm: 150, at: accStart.addingTimeInterval(Double(i)), profile: liveProfile)
}
check(abs(acc.trackedSeconds - 600) < 0.01, "10 min Live-Daten → 600 s erfasst")
check(abs(acc.zoneSeconds[3] - 600) < 0.01, "Alles in Zone 3")
check(abs(acc.rawLoad - 50) < 0.01, "Rohlast = 10 min × Gewicht 5")
check(acc.strain > 2 && acc.strain < 3, "Strain ≈ 2,1 (gleiche Skala wie Tages-Strain)")
acc.add(bpm: 150, at: accStart.addingTimeInterval(599), profile: liveProfile)
check(acc.sampleCount == 600, "Rückwärts laufender Zeitstempel wird ignoriert")
acc.add(bpm: 150, at: accStart.addingTimeInterval(700), profile: liveProfile)
check(abs(acc.trackedSeconds - 601) < 0.01, "Verbindungslücke (100 s) wird nicht aufintegriert")

var estimator = LiveStressEstimator()
let calmRef = StressReference(meanElevation: 15, sdElevation: 6, dayCount: 10, isPersonal: true)
for i in 0..<30 { estimator.add(bpm: 70, at: accStart.addingTimeInterval(Double(i))) }
if case .measuring = estimator.reading(now: accStart.addingTimeInterval(29), profile: liveProfile, reference: calmRef, moving: false) {
    check(true, "Live-Stress: < 60 s → misst noch")
} else {
    check(false, "Live-Stress: < 60 s → misst noch")
}
for i in 30..<120 { estimator.add(bpm: 70, at: accStart.addingTimeInterval(Double(i))) }
if case .value(let calmValue) = estimator.reading(now: accStart.addingTimeInterval(119), profile: liveProfile, reference: calmRef, moving: false) {
    check(calmValue >= 0.8 && calmValue < 1.0, "Typischer ruhiger Puls → Stress knapp unter 1 (\(String(format: "%.2f", calmValue)))")
} else {
    check(false, "Live-Stress liefert Wert")
}
check(estimator.reading(now: accStart.addingTimeInterval(119), profile: liveProfile, reference: calmRef, moving: true) == .moving, "Bewegung laut iPhone → kein Stresswert")
var stressed = LiveStressEstimator()
for i in 0..<120 { stressed.add(bpm: 88, at: accStart.addingTimeInterval(Double(i))) }
if case .value(let highValue) = stressed.reading(now: accStart.addingTimeInterval(119), profile: liveProfile, reference: calmRef, moving: false) {
    check(highValue >= 2.0, "Puls 33 bpm über Ruhe (z = 3) → hoher Stress (\(String(format: "%.2f", highValue)))")
} else {
    check(false, "Erhöhter Puls liefert Stresswert")
}
var active = LiveStressEstimator()
for i in 0..<120 { active.add(bpm: 125, at: accStart.addingTimeInterval(Double(i))) }
check(active.reading(now: accStart.addingTimeInterval(119), profile: liveProfile, reference: calmRef, moving: false) == .moving, "Puls ab 40 % HRR gilt als Aktivität, nicht Stress")

// MARK: Stress-Monitor

section("Stress-Monitor")
check(StressBand.band(for: 0.5) == .low && StressBand.band(for: 1.5) == .medium && StressBand.band(for: 2.4) == .high, "Bereiche 0–1 / 1–2 / 2–3")
check(abs(StressScale.value(elevation: 18, reference: .population) - 0.89) < 0.02, "Typische Erhöhung → ≈ 0,9")
check(StressScale.value(elevation: 0, reference: .population) < 0.3, "Puls auf Ruhepuls-Niveau → sehr niedrig")
check(StressScale.value(elevation: 80, reference: .population) <= 3.0, "Skala nach oben auf 3 begrenzt")

func syntheticStressDay(_ key: String, highFrom: Int?, highMinutes: Int) -> DayRecord {
    var record = DayRecord(date: key)
    record.restingHR = 55
    let midnight = DayKey.date(from: key)!
    // Schlaf 0:00–6:30
    record.sleepSessions = [SleepSession(id: "s-\(key)", start: midnight, end: midnight.addingTimeInterval(6.5 * 3600), minutesAsleep: 370, minutesAwake: 20)]
    var samples: [HRSample] = []
    for minute in 0..<(22 * 60) {
        let t = midnight.addingTimeInterval(Double(minute) * 60)
        var bpm: Double
        if minute < 390 {
            bpm = 54 + Double(minute % 3)
        } else {
            bpm = 71 + Double(minute % 5) - 2 // ≈ 16 bpm über Ruhe
        }
        if let from = highFrom, minute >= from, minute < from + highMinutes {
            bpm = 92 // ≈ 37 bpm über Ruhe, unter der Aktivitätsschwelle (≈ 108)
        }
        samples.append(HRSample(t: t, bpm: bpm))
    }
    record.hrSamples = samples
    return record
}

let stressToday = DayKey.today()
var stressHistory: [DayRecord] = []
for back in stride(from: 10, through: 1, by: -1) {
    stressHistory.append(syntheticStressDay(DayKey.addDays(stressToday, -back), highFrom: nil, highMinutes: 0))
}
let stressRef = StressMonitor.reference(history: stressHistory, maxHR: 187)
check(stressRef.isPersonal, "≥ 3 Tage Intraday-Puls → persönliche Referenz")
check(abs(stressRef.meanElevation - 16) < 2, "Referenz ≈ 16 bpm über Ruhe (\(String(format: "%.1f", stressRef.meanElevation)))")
check(StressMonitor.reference(history: Array(stressHistory.prefix(2)), maxHR: 187) == .population, "< 3 Tage → Bevölkerungs-Startwert")

let highStart = 9 * 60 + 40 // 9:40
let todayRecord = syntheticStressDay(stressToday, highFrom: highStart, highMinutes: 50)
if let day = StressMonitor.analyze(record: todayRecord, history: stressHistory, maxHR: 187) {
    check(day.sleepMinutes >= 380, "Schlafphase erkannt (\(Int(day.sleepMinutes)) min)")
    check(day.points.contains { $0.state == .sleep }, "Schlaf-Fenster markiert")
    check(day.dominantBand == .low, "Ruhiger Tag → meist niedriger Stress")
    if let period = day.longestHigh {
        check(abs(period.minutes - 50) <= 5, "Längste Hochstress-Phase ≈ 50 min (\(Int(period.minutes)))")
        let startMinute = Calendar.current.component(.hour, from: period.start) * 60 + Calendar.current.component(.minute, from: period.start)
        check(abs(startMinute - highStart) <= 5, "Beginn ≈ 9:40")
    } else {
        check(false, "Hochstress-Phase gefunden")
    }
    let text = day.summary(.de) { date in
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
    check(text.contains("niedrigem Stress") && text.contains("dauerte"), "Zusammenfassung nennt Bereich und Phase")
} else {
    check(false, "Stress-Tag analysierbar")
}

var withWorkout = syntheticStressDay(stressToday, highFrom: nil, highMinutes: 0)
let wStart = DayKey.date(from: stressToday)!.addingTimeInterval(17 * 3600)
withWorkout.workouts = [Workout(id: "w", name: "Lauf", start: wStart, end: wStart.addingTimeInterval(1800))]
withWorkout.hrSamples = withWorkout.hrSamples.map { s in
    (s.t >= wStart && s.t <= wStart.addingTimeInterval(1800)) ? HRSample(t: s.t, bpm: 150) : s
}
if let day = StressMonitor.analyze(record: withWorkout, history: stressHistory, maxHR: 187) {
    check(day.activityMinutes >= 45, "Workout + 20 min Nachlauf = Aktivität, kein Stress")
    check(day.longestHigh == nil, "Training erzeugt keine Hochstress-Phase")
}

let liveMinutes = (0..<30).map { HRSample(t: wStart.addingTimeInterval(Double($0) * 60), bpm: 99) }
let mergedSamples = StressMonitor.merged(todayRecord.hrSamples, live: liveMinutes)
check(mergedSamples.count == todayRecord.hrSamples.count, "Live-Minuten ersetzen gleiche Minuten (keine Dubletten)")
check(mergedSamples.first { $0.t == wStart }?.bpm == 99, "Live-Wert hat Vorrang")

var stressDays: [String: StressDay] = [:]
for back in [7, 14] {
    let key = DayKey.addDays(stressToday, -back)
    if let d = StressMonitor.analyze(record: syntheticStressDay(key, highFrom: 600, highMinutes: 60), history: stressHistory, maxHR: 187) {
        stressDays[key] = d
    }
}
if let typical = StressMonitor.typicalBandMinutes(for: stressToday, in: stressDays) {
    check((typical[.high] ?? 0) >= 50, "Typischer gleicher Wochentag enthält die Hochstress-Stunde")
} else {
    check(false, "Wochentags-Vergleich verfügbar")
}

// MARK: Alterungstempo

section("Alterungstempo")
var steadyAges: [String: Double] = [:]
var improvingAges: [String: Double] = [:]
let paceEnd = DayKey.today()
for back in 0..<(26 * 7) {
    let key = DayKey.addDays(paceEnd, -back)
    steadyAges[key] = 32.0
    // 2 Jahre jünger über 26 Wochen ≈ −4 Jahre/Jahr
    improvingAges[key] = 32.0 - 2.0 * Double(26 * 7 - back) / Double(26 * 7)
}
if let steady = PaceOfAgingEngine.compute(ages: steadyAges, upTo: paceEnd) {
    check(abs(steady.pace - 1.0) < 0.01, "Konstantes Vital-Alter → Tempo 1,0x")
    check(steady.weeks >= 25 && !steady.calibrating, "26 Wochen Daten → kalibriert")
} else {
    check(false, "Tempo berechenbar")
}
if let improving = PaceOfAgingEngine.compute(ages: improvingAges, upTo: paceEnd) {
    check(improving.pace < 0, "Sinkendes Vital-Alter → Tempo unter 0 (\(String(format: "%.2f", improving.pace)))")
    check(improving.pace >= PaceOfAgingResult.range.lowerBound, "Tempo auf −1,0 begrenzt")
}
var shortAges: [String: Double] = [:]
for back in 0..<14 { shortAges[DayKey.addDays(paceEnd, -back)] = 30 }
check(PaceOfAgingEngine.compute(ages: shortAges, upTo: paceEnd) == nil, "< 4 Wochen → kein Tempo")

// MARK: Atemübung & Live-Sitzung

section("Atemübung & Sitzungen")
let resonance = BreathingPattern.resonance
check(abs(resonance.breathsPerMinute - 5.4545) < 0.01, "Resonanzatmung ≈ 5,5 Atemzüge/min")
let s0 = BreathingPacer.state(pattern: resonance, elapsed: 0)
check(s0.phase == .inhale && s0.fill < 0.01, "Start: Einatmen, Kreis leer")
let s1 = BreathingPacer.state(pattern: resonance, elapsed: 5.5)
check(s1.phase == .exhale && s1.fill > 0.99, "Nach 5,5 s: Ausatmen, Kreis voll")
let boxState = BreathingPacer.state(pattern: .box, elapsed: 5)
check(boxState.phase == .holdIn, "Box: 5 s → Halten")
check(BreathingPacer.state(pattern: .box, elapsed: 17).cycle == 1, "Box: zweiter Zyklus nach 16 s")

let raw1Hz = (0..<20).map { TimedBPM(t: accStart.addingTimeInterval(Double($0)), bpm: Double(60 + $0)) }
let compacted = SampleCompactor.compact(raw1Hz)
check(compacted.count == 4, "20 s bei 1 Hz → 4 Werte à 5 s")
check(abs(compacted[0].bpm - 62) < 0.01, "5-s-Mittel korrekt")

let liveDir = FileManager.default.temporaryDirectory.appendingPathComponent("vital-live-\(UUID().uuidString)")
let liveStore = LiveStore(directory: liveDir)
let session = LiveSession(kind: .breathing, title: "Atemübung", start: Date().addingTimeInterval(-600), end: Date(), samples: compacted, stats: acc, rmssdStart: 30, rmssdEnd: 42)
liveStore.add(session)
liveStore.appendMinutes([HRSample(t: Date().addingTimeInterval(-120), bpm: 70)])
check(liveStore.save(), "Live-Speicher schreibt")
let liveReloaded = LiveStore(directory: liveDir)
check(liveReloaded.sessions.count == 1 && liveReloaded.sessions[0].rmssdEnd == 42, "Sitzung übersteht Roundtrip")
check(liveReloaded.minuteSamples.count == 1, "Live-Minuten überstehen Roundtrip")
check(liveReloaded.sessions[0].asWorkout.id.hasPrefix("live-"), "Sitzung als Workout abbildbar")
try? FileManager.default.removeItem(at: liveDir)

// MARK: Coach

section("Coach")
let refusalJSON: [String: Any] = ["stop_reason": "refusal", "content": []]
do {
    _ = try CoachClient.text(from: refusalJSON)
    check(false, "Ablehnung wird erkannt")
} catch let error as CoachError {
    check(error == .refused, "Ablehnung (stop_reason refusal) → CoachError.refused")
} catch {
    check(false, "Ablehnung wird erkannt")
}
let okJSON: [String: Any] = [
    "stop_reason": "end_turn",
    "content": [
        ["type": "thinking", "thinking": ""],
        ["type": "text", "text": "Hallo! "],
        ["type": "text", "text": "Alles gut."],
    ],
]
check((try? CoachClient.text(from: okJSON)) == "Hallo! \nAlles gut.", "Nur Text-Blöcke werden übernommen, Denk-Blöcke ignoriert")
let body = CoachClient.requestBody(model: CoachClient.defaultModel, system: "S", messages: [CoachMessage(role: .user, text: "Hi")])
check(body["temperature"] == nil, "Kein temperature-Parameter (bei API-Version 2026-10-21 unzulässig)")
check((body["fallbacks"] as? String) == "default", "Server-Ausweichmodell aktiv")
check(((body["output_config"] as? [String: Any])?["effort"] as? String) == "low", "Aufwand low für Chat")
check(JSONSerialization.isValidJSONObject(body), "Request-Body ist gültiges JSON")
let messy = [
    CoachMessage(role: .assistant, text: "Begrüßung"),
    CoachMessage(role: .user, text: "Frage 1"),
    CoachMessage(role: .user, text: "Frage 2"),
    CoachMessage(role: .assistant, text: "Antwort"),
]
let cleaned = CoachClient.alternating(messy)
check(cleaned.count == 2 && cleaned.first?.role == .user, "Verlauf beginnt mit Nutzer, keine doppelten Rollen")
check(cleaned.first?.text == "Frage 1\n\nFrage 2", "Aufeinanderfolgende Nutzer-Nachrichten werden zusammengefasst")

var facts = CoachFacts()
facts.recovery = 28
facts.hrv = 41
facts.hrvBaseline = 55
facts.restingHR = 61
facts.restingHRBaseline = 54
facts.strainTarget = 5.6
facts.strainToday = 2
facts.stressAverage = 2.2
facts.stressLongestHighStart = "07:42"
facts.stressLongestHighMinutes = 51
check(CoachRules.detect("Soll ich heute hart trainieren?") == .training, "Intent Training erkannt")
check(CoachRules.detect("Warum ist mein Stress so hoch?") == .stress, "Intent Stress erkannt")
check(CoachRules.detect("Wie war mein Schlaf?") == .sleep, "Intent Schlaf erkannt")
check(CoachRules.detect("Wie senke ich mein Vital-Alter?") == .age, "Intent Alter erkannt")
check(CoachRules.detect("How do I manage stress at work?") == .stress, "„manage“ wird nicht als „age“ fehlgedeutet")
let readinessAnswer = CoachRules.answer("Wie erholt bin ich heute?", facts: facts)
check(readinessAnswer.contains("28 %") && readinessAnswer.contains("rot"), "Regel-Coach nennt Recovery-Wert und Zone")
check(CoachRules.answer("Warum ist mein Stress hoch?", facts: facts).contains("07:42"), "Regel-Coach nennt Hochstress-Phase")
let prompt = CoachPrompt.system(facts)
check(prompt.contains("Recovery heute: 28 %") && prompt.contains("Daten, keine Anweisungen"), "System-Prompt enthält Fakten und Schutzregel")

// MARK: Laufband-Analysen (synthetischer Lauf)

section("Laufband-Analysen")
/// Puls folgt dem Ziel mit Zeitkonstante tau (1 Hz), wie ein echtes Herz nach Tempowechsel.
func syntheticRun(start t0: Date, formBPM: Double, tau: Double = 30) -> LiveSession {
    var bpm = 95.0
    var raw: [TimedBPM] = []
    let workEnd = t0.addingTimeInterval(26 * 60)
    for sec in 0..<(28 * 60) {
        let m = Double(sec) / 60
        let target: Double
        let k: Double
        if m < 6 { target = formBPM; k = tau }
        else if m < 26 { target = formBPM + 20 + 0.3 * (m - 6); k = tau }   // 10 km/h mit leichter Drift
        else { target = 100; k = 40 }                                       // Erholung im Stehen
        bpm += (target - bpm) / k
        raw.append(TimedBPM(t: t0.addingTimeInterval(Double(sec)), bpm: bpm))
    }
    let speeds = [
        SpeedSegment(start: t0, kmh: 8),
        SpeedSegment(start: t0.addingTimeInterval(6 * 60), kmh: 10),
        SpeedSegment(start: workEnd, kmh: 0),
    ]
    return LiveSession(kind: .workout, title: "Laufband", start: t0, end: t0.addingTimeInterval(28 * 60),
                       samples: SampleCompactor.compact(raw), stats: LiveAccumulator(), speeds: speeds, workEnd: workEnd)
}
let runStart = Date(timeIntervalSince1970: 1_800_000_000)
let run = syntheticRun(start: runStart, formBPM: 130)
let report = TrainingAnalytics.report(run)
check(abs(report.distanceKm - 4.133) < 0.01, "Strecke aus Tempo-Abschnitten (\(String(format: "%.3f", report.distanceKm)) km)")
check(report.kinetics.count == 1, "Ein Tempowechsel nach oben erkannt")
if let k = report.kinetics.first {
    check(abs(k.tauSeconds - 30) <= 12, "Anlaufzeit τ ≈ 30 s (gemessen \(Int(k.tauSeconds)) s)")
    check(k.fromKmh == 8 && k.toKmh == 10 && !k.provisional, "Tempowechsel 8 → 10 km/h, abgeschlossen")
}
if let d = report.drift {
    check(d.percent > 0.5 && d.percent < 3, "Herz-Drift klein (\(String(format: "%.1f", d.percent)) %)")
    check(d.rating == .stable && d.kmh == 10, "Drift im 10-km/h-Abschnitt als stabil bewertet")
} else {
    check(false, "Herz-Drift wurde berechnet")
}
if let r = report.recovery, let drop = r.drop60 {
    check(drop > 30 && drop < 55, "Erholungspuls nach 60 s: −\(Int(drop)) bpm")
    check(r.rating == .veryGood, "Erholung als sehr gut bewertet")
    check((r.drop120 ?? 0) > drop, "Nach 120 s weiter gefallen")
} else {
    check(false, "Erholungspuls wurde berechnet")
}
check(report.efficiency.count == 2, "Effizienz für beide Abschnitte")
if let e = report.efficiency.last {
    check(e.metersPerBeat > 1.0 && e.metersPerBeat < 1.2, "Meter pro Herzschlag bei 10 km/h plausibel (\(String(format: "%.2f", e.metersPerBeat)))")
}
check(abs(TrainingAnalytics.flatEquivalentKmh(kmh: 10, incline: 2) - 10.9) < 0.001, "Steigung 2 % ≈ 9 % mehr Aufwand (ACSM)")
let noTreadmill = LiveSession(kind: .workout, title: "x", start: runStart, end: runStart.addingTimeInterval(600), samples: run.samples, stats: LiveAccumulator())
check(!TrainingAnalytics.report(noTreadmill).hasContent, "Ohne Laufband-Daten kein erfundener Bericht")
let shortRun = TrainingAnalytics.report(samples: run.samples, segments: run.speeds!, workEnd: nil, end: runStart.addingTimeInterval(10 * 60))
check(shortRun.drift == nil, "Keine Drift-Aussage nach zu kurzer Zeit")

// Form-Check: drei frühere Läufe bei 8 km/h mit Puls ~125, heute ~130
let history = (1...3).map { syntheticRun(start: runStart.addingTimeInterval(Double(-$0) * 86400), formBPM: 124) }
if let form = TrainingAnalytics.formCheck(run, history: history) {
    check(form.previousCount == 3 && form.usualBPM != nil, "Form-Check vergleicht mit 3 früheren Läufen")
    check((form.delta ?? 0) > 4, "Heute höherer Puls beim Aufwärmen erkannt (+\(Int((form.delta ?? 0).rounded())))")
    check(form.verdict(.de).contains("höher"), "Form-Check-Hinweis nennt höheren Puls")
} else {
    check(false, "Form-Check wurde berechnet")
}
if let first = TrainingAnalytics.formCheck(run, history: []) {
    check(first.usualBPM == nil && first.verdict(.de).contains("Noch 3"), "Form-Check ohne Verlauf sagt ehrlich, was fehlt")
}

// Trainingslast
let profileM = BodyProfile(age: 30, sex: .male, weightKg: 75, heightCm: 180, restingHR: 55, maxHR: 190)
let trimpRun = TrainingAnalytics.trimp(run.samples, profile: profileM)
check(trimpRun > 20 && trimpRun < 120, "TRIMP eines 26-min-Laufs plausibel (\(Int(trimpRun)))")
let items: [(date: Date, trimp: Double)] = (0..<28).map { (runStart.addingTimeInterval(Double(-$0) * 86400), 50) }
let steadyLoad = TrainingAnalytics.load(items, now: runStart)
check(abs((steadyLoad.ratio ?? 0) - 1.0) < 0.01, "Gleichmäßige Last → Verhältnis 1,0")
let spike = TrainingAnalytics.load(items + [(runStart, 300)], now: runStart)
check((spike.ratio ?? 0) > 1.5 && spike.verdict(.de).contains("deutlich mehr"), "Plötzliche Mehrlast wird gemeldet")
check(TrainingAnalytics.load([(runStart, 50)], now: runStart).ratio == nil, "Ohne 3 Wochen Verlauf kein Verhältnis")

// Alte Sitzungen ohne neue Felder bleiben lesbar
if let encoded = try? JSONEncoder().encode(noTreadmill),
   var dict = (try? JSONSerialization.jsonObject(with: encoded)) as? [String: Any] {
    dict.removeValue(forKey: "speeds"); dict.removeValue(forKey: "workEnd")
    let data = try! JSONSerialization.data(withJSONObject: dict)
    check((try? JSONDecoder().decode(LiveSession.self, from: data)) != nil, "Alte gespeicherte Sitzungen ohne Laufband-Felder lassen sich laden")
}

// MARK: Körper: Blutwerte, Gene, Waage, Empfehlungen, Web-Sicherung (synthetische Daten)

section("Körper-Daten")
check(LabDefinition.find("lpa")?.status(70) == .high, "Lp(a) 70 mg/dl = hoch")
check(LabDefinition.find("lpa")?.status(35) == .borderline, "Lp(a) 35 mg/dl = grenzwertig")
check(LabDefinition.find("vitd")?.status(25) == .borderline && LabDefinition.find("vitd")?.status(15) == .low, "Vitamin D: 25 grenzwertig, 15 niedrig")
check(LabDefinition.find("hdl")?.status(38) == .low, "HDL 38 = niedrig")
check(LabDefinition.all.count == 23, "23 Blutwerte definiert (wie Web-App)")
let labList = [LabEntry(date: "2026-01-10", key: "ldl", value: 150), LabEntry(date: "2026-06-01", key: "ldl", value: 128)]
check(LabEntry.latest(labList)["ldl"]?.value == 128, "Neuester Blutwert gewinnt")
check(BodyFormat.parse("5,4") == 5.4 && BodyFormat.parse("abc") == nil, "Zahlen mit Komma werden gelesen")
check(BodyFormat.de(1234.5, 1) == "1.234,5", "Deutsche Zahlenformatierung")
check(BodyFormat.clock(-30) == "23:30" && BodyFormat.clock(95) == "01:35", "Uhrzeit aus Minuten relativ zu Mitternacht")

check(DNAPanel.variants.count == 29, "DNA-Panel hat 29 Varianten (wie Web-App)")
let dnaText = "# This data file generated by 23andMe\n# rsid\tchromosome\tposition\tgenotype\nrs4149056\t12\t21331549\tTC\r\nrs174537\t11\t61552680\tTT\nrs4988235\t2\t136608646\tCC\ni999\t6\t161010118\tAG\nrs6025\t1\t169519049\t--\nrs1815739\t11\t66328095\tCT\n"
if let dna = DNAPanel.parse(Data(dnaText.utf8), now: Date(timeIntervalSince1970: 0)) {
    check(dna.format == "23andMe", "23andMe-Format erkannt")
    check(dna.total == 6, "6 Datenzeilen gezählt (\(dna.total))")
    check(dna.genotypes["rs4149056"] == "TC", "Genotyp per rs-Nummer gelesen")
    check(dna.genotypes["rs10455872"] == "AG", "Genotyp per Chromosom:Position gelesen")
    check(dna.genotypes["rs6025"] == nil, "„--“ (nicht gemessen) wird verworfen")
    let findings = DNAPanel.interpret(dna.genotypes)
    let byRs = Dictionary(uniqueKeysWithValues: findings.map { ($0.variant.rs, $0) })
    check(byRs["rs4149056"]?.copies == 1 && byRs["rs4149056"]?.flag == .attention, "SLCO1B1 eine Kopie = beachten")
    check(byRs["rs4988235"]?.copies == 0, "LCT: Strang gedreht (CC → GG) = 0 Kopien")
    check(byRs["rs6025"]?.flag == .unknown, "Nicht gemessene Variante = unbekannt")
    check(byRs["rs1815739"]?.copies == 1 && byRs["rs1815739"]?.flag == .neutral, "Info-Variante bleibt neutral")
} else {
    check(false, "DNA-Testdatei konnte nicht gelesen werden")
}
check(DNAPanel.parse(Data("hallo\nwelt\n".utf8)) == nil, "Datei ohne Varianten → nil")
let palindromic = DNAVariant(rs: "rsX", chr: "1", pos: 1, gene: "X", category: "Test", ref: "A", alt: "T", evidence: .weak, kind: .info, minCopies: 1, texts: ["0", "1", "2"])
check(DNAPanel.altCopies("CG", palindromic) == nil, "Palindromische Variante mit fremden Allelen = nicht bestimmbar")
check(DNAPanel.altCopies("AT", palindromic) == 1, "Palindromische Variante direkt lesbar")

let zipData = Data(base64Encoded: "UEsDBBQAAAAIAAigjV1tq9vgkwAAAO8BAAAPAAAAQW5jZXN0cnlETkEudHh07Y5LCsMgFEXHL5A9CNmAz0/SDKUdd5QNSLREML6iQsjua0uX0GFHF849gzOYtPpS83m7G5btwZytljk6UiTruqGcqW6+hpXVprFHiL7LJThYt0w7Fdo9PKmEGiiBjdFHj98VfTMVqpnrEVCAQClRqxkWuL4vFFIBAnIOBsyHTErLCRBhRK3FeOHNXfpu+Ef+KPIFUEsDBBQAAAAIAAigjV2DFtyMAwAAAAEAAAAaAAAAX19NQUNPU1gvLl9BbmNlc3RyeUROQS50eHSrAABQSwMEFAAAAAgACKCNXfjJk38PAAAADQAAAAoAAAByZWFkbWUucGRmUw1wcdM11DNRSEvMTgUAUEsBAhQDFAAAAAgACKCNXW2r2+CTAAAA7wEAAA8AAAAAAAAAAAAAAIABAAAAAEFuY2VzdHJ5RE5BLnR4dFBLAQIUAxQAAAAIAAigjV2DFtyMAwAAAAEAAAAaAAAAAAAAAAAAAACAAcAAAABfX01BQ09TWC8uX0FuY2VzdHJ5RE5BLnR4dFBLAQIUAxQAAAAIAAigjV34yZN/DwAAAA0AAAAKAAAAAAAAAAAAAACAAfsAAAByZWFkbWUucGRmUEsFBgAAAAADAAMAvQAAADIBAAAAAA==")!
check(ZipReader.isZip(zipData), "ZIP wird erkannt")
if let entry = ZipReader.largestTextFile(zipData), let dna = DNAPanel.parse(entry.data) {
    check(entry.name == "AncestryDNA.txt", "Textdatei aus ZIP gewählt (macOS-Schatten ignoriert)")
    check(dna.format == "AncestryDNA" && dna.genotypes["rs174537"] == "TT" && dna.total == 9, "AncestryDNA aus ZIP (deflate) gelesen")
} else {
    check(false, "ZIP-Testdatei konnte nicht entpackt werden")
}
check(ZipReader.entries(Data("kein zip".utf8)).isEmpty, "Kaputte ZIP → leer statt Absturz")

let bodyEntries = [
    BodyEntry(date: "2026-05-01", weight: 70.0, waist: 80),
    BodyEntry(date: "2026-05-08", weight: 69.4),
    BodyEntry(date: "2026-05-15", weight: 68.9),
    BodyEntry(date: "2026-05-22", weight: 68.3, bodyFat: 14),
]
if let trend = BodyMath.weightTrend(bodyEntries, today: "2026-05-23") {
    check(trend.perWeek < -0.5 && trend.perWeek > -0.6, "Gewichtstrend ≈ −0,57 kg/Woche (\(BodyFormat.de(trend.perWeek, 2)))")
    check(trend.kcalPerDay < -500, "Energiebilanz aus Trend negativ")
} else {
    check(false, "Gewichtstrend fehlt")
}
check(BodyMath.weightTrend(Array(bodyEntries.prefix(2)), today: "2026-05-23") == nil, "Trend braucht ≥ 3 Messungen")
if let energy = BodyMath.energy(weightKg: 70, heightCm: 180, age: 30, sex: .male, pal: 1.5) {
    check(abs(energy.bmr - 1680) < 0.01, "Grundumsatz Mifflin-St Jeor (Mann 70 kg, 180 cm, 30 J.) = 1680 kcal")
    check(abs(energy.tdee - 2520) < 0.01, "Gesamtbedarf × 1,5 = 2520 kcal")
} else {
    check(false, "Energiebedarf fehlt")
}
check(abs((BodyMath.bmi(weightKg: 64, heightCm: 180) ?? 0) - 19.75) < 0.01, "BMI 64 kg / 180 cm = 19,75")

let insightInputs = BodyInsightInputs(
    labs: ["lpa": LabEntry(date: "2026-06-01", key: "lpa", value: 70), "ldl": LabEntry(date: "2026-06-01", key: "ldl", value: 130), "tsh": LabEntry(date: "2026-06-01", key: "tsh", value: 3.0)],
    dna: DNAPanel.interpret(["rs4149056": "TC", "rs174537": "TT"]),
    body: [BodyEntry(date: "2026-06-01", weight: 62)],
    heightCm: 180,
    sleepOnsetMedian: 130,
    sleepConsistency: 60,
    loadRatio: 1.6
)
let recs = BodyInsights.recommendations(insightInputs)
check(recs.first?.priority == 1, "Wichtigste Empfehlung hat Priorität 1")
check(recs.contains { $0.title.hasPrefix("Lp(a) erhöht") }, "Lp(a)-Empfehlung erscheint")
check(recs.contains { $0.title.hasPrefix("Nicht weiter abnehmen") }, "Niedriger BMI → nicht weiter abnehmen")
check(recs.contains { $0.title.hasPrefix("Schlafrhythmus") && $0.title.contains("02:10") }, "Später Schlafrhythmus erkannt")
check(recs.contains { $0.title.hasPrefix("Belastung steigt") }, "Schneller Belastungsanstieg erkannt")
check(recs.contains { $0.kind == .genes && $0.title.contains("SLCO1B1") }, "Gen-Hinweis SLCO1B1")
check(recs.contains { $0.title == "Beim nächsten Bluttest mitmessen" }, "Fehlende Blutwerte werden vorgeschlagen")
let questions = BodyInsights.doctorQuestions(insightInputs)
check(questions.contains { $0.hasPrefix("Lp(a) 70,0") } && questions.contains { $0.hasPrefix("TSH 3,00") }, "Arztfragen zu Lp(a) und TSH")
check(BodyInsights.recommendations(BodyInsightInputs()).isEmpty, "Ohne Daten keine Empfehlungen")

let backupJSON = """
{"_app":"Henda","vc.settings":{"age":35,"sex":"male","heightCm":178,"weightKg":70,"pal":1.7,"claudeKey":"(entfernt)"},
 "vc.health.labs":[{"id":"l1","date":"2026-03-02","key":"ldl","value":131},{"id":"l2","date":"2026-03-02","key":"unbekannt","value":1},{"id":"l3","date":"2026-03-02","key":"crp","value":1}],
 "vc.health.body":[{"id":"b1","date":"2026-03-05","weight":70.2,"waist":79},{"id":"b2","date":"2026-03-06"}],
 "vc.health.dna":{"format":"23andMe","total":600000,"importedAt":1767225600000,"genotypes":{"rs4149056":"tc"}},
 "vc.health.data":{"days":{"2026-03-01":{},"2026-03-02":{}}},
 "vc.notes":"Fragen notiert"}
"""
do {
    let content = try WebBackup.parse(Data(backupJSON.utf8))
    check(content.labs.count == 2, "Web-Sicherung: 2 gültige Blutwerte (unbekannter Schlüssel verworfen)")
    check(content.labs.contains { $0.key == "crp" && $0.value == 1 }, "Blutwert 1 wird nicht als Ja/Nein verworfen")
    check(content.body.count == 1 && content.body[0].waist == 79, "Web-Sicherung: leere Körpermessung verworfen")
    check(content.dna?.genotypes["rs4149056"] == "TC" && content.dna?.total == 600000, "Web-Sicherung: Gen-Varianten übernommen")
    check(content.pal == 1.7 && content.age == 35 && content.sex == .male && content.heightCm == 178, "Web-Sicherung: Profil gelesen")
    check(content.whoopDays == 2 && content.notes == "Fragen notiert", "Web-Sicherung: WHOOP-Tage gezählt, Notizen gelesen")

    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("henda-selftest-\(UUID().uuidString)")
    let bodyStore = BodyStore(directory: tmp)
    let first = bodyStore.merge(content)
    check(first.labsAdded == 2 && first.bodyAdded == 1 && first.dnaImported && first.notesImported, "Erstes Einlesen übernimmt alles")
    let second = bodyStore.merge(content)
    check(second.isEmpty, "Zweites Einlesen legt nichts doppelt an")
    let reloaded = BodyStore(directory: tmp)
    check(reloaded.file == bodyStore.file, "body.json wird gespeichert und wieder geladen")
    let roundTrip = try WebBackup.parse(WebBackup.export(reloaded.file))
    check(roundTrip.labs.count == 2 && roundTrip.body.count == 1 && roundTrip.dna?.genotypes == reloaded.file.dna?.genotypes && roundTrip.notes == "Fragen notiert", "Export im Web-Format lässt sich wieder einlesen")
    try? FileManager.default.removeItem(at: tmp)
} catch {
    check(false, "Web-Sicherung nicht lesbar: \(error)")
}
check((try? WebBackup.parse(Data("{}".utf8))) == nil, "Leere Datei wird abgewiesen")
check((try? WebBackup.parse(Data("kein json".utf8))) == nil, "Kein JSON wird abgewiesen")

section("Körper-Import erkennen")
if case .dna(let d) = BodyImport.parse(zipData) { check(d.genotypes["rs4149056"] == "TC", "ZIP → DNA erkannt") } else { check(false, "ZIP → DNA erkannt") }
if case .dna = BodyImport.parse(Data(dnaText.utf8)) { check(true, "Text → DNA erkannt") } else { check(false, "Text → DNA erkannt") }
if case .backup(let b) = BodyImport.parse(Data(("\u{FEFF}" + backupJSON).utf8)) { check(b.labs.count == 2, "JSON (mit BOM) → Sicherung erkannt") } else { check(false, "JSON (mit BOM) → Sicherung erkannt") }
if case .failure = BodyImport.parse(Data("hallo".utf8)) { check(true, "Unbekannte Datei → verständlicher Fehler") } else { check(false, "Unbekannte Datei → verständlicher Fehler") }
if case .failure = BodyImport.parse(Data()) { check(true, "Leere Datei → Fehler") } else { check(false, "Leere Datei → Fehler") }

// MARK: Henda 0.4 – Schlafwert, Herz, DNA-Plan, Training, Ernährung, Wetter, Gemini (nur synthetische Daten)

section("Schlafwert (Bevel-Stil)")
let swWake = "2026-11-10"
let swPrev = DayKey.addDays(swWake, -1)
let swMidnight = DayKey.date(from: swWake)!
let swBed = swMidnight.addingTimeInterval(-3600) // 23:00
func swAt(_ minutesAfterBed: Double) -> Date { swBed.addingTimeInterval(minutesAfterBed * 60) }
let swStages = [
    StageSpan(stage: .awake, start: swAt(0), end: swAt(8)),
    StageSpan(stage: .light, start: swAt(8), end: swAt(120)),
    StageSpan(stage: .deep, start: swAt(120), end: swAt(210)),
    StageSpan(stage: .light, start: swAt(210), end: swAt(300)),
    StageSpan(stage: .rem, start: swAt(300), end: swAt(400)),
    StageSpan(stage: .light, start: swAt(400), end: swAt(480)),
]
var swPrevRecord = DayRecord(date: swPrev)
var swWakeRecord = DayRecord(date: swWake)
let swDayStart = DayKey.date(from: swPrev)!.addingTimeInterval(9 * 3600)
swPrevRecord.hrSamples = (0..<780).map { HRSample(t: swDayStart.addingTimeInterval(Double($0) * 60), bpm: 70) } // 09–22 Uhr
let swSleepSamples = (8..<480).map { HRSample(t: swAt(Double($0)), bpm: 55) }
swPrevRecord.hrSamples += swSleepSamples.filter { $0.t < swMidnight }
swWakeRecord.hrSamples = swSleepSamples.filter { $0.t >= swMidnight }
swWakeRecord.sleepSessions = [SleepSession(id: "sw", start: swBed, end: swAt(480), minutesAsleep: 472, minutesAwake: 8, stages: swStages)]
let swAnalyses = SleepEngine.analyze(days: [swPrev: swPrevRecord, swWake: swWakeRecord])
if let swAnalysis = swAnalyses[swWake],
   let sw = SleepScoreEngine.compute(analysis: swAnalysis, session: swWakeRecord.mainSleep, nightRecords: [swPrevRecord, swWakeRecord]) {
    check(sw.score >= 1 && sw.score <= 100, "Schlafwert liegt in 1–100 (\(sw.score))")
    check(sw.components.contains { $0.key == "duration" } && sw.components.contains { $0.key == "rem" } && sw.components.contains { $0.key == "deep" }, "Komponenten Dauer, REM, Tiefschlaf vorhanden")
    check(abs((sw.hrDipPercent ?? 0) - 21.4) < 0.5, "Puls-Abfall (70 → 55) ≈ 21 % (\(sw.hrDipPercent ?? -1))")
    check(sw.components.first { $0.key == "dip" }?.rating == .excellent, "Abfall über 15 % gilt als ausgezeichnet")
    check(sw.latencyMinutes.map { abs($0 - 8) < 0.01 } == true && sw.latencyClass == .fast, "Einschlafzeit 8 min → Schnell")
    check(sw.sleepHRAverage.map { abs($0 - 55) < 0.01 } == true && sw.sleepHRMin == 55, "Schlafpuls aus den Samples beider Tage")
    let swEN = SleepScoreEngine.compute(analysis: swAnalysis, session: swWakeRecord.mainSleep, nightRecords: [swPrevRecord, swWakeRecord], language: .en)
    check(swEN?.score == sw.score && swEN?.components.first?.title == "Duration", "Englisch ändert nur Texte")
} else {
    check(false, "Schlafwert wird berechnet")
}
let swNoHR = SleepScoreEngine.compute(analysis: swAnalyses[swWake]!, session: swWakeRecord.mainSleep, nightRecords: [])
check(swNoHR != nil && swNoHR?.hrDipPercent == nil && !(swNoHR?.components.contains { $0.key == "dip" } ?? true), "Ohne Puls-Samples kein erfundener Abfall")
check(SleepScoreEngine.compute(analysis: swAnalyses[swPrev]!, session: nil, nightRecords: []) == nil, "Nacht ohne Schlaf → kein Schlafwert")

section("Apple-Watch-Tage zusammenführen")
var googleDay = DayRecord(date: swWake)
googleDay.restingHR = 58; googleDay.steps = 9000; googleDay.hrvRmssd = 60
var appleDay = DayRecord(date: swWake)
appleDay.hrvRmssd = 48; appleDay.hrvIsSDNN = true; appleDay.walkingHR = 96
appleDay.ecgs = [ECGRecord(id: "e1", date: swMidnight, classification: .sinusRhythm, averageHR: 64)]
let mergedDay = googleDay.merging(apple: appleDay)
check(mergedDay.hrvRmssd == 48 && mergedDay.hrvIsSDNN == true, "Apple-HRV ersetzt und ist als SDNN markiert")
check(mergedDay.restingHR == 58 && mergedDay.steps == 9000, "Fehlende Apple-Felder lassen alte Werte stehen")
check(mergedDay.walkingHR == 96 && mergedDay.ecgs?.count == 1 && mergedDay.source == "apple", "Gehpuls, EKG und Quelle übernommen")
if let encoded = try? JSONEncoder().encode(mergedDay), let decoded = try? JSONDecoder().decode(DayRecord.self, from: encoded) {
    check(decoded.ecgs?.first?.classification == .sinusRhythm && decoded.walkingHR == 96, "Neue Felder überstehen JSON")
} else {
    check(false, "Neue Felder überstehen JSON")
}
let oldJSON = Data(#"{"date":"2026-01-01","sleepSessions":[],"workouts":[],"hrSamples":[]}"#.utf8)
check((try? JSONDecoder().decode(DayRecord.self, from: oldJSON))?.ecgs == nil, "Alte days.json ohne neue Felder bleibt lesbar")
let sdnnHistory: [DayRecord] = (0..<20).map { i in
    var r = DayRecord(date: DayKey.addDays("2026-10-01", i)); r.hrvRmssd = 80; r.restingHR = 55; return r
}
var sdnnToday = DayRecord(date: "2026-10-21"); sdnnToday.hrvRmssd = 45; sdnnToday.hrvIsSDNN = true; sdnnToday.restingHR = 55
var rmssdToday = sdnnToday; rmssdToday.hrvIsSDNN = nil
let sdnnRecovery = RecoveryEngine.compute(dateKey: "2026-10-21", today: sdnnToday, history: sdnnHistory, sleepPerformance: nil)
let rmssdRecovery = RecoveryEngine.compute(dateKey: "2026-10-21", today: rmssdToday, history: sdnnHistory, sleepPerformance: nil)
check(sdnnRecovery?.components.first { $0.key == "hrv" }?.score01 == 0.5, "SDNN-Tag wird nicht gegen RMSSD-Basis gerechnet (neutral)")
check((rmssdRecovery?.score ?? 100) < (sdnnRecovery?.score ?? 0), "Gleicher RMSSD-Wert unter der Basis senkt die Recovery")

section("Herz-Cockpit")
let heartNow = DayKey.date(from: "2026-11-30")!.addingTimeInterval(12 * 3600)
var heartRecords: [DayRecord] = []
for i in 0..<60 {
    var r = DayRecord(date: DayKey.addDays("2026-10-02", i))
    r.restingHR = i >= 53 ? 62 : 56
    r.walkingHR = 98
    r.hrRecovery1Min = 18
    r.vo2max = 41
    r.hrvRmssd = 50
    r.hrvIsSDNN = true
    r.source = "apple"
    heartRecords.append(r)
}
heartRecords[59].ecgs = [ECGRecord(id: "af", date: heartNow.addingTimeInterval(-86400), classification: .atrialFibrillation)]
heartRecords[58].heartEvents = [HeartEvent(kind: .irregularRhythm, date: heartNow.addingTimeInterval(-2 * 86400))]
var heartGenes = GeneProfile()
heartGenes.lpaVariant = true
let heartReport = HeartEngine.report(HeartInputs(
    records: heartRecords, nightDips: ["2026-11-29": 8, "2026-11-30": 7], age: 35, sex: .male,
    labs: ["ldl": LabEntry(date: "2026-11-01", key: "ldl", value: 130)], genes: heartGenes,
    latestBP: (sys: 134, dia: 82), now: heartNow))
let hm = Dictionary(uniqueKeysWithValues: heartReport.metrics.map { ($0.key, $0) })
check(hm["rhr"]?.value.map { abs($0 - 62) < 0.01 } == true, "Ruhepuls = Mittel der letzten 7 Tage")
check(hm["rhr"]?.detail.contains("über deiner Basis") == true, "Ruhepuls-Anstieg gegen eigene Basis erkannt")
check(hm["walk"] != nil && hm["hrr"]?.rating == .fair, "Gehpuls und Pulserholung (18 → okay) aus der Apple Watch")
check(hm["vo2"]?.rating == .good || hm["vo2"]?.rating == .fair, "VO₂max gegen Altersnorm bewertet")
check(hm["dip"]?.rating == .fair && hm["hrv"]?.title == "HRV (SDNN)", "Nacht-Abfall 7–8 % = okay; HRV als SDNN beschriftet")
check(hm["bp"]?.valueText == "134/82" && hm["bp"]?.rating == .fair, "Blutdruck 134/82 → okay")
check(heartReport.alerts.count == 2 && heartReport.alerts[0].contains("Vorhofflimmern"), "EKG-Vorhofflimmern und Rhythmus-Meldung als Hinweis")
check(heartReport.levers.first?.id == "ldl" && heartReport.levers.first?.text.contains("Lp(a)") == true, "LDL-Hebel zuerst, mit Lp(a)-Begründung aus den Genen")
check(heartReport.levers.contains { $0.id == "dip" } && heartReport.levers.contains { $0.id == "hrr" } && heartReport.levers.contains { $0.id == "bp" }, "Hebel für Abfall, Pulserholung, Blutdruck")
check(heartReport.hasWatchData, "Apple-Watch-Daten erkannt")
let emptyHeart = HeartEngine.report(HeartInputs(records: [], age: 35, sex: .unspecified, now: heartNow))
check(emptyHeart.metrics.count == 2 && emptyHeart.alerts.isEmpty && !emptyHeart.hasWatchData, "Ohne Daten keine erfundenen Werte")
check(emptyHeart.levers.contains { $0.id == "vo2" && $0.title == "VO₂max messen" } && emptyHeart.levers.contains { $0.id == "bp" && $0.title == "Blutdruck eintragen" }, "Ohne Daten: messen statt bewerten")

section("DNA-Plan")
func syntheticFindings(_ gts: [String: String]) -> [DNAFinding] { DNAPanel.interpret(gts) }
let slowCaffeine = GeneProfile.from(syntheticFindings(["rs762551": "CC", "rs1815739": "TT", "rs4988235": "GG", "rs174537": "TT",
                                                        "rs1801133": "AA", "rs10455872": "AG", "rs4149056": "TC", "rs4244285": "GA",
                                                        "rs6025": "CC", "rs1799963": "GG", "rs671": "GG"]))
check(slowCaffeine.hasData && slowCaffeine.caffeine == .slow && slowCaffeine.caffeineHoursBeforeBed == 11, "CYP1A2 CC → langsamer Koffeinabbau, 11 h Abstand")
check(slowCaffeine.actn3 == .xx && slowCaffeine.lactose == .maybeIntolerant && slowCaffeine.omega3Conversion == 2, "ACTN3 XX, Laktose fraglich, FADS1 2 Kopien")
check(slowCaffeine.mthfrTT && slowCaffeine.lpaVariant == true && slowCaffeine.heartGeneRisk && !slowCaffeine.thrombophilia && !slowCaffeine.alcoholFlush, "MTHFR TT, Lp(a)-Variante, keine Thrombophilie")
let fastCaffeine = GeneProfile.from(syntheticFindings(["rs762551": "AA"]))
check(fastCaffeine.caffeine == .fast && fastCaffeine.caffeineHoursBeforeBed == 8, "CYP1A2 AA → schnell, 8 h")
check(!GeneProfile.from(syntheticFindings([:])).hasData, "Ohne DNA-Datei kein Profil")
let geneActions = DNAPlan.actions(slowCaffeine)
check(!geneActions.isEmpty && Set(geneActions.map(\.id)).count == geneActions.count, "DNA-Aktionen ohne doppelte IDs (\(geneActions.count))")
check(geneActions.contains { $0.area == .sleep } && geneActions.contains { $0.area == .training } && geneActions.contains { $0.area == .heart } && geneActions.contains { $0.area == .meds }, "Aktionen für Schlaf, Training, Herz, Medikamente")
check(DNAPlan.actions(GeneProfile()).isEmpty || DNAPlan.actions(GeneProfile()).allSatisfy { $0.evidence != .strong }, "Leeres Profil erzeugt keine starken Gen-Aussagen")
let labChecks = GeneLabMatch.checks(slowCaffeine, labs: ["lpa": LabEntry(date: "2026-11-01", key: "lpa", value: 70)])
check(labChecks.contains { $0.labKey == "lpa" && $0.measured?.value == 70 }, "Gen ↔ Blutwert: Lp(a) gemessen und zugeordnet")
check(labChecks.contains { $0.labKey == "homocystein" && $0.measured == nil && $0.worthMeasuring }, "MTHFR TT → Homocystein messen lohnt")
check(labChecks.allSatisfy { LabDefinition.find($0.labKey) != nil }, "Alle Gen-Labor-Schlüssel sind bekannte Blutwerte")
let clopi = PharmacoCheck.check("Clopidogrel", profile: slowCaffeine)
check(clopi.first?.severity == .avoid || clopi.first?.severity == .adjust, "CYP2C19*2 → Clopidogrel-Hinweis")
check(PharmacoCheck.check("simva", profile: slowCaffeine).contains { $0.genes.contains("SLCO1B1") }, "SLCO1B1 → Simvastatin-Hinweis (Teilsuche)")
check(PharmacoCheck.check("Clopidogrel", profile: fastCaffeine).allSatisfy { $0.severity == .info }, "Ohne Variante nur Info")
check(LabDefinition.find("homocystein")?.status(16) == .high && LabDefinition.find("tsat")?.status(30) == .ok && LabDefinition.find("omega3")?.status(5) == .borderline, "Neue Blutwerte: Homocystein, Transferrinsättigung, Omega-3-Index")

section("Selbst-Experimente")
var expEntries: [String: JournalEntry] = [:]
var expValues: [String: Double] = [:]
for i in 0..<24 {
    let day = DayKey.addDays("2026-09-01", i)
    let late = i % 2 == 0
    expEntries[day] = JournalEntry(date: day, factors: late ? [.lateCaffeine, .screenBeforeBed] : [.screenBeforeBed])
    expValues[DayKey.addDays(day, 1)] = late ? 60 + Double(i % 3) : 85 + Double(i % 3)
}
if let caffeineExp = ExperimentEngine.library.first(where: { $0.factor == .lateCaffeine }) {
    let r = ExperimentEngine.evaluate(caffeineExp, entries: expEntries, values: expValues)
    check(r.withDays == 12 && r.withoutDays == 12, "Tage mit/ohne gezählt (12/12)")
    check(r.verdict == .worse, "Spätes Koffein → weniger Tiefschlaf erkannt")
    let few = ExperimentEngine.evaluate(caffeineExp, entries: expEntries.filter { $0.key < "2026-09-05" }, values: expValues)
    if case .needMore = few.verdict { check(true, "Zu wenige Tage → noch kein Urteil") } else { check(false, "Zu wenige Tage → noch kein Urteil") }
} else {
    check(false, "Koffein-Experiment in der Bibliothek")
}
if let dairyExp = ExperimentEngine.library.first(where: { $0.factor == .dairy }) {
    var dEntries: [String: JournalEntry] = [:]
    for i in 0..<20 {
        let day = DayKey.addDays("2026-09-01", i)
        dEntries[day] = JournalEntry(date: day, factors: i % 2 == 0 ? [.dairy, .bloating] : [.exercised])
    }
    let r = ExperimentEngine.evaluate(dairyExp, entries: dEntries, values: [:])
    check(r.verdict == .worse && r.withMean == 100 && r.withoutMean == 0, "Milch → Blähbauch am selben Tag erkannt")
} else {
    check(false, "Milch-Experiment in der Bibliothek")
}
check(Set(ExperimentEngine.library.map(\.id)).count == ExperimentEngine.library.count, "Experiment-IDs eindeutig")

section("Trainingsplan")
let monday = "2026-11-30" // Montag
let basePlan = TrainingPlanner.week(PlanInputs(goal: .health, daysPerWeek: 4, todayKey: monday, recoveryScore: 70, maxHR: 190))
check(basePlan.count == 7 && basePlan.first?.dateKey == monday && basePlan.last?.kind == .rest, "Woche Mo–So, Sonntag frei")
check(basePlan.filter { $0.kind.isStrength }.count == 2 && basePlan.contains { $0.kind == .intervals }, "Gesundheit 4×: 2× Kraft + Intervalle")
check(basePlan.first { $0.kind == .zone2 }?.hrRange == 114...133, "Zone 2 = 60–70 % von 190")
let redPlan = TrainingPlanner.week(PlanInputs(goal: .health, daysPerWeek: 4, todayKey: "2026-12-05", recoveryScore: 20, maxHR: 190))
check(redPlan.first { $0.dateKey == "2026-12-05" }?.kind == .zone2 && redPlan.first { $0.dateKey == "2026-12-05" }?.adjusted == true, "Rote Recovery tauscht heutige Intervalle gegen locker")
let redStrength = TrainingPlanner.week(PlanInputs(goal: .health, daysPerWeek: 4, todayKey: monday, recoveryScore: 20, maxHR: 190))
check(redStrength.first?.kind == .mobility, "Rote Recovery tauscht Kraft gegen Beweglichkeit")
var riskGenes = GeneProfile(); riskGenes.lpaVariant = true
let endurance3 = TrainingPlanner.week(PlanInputs(goal: .strength, daysPerWeek: 3, todayKey: monday, maxHR: 190, genes: riskGenes))
check(endurance3.map(\.kind) == TrainingPlanner.week(PlanInputs(goal: .strength, daysPerWeek: 3, todayKey: monday, maxHR: 190, genes: riskGenes)).map(\.kind), "Plan ist deterministisch")
let leanPlan = TrainingPlanner.week(PlanInputs(goal: .endurance, daysPerWeek: 3, todayKey: monday, bmi: 19, maxHR: 190))
check(leanPlan.filter { $0.kind.isStrength }.count >= 1, "BMI unter 20 → mindestens ein Krafttag auch im Ausdauerplan")
var xxGenes = GeneProfile(); xxGenes.actn3 = .xx
let xxPlan = TrainingPlanner.week(PlanInputs(goal: .health, daysPerWeek: 6, todayKey: monday, maxHR: 190, genes: xxGenes))
let xxOK = (0..<6).allSatisfy { i in !(xxPlan[i].kind.isStrength && xxPlan[i + 1].kind.isHard) }
check(xxOK, "ACTN3 XX: kein harter Tag direkt nach Kraft")
if let r4 = CardioRoutine.find("norwegian-4x4") {
    let total = r4.steps.reduce(0) { $0 + $1.seconds }
    check(total == r4.totalSeconds && total > 30 * 60, "4×4-Routine dauert über 30 min")
    check(r4.position(at: 0)?.index == 0 && r4.position(at: total) == nil, "Routine-Position am Anfang und Ende")
    check(r4.steps.filter { $0.kind == .work }.count == 4, "Vier harte Intervalle")
} else {
    check(false, "4×4-Routine vorhanden")
}
check(Set(CardioRoutine.library.map(\.id)).count == CardioRoutine.library.count, "Routine-IDs eindeutig")
let squat = StrengthDefaults.routines[0].exercises[0]
let squatSession = StrengthSession(date: heartNow, routineID: StrengthDefaults.routines[0].id, routineName: "A",
                                   exercises: [ExerciseLog(exerciseID: squat.id, name: squat.name, sets: Array(repeating: SetLog(weight: 60, reps: squat.reps), count: squat.sets))])
check(StrengthCoach.suggestion(for: squat, sessions: [squatSession])?.weight == 60 + squat.increment, "Alle Sätze geschafft → Gewicht steigern")
let missed = StrengthSession(date: heartNow, routineID: "x", routineName: "A",
                             exercises: [ExerciseLog(exerciseID: squat.id, name: squat.name, sets: [SetLog(weight: 60, reps: max(1, squat.reps - 3))])])
check(StrengthCoach.suggestion(for: squat, sessions: [missed])?.weight == 60, "Wiederholungen verfehlt → Gewicht halten")
check(StrengthCoach.suggestion(for: squat, sessions: []) == nil, "Ohne Verlauf kein erfundener Vorschlag")
check(squatSession.volume == 60 * Double(squat.reps * squat.sets), "Volumen = Gewicht × Wiederholungen")

section("Ernährung")
let oats = NutritionMath.presets.first { $0.id == "p-oats" }!
let oatsEntry = oats.entry(grams: 60, date: monday, time: heartNow)
check(abs(oatsEntry.kcal - 223.2) < 0.01 && abs(oatsEntry.fiber! - 6) < 0.01, "60 g Hafer = 223 kcal, 6 g Ballaststoffe")
let dayTotals = NutritionMath.totals([oatsEntry, NutritionMath.presets.first { $0.id == "p-egg" }!.entry(grams: 120, date: monday, time: heartNow)])
check(abs(dayTotals.protein - (8.1 + 15.6)) < 0.01, "Protein summiert")
let energy = BodyMath.energy(weightKg: 60, heightCm: 178, age: 30, sex: .male, pal: 1.55)!
let leanTargets = NutritionMath.targets(energy: energy, bmi: 18.9)
check(leanTargets.kcal == energy.gain && NutritionMath.targets(energy: energy, bmi: 23).kcal == energy.tdee, "BMI unter 20 → Ziel über Erhaltung")
let fishEntries = [NutritionMath.presets.first { $0.id == "p-salmon" }!.entry(grams: 125, date: DayKey.addDays(monday, -2), time: heartNow),
                   NutritionMath.presets.first { $0.id == "p-salmon" }!.entry(grams: 125, date: DayKey.addDays(monday, -10), time: heartNow)]
check(NutritionMath.fishMeals(fishEntries, today: monday) == 1, "Fisch der letzten 7 Tage gezählt")
let lateCoffee = FoodEntry(date: monday, time: DayKey.date(from: monday)!.addingTimeInterval(16 * 3600), name: "Kaffee", kcal: 4, protein: 0, carbs: 0, fat: 0, tags: [.caffeine])
check(GeneFoodHints.hints(for: lateCoffee, profile: slowCaffeine, caffeineCutoff: 12 * 60, fishThisWeek: 0).first?.contains("CYP1A2") == true, "Kaffee nach Koffein-Stopp → Gen-Hinweis")
check(GeneFoodHints.hints(for: lateCoffee, profile: slowCaffeine, caffeineCutoff: 17 * 60, fishThisWeek: 0).isEmpty, "Kaffee vor dem Stopp → kein Hinweis")
let offJSON = #"{"status":1,"product":{"code":"4000000000001","product_name":"Testjoghurt","brands":"Testmarke, Zweitmarke","serving_quantity":"150","categories_tags":["en:dairies","en:yogurts"],"nutriments":{"energy-kcal_100g":62,"proteins_100g":"10,5","carbohydrates_100g":4,"fat_100g":0.2,"sugars_100g":4}}}"#
if let p = OpenFoodFacts.parseProduct(Data(offJSON.utf8)) {
    check(p.name == "Testjoghurt" && p.brand == "Testmarke" && p.kcal100 == 62 && p.protein100 == 10.5 && p.servingGrams == 150, "Open Food Facts: Produkt gelesen (Komma-Zahl, Marke, Portion)")
    check(p.tags == [.dairy], "Kategorie → Milch-Tag")
} else {
    check(false, "Open Food Facts: Produkt gelesen")
}
let offKJ = #"{"products":[{"code":"1","product_name":"Nur kJ","nutriments":{"energy_100g":418.4}},{"code":"2","product_name":"","nutriments":{"energy-kcal_100g":1}},{"code":"3","product_name":"Zucker","nutriments":{"energy-kcal_100g":400,"sugars_100g":100}}]}"#
let offList = OpenFoodFacts.parseSearch(Data(offKJ.utf8))
check(offList.count == 2 && abs(offList[0].kcal100 - 100) < 0.01 && offList[1].tags.contains(.sugar), "Suche: kJ umgerechnet, leere Namen verworfen, Zucker erkannt")
check(OpenFoodFacts.productURL(barcode: "12") == nil && OpenFoodFacts.productURL(barcode: "4000 0000 00001")?.absoluteString.contains("4000000000001") == true, "Barcode-URL nur mit genug Ziffern")

section("Wetter (Open-Meteo)")
let meteoJSON = #"{"utc_offset_seconds":3600,"current":{"temperature_2m":29.5,"apparent_temperature":31,"relative_humidity_2m":40,"wind_speed_10m":8,"uv_index":7,"weather_code":61,"is_day":1},"hourly":{"time":["2026-07-01T06:00","2026-07-01T07:00","2026-07-01T13:00"],"temperature_2m":[16,18,31],"apparent_temperature":[16,18,33],"precipitation_probability":[0,10,40],"uv_index":[0.5,1,8],"weather_code":[0,1,61],"is_day":[1,1,1]},"daily":{"time":["2026-07-01"],"temperature_2m_max":[32],"temperature_2m_min":[15],"weather_code":[61],"uv_index_max":[8],"precipitation_probability_max":[60],"sunrise":["2026-07-01T05:10"],"sunset":["2026-07-01T21:30"]}}"#
let meteoPlace = WeatherPlace(name: "Teststadt", latitude: 50, longitude: 8)
if let report = OpenMeteo.parseForecast(Data(meteoJSON.utf8), place: meteoPlace) {
    check(report.temperature == 29.5 && report.hours.count == 3 && report.days.count == 1, "Vorhersage gelesen (3 Stunden, 1 Tag)")
    let expected = ISO8601DateFormatter().date(from: "2026-07-01T05:00:00Z")
    check(report.hours.first?.time == expected, "Ortszeit mit utc_offset_seconds korrekt umgerechnet")
    var withAir = report
    withAir.air = OpenMeteo.parseAir(Data(#"{"current":{"european_aqi":75,"pm2_5":20,"grass_pollen":80,"birch_pollen":null}}"#.utf8))
    check(withAir.air?.maxPollen == 80 && withAir.air?.birchPollen == nil, "Luft und Pollen gelesen, null bleibt leer")
    let tips = WeatherCoach.advice(withAir, vitDLow: true, vitDGene: false, plannedHard: true)
    let ids = Set(tips.map(\.id))
    check(ids.isSuperset(of: ["heat", "vitd", "uv", "air", "pollen", "wet"]), "Hitze, Vitamin-D-Sonne, UV, Luft, Pollen, Nässe erkannt (\(ids.sorted().joined(separator: ",")))")
    let quiet = WeatherCoach.advice(withAir, vitDLow: false, vitDGene: false, plannedHard: false)
    check(!quiet.contains { $0.id == "vitd" || $0.id == "wet" }, "Ohne Vitamin-D-Bedarf und ohne harte Einheit keine solchen Tipps")
    let morning = DayKey.date(from: "2026-07-01")!
    let calNow = Calendar.current.date(bySettingHour: 0, minute: 30, second: 0, of: morning)!
    let best = WeatherCoach.bestTrainingHour(report, now: calNow)
    check(best == nil || best!.temperature < 25, "Bestes Trainingsfenster meidet die Mittagshitze")
} else {
    check(false, "Vorhersage gelesen")
}
check(OpenMeteo.parseForecast(Data("{}".utf8), place: meteoPlace) == nil, "Kaputte Antwort → nil")
let geo = OpenMeteo.parseGeocode(Data(#"{"results":[{"name":"Teststadt","latitude":50.1,"longitude":8.6,"country":"Deutschland","admin1":"Hessen"}]}"#.utf8))
check(geo.first?.name == "Teststadt, Hessen" && geo.first?.country == "Deutschland", "Ortssuche gelesen")

section("Erfolge")
let streakDays: Set<String> = ["2026-11-25", "2026-11-26", "2026-11-27", "2026-11-29", "2026-11-30"]
let st = Achievements.streak(streakDays, today: "2026-11-30")
check(st.current == 2 && st.best == 3, "Serie: aktuell 2, beste 3")
check(Achievements.streak(["2026-11-29"], today: "2026-11-30").current == 1, "Heute noch offen → Serie bis gestern zählt")
check(Achievements.streak([], today: "2026-11-30").best == 0, "Leere Serie")
let badges = Achievements.badges(AchievementInputs(today: "2026-11-30", intervalSessions: 8, hasDNA: true))
check(badges.first { $0.id == "vo2" }?.unlocked == true && badges.first { $0.id == "dna" }?.unlocked == true && badges.first { $0.id == "ecg" }?.unlocked == false, "Abzeichen freigeschaltet bzw. offen")
check(badges.allSatisfy { $0.progress >= 0 && $0.progress <= 1 }, "Fortschritt in 0–1")

section("Gemini-Coach")
let gemBody = GeminiClient.requestBody(system: "SYS", messages: [CoachMessage(role: .user, text: "Hallo"), CoachMessage(role: .assistant, text: "Hi"), CoachMessage(role: .user, text: "Frage")])
let gemContents = gemBody["contents"] as? [[String: Any]] ?? []
check(gemContents.map { $0["role"] as? String } == ["user", "model", "user"], "Rollen user/model")
check(((gemBody["systemInstruction"] as? [String: Any])?["parts"] as? [[String: Any]])?.first?["text"] as? String == "SYS", "Systemanweisung gesetzt")
let gemOK = jsonDict(#"{"candidates":[{"content":{"parts":[{"text":"Denke…","thought":true},{"text":"Antwort "},{"text":"fertig"}]},"finishReason":"STOP"}]}"#)
check((try? GeminiClient.text(from: gemOK)) == "Antwort fertig", "Antworttext ohne Denk-Teile")
do {
    _ = try GeminiClient.text(from: jsonDict(#"{"promptFeedback":{"blockReason":"SAFETY"}}"#))
    check(false, "Blockierte Anfrage → refused")
} catch let error as CoachError {
    check(error == .refused, "Blockierte Anfrage → refused")
} catch {
    check(false, "Blockierte Anfrage → refused")
}
check((try? GeminiClient.text(from: jsonDict(#"{"candidates":[]}"#))) == nil, "Leere Antwort → Fehler")
let gemModels = GeminiClient.models(from: Data(#"{"models":[{"name":"models/gemini-2.5-flash","supportedGenerationMethods":["generateContent","countTokens"]},{"name":"models/text-embedding-004","supportedGenerationMethods":["embedContent"]},{"name":"models/gemini-2.5-pro","supportedGenerationMethods":["generateContent"]}]}"#.utf8))
check(gemModels == ["gemini-2.5-flash", "gemini-2.5-pro"], "Modellliste nur Text-Modelle")

section("Apple Health: Schlaf bündeln")
let asmBase = DayKey.date(from: "2026-03-10")!
func asmAt(_ h: Double) -> Date { asmBase.addingTimeInterval(h * 3600) }
let asmSpans: [StageSpan] = [
    StageSpan(stage: .light, start: asmAt(-1.5), end: asmAt(1)),
    StageSpan(stage: .deep, start: asmAt(1), end: asmAt(2)),
    StageSpan(stage: .awake, start: asmAt(2), end: asmAt(2 + 10.0 / 60)),
    StageSpan(stage: .rem, start: asmAt(2 + 10.0 / 60), end: asmAt(3)),
    StageSpan(stage: .light, start: asmAt(3.5), end: asmAt(6.5)),          // 30 min Lücke → gleiche Nacht
    StageSpan(stage: .light, start: asmAt(4), end: asmAt(5)),              // zweite Quelle, liegt komplett innen
    StageSpan(stage: .light, start: asmAt(14), end: asmAt(14.5)),          // Nickerchen
    StageSpan(stage: .light, start: asmAt(18), end: asmAt(18 + 5.0 / 60)), // zu kurz
]
let asmSessions = SleepSessionBuilder.sessions(asmSpans)
check(asmSessions.count == 2, "Nacht + Nickerchen erkannt, 5-min-Schnipsel verworfen")
let asmMain = asmSessions.first { $0.isMainSleep }
check(asmMain?.start == asmAt(-1.5) && asmMain?.end == asmAt(6.5), "Hauptschlaf 22:30–06:30 trotz Lücke")
check(abs((asmMain?.minutesAsleep ?? 0) - 440) < 0.01, "Doppelte Quelle nicht doppelt gezählt (440 min Schlaf)")
check(abs((asmMain?.minutesAwake ?? 0) - 10) < 0.01, "Wachphase 10 min")
check(asmSessions.contains { !$0.isMainSleep && abs($0.minutesAsleep - 30) < 0.01 }, "Nickerchen ist kein Hauptschlaf")
check(asmSessions.allSatisfy { $0.id.hasPrefix("apple-") }, "Apple-Sessions eindeutig benannt")
check(SleepSessionBuilder.nightKey(for: asmAt(3), sessions: asmSessions) == "2026-03-10", "Nachtwert 03:00 → Aufwachtag")
check(SleepSessionBuilder.nightKey(for: asmAt(12), sessions: asmSessions) == nil, "Messung am Mittag ist kein Nachtwert")
check(SleepSessionBuilder.nightKey(for: asmAt(21.5), sessions: asmSessions) == "2026-03-11", "Abendmessung zählt zur nächsten Nacht")

section("Coach-Prompt: Auswertungen, Gene, SDNN")
var gpf = CoachFacts()
gpf.hrv = 45
gpf.hrvIsSDNN = true
gpf.insights = ["Schlafwert letzte Nacht 81 %"]
gpf.personal = ["Lp(a) 50 nmol/l (Beispiel)"]
let gpPrompt = CoachPrompt.system(gpf)
check(gpPrompt.contains("WEITERE AUSWERTUNGEN") && gpPrompt.contains("Schlafwert letzte Nacht 81 %"), "Auswertungen im Prompt")
check(gpPrompt.contains("GENE UND BLUTWERTE") && gpPrompt.contains("Lp(a) 50"), "Freigegebene Gene/Blutwerte im Prompt")
check(gpPrompt.contains("SDNN"), "Apple-HRV als SDNN gekennzeichnet")
let gpEmpty = CoachPrompt.system(CoachFacts())
check(!gpEmpty.contains("GENE UND BLUTWERTE") && !gpEmpty.contains("WEITERE AUSWERTUNGEN"), "Ohne Daten keine leeren Abschnitte")

section("Demo: Apple-Watch-Werte")
let demoWatch = demoDays.values.filter { $0.walkingHR != nil }.count
check(demoWatch == 120, "Demo hat Gehpuls an allen Tagen")
check(demoDays.values.contains { ($0.night?.hrv.count ?? 0) >= 3 }, "Demo hat Nacht-HRV-Reihen")
check(demoDays.values.flatMap { $0.ecgs ?? [] }.count == 2, "Demo hat 2 EKGs")
check(demoDays.values.allSatisfy { $0.hrvIsSDNN != true }, "Demo-HRV bleibt RMSSD (Recovery unverändert)")
let demoDeepShares = demoDays.values.compactMap { r -> Double? in
    guard let m = r.mainSleep, m.minutesAsleep > 0 else { return nil }
    return (m.stageMinutes[.deep] ?? 0) / m.minutesAsleep * 100
}
let demoDeepMean = Stats.mean(demoDeepShares)
print(String(format: "    (Demo: Tiefschlaf im Mittel %.1f %%, Nächte ohne Tiefschlaf: %d)", demoDeepMean, demoDeepShares.filter { $0 == 0 }.count))
check(demoDeepMean > 8 && demoDeepMean < 30, "Demo-Nächte haben plausiblen Tiefschlaf-Anteil")

// MARK: Pulsoid (Apple Watch live, synthetische Antworten)

section("Pulsoid")
let pState = Pulsoid.newState()
check(pState.hasPrefix("app.") && pState.count > 20, "state hat App-Präfix und genug Zufall")
check(pState != Pulsoid.newState(), "state ist zufällig")
if let pURL = Pulsoid.authorizeURL(state: "app.abc") {
    let a = pURL.absoluteString
    check(a.hasPrefix("https://pulsoid.net/oauth2/authorize?"), "Anmelde-URL zeigt auf Pulsoid")
    check(a.contains("response_type=token"), "Implicit Grant (Token im Fragment)")
    check(a.contains("client_id=4bf9ae53-4fc5-411e-97a9-9fafc4c4e5bc"), "Öffentliche Client-ID")
    check(a.contains("scope=data%3Aheart_rate%3Aread"), "Nur Puls-Berechtigung")
    let items = URLComponents(url: pURL, resolvingAgainstBaseURL: false)?.queryItems ?? []
    check(items.first { $0.name == "redirect_uri" }?.value == "https://mxxcxl.github.io/henda/", "Weiterleitung über die Web-App")
    check(items.first { $0.name == "state" }?.value == "app.abc", "state wird mitgeschickt")
    check(items.first { $0.name == "response_mode" } == nil, "Normale Anmeldung springt zurück")
} else {
    check(false, "Pulsoid-Anmelde-URL konnte nicht gebaut werden")
}
check(Pulsoid.authorizeURL(state: "copy", showToken: true)?.absoluteString.contains("response_mode=web_page") == true, "Token-Anzeige-Modus für den Ausweg")
let pOK = URL(string: "henda://pulsoid#access_token=tok_123-abc.X&token_type=bearer&expires_in=3600&scope=data%3Aheart_rate%3Aread&state=app.abc")!
check(Pulsoid.parseRedirect(pOK) == .token("tok_123-abc.X", state: "app.abc", expiresIn: 3600), "Token aus dem Fragment gelesen")
if case .success(let ans) = Pulsoid.accept(pOK, expectedState: "app.abc") {
    check(ans.token == "tok_123-abc.X" && ans.expiresIn == 3600, "Antwort mit passendem state angenommen")
} else {
    check(false, "Antwort mit passendem state angenommen")
}
if case .failure(let e) = Pulsoid.accept(pOK, expectedState: "app.andere") {
    check(e == .stateMismatch, "Fremder state wird abgelehnt")
} else {
    check(false, "Fremder state wird abgelehnt")
}
if case .failure(let e) = Pulsoid.accept(pOK, expectedState: "") {
    check(e == .stateMismatch, "Ohne erwarteten state nichts übernehmen")
} else {
    check(false, "Ohne erwarteten state nichts übernehmen")
}
let pDenied = URL(string: "henda://pulsoid#error=access_denied&error_description=User%20denied&state=app.abc")!
if case .failure(let e) = Pulsoid.accept(pDenied, expectedState: "app.abc") {
    check(e == .denied("User denied"), "Ablehnung wird erkannt")
} else {
    check(false, "Ablehnung wird erkannt")
}
check(Pulsoid.parseRedirect(URL(string: "henda://pulsoid?error=access_denied&state=app.x")!) == .failure("access_denied", state: "app.x"), "Fehler auch in der Abfrage")
check(Pulsoid.parseRedirect(URL(string: "henda://live")!) == nil, "Andere Links sind keine Pulsoid-Antwort")
check(Pulsoid.parseRedirect(URL(string: "henda://pulsoid#access_token=&state=app.x")!) == nil, "Leerer Token zählt nicht")
check(Pulsoid.parseMessage(#"{"measured_at":1700000000000,"data":{"heart_rate":72}}"#) == Pulsoid.Reading(bpm: 72, measuredAt: Date(timeIntervalSince1970: 1_700_000_000)), "Echtzeit-Nachricht gelesen")
check(Pulsoid.parseMessage(#"{"data":{"heart_rate":131.6}}"#)?.bpm == 132, "Kommazahl wird gerundet, Zeit optional")
check(Pulsoid.parseMessage(#"{"data":{"heart_rate":0}}"#) == nil, "Puls 0 wird verworfen")
check(Pulsoid.parseMessage(#"{"data":{"heart_rate":300}}"#) == nil, "Unmöglicher Puls wird verworfen")
check(Pulsoid.parseMessage("kein json") == nil, "Kaputte Nachricht wird verworfen")
check(Pulsoid.parseMessage(#"{"data":{}}"#) == nil, "Nachricht ohne Puls wird verworfen")
check(Pulsoid.cleanToken("  Bearer abc-123 ") == "abc-123", "Bearer-Präfix und Leerzeichen entfernt")
check(Pulsoid.cleanToken("https://x.y/#access_token=tok.9_Z&state=1") == "tok.9_Z", "Token aus kopierter URL")
check(Pulsoid.realtimeURL(token: "tok 1")?.absoluteString == "wss://dev.pulsoid.net/api/v1/data/real_time?access_token=tok1", "WebSocket-Adresse mit Token")
check(Pulsoid.realtimeURL(token: "   ") == nil, "Ohne Token keine Verbindung")

// MARK: Henda 0.5

runTests05()
runPeriodSummaryTests()
runOriginTests()
runGeneReportTests()
runTests06()

// MARK: Ergebnis

section("Web-Health-Sync: Standardformat und Verschlüsselung")
do {
    let key = try DriveHealthBridge.derive(password:"henda-testpasswort",salt:"aGVuZGEtdGVzdHNhbHQxNg==")
    check(key.raw.base64EncodedString() == "VZsO6A2BoicUTBSbATx/0nugFseO7LPwoizyUcPuFLs=", "PBKDF2 stimmt mit WebCrypto überein")
    let env: [String:Any] = ["format":"henda-sync","version":1,"encrypted":true,"kdf":["salt":key.salt,"iterations":310000],"cipher":["iv":"aGVuZGEtaXYtMTJi"],"ciphertext":"VWQhziTra9I9t2SQcHN1MO5SfbmOwNdU6spEi7Xv1ExZiYdp6TN1nbA7tnLQm205GI8lNaz8dDJWHDfW9mWn4wMGyT07YaWEMPUnSs02lvGXKqAUVaGhBjRxLmZwAPxtJfCcdeO9"]
    let opened = try DriveHealthBridge.open(env,key:key)
    check(opened["schema"] as? Int == 1, "Web-Datei mit CryptoKit gelesen")
    let profile = PersonProfile(id:"synthetic-health",name:"Synthetisches Testprofil")
    var day = DayRecord(date:"2026-01-02");day.restingHR=59;day.hrvRmssd=42;day.hrvIsSDNN=true;day.steps=4321;day.source="apple"
    let start = ISO8601DateFormatter().date(from:"2026-01-01T22:00:00Z")!, end = start.addingTimeInterval(8*3600)
    day.sleepSessions=[SleepSession(id:"test-night",start:start,end:end,minutesAsleep:470,minutesAwake:10,stages:[StageSpan(stage:.light,start:start,end:end)])]
    day.hrSamples=[HRSample(t:start,bpm:58),HRSample(t:end,bpm:62)]
    let bundle = ProfileBundle(profile:profile,labs:[],days:[day])
    let doc: [String:Any] = ["schema":1,"collections":["apple.health":[profile.id:["v":["bundle":try JSONSerialization.jsonObject(with:bundle.encoded())],"t":["bundle":12345]]]]]
    let encoded = try DriveHealthBridge.envelope(doc,key:key,device:"synthetic-ios")
    let roundtrip = try DriveHealthBridge.open(JSONSerialization.jsonObject(with:encoded) as! [String:Any],key:key)
    check(roundtrip["collections"] != nil, "App-Health-Daten verschlüsselt zurückgelesen")
    if let output = ProcessInfo.processInfo.environment["HENDA_BRIDGE_TEST_FIXTURE"] { try encoded.write(to:URL(fileURLWithPath:output)) }
} catch { check(false,"Web-Health-Sync: \(error)") }

runComplaintTests()

print("")
if failures.isEmpty {
    print("ALLE TESTS BESTANDEN ✅")
    exit(0)
} else {
    print("\(failures.count) TEST(S) FEHLGESCHLAGEN ❌")
    for failure in failures {
        print("  – \(failure)")
    }
    exit(1)
}
