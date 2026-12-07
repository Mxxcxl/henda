import Foundation

// MARK: - HRV aus RR-Intervallen

/// HRV-Kennzahlen aus Schlag-zu-Schlag-Intervallen (nur mit Geräten, die
/// RR-Intervalle senden, z. B. Brustgurte – nicht mit dem Fitbit Air).
public enum HRVMath {
    /// Plausibler RR-Bereich (≈ 30–200 bpm).
    public static let validRange: ClosedRange<Double> = 300...2000

    /// Artefaktfilter: verwirft RR außerhalb des plausiblen Bereichs und Sprünge
    /// über 20 % zum vorherigen gültigen Intervall (Malik-Kriterium).
    public static func clean(_ rr: [Double], previous: Double? = nil) -> [Double] {
        var last = previous
        var rejectedInRow = 0
        var result: [Double] = []
        for value in rr where validRange.contains(value) {
            if let reference = last, abs(value - reference) / reference > 0.2 {
                rejectedInRow += 1
                // Drei Ausreißer in Folge = echte Frequenzänderung → neuer Bezug.
                if rejectedInRow >= 3 {
                    last = value
                    rejectedInRow = 0
                }
                continue
            }
            rejectedInRow = 0
            result.append(value)
            last = value
        }
        return result
    }

    /// RMSSD in ms (Root Mean Square of Successive Differences); nil unter 8 Intervallen.
    public static func rmssd(_ rr: [Double]) -> Double? {
        guard rr.count >= 8 else { return nil }
        var sum = 0.0
        for i in 1..<rr.count {
            let d = rr[i] - rr[i - 1]
            sum += d * d
        }
        return sqrt(sum / Double(rr.count - 1))
    }

    /// SDNN in ms (Standardabweichung der Intervalle); nil unter 8 Intervallen.
    public static func sdnn(_ rr: [Double]) -> Double? {
        guard rr.count >= 8 else { return nil }
        return Stats.standardDeviation(rr)
    }
}

// MARK: - Körperprofil, Zonen, Energie

public struct BodyProfile: Sendable, Equatable {
    public var age: Int
    public var sex: BiologicalSex
    public var weightKg: Double
    public var heightCm: Double
    public var restingHR: Double
    public var maxHR: Double

    public init(age: Int, sex: BiologicalSex, weightKg: Double, heightCm: Double, restingHR: Double, maxHR: Double) {
        self.age = age
        self.sex = sex
        self.weightKg = weightKg
        self.heightCm = heightCm
        self.restingHR = restingHR
        self.maxHR = maxHR
    }

    /// Herzfrequenz-Reserve (Karvonen); mindestens 20 bpm, damit nichts durch 0 teilt.
    public var heartRateReserve: Double {
        max(20, maxHR - restingHR)
    }
}

public enum HeartZones {
    /// Anteil der Herzfrequenz-Reserve (0 = Ruhepuls, 1 = Maxpuls).
    public static func fraction(bpm: Double, profile: BodyProfile) -> Double {
        (bpm - profile.restingHR) / profile.heartRateReserve
    }

    /// Zone 0–5 wie in der StrainEngine; nil = unterhalb (Ruhe/Alltag).
    public static func zone(bpm: Double, profile: BodyProfile) -> Int? {
        StrainEngine.zoneIndex(for: fraction(bpm: bpm, profile: profile))
    }

    /// Pulsbereich einer Zone in bpm.
    public static func bpmRange(zone: Int, profile: BodyProfile) -> ClosedRange<Double> {
        let bounds = StrainEngine.zoneLowerBounds
        let lower = profile.restingHR + bounds[zone] * profile.heartRateReserve
        let upperFraction = zone + 1 < bounds.count ? bounds[zone + 1] : 1.0
        let upper = profile.restingHR + upperFraction * profile.heartRateReserve
        return lower...max(lower, upper)
    }

    public static func label(zone: Int?, _ lang: PulseLanguage) -> String {
        guard let zone else { return lang == .de ? "Ruhe" : "Rest" }
        let de = ["Sehr leicht", "Leicht", "Moderat", "Fordernd", "Hart", "Maximal"]
        let en = ["Very light", "Light", "Moderate", "Demanding", "Hard", "Max"]
        let list = lang == .de ? de : en
        return list[min(max(zone, 0), list.count - 1)]
    }
}

public enum EnergyMath {
    /// Grundumsatz in kcal/Tag (Mifflin-St Jeor).
    public static func basalKcalPerDay(_ p: BodyProfile) -> Double {
        let base = 10 * p.weightKg + 6.25 * p.heightCm - 5 * Double(p.age)
        switch p.sex {
        case .male: return base + 5
        case .female: return base - 161
        case .unspecified: return base - 78
        }
    }

    /// Energieumsatz in kcal/min aus dem Puls (Keytel et al. 2005, ohne VO₂max).
    /// Die Formel gilt für Belastung; in Ruhe liefert sie Unsinn, daher wird
    /// mindestens der Grundumsatz angesetzt. Ergebnis ist eine Schätzung.
    public static func kcalPerMinute(bpm: Double, profile p: BodyProfile) -> Double {
        let age = Double(p.age)
        let male = (-55.0969 + 0.6309 * bpm + 0.1988 * p.weightKg + 0.2017 * age) / 4.184
        let female = (-20.4022 + 0.4472 * bpm - 0.1263 * p.weightKg + 0.074 * age) / 4.184
        let active: Double
        switch p.sex {
        case .male: active = male
        case .female: active = female
        case .unspecified: active = (male + female) / 2
        }
        let basal = basalKcalPerDay(p) / 1440
        return max(basal, active)
    }
}

// MARK: - Laufende Live-Auswertung

/// Summiert eine Live-Aufzeichnung Probe für Probe: Zonenzeit, Belastung
/// (gleiche Gewichte wie die Tages-Strain), Kalorien, Durchschnitt/Spitze.
public struct LiveAccumulator: Sendable, Codable, Equatable {
    public private(set) var start: Date?
    public private(set) var lastSample: Date?
    public private(set) var sampleCount = 0
    public private(set) var sumBPM = 0.0
    public private(set) var peakBPM = 0.0
    public private(set) var minBPM = 0.0
    /// Sekunden je Zone 0–5.
    public private(set) var zoneSeconds: [Double] = Array(repeating: 0, count: StrainEngine.zoneWeights.count)
    public private(set) var restSeconds = 0.0
    /// Gewichtete Zonenminuten (Rohlast, wie StrainEngine.accumulate).
    public private(set) var rawLoad = 0.0
    public private(set) var kcal = 0.0

    /// Lücken über diesem Wert (z. B. Verbindungsabbruch) werden nicht aufintegriert.
    public static let maxGapSeconds = 10.0

    public init() {}

    public mutating func add(bpm: Double, at t: Date, profile: BodyProfile) {
        var dt = 1.0
        if let last = lastSample {
            let gap = t.timeIntervalSince(last)
            guard gap > 0 else { return } // doppelter oder rückwärts laufender Zeitstempel
            dt = gap > Self.maxGapSeconds ? 1.0 : gap
        } else {
            start = t
            minBPM = bpm
        }
        lastSample = t
        sampleCount += 1
        sumBPM += bpm
        peakBPM = max(peakBPM, bpm)
        minBPM = min(minBPM, bpm)
        kcal += EnergyMath.kcalPerMinute(bpm: bpm, profile: profile) * dt / 60

        if let zone = HeartZones.zone(bpm: bpm, profile: profile) {
            zoneSeconds[zone] += dt
            rawLoad += StrainEngine.zoneWeights[zone] * dt / 60
        } else {
            restSeconds += dt
        }
    }

    public var averageBPM: Double? {
        sampleCount > 0 ? sumBPM / Double(sampleCount) : nil
    }

    /// Erfasste Zeit (Summe der integrierten Intervalle) in Sekunden.
    public var trackedSeconds: Double {
        restSeconds + zoneSeconds.reduce(0, +)
    }

    public var strain: Double {
        StrainEngine.strain(fromRaw: rawLoad)
    }

    public var zoneMinutes: [Double] {
        zoneSeconds.map { $0 / 60 }
    }
}

// MARK: - Live-Stress

public struct TimedBPM: Sendable, Equatable {
    public var t: Date
    public var bpm: Double

    public init(t: Date, bpm: Double) {
        self.t = t
        self.bpm = bpm
    }
}

/// Schätzt den momentanen Stress (0–3) aus dem Live-Puls: Median der letzten
/// zwei Minuten über dem Ruhepuls, verglichen mit deinem typischen ruhigen
/// Wachzustand. Bewegung (laut iPhone-Bewegungssensor oder Puls ab Zone
/// „Moderat“) wird nicht als Stress gewertet.
public struct LiveStressEstimator: Sendable {
    public enum Reading: Sendable, Equatable {
        /// Noch zu wenig Daten im Fenster.
        case measuring(secondsLeft: Int)
        /// Bewegung erkannt – kein Stresswert.
        case moving
        case value(Double)
    }

    public var windowSeconds: Double = 120
    public var minimumSeconds: Double = 60
    public private(set) var samples: [TimedBPM] = []

    public init() {}

    public mutating func add(bpm: Double, at t: Date) {
        samples.append(TimedBPM(t: t, bpm: bpm))
        let cutoff = t.addingTimeInterval(-windowSeconds)
        if let firstValid = samples.firstIndex(where: { $0.t >= cutoff }), firstValid > 0 {
            samples.removeFirst(firstValid)
        }
    }

    public mutating func reset() {
        samples.removeAll()
    }

    public func reading(now: Date, profile: BodyProfile, reference: StressReference, moving: Bool) -> Reading {
        guard let first = samples.first else {
            return .measuring(secondsLeft: Int(minimumSeconds))
        }
        let span = now.timeIntervalSince(first.t)
        guard span >= minimumSeconds else {
            return .measuring(secondsLeft: max(1, Int(minimumSeconds - span)))
        }
        guard let median = Stats.percentile(samples.map(\.bpm), 0.5) else {
            return .measuring(secondsLeft: Int(minimumSeconds))
        }
        if moving || StressMonitor.isActivity(bpm: median, profile: profile) {
            return .moving
        }
        return .value(StressScale.value(elevation: median - profile.restingHR, reference: reference))
    }
}
