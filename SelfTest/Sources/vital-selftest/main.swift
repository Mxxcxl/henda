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
check(LabDefinition.all.count == 13, "13 Blutwerte definiert (wie Web-App)")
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

// MARK: Apple Watch / Apple Health

section("Apple Health: alte Daten bleiben lesbar")
do {
    let legacy = #"{"date":"2026-01-02","hrvRmssd":55,"restingHR":52,"sleepSessions":[],"workouts":[],"hrSamples":[]}"#
    let decoded = try JSONDecoder().decode(DayRecord.self, from: Data(legacy.utf8))
    check(decoded.hrvSdnn == nil && decoded.ecgs == nil && decoded.heartEvents == nil, "DayRecord ohne neue Felder wird gelesen")
    var withHeart = decoded
    withHeart.ecgs = [ECGRecord(id: "x", date: Date(timeIntervalSince1970: 1_700_000_000), classification: .sinusRhythm, averageHR: 70)]
    withHeart.heartEvents = [HeartEvent(id: "e", kind: .irregularRhythm, start: Date(), end: Date())]
    let roundTrip = try JSONDecoder().decode(DayRecord.self, from: JSONEncoder().encode(withHeart))
    check(roundTrip.ecgs?.first?.classification == .sinusRhythm && roundTrip.heartEvents?.first?.kind == .irregularRhythm, "EKG und Herz-Mitteilung überstehen Speichern/Laden")
} catch {
    check(false, "DayRecord-Decoding: \(error)")
}

section("Apple Health: Schlaf aus Schlafphasen")
do {
    let base = DayKey.date(from: "2026-03-10")!.addingTimeInterval(-2 * 3600) // 22:00 Vortag
    func seg(_ v: AppleSleepSegment.Value, _ fromMin: Double, _ toMin: Double) -> AppleSleepSegment {
        AppleSleepSegment(value: v, start: base.addingTimeInterval(fromMin * 60), end: base.addingTimeInterval(toMin * 60))
    }
    let segments = [
        seg(.inBed, -10, 500),
        seg(.core, 0, 90), seg(.deep, 90, 150), seg(.rem, 150, 200), seg(.awake, 200, 210), seg(.core, 210, 480),
        // Nickerchen am Nachmittag (> 1 h Abstand)
        seg(.core, 1000, 1030),
        // Mini-Abschnitt < 15 min wird verworfen
        seg(.core, 1300, 1310),
    ]
    let sessions = AppleHealthMerge.sleepSessions(from: segments)
    check(sessions.count == 2, "Zwei Sessions (Nacht + Nickerchen), Mini-Abschnitt verworfen")
    let night = sessions.first { $0.isMainSleep }
    check(night.map { abs($0.minutesAsleep - 470) < 0.01 } ?? false, "Schlafminuten ohne Wachphase und ohne Im-Bett (470)")
    check(night.map { abs($0.minutesAwake - 10) < 0.01 } ?? false, "Wachminuten (10)")
    check(night.map { abs($0.minutes(in: .deep) - 60) < 0.01 } ?? false, "Tiefschlaf 60 min")
    check(night.map { abs($0.minutes(in: .rem) - 50) < 0.01 } ?? false, "REM 50 min")
    let byDay = AppleHealthMerge.sessionsByWakeDay(sessions)
    check(byDay["2026-03-10"]?.filter(\.isMainSleep).count == 1, "Pro Aufwachtag genau ein Hauptschlaf")
}

section("Apple Health: Nachtwerte")
do {
    let key = "2026-03-10"
    let midnight = DayKey.date(from: key)!
    let sleep = SleepSession(id: "s", start: midnight.addingTimeInterval(-3600), end: midnight.addingTimeInterval(6 * 3600), minutesAsleep: 400, minutesAwake: 20)
    let values = [
        TimedValue(start: midnight.addingTimeInterval(3600), value: 40),
        TimedValue(start: midnight.addingTimeInterval(4 * 3600), value: 60),
        TimedValue(start: midnight.addingTimeInterval(14 * 3600), value: 20), // tagsüber, zählt nicht
    ]
    check(AppleHealthMerge.nightlyMean(values, dayKey: key, mainSleep: sleep) == 50, "SDNN-Nachtmittel nur aus dem Schlaf")
    check(AppleHealthMerge.nightlyMin(values, dayKey: key, mainSleep: sleep) == 40, "Nacht-Minimum")
    check(AppleHealthMerge.nightlyMean([], dayKey: key, mainSleep: sleep) == nil, "Ohne Werte nil statt 0")
    check(AppleHealthMerge.nightlyMean(values, dayKey: key, mainSleep: nil) == 50, "Ohne Schlaf: Nachtfenster 18–12 Uhr")
}

section("Apple Health: Zusammenführen je Modus")
do {
    var apple = AppleHealthDay(date: "2026-03-10")
    apple.restingHR = 50
    apple.hrvSdnn = 42
    apple.steps = 9000
    apple.wristTemp = 35.7
    apple.ecgs = [ECGRecord(id: "a", date: Date(), classification: .atrialFibrillation)]

    var fitbit = DayRecord(date: "2026-03-10")
    fitbit.restingHR = 55
    fitbit.hrvRmssd = 60
    fitbit.bodyTemp = 33.9

    var g = fitbit
    AppleHealthMerge.merge(apple, into: &g, mode: .google)
    check(g.restingHR == 55 && g.steps == nil && g.hrvSdnn == 42 && g.ecgs?.count == 1, "Modus Fitbit: nur Herz-Extras von Apple")

    var c = fitbit
    AppleHealthMerge.merge(apple, into: &c, mode: .combined)
    check(c.restingHR == 55 && c.steps == 9000 && c.bodyTemp == 33.9, "Modus kombiniert: Apple füllt nur Lücken, Temperatur bleibt Fitbit")

    var a = fitbit
    AppleHealthMerge.merge(apple, into: &a, mode: .appleHealth)
    check(a.restingHR == 50 && a.steps == 9000 && a.bodyTemp == 35.7 && a.hrvRmssd == 60, "Modus Apple zuerst: Apple überschreibt, RMSSD bleibt getrennt")
}

section("HRV: RMSSD und SDNN werden nie gemischt")
do {
    var history: [DayRecord] = []
    for i in 0..<10 {
        var r = DayRecord(date: DayKey.addDays("2026-03-01", i))
        r.hrvSdnn = 40 + Double(i % 3)
        r.restingHR = 55
        history.append(r)
    }
    var today = DayRecord(date: "2026-03-11")
    today.hrvSdnn = 41
    today.restingHR = 55
    let rec = RecoveryEngine.compute(dateKey: today.date, today: today, history: history, sleepPerformance: 80)
    check(rec?.hrvKind == .sdnn, "Nur Apple-Daten → Recovery nutzt SDNN")
    check(rec?.hrvBaseline != nil, "SDNN-Baseline aus SDNN-Historie")
    check(rec?.components.contains { $0.label == "HRV (SDNN)" } ?? false, "Komponente heißt „HRV (SDNN)“")

    var mixed = today
    mixed.hrvRmssd = 70
    let rec2 = RecoveryEngine.compute(dateKey: mixed.date, today: mixed, history: history, sleepPerformance: 80)
    check(rec2?.hrvKind == .rmssd && rec2?.hrvBaseline == nil, "RMSSD heute + nur SDNN-Historie → keine falsche Baseline")
    check(HRVKind.preferred(for: history) == .sdnn, "Verlauf ohne RMSSD → SDNN")
}

section("Herz-Übersicht und Hinweise")
do {
    var days: [String: DayRecord] = [:]
    let end = "2026-03-30"
    for i in 0..<30 {
        let key = DayKey.addDays(end, -i)
        var r = DayRecord(date: key)
        r.restingHR = i < 7 ? 62 : 55
        r.hrvSdnn = 45
        days[key] = r
    }
    let d = DayKey.date(from: end)!
    days[end]?.ecgs = [
        ECGRecord(id: "1", date: d, classification: .atrialFibrillation),
        ECGRecord(id: "2", date: d.addingTimeInterval(60), classification: .inconclusivePoorReading),
    ]
    days[DayKey.addDays(end, -3)]?.heartEvents = [HeartEvent(id: "i", kind: .irregularRhythm, start: d, end: d)]
    days[DayKey.addDays(end, -40)] = { var r = DayRecord(date: DayKey.addDays(end, -40)); r.ecgs = [ECGRecord(id: "alt", date: d, classification: .atrialFibrillation)]; return r }()

    let o = HeartInsights.overview(records: days, endKey: end, days: 30)
    check(o.ecgs.count == 2 && o.afibECGCount == 1 && o.inconclusiveECGCount == 1, "EKGs im Fenster gezählt, alte ignoriert")
    check(o.eventCount(.irregularRhythm) == 1, "Rhythmus-Mitteilung gezählt")
    check(o.restingHRChange.map { abs($0 - 7) < 0.01 } ?? false, "Ruhepuls-Anstieg Woche zu Woche (+7)")
    let notes = HeartInsights.notes(o, language: .de)
    check(notes.filter(\.important).count >= 2, "AFib-EKG und Rhythmus-Mitteilung sind „wichtig“")
    check(notes.contains { $0.text.contains("Ruhepuls diese Woche") }, "Hinweis auf gestiegenen Ruhepuls")
    check(HeartInsights.coachSummary(o)?.contains("Vorhofflimmern 1") ?? false, "Coach-Zusammenfassung enthält EKG-Einstufung")
    check(HeartInsights.coachSummary(HeartOverview(days: 30)) == nil, "Ohne Apple-Daten keine Coach-Zeile")
}

section("Demo: Herzdaten vorhanden, Fitbit-Werte unverändert")
do {
    let demo = DemoData.generate(daysBack: 60, seed: 42)
    check(demo.values.contains { !($0.ecgs ?? []).isEmpty }, "Demo hat EKGs")
    check(demo.values.allSatisfy { $0.hrvRmssd == nil || $0.hrvSdnn != nil }, "Demo hat SDNN neben RMSSD")
    let rec = RecoveryEngine.compute(dateKey: "x", today: demo[DayKey.today()]!, history: [], sleepPerformance: nil)
    check(rec?.hrvKind == .rmssd, "Mit Fitbit-RMSSD bleibt Recovery bei RMSSD")
}

// MARK: Ergebnis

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
