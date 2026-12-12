import Foundation

// MARK: - Laufband-Tempo

/// Ab `start` gilt dieses Laufband-Tempo (km/h) und diese Steigung (%).
/// Tempo 0 = Stillstand (z. B. Erholungsmessung nach dem Training).
public struct SpeedSegment: Codable, Sendable, Equatable, Hashable {
    public var start: Date
    public var kmh: Double
    public var incline: Double

    public init(start: Date, kmh: Double, incline: Double = 0) {
        self.start = start
        self.kmh = kmh
        self.incline = incline
    }
}

/// Herz-Analysen fürs Training. Alles rein rechnend aus dem Pulsverlauf
/// (5-Sekunden-Mittel) und den eingetragenen Laufband-Tempi. Keine Diagnose:
/// Die Werte zeigen Tendenzen, die man mit sich selbst vergleicht.
public enum TrainingAnalytics {
    // MARK: Bausteine

    /// Abschnitt mit konstantem Tempo und konstanter Steigung.
    public struct Block: Sendable, Equatable {
        public var start: Date
        public var end: Date
        public var kmh: Double
        public var incline: Double

        public var seconds: Double { max(0, end.timeIntervalSince(start)) }
        public var flatKmh: Double { TrainingAnalytics.flatEquivalentKmh(kmh: kmh, incline: incline) }
    }

    /// Tempo-Abschnitte bis `end`; Stillstand (≤ 0,5 km/h) wird ausgelassen.
    public static func blocks(_ segments: [SpeedSegment], until end: Date) -> [Block] {
        let sorted = segments.sorted { $0.start < $1.start }
        var out: [Block] = []
        for (i, s) in sorted.enumerated() where s.start < end {
            let stop = i + 1 < sorted.count ? min(sorted[i + 1].start, end) : end
            guard stop > s.start, s.kmh > 0.5 else { continue }
            out.append(Block(start: s.start, end: stop, kmh: s.kmh, incline: s.incline))
        }
        return out
    }

    /// Gleichwertiges Flachtempo nach der ACSM-Laufformel
    /// (VO₂ = 0,2·v + 0,9·v·Steigung + 3,5): v · (1 + 4,5 · Steigung).
    public static func flatEquivalentKmh(kmh: Double, incline: Double) -> Double {
        kmh * (1 + 4.5 * max(0, incline) / 100)
    }

    /// Mittel der Pulswerte mit a ≤ t < b; nil, wenn weniger als `minCount` Werte.
    static func mean(_ samples: [HRSample], from a: Date, to b: Date, minCount: Int = 1) -> Double? {
        let values = samples.filter { $0.t >= a && $0.t < b }.map(\.bpm)
        guard values.count >= minCount else { return nil }
        return Stats.mean(values)
    }

    // MARK: Herz-Drift (kardiale Drift / Entkopplung)

    public enum DriftRating: String, Sendable {
        case stable, moderate, high

        public func label(_ lang: PulseLanguage) -> String {
            switch (self, lang) {
            case (.stable, .de): return "stabil"
            case (.stable, .en): return "stable"
            case (.moderate, .de): return "deutliche Drift"
            case (.moderate, .en): return "noticeable drift"
            case (.high, .de): return "starke Drift"
            case (.high, .en): return "strong drift"
            }
        }
    }

    public struct Drift: Sendable, Equatable {
        public var firstHalfBPM: Double
        public var secondHalfBPM: Double
        /// Anstieg der zweiten gegenüber der ersten Hälfte in Prozent.
        public var percent: Double
        /// Ausgewertete Minuten (ohne Einschwingphase).
        public var minutes: Double
        public var kmh: Double
        public var incline: Double

        /// Unter 5 % gilt nach gängiger Trainingspraxis (Friel) als aerob stabil.
        public var rating: DriftRating {
            percent < 5 ? .stable : (percent < 10 ? .moderate : .high)
        }
    }

    /// Drift in einem Abschnitt: die ersten `settleSeconds` (Einschwingen des
    /// Pulses) bleiben außen vor, der Rest wird halbiert und verglichen.
    public static func drift(_ samples: [HRSample], block: Block, settleSeconds: Double = 300, minAnalyzedSeconds: Double = 480) -> Drift? {
        let from = block.start.addingTimeInterval(settleSeconds)
        let analyzed = block.end.timeIntervalSince(from)
        guard analyzed >= minAnalyzedSeconds else { return nil }
        let mid = from.addingTimeInterval(analyzed / 2)
        let minCount = max(6, Int(analyzed / 2 / 5 * 0.5)) // mind. halbe Abdeckung bei 5-s-Werten
        guard let a = mean(samples, from: from, to: mid, minCount: minCount),
              let b = mean(samples, from: mid, to: block.end, minCount: minCount),
              a > 0 else { return nil }
        return Drift(firstHalfBPM: a, secondHalfBPM: b, percent: (b / a - 1) * 100, minutes: analyzed / 60, kmh: block.kmh, incline: block.incline)
    }

    /// Drift im längsten auswertbaren Abschnitt.
    public static func bestDrift(_ samples: [HRSample], segments: [SpeedSegment], end: Date) -> Drift? {
        blocks(segments, until: end)
            .sorted { $0.seconds > $1.seconds }
            .lazy
            .compactMap { drift(samples, block: $0) }
            .first
    }

    // MARK: Anlaufzeit (Puls-Kinetik)

    public struct Kinetics: Sendable, Equatable {
        public var at: Date
        public var fromKmh: Double
        public var toKmh: Double
        public var baseBPM: Double
        public var steadyBPM: Double
        /// Sekunden, bis 63 % des Pulsanstiegs erreicht sind (Zeitkonstante τ).
        public var tauSeconds: Double
        /// true, solange der neue Abschnitt noch kurz ist (Wert kann sich ändern).
        public var provisional: Bool
    }

    /// Wie schnell der Puls nach einem schnelleren Tempo nachzieht. Ein
    /// trainiertes Herz-Kreislauf-System passt sich schneller an (kleineres τ).
    public static func kinetics(_ samples: [HRSample], segments: [SpeedSegment], end: Date) -> [Kinetics] {
        let list = blocks(segments, until: end)
        guard list.count >= 2 else { return [] }
        var out: [Kinetics] = []
        for i in 1..<list.count {
            let prev = list[i - 1], cur = list[i]
            guard cur.flatKmh >= prev.flatKmh + 0.8,
                  abs(cur.start.timeIntervalSince(prev.end)) < 1,
                  cur.seconds >= 120 else { continue }
            let change = cur.start
            guard let base = mean(samples, from: change.addingTimeInterval(-30), to: change, minCount: 3) else { continue }
            let steadyEnd = min(cur.end, change.addingTimeInterval(360))
            let window: Double = cur.seconds >= 240 ? 60 : 30
            guard let steady = mean(samples, from: steadyEnd.addingTimeInterval(-window), to: steadyEnd, minCount: 3) else { continue }
            let rise = steady - base
            guard rise >= 6 else { continue }
            let target = base + 0.632 * rise
            guard let hit = samples.first(where: { $0.t >= change && $0.t < steadyEnd && $0.bpm >= target }) else { continue }
            out.append(Kinetics(
                at: change, fromKmh: prev.kmh, toKmh: cur.kmh, baseBPM: base, steadyBPM: steady,
                tauSeconds: max(5, hit.t.timeIntervalSince(change)), provisional: cur.seconds < 240
            ))
        }
        return out
    }

    // MARK: Erholungspuls (HRR)

    public enum RecoveryRating: String, Sendable {
        case low, fair, good, veryGood

        public func label(_ lang: PulseLanguage) -> String {
            switch (self, lang) {
            case (.low, .de): return "niedrig"
            case (.low, .en): return "low"
            case (.fair, .de): return "mittel"
            case (.fair, .en): return "fair"
            case (.good, .de): return "gut"
            case (.good, .en): return "good"
            case (.veryGood, .de): return "sehr gut"
            case (.veryGood, .en): return "very good"
            }
        }
    }

    public struct Recovery: Sendable, Equatable {
        public var peakBPM: Double
        public var after60BPM: Double?
        public var after120BPM: Double?

        public var drop60: Double? { after60BPM.map { peakBPM - $0 } }
        public var drop120: Double? { after120BPM.map { peakBPM - $0 } }

        /// Grenzen angelehnt an Cole et al. (NEJM 1999): ≤ 12 Schläge in der
        /// ersten Minute gelten als auffällig niedrig. Kein Diagnosewert.
        public var rating: RecoveryRating? {
            guard let d = drop60 else { return nil }
            if d < 12 { return .low }
            if d < 18 { return .fair }
            if d < 25 { return .good }
            return .veryGood
        }
    }

    /// Puls am Belastungsende (Mittel der letzten 15 s) gegen 60 s / 120 s danach.
    public static func recovery(_ samples: [HRSample], workEnd: Date) -> Recovery? {
        guard let peak = mean(samples, from: workEnd.addingTimeInterval(-15), to: workEnd, minCount: 2) else { return nil }
        let a60 = mean(samples, from: workEnd.addingTimeInterval(50), to: workEnd.addingTimeInterval(70), minCount: 2)
        let a120 = mean(samples, from: workEnd.addingTimeInterval(110), to: workEnd.addingTimeInterval(130), minCount: 2)
        return Recovery(peakBPM: peak, after60BPM: a60, after120BPM: a120)
    }

    // MARK: Effizienz (Meter pro Herzschlag)

    public struct Efficiency: Sendable, Equatable {
        public var kmh: Double
        public var incline: Double
        public var bpm: Double
        public var minutes: Double
        /// Flach-gleichwertige Meter je Herzschlag.
        public var metersPerBeat: Double
    }

    public static func metersPerBeat(kmh: Double, incline: Double, bpm: Double) -> Double? {
        guard bpm > 30, kmh > 0.5 else { return nil }
        return flatEquivalentKmh(kmh: kmh, incline: incline) * 1000 / 60 / bpm
    }

    /// Je Abschnitt ab 4 Minuten (ohne die ersten 2 Minuten Einschwingen).
    public static func efficiency(_ samples: [HRSample], segments: [SpeedSegment], end: Date) -> [Efficiency] {
        blocks(segments, until: end).compactMap { b in
            guard b.seconds >= 240,
                  let bpm = mean(samples, from: b.start.addingTimeInterval(120), to: b.end, minCount: 6),
                  let mpb = metersPerBeat(kmh: b.kmh, incline: b.incline, bpm: bpm) else { return nil }
            return Efficiency(kmh: b.kmh, incline: b.incline, bpm: bpm, minutes: b.seconds / 60, metersPerBeat: mpb)
        }
    }

    /// Strecke in km aus den Tempo-Abschnitten.
    public static func distanceKm(_ segments: [SpeedSegment], end: Date) -> Double {
        blocks(segments, until: end).reduce(0) { $0 + $1.kmh * $1.seconds / 3600 }
    }

    // MARK: Gesamtbericht einer Sitzung

    public struct Report: Sendable, Equatable {
        public var distanceKm: Double
        public var drift: Drift?
        public var kinetics: [Kinetics]
        public var recovery: Recovery?
        public var efficiency: [Efficiency]

        public var hasContent: Bool {
            distanceKm > 0 || drift != nil || !kinetics.isEmpty || recovery?.drop60 != nil || !efficiency.isEmpty
        }

        /// Mittlere Anlaufzeit aller fertigen Tempowechsel.
        public var meanTau: Double? {
            let done = kinetics.filter { !$0.provisional }.map(\.tauSeconds)
            return done.isEmpty ? nil : Stats.mean(done)
        }
    }

    public static func report(samples: [HRSample], segments: [SpeedSegment], workEnd: Date?, end: Date) -> Report {
        let stop = workEnd ?? end
        return Report(
            distanceKm: distanceKm(segments, end: stop),
            drift: bestDrift(samples, segments: segments, end: stop),
            kinetics: kinetics(samples, segments: segments, end: stop),
            recovery: workEnd.flatMap { recovery(samples, workEnd: $0) },
            efficiency: efficiency(samples, segments: segments, end: stop)
        )
    }

    public static func report(_ session: LiveSession) -> Report {
        report(samples: session.samples, segments: session.speeds ?? [], workEnd: session.workEnd, end: session.end)
    }

    // MARK: Form-Check (Tagesform beim Aufwärmen)

    public struct FormCheck: Sendable, Equatable {
        public var kmh: Double
        public var incline: Double
        /// Mittlerer Puls in Minute 4–5 des ersten Abschnitts.
        public var bpm: Double
        /// Median früherer Form-Checks mit gleichem Tempo (nil bei < 3).
        public var usualBPM: Double?
        public var previousCount: Int

        public var delta: Double? { usualBPM.map { bpm - $0 } }

        public func verdict(_ lang: PulseLanguage) -> String {
            let de = lang == .de
            guard let delta else {
                let missing = max(0, 3 - previousCount)
                return de
                    ? "Noch \(missing) Läufe mit \(Self.speed(kmh)) km/h zum Start, dann vergleicht die App deine Tagesform."
                    : "\(missing) more runs starting at \(Self.speed(kmh)) km/h, then the app compares your daily form."
            }
            let d = Int(delta.rounded())
            if d >= 5 {
                return de
                    ? "Puls \(d) Schläge höher als sonst bei diesem Tempo. Möglich: noch nicht erholt, wenig Schlaf, Hitze, Koffein oder ein Infekt. Heute eher locker."
                    : "Heart rate \(d) beats higher than usual at this pace. Possible: not recovered, short sleep, heat, caffeine or an infection. Go easy today."
            }
            if d <= -4 {
                return de
                    ? "Puls \(-d) Schläge niedriger als sonst bei diesem Tempo: gut erholt oder fitter geworden."
                    : "Heart rate \(-d) beats lower than usual at this pace: well recovered or fitter."
            }
            return de ? "Puls im üblichen Bereich (\(d >= 0 ? "+" : "")\(d)): normale Tagesform." : "Heart rate in your usual range (\(d >= 0 ? "+" : "")\(d)): normal form."
        }

        static func speed(_ v: Double) -> String {
            String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",")
        }
    }

    /// Wert für den Form-Check: erster Abschnitt beginnt mit der Sitzung und
    /// läuft mindestens 5 Minuten; gemessen wird Minute 4–5.
    public static func formCheckValue(_ session: LiveSession) -> (kmh: Double, incline: Double, bpm: Double)? {
        guard let first = blocks(session.speeds ?? [], until: session.workEnd ?? session.end).first,
              first.start.timeIntervalSince(session.start) <= 60,
              first.seconds >= 300,
              let bpm = mean(session.samples, from: first.start.addingTimeInterval(240), to: first.start.addingTimeInterval(300), minCount: 6)
        else { return nil }
        return (first.kmh, first.incline, bpm)
    }

    public static func formCheck(_ session: LiveSession, history: [LiveSession]) -> FormCheck? {
        guard let now = formCheckValue(session) else { return nil }
        let previous = history
            .filter { $0.id != session.id && $0.start < session.start }
            .sorted { $0.start > $1.start }
            .compactMap { formCheckValue($0) }
            .filter { abs($0.kmh - now.kmh) < 0.05 && abs($0.incline - now.incline) < 0.25 }
            .prefix(10)
            .map(\.bpm)
        let usual = previous.count >= 3 ? Stats.percentile(Array(previous), 0.5) : nil
        return FormCheck(kmh: now.kmh, incline: now.incline, bpm: now.bpm, usualBPM: usual, previousCount: previous.count)
    }

    // MARK: Trainingslast (TRIMP, akut : chronisch)

    /// Banister-TRIMP: Minuten · HRR-Anteil · Gewichtung (Männer 0,64·e^(1,92x),
    /// Frauen 0,86·e^(1,67x)).
    public static func trimp(_ samples: [HRSample], profile: BodyProfile) -> Double {
        let sorted = samples.sorted { $0.t < $1.t }
        guard sorted.count >= 2 else { return 0 }
        let (a, b) = profile.sex == .female ? (0.86, 1.67) : (0.64, 1.92)
        var total = 0.0
        for i in 1..<sorted.count {
            let dt = min(15, sorted[i].t.timeIntervalSince(sorted[i - 1].t))
            guard dt > 0 else { continue }
            let x = Stats.clamp(HeartZones.fraction(bpm: sorted[i].bpm, profile: profile), 0, 1)
            total += dt / 60 * x * a * exp(b * x)
        }
        return total
    }

    public struct Load: Sendable, Equatable {
        /// Summe der letzten 7 Tage.
        public var acute: Double
        /// Wochenmittel der letzten 28 Tage.
        public var chronic: Double
        /// akut : chronisch; nil, solange weniger als 21 Tage Verlauf da sind.
        public var ratio: Double?

        public func verdict(_ lang: PulseLanguage) -> String {
            let de = lang == .de
            guard let r = ratio else {
                return de ? "Noch zu wenig Verlauf (mind. 3 Wochen mit Trainings)." : "Not enough history yet (at least 3 weeks of workouts)."
            }
            let v = String(format: "%.2f", r).replacingOccurrences(of: ".", with: de ? "," : ".")
            if r > 1.5 { return de ? "\(v): deutlich mehr als gewohnt – Verletzungs- und Überlastungsrisiko steigt." : "\(v): much more than usual – injury and overload risk rises." }
            if r > 1.3 { return de ? "\(v): mehr als gewohnt – Erholung im Blick behalten." : "\(v): more than usual – watch your recovery." }
            if r >= 0.8 { return de ? "\(v): passende Steigerung." : "\(v): sensible progression." }
            return de ? "\(v): weniger als gewohnt – Form kann leicht nachlassen." : "\(v): less than usual – fitness may slip slightly."
        }
    }

    /// `items`: (Zeitpunkt, TRIMP) aller Trainings.
    public static func load(_ items: [(date: Date, trimp: Double)], now: Date) -> Load {
        let day = 86400.0
        let acute = items.filter { now.timeIntervalSince($0.date) < 7 * day && $0.date <= now }.reduce(0) { $0 + $1.trimp }
        let month = items.filter { now.timeIntervalSince($0.date) < 28 * day && $0.date <= now }
        let chronic = month.reduce(0) { $0 + $1.trimp } / 4
        let earliest = items.map(\.date).min()
        let enough = earliest.map { now.timeIntervalSince($0) >= 21 * day } ?? false
        return Load(acute: acute, chronic: chronic, ratio: enough && chronic > 0 ? acute / chronic : nil)
    }
}
