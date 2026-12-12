import Foundation

// MARK: - Aufgezeichnete Live-Sitzung

public enum LiveSessionKind: String, Codable, CaseIterable, Sendable {
    case workout
    case breathing
    case free

    public func label(_ lang: PulseLanguage) -> String {
        switch (self, lang) {
        case (.workout, .de): return "Training"
        case (.workout, .en): return "Workout"
        case (.breathing, .de): return "Atemübung"
        case (.breathing, .en): return "Breathing"
        case (.free, .de): return "Live-Aufzeichnung"
        case (.free, .en): return "Live recording"
        }
    }

    public var symbol: String {
        switch self {
        case .workout: return "figure.run"
        case .breathing: return "wind"
        case .free: return "waveform.path.ecg"
        }
    }
}

/// Eine Live-Aufzeichnung (Training, Atemübung oder freie Messung) mit
/// verdichtetem Pulsverlauf (5-Sekunden-Mittel) und Kennzahlen.
public struct LiveSession: Codable, Sendable, Identifiable, Equatable {
    public var id: UUID
    public var kind: LiveSessionKind
    public var title: String
    public var start: Date
    public var end: Date
    public var samples: [HRSample]
    public var stats: LiveAccumulator
    /// RMSSD am Anfang/Ende (nur mit RR-Intervallen, z. B. Brustgurt).
    public var rmssdStart: Double?
    public var rmssdEnd: Double?
    /// Gerätename (z. B. „Google Fitbit Air“).
    public var deviceName: String?
    /// Laufband-Tempi (nil bei Sitzungen ohne Laufband).
    public var speeds: [SpeedSegment]?
    /// Ende der Belastung; danach folgt die Erholungsmessung bis `end`.
    public var workEnd: Date?

    public init(
        id: UUID = UUID(),
        kind: LiveSessionKind,
        title: String,
        start: Date,
        end: Date,
        samples: [HRSample],
        stats: LiveAccumulator,
        rmssdStart: Double? = nil,
        rmssdEnd: Double? = nil,
        deviceName: String? = nil,
        speeds: [SpeedSegment]? = nil,
        workEnd: Date? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.start = start
        self.end = end
        self.samples = samples
        self.stats = stats
        self.rmssdStart = rmssdStart
        self.rmssdEnd = rmssdEnd
        self.deviceName = deviceName
        self.speeds = speeds
        self.workEnd = workEnd
    }

    public var durationMinutes: Double {
        max(0, end.timeIntervalSince(start) / 60)
    }

    public var dayKey: String {
        DayKey.string(from: start)
    }

    /// Durchschnittspuls der ersten bzw. letzten `seconds` Sekunden.
    public func averageBPM(firstSeconds seconds: Double) -> Double? {
        let slice = samples.filter { $0.t.timeIntervalSince(start) <= seconds }
        return slice.isEmpty ? nil : Stats.mean(slice.map(\.bpm))
    }

    public func averageBPM(lastSeconds seconds: Double) -> Double? {
        let slice = samples.filter { end.timeIntervalSince($0.t) <= seconds }
        return slice.isEmpty ? nil : Stats.mean(slice.map(\.bpm))
    }

    /// Als Workout für die Tagesansicht (fließt in die Tages-Strain ein, wenn
    /// Google Health das Training nicht selbst erfasst hat).
    public var asWorkout: Workout {
        Workout(
            id: "live-\(id.uuidString)",
            name: title,
            start: start,
            end: end,
            averageHR: stats.averageBPM,
            calories: stats.kcal,
            strain: stats.strain
        )
    }
}

/// Verdichtet 1-Hz-Werte zu Mittelwerten fester Länge (Standard 5 s).
public enum SampleCompactor {
    public static func compact(_ samples: [TimedBPM], bucketSeconds: Double = 5) -> [HRSample] {
        guard !samples.isEmpty else { return [] }
        var buckets: [Int: [Double]] = [:]
        for s in samples {
            buckets[Int(floor(s.t.timeIntervalSince1970 / bucketSeconds)), default: []].append(s.bpm)
        }
        return buckets.keys.sorted().map { key in
            HRSample(t: Date(timeIntervalSince1970: Double(key) * bucketSeconds), bpm: Stats.mean(buckets[key]!))
        }
    }

    /// Minutenmittel – passend zur Auflösung der Google-Health-Intraday-Daten.
    public static func perMinute(_ samples: [HRSample]) -> [HRSample] {
        compact(samples.map { TimedBPM(t: $0.t, bpm: $0.bpm) }, bucketSeconds: 60)
    }
}

// MARK: - Speicher

/// JSON-Speicher für Live-Sitzungen und den heutigen Live-Puls (Minutenmittel),
/// damit der Stress-Monitor auch zwischen zwei Google-Synchronisierungen
/// aktuelle Werte hat.
public final class LiveStore {
    public private(set) var sessions: [LiveSession] = []
    /// Minutenmittel des Live-Pulses der letzten 3 Tage.
    public private(set) var minuteSamples: [HRSample] = []

    private let sessionsURL: URL
    private let samplesURL: URL
    public var retentionDaysForSamples = 3

    public init(directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        sessionsURL = directory.appendingPathComponent("live-sessions.json")
        samplesURL = directory.appendingPathComponent("live-minutes.json")
        load()
    }

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    public func load() {
        if let data = try? Data(contentsOf: sessionsURL),
           let decoded = try? Self.decoder.decode([LiveSession].self, from: data) {
            sessions = decoded.sorted { $0.start > $1.start }
        }
        if let data = try? Data(contentsOf: samplesURL),
           let decoded = try? Self.decoder.decode([HRSample].self, from: data) {
            minuteSamples = decoded
        }
    }

    @discardableResult
    public func save() -> Bool {
        prune()
        guard let sessionData = try? Self.encoder.encode(sessions),
              let sampleData = try? Self.encoder.encode(minuteSamples) else { return false }
        do {
            try sessionData.write(to: sessionsURL, options: .atomic)
            try sampleData.write(to: samplesURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    public func add(_ session: LiveSession) {
        sessions.removeAll { $0.id == session.id }
        sessions.insert(session, at: 0)
    }

    public func delete(_ id: UUID) {
        sessions.removeAll { $0.id == id }
    }

    /// Fügt Minutenmittel hinzu (gleiche Minute wird ersetzt).
    public func appendMinutes(_ newSamples: [HRSample]) {
        guard !newSamples.isEmpty else { return }
        minuteSamples = StressMonitor.merged(minuteSamples, live: newSamples)
    }

    public func minuteSamples(for dayKey: String) -> [HRSample] {
        minuteSamples.filter { DayKey.string(from: $0.t) == dayKey }
    }

    public func sessions(for dayKey: String) -> [LiveSession] {
        sessions.filter { $0.dayKey == dayKey }
    }

    public func wipe() {
        sessions = []
        minuteSamples = []
        try? FileManager.default.removeItem(at: sessionsURL)
        try? FileManager.default.removeItem(at: samplesURL)
    }

    private func prune() {
        let cutoff = Date().addingTimeInterval(-Double(retentionDaysForSamples) * 86400)
        minuteSamples.removeAll { $0.t < cutoff }
        // Sitzungen 365 Tage behalten.
        let sessionCutoff = Date().addingTimeInterval(-365 * 86400)
        sessions.removeAll { $0.start < sessionCutoff }
    }
}

// MARK: - Atemübung

/// Atemmuster für die geführte Übung.
public struct BreathingPattern: Sendable, Equatable, Identifiable, Hashable {
    public var id: String
    public var inhale: Double
    public var holdIn: Double
    public var exhale: Double
    public var holdOut: Double

    public init(id: String, inhale: Double, holdIn: Double, exhale: Double, holdOut: Double) {
        self.id = id
        self.inhale = inhale
        self.holdIn = holdIn
        self.exhale = exhale
        self.holdOut = holdOut
    }

    public var cycleSeconds: Double {
        inhale + holdIn + exhale + holdOut
    }

    public var breathsPerMinute: Double {
        60 / cycleSeconds
    }

    /// Resonanzatmung ≈ 5,5 Atemzüge/min (Lehrer & Gevirtz 2014).
    public static let resonance = BreathingPattern(id: "resonance", inhale: 5.5, holdIn: 0, exhale: 5.5, holdOut: 0)
    /// Verlängerte Ausatmung zum Runterfahren.
    public static let calm = BreathingPattern(id: "calm", inhale: 4, holdIn: 0, exhale: 6, holdOut: 0)
    /// Box Breathing 4-4-4-4.
    public static let box = BreathingPattern(id: "box", inhale: 4, holdIn: 4, exhale: 4, holdOut: 4)

    public static let all: [BreathingPattern] = [.resonance, .calm, .box]

    public func title(_ lang: PulseLanguage) -> String {
        switch (id, lang) {
        case ("resonance", .de): return "Resonanz (5,5/min)"
        case ("resonance", _): return "Resonance (5.5/min)"
        case ("calm", .de): return "Runterfahren (4–6)"
        case ("calm", _): return "Wind down (4–6)"
        case ("box", .de): return "Box (4-4-4-4)"
        default: return "Box (4-4-4-4)"
        }
    }
}

public enum BreathingPhase: String, Sendable {
    case inhale, holdIn, exhale, holdOut

    public func label(_ lang: PulseLanguage) -> String {
        switch (self, lang) {
        case (.inhale, .de): return "Einatmen"
        case (.inhale, .en): return "Breathe in"
        case (.holdIn, .de), (.holdOut, .de): return "Halten"
        case (.holdIn, .en), (.holdOut, .en): return "Hold"
        case (.exhale, .de): return "Ausatmen"
        case (.exhale, .en): return "Breathe out"
        }
    }
}

public struct BreathingState: Sendable, Equatable {
    public let phase: BreathingPhase
    /// Fortschritt in der Phase 0–1.
    public let progress: Double
    /// Kreisgröße 0 (leer) … 1 (voll eingeatmet).
    public let fill: Double
    public let secondsLeftInPhase: Double
    public let cycle: Int
}

public enum BreathingPacer {
    public static func state(pattern: BreathingPattern, elapsed: Double) -> BreathingState {
        let cycleLength = max(pattern.cycleSeconds, 0.1)
        let t = max(0, elapsed)
        let cycle = Int(t / cycleLength)
        var inCycle = t.truncatingRemainder(dividingBy: cycleLength)

        let phases: [(BreathingPhase, Double)] = [
            (.inhale, pattern.inhale), (.holdIn, pattern.holdIn),
            (.exhale, pattern.exhale), (.holdOut, pattern.holdOut),
        ]
        for (phase, length) in phases where length > 0 {
            if inCycle < length {
                let progress = inCycle / length
                // Sanfte Kurve statt linear (fühlt sich natürlicher an).
                let eased = 0.5 - 0.5 * cos(progress * .pi)
                let fill: Double
                switch phase {
                case .inhale: fill = eased
                case .holdIn: fill = 1
                case .exhale: fill = 1 - eased
                case .holdOut: fill = 0
                }
                return BreathingState(phase: phase, progress: progress, fill: fill, secondsLeftInPhase: length - inCycle, cycle: cycle)
            }
            inCycle -= length
        }
        return BreathingState(phase: .inhale, progress: 0, fill: 0, secondsLeftInPhase: pattern.inhale, cycle: cycle + 1)
    }
}
