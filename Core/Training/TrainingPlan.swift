import Foundation

// Wochen-Trainingsplan, geführte Cardio-Routinen und Krafttraining-Notizen.
// Regeln statt KI: Ziel + Tage pro Woche ergeben eine Vorlage; Recovery,
// Belastung, VO₂max, Körpergewicht und Gene passen sie an. Pulszonen nach
// Prozent der maximalen Herzfrequenz.

public enum TrainingGoal: String, Codable, CaseIterable, Sendable {
    case health, endurance, strength

    public func label(_ lang: PulseLanguage) -> String {
        let de = lang == .de
        switch self {
        case .health: return de ? "Herz & Gesundheit" : "Heart & health"
        case .endurance: return de ? "Ausdauer" : "Endurance"
        case .strength: return de ? "Muskelaufbau" : "Muscle"
        }
    }
}

public enum SessionKind: String, Codable, Sendable {
    case zone2, intervals, tempo, strengthA, strengthB, mobility, walk, rest

    public var isHard: Bool { self == .intervals || self == .tempo }
    public var isStrength: Bool { self == .strengthA || self == .strengthB }

    public func title(_ lang: PulseLanguage) -> String {
        let de = lang == .de
        switch self {
        case .zone2: return de ? "Grundlage (Zone 2)" : "Base (Zone 2)"
        case .intervals: return de ? "Intervalle 4×4" : "Intervals 4×4"
        case .tempo: return "Tempo"
        case .strengthA: return de ? "Kraft A (Ganzkörper)" : "Strength A (full body)"
        case .strengthB: return de ? "Kraft B (Ganzkörper)" : "Strength B (full body)"
        case .mobility: return de ? "Beweglichkeit" : "Mobility"
        case .walk: return de ? "Spaziergang" : "Walk"
        case .rest: return de ? "Ruhetag" : "Rest day"
        }
    }

    public var symbol: String {
        switch self {
        case .zone2: return "figure.run"
        case .intervals: return "bolt.heart.fill"
        case .tempo: return "speedometer"
        case .strengthA, .strengthB: return "dumbbell.fill"
        case .mobility: return "figure.flexibility"
        case .walk: return "figure.walk"
        case .rest: return "bed.double.fill"
        }
    }

    /// Passende geführte Routine.
    public var routineID: String? {
        switch self {
        case .zone2: return "zone2-40"
        case .intervals: return "norwegian-4x4"
        case .tempo: return "tempo-3x8"
        default: return nil
        }
    }
}

public struct PlanDay: Sendable, Identifiable {
    public let dateKey: String
    public let kind: SessionKind
    public let minutes: Int
    public let hrRange: ClosedRange<Int>?
    public let notes: [String]
    /// true = wegen niedriger Recovery/hoher Last heute getauscht.
    public let adjusted: Bool
    public var id: String { dateKey }
}

public struct PlanInputs: Sendable {
    public var goal: TrainingGoal
    public var daysPerWeek: Int
    public var todayKey: String
    public var recoveryScore: Int?
    public var loadRatio: Double?
    public var vo2maxRatio: Double?   // VO₂max / Altersnorm
    public var bmi: Double?
    public var maxHR: Double
    public var genes: GeneProfile

    public init(goal: TrainingGoal, daysPerWeek: Int, todayKey: String, recoveryScore: Int? = nil, loadRatio: Double? = nil,
                vo2maxRatio: Double? = nil, bmi: Double? = nil, maxHR: Double, genes: GeneProfile = GeneProfile()) {
        self.goal = goal
        self.daysPerWeek = daysPerWeek
        self.todayKey = todayKey
        self.recoveryScore = recoveryScore
        self.loadRatio = loadRatio
        self.vo2maxRatio = vo2maxRatio
        self.bmi = bmi
        self.maxHR = maxHR
        self.genes = genes
    }
}

public enum TrainingPlanner {
    /// Pulsbereich als Anteil der maximalen Herzfrequenz.
    public static func range(_ kind: SessionKind, maxHR: Double) -> ClosedRange<Int>? {
        func r(_ a: Double, _ b: Double) -> ClosedRange<Int> { Int((maxHR * a).rounded())...Int((maxHR * b).rounded()) }
        switch kind {
        case .zone2: return r(0.60, 0.70)
        case .intervals: return r(0.85, 0.95)
        case .tempo: return r(0.80, 0.87)
        case .walk: return r(0.50, 0.60)
        default: return nil
        }
    }

    /// Vorlage: welche Einheit an welchem Wochentag-Index (0 = Montag).
    static func template(_ goal: TrainingGoal, days: Int) -> [Int: SessionKind] {
        let d = max(2, min(6, days))
        switch (goal, d) {
        case (.health, 2): return [1: .strengthA, 4: .intervals]
        case (.health, 3): return [0: .strengthA, 2: .intervals, 4: .zone2]
        case (.health, 4): return [0: .strengthA, 1: .zone2, 3: .strengthB, 5: .intervals]
        case (.health, 5): return [0: .strengthA, 1: .zone2, 2: .intervals, 3: .strengthB, 5: .zone2]
        case (.health, _): return [0: .strengthA, 1: .zone2, 2: .intervals, 3: .strengthB, 4: .zone2, 5: .tempo]
        case (.endurance, 2): return [1: .intervals, 5: .zone2]
        case (.endurance, 3): return [1: .intervals, 3: .zone2, 5: .zone2]
        case (.endurance, 4): return [0: .zone2, 1: .intervals, 3: .tempo, 5: .zone2]
        case (.endurance, 5): return [0: .zone2, 1: .intervals, 2: .strengthA, 3: .tempo, 5: .zone2]
        case (.endurance, _): return [0: .zone2, 1: .intervals, 2: .zone2, 3: .tempo, 4: .strengthA, 5: .zone2]
        case (.strength, 2): return [1: .strengthA, 4: .strengthB]
        case (.strength, 3): return [0: .strengthA, 2: .strengthB, 4: .strengthA]
        case (.strength, 4): return [0: .strengthA, 1: .zone2, 3: .strengthB, 4: .strengthA]
        case (.strength, 5): return [0: .strengthA, 1: .zone2, 2: .strengthB, 4: .strengthA, 5: .intervals]
        case (.strength, _): return [0: .strengthA, 1: .zone2, 2: .strengthB, 3: .walk, 4: .strengthA, 5: .intervals]
        }
    }

    static func minutes(_ kind: SessionKind, goal: TrainingGoal, lean: Bool) -> Int {
        switch kind {
        case .zone2: return lean ? 35 : (goal == .endurance ? 50 : 40)
        case .intervals: return 38
        case .tempo: return 40
        case .strengthA, .strengthB: return 50
        case .mobility: return 15
        case .walk: return 30
        case .rest: return 0
        }
    }

    /// Plan für die 7 Tage ab Montag der aktuellen Woche.
    public static func week(_ x: PlanInputs, language: PulseLanguage = .de) -> [PlanDay] {
        let de = language == .de
        guard let today = DayKey.date(from: x.todayKey) else { return [] }
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        let weekday = (cal.component(.weekday, from: today) + 5) % 7 // Montag = 0
        let monday = DayKey.addDays(x.todayKey, -weekday)
        let lean = (x.bmi ?? 22) < 20
        var plan = template(x.goal, days: x.daysPerWeek)

        // Gene: Herzrisiko → mindestens eine 4×4-Einheit.
        if x.genes.heartGeneRisk || (x.vo2maxRatio ?? 1) < 0.9, !plan.values.contains(.intervals) {
            if let slot = plan.keys.sorted().first(where: { plan[$0] == .zone2 }) { plan[slot] = .intervals }
        }
        // Stoffwechsel-Veranlagung → mindestens zwei Krafttage.
        if x.genes.metabolicRisk || lean, plan.values.filter(\.isStrength).count < 2,
           let slot = plan.keys.sorted().first(where: { plan[$0] == .zone2 || plan[$0] == .tempo }) {
            plan[slot] = plan.values.contains(.strengthA) ? .strengthB : .strengthA
        }
        // ACTN3 XX: nach Krafttag kein harter Tag.
        if x.genes.actn3 == .xx {
            for day in plan.keys.sorted() where plan[day]?.isStrength == true {
                if let next = plan[day + 1], next.isHard, let free = (0..<7).first(where: { plan[$0] == nil && plan[$0 - 1] == nil && $0 != day + 1 }) {
                    plan[day + 1] = nil
                    plan[free] = next
                }
            }
        }

        var out: [PlanDay] = []
        for i in 0..<7 {
            let key = DayKey.addDays(monday, i)
            var kind = plan[i] ?? (i == 6 ? .rest : .walk)
            var notes: [String] = []
            var adjusted = false
            if key == x.todayKey {
                let red = (x.recoveryScore ?? 50) < 34
                let overload = (x.loadRatio ?? 1) > 1.3
                if kind.isHard && (red || overload) {
                    kind = .zone2
                    adjusted = true
                    notes.append(red ? (de ? "Heute getauscht: Recovery niedrig – locker statt hart." : "Swapped today: low recovery – easy instead of hard.")
                                     : (de ? "Heute getauscht: Belastung steigt zu schnell." : "Swapped today: load rising too fast."))
                } else if kind.isStrength && red {
                    kind = .mobility
                    adjusted = true
                    notes.append(de ? "Heute getauscht: Recovery niedrig – Beweglichkeit statt Kraft." : "Swapped today: low recovery – mobility instead of strength.")
                }
            }
            switch kind {
            case .intervals:
                notes.append(de ? "10 min einlaufen, 4× 4 min hart mit 3 min locker, 5 min auslaufen. Die wirksamste Einheit für die VO₂max." : "10 min warm-up, 4× 4 min hard with 3 min easy, 5 min cool-down.")
                if x.genes.ampd1Deficiency { notes.append(de ? "AMPD1: Pausen ruhig auf 4 min verlängern." : "AMPD1: extend rests to 4 min.") }
            case .zone2:
                notes.append(de ? "So locker, dass du noch ganze Sätze sprechen kannst." : "Easy enough to talk in full sentences.")
            case .strengthA, .strengthB:
                notes.append(de ? "3 Sätze à 6–10 Wiederholungen, 1–2 Wiederholungen Reserve. Gewicht steigern, wenn alle Sätze klappen." : "3 sets of 6–10 reps, 1–2 reps in reserve.")
                if lean { notes.append(de ? "Danach Protein und Kohlenhydrate essen – du willst zunehmen, nicht abnehmen." : "Eat protein and carbs afterwards.") }
                if x.genes.actn3 == .xx { notes.append(de ? "ACTN3 XX: Negativ-Phase kontrolliert, aber nicht extra langsam." : "ACTN3 XX: controlled, not extra-slow negatives.") }
            case .walk:
                notes.append(de ? "Locker gehen, gern nach dem Essen – senkt den Blutzucker." : "Easy walk, ideally after a meal.")
            case .rest:
                notes.append(de ? "Frei. Schlaf ist heute dein Training." : "Off. Sleep is today's training.")
            default: break
            }
            out.append(PlanDay(dateKey: key, kind: kind, minutes: minutes(kind, goal: x.goal, lean: lean),
                               hrRange: range(kind, maxHR: x.maxHR), notes: notes, adjusted: adjusted))
        }
        return out
    }
}

// MARK: - Geführte Cardio-Routinen

public enum StepKind: String, Codable, Sendable {
    case warmup, work, recover, cooldown

    public func label(_ lang: PulseLanguage) -> String {
        let de = lang == .de
        switch self {
        case .warmup: return de ? "Einlaufen" : "Warm-up"
        case .work: return de ? "Belastung" : "Work"
        case .recover: return de ? "Erholung" : "Recover"
        case .cooldown: return de ? "Auslaufen" : "Cool-down"
        }
    }
}

public struct RoutineStep: Sendable, Hashable {
    public let kind: StepKind
    public let seconds: Int
    /// Anteil der maximalen Herzfrequenz (untere/obere Grenze).
    public let low: Double
    public let high: Double

    public init(_ kind: StepKind, _ seconds: Int, _ low: Double, _ high: Double) {
        self.kind = kind
        self.seconds = seconds
        self.low = low
        self.high = high
    }

    public func range(maxHR: Double) -> ClosedRange<Int> {
        Int((maxHR * low).rounded())...Int((maxHR * high).rounded())
    }
}

public struct CardioRoutine: Sendable, Identifiable, Hashable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let symbol: String
    public let steps: [RoutineStep]

    public var totalSeconds: Int { steps.reduce(0) { $0 + $1.seconds } }
    public var workCount: Int { steps.filter { $0.kind == .work }.count }

    static func intervals(_ n: Int, work: Int, rest: Int, _ wl: Double, _ wh: Double) -> [RoutineStep] {
        var s: [RoutineStep] = []
        for i in 0..<n {
            s.append(RoutineStep(.work, work, wl, wh))
            if i < n - 1 { s.append(RoutineStep(.recover, rest, 0.60, 0.70)) }
        }
        return s
    }

    public static let library: [CardioRoutine] = [
        CardioRoutine(id: "norwegian-4x4", title: "Norwegisches 4×4", subtitle: "VO₂max-Booster · 40 min", symbol: "bolt.heart.fill",
                      steps: [RoutineStep(.warmup, 600, 0.60, 0.70)] + intervals(4, work: 240, rest: 180, 0.85, 0.95) + [RoutineStep(.cooldown, 300, 0.50, 0.65)]),
        CardioRoutine(id: "zone2-40", title: "Zone 2 · 40 min", subtitle: "Grundlage, Fettstoffwechsel, Pulserholung", symbol: "figure.run",
                      steps: [RoutineStep(.warmup, 300, 0.55, 0.62), RoutineStep(.work, 2100, 0.60, 0.70), RoutineStep(.cooldown, 300, 0.50, 0.60)]),
        CardioRoutine(id: "30-30", title: "30/30 × 10", subtitle: "Kurz und knackig · 25 min", symbol: "timer",
                      steps: [RoutineStep(.warmup, 480, 0.60, 0.70)] + intervals(10, work: 30, rest: 30, 0.88, 0.97) + [RoutineStep(.cooldown, 300, 0.50, 0.65)]),
        CardioRoutine(id: "pyramid", title: "Pyramide 1-2-3-2-1", subtitle: "Abwechslung · 30 min", symbol: "triangle.fill",
                      steps: [RoutineStep(.warmup, 480, 0.60, 0.70),
                              RoutineStep(.work, 60, 0.85, 0.95), RoutineStep(.recover, 60, 0.60, 0.70),
                              RoutineStep(.work, 120, 0.85, 0.93), RoutineStep(.recover, 90, 0.60, 0.70),
                              RoutineStep(.work, 180, 0.83, 0.92), RoutineStep(.recover, 120, 0.60, 0.70),
                              RoutineStep(.work, 120, 0.85, 0.93), RoutineStep(.recover, 90, 0.60, 0.70),
                              RoutineStep(.work, 60, 0.88, 0.97), RoutineStep(.cooldown, 360, 0.50, 0.65)]),
        CardioRoutine(id: "tempo-3x8", title: "Tempo 3×8", subtitle: "Schwelle · 40 min", symbol: "speedometer",
                      steps: [RoutineStep(.warmup, 600, 0.60, 0.70)] + intervals(3, work: 480, rest: 120, 0.80, 0.87) + [RoutineStep(.cooldown, 300, 0.50, 0.65)]),
        CardioRoutine(id: "quick-20", title: "Herz-Kurz · 20 min", subtitle: "Für volle Tage", symbol: "heart.circle.fill",
                      steps: [RoutineStep(.warmup, 300, 0.60, 0.70)] + intervals(5, work: 60, rest: 60, 0.85, 0.93) + [RoutineStep(.cooldown, 360, 0.50, 0.65)]),
    ]

    public static func find(_ id: String) -> CardioRoutine? { library.first { $0.id == id } }

    /// Schritt und Restsekunden zu einer verstrichenen Zeit.
    public func position(at elapsed: Int) -> (index: Int, remaining: Int)? {
        var t = elapsed
        for (i, step) in steps.enumerated() {
            if t < step.seconds { return (i, step.seconds - t) }
            t -= step.seconds
        }
        return nil
    }
}

// MARK: - Krafttraining

public struct ExercisePlan: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    public var name: String
    public var sets: Int
    public var reps: Int
    /// Schrittweite fürs Steigern (kg).
    public var increment: Double
    public var note: String

    public init(id: String = UUID().uuidString, name: String, sets: Int = 3, reps: Int = 8, increment: Double = 2.5, note: String = "") {
        self.id = id
        self.name = name
        self.sets = sets
        self.reps = reps
        self.increment = increment
        self.note = note
    }
}

public struct StrengthRoutine: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    public var name: String
    public var note: String
    public var exercises: [ExercisePlan]

    public init(id: String = UUID().uuidString, name: String, note: String = "", exercises: [ExercisePlan]) {
        self.id = id
        self.name = name
        self.note = note
        self.exercises = exercises
    }
}

public struct SetLog: Codable, Sendable, Hashable {
    public var weight: Double
    public var reps: Int

    public init(weight: Double, reps: Int) {
        self.weight = weight
        self.reps = reps
    }
}

public struct ExerciseLog: Codable, Sendable, Hashable, Identifiable {
    public var exerciseID: String
    public var name: String
    public var sets: [SetLog]
    public var note: String
    public var id: String { exerciseID }

    public init(exerciseID: String, name: String, sets: [SetLog], note: String = "") {
        self.exerciseID = exerciseID
        self.name = name
        self.sets = sets
        self.note = note
    }
}

public struct StrengthSession: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    public var date: Date
    public var routineID: String
    public var routineName: String
    public var exercises: [ExerciseLog]
    public var note: String

    public init(id: String = UUID().uuidString, date: Date, routineID: String, routineName: String, exercises: [ExerciseLog], note: String = "") {
        self.id = id
        self.date = date
        self.routineID = routineID
        self.routineName = routineName
        self.exercises = exercises
        self.note = note
    }

    /// Bewegte Last (kg × Wiederholungen).
    public var volume: Double {
        exercises.flatMap(\.sets).reduce(0) { $0 + $1.weight * Double($1.reps) }
    }
}

public struct CardioLog: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    public var date: Date
    public var routineID: String
    public var title: String
    public var seconds: Int
    public var averageHR: Double?
    public var timeInZone: Double? // Anteil 0–1

    public init(id: String = UUID().uuidString, date: Date, routineID: String, title: String, seconds: Int, averageHR: Double? = nil, timeInZone: Double? = nil) {
        self.id = id
        self.date = date
        self.routineID = routineID
        self.title = title
        self.seconds = seconds
        self.averageHR = averageHR
        self.timeInZone = timeInZone
    }
}

/// Alles rund ums Training in einer eigenen Datei (training.json).
public struct TrainingFile: Codable, Sendable {
    public var goal: TrainingGoal
    public var daysPerWeek: Int
    public var routines: [StrengthRoutine]
    public var sessions: [StrengthSession]
    public var cardio: [CardioLog]

    public init(goal: TrainingGoal = .health, daysPerWeek: Int = 4, routines: [StrengthRoutine] = StrengthDefaults.routines,
                sessions: [StrengthSession] = [], cardio: [CardioLog] = []) {
        self.goal = goal
        self.daysPerWeek = daysPerWeek
        self.routines = routines
        self.sessions = sessions
        self.cardio = cardio
    }
}

public enum StrengthDefaults {
    public static let routines: [StrengthRoutine] = [
        StrengthRoutine(id: "full-a", name: "Ganzkörper A", note: "Grundübungen. Technik vor Gewicht.", exercises: [
            ExercisePlan(id: "squat", name: "Kniebeuge", sets: 3, reps: 8, increment: 2.5, note: "Knie über die Zehen, Rücken neutral."),
            ExercisePlan(id: "bench", name: "Bankdrücken", sets: 3, reps: 8, increment: 2.5, note: "Schulterblätter zusammen."),
            ExercisePlan(id: "row", name: "Rudern (Kurzhantel)", sets: 3, reps: 10, increment: 2, note: ""),
            ExercisePlan(id: "rdl", name: "Rumänisches Kreuzheben", sets: 3, reps: 8, increment: 2.5, note: "Hüfte nach hinten, Stange nah am Bein."),
            ExercisePlan(id: "plank", name: "Unterarmstütz (Sekunden)", sets: 3, reps: 40, increment: 0, note: ""),
        ]),
        StrengthRoutine(id: "full-b", name: "Ganzkörper B", note: "Zug und einbeinig.", exercises: [
            ExercisePlan(id: "deadlift", name: "Kreuzheben", sets: 3, reps: 5, increment: 5, note: "Erster Satz leicht zum Einstimmen."),
            ExercisePlan(id: "ohp", name: "Schulterdrücken", sets: 3, reps: 8, increment: 1, note: ""),
            ExercisePlan(id: "pullup", name: "Klimmzug / Latzug", sets: 3, reps: 8, increment: 2.5, note: ""),
            ExercisePlan(id: "lunge", name: "Ausfallschritte", sets: 3, reps: 10, increment: 2, note: "Pro Bein."),
            ExercisePlan(id: "sideplank", name: "Seitstütz (Sekunden)", sets: 2, reps: 30, increment: 0, note: ""),
        ]),
    ]
}

public enum StrengthCoach {
    /// Letzte Sätze einer Übung (neueste Einheit zuerst gesucht).
    public static func last(_ exerciseID: String, in sessions: [StrengthSession]) -> ExerciseLog? {
        for session in sessions.sorted(by: { $0.date > $1.date }) {
            if let log = session.exercises.first(where: { $0.exerciseID == exerciseID }), !log.sets.isEmpty { return log }
        }
        return nil
    }

    /// Vorschlag fürs nächste Mal: alle Sätze geschafft → Gewicht + Schrittweite.
    public static func suggestion(for plan: ExercisePlan, sessions: [StrengthSession]) -> (weight: Double, reason: String)? {
        guard let last = last(plan.id, in: sessions), let top = last.sets.map(\.weight).max() else { return nil }
        let allDone = last.sets.count >= plan.sets && last.sets.allSatisfy { $0.reps >= plan.reps }
        if allDone && plan.increment > 0 {
            return (top + plan.increment, "Letztes Mal alle \(plan.sets)×\(plan.reps) geschafft → +\(BodyFormat.compact(plan.increment)) kg")
        }
        return (top, allDone ? "Gleiches Gewicht" : "Gleiches Gewicht, bis alle Sätze klappen")
    }
}
