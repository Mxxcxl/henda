import SwiftUI

// MARK: - Karten

struct SectionCard<Content: View>: View {
    let title: String?
    let content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let title {
                Text(title.uppercased())
                    .font(.system(.caption, design: .rounded).weight(.semibold))
                    .kerning(1.1)
                    .foregroundStyle(Theme.textSecondary)
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Theme.cardGradient)
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1))
        )
        .scrollReveal()
    }
}

// MARK: - Gauges

struct RingGauge<Center: View>: View {
    var progress: Double // 0–1
    var color: Color
    var lineWidth: CGFloat = 16
    @ViewBuilder var center: Center
    @Environment(\.gaugesAnimate) private var animate
    @State private var shown: Double?

    var body: some View {
        let value = animate ? (shown ?? 0) : progress
        ZStack {
            Circle()
                .stroke(color.opacity(0.12), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(max(0.003, min(1, value))))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: color.opacity(0.35), radius: lineWidth * 0.6)
            center
        }
        .padding(lineWidth / 2)
        .onAppear { withAnimation(.easeOut(duration: 1.0)) { shown = progress } }
        .onChange(of: progress) { _, new in withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) { shown = new } }
    }
}

/// 270°-Bogen für die Strain-Skala (0–21). `marker` (0–1) zeichnet einen
/// weißen Ziel-Strich auf den Bogen (wie Whoops Strain Target).
struct ArcGauge<Center: View>: View {
    var fraction: Double // 0–1
    var color: Color
    var lineWidth: CGFloat = 16
    var marker: Double? = nil
    @ViewBuilder var center: Center
    @Environment(\.gaugesAnimate) private var animate
    @State private var shown: Double?

    var body: some View {
        let value = animate ? (shown ?? 0) : fraction
        ZStack {
            Circle()
                .trim(from: 0, to: 0.75)
                .stroke(color.opacity(0.12), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(135))
            Circle()
                .trim(from: 0, to: 0.75 * CGFloat(max(0.004, min(1, value))))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(135))
                .shadow(color: color.opacity(0.35), radius: lineWidth * 0.6)
            if let marker {
                GeometryReader { geo in
                    let radius = min(geo.size.width, geo.size.height) / 2
                    Capsule()
                        .fill(Color.white.opacity(0.9))
                        .frame(width: 3, height: lineWidth + 8)
                        .position(x: geo.size.width / 2, y: geo.size.height / 2 - radius)
                        // 12-Uhr-Position → Startpunkt (135°) + Anteil des 270°-Bogens.
                        .rotationEffect(.degrees(Stats.clamp(marker, 0, 1) * 270 - 135))
                }
            }
            center
        }
        .padding(lineWidth / 2)
        .onAppear { withAnimation(.easeOut(duration: 1.0)) { shown = fraction } }
        .onChange(of: fraction) { _, new in withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) { shown = new } }
    }
}

// MARK: - Kleinteile

struct StatCell: View {
    @Environment(AppModel.self) private var model
    @State private var showDetails = false
    let label: String
    let value: String
    var sub: String? = nil
    var color: Color = Theme.textPrimary
    var detail: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.system(.title3, design: .rounded).weight(.bold))
                .foregroundStyle(color)
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            if let sub {
                Text(sub)
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary.opacity(0.8))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { showDetails = true }
        .onChange(of: model.activeProfileID) { _, _ in showDetails = false }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("stat-" + label)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(model.loc("Bedeutung und Details anzeigen", "Show meaning and details"))
        .fullScreenCover(isPresented: $showDetails) {
            ExpandedPanel(title: label) {
                Text(value).font(.system(size: 42, weight: .bold, design: .rounded)).foregroundStyle(color)
                    .textSelection(.enabled)
                if let sub { Text(sub).foregroundStyle(Theme.textSecondary).textSelection(.enabled) }
                Text(detail ?? MetricExplanation.text(label, language: model.language))
                    .font(.body).foregroundStyle(Theme.textPrimary).textSelection(.enabled)
                Text(model.loc("Profil: \(model.activeProfile.name). Der Wert gehört zum Zeitraum dieser Ansicht. „–“ bedeutet, dass dafür kein Messwert vorliegt.", "Profile: \(model.activeProfile.name). The value belongs to the period shown on this screen. “–” means no measurement is available."))
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

enum MetricExplanation {
    static func text(_ label: String, language: PulseLanguage) -> String {
        let key = label.lowercased()
        let de = language == .de
        if key.contains("hrv") {
            return de ? "Herzratenvariabilität beschreibt Unterschiede zwischen aufeinanderfolgenden Herzschlägen in Millisekunden. Apple Watch liefert SDNN, Fitbit meist RMSSD. Diese Messmethoden werden getrennt mit der eigenen Historie verglichen; ein einzelner Wert ist keine Diagnose." : "Heart rate variability describes differences between consecutive heartbeats in milliseconds. Apple Watch reports SDNN; Fitbit usually reports RMSSD. Methods are compared separately with your own history. A single value is not a diagnosis."
        }
        if key.contains("recovery") || key.contains("erholung") {
            return de ? "Recovery ist Hendas geschätzte Erholung. Der Score berücksichtigt HRV, Ruhepuls, Schlaf und vorhandene Atemwerte im Vergleich zur eigenen Vorgeschichte. Grün beginnt bei 67, Gelb bei 34 Punkten. Fehlende Daten und die anfängliche Kalibrierung begrenzen die Aussagekraft." : "Recovery estimates readiness from HRV, resting heart rate, sleep and available breathing data against your own history. Green starts at 67; yellow at 34. Missing data and initial calibration limit confidence."
        }
        if key.contains("strain") || key.contains("belastung") {
            return de ? "Belastung wird aus Dauer und Intensität des aufgezeichneten Pulses geschätzt. Die Strain-Skala reicht von 0 bis 21 und ist nicht linear. Fehlende Aufzeichnungszeit kann zu einem zu niedrigen Wert führen. Im kombinierten Diagramm wird die Linie nur für die Zeichnung auf 100 skaliert; die Ablesung zeigt den echten Strain-Wert." : "Strain estimates load from recorded heart rate intensity and duration on a non-linear 0–21 scale. Missing recording time can lower the estimate. Combined charts scale the line to 100 for display; the readout shows actual strain."
        }
        if key.contains("schlafschuld") || key.contains("debt") {
            return de ? "Schlafschuld ist Hendas geschätzter angesammelter Abstand zwischen Schlafdauer und errechnetem Schlafbedarf. Sie ist eine Planungshilfe, keine medizinische Messgröße. Im Schlafverlauf siehst du die zugrunde liegenden Nächte." : "Sleep debt estimates accumulated shortfall against calculated sleep need. It is a planning aid rather than a medical measurement. Open sleep history to see the underlying nights."
        }
        if key.contains("schlaf") || key.contains("sleep") || key.contains("bedarf") {
            return de ? "Diese Angabe beschreibt die aufgezeichnete Schlafzeit beziehungsweise den geschätzten Bedarf. Schlafphasen und Wachzeiten sind Schätzungen des Trackers. Antippen oder Ziehen im Schlafdiagramm zeigt Zeitpunkt, Phase und verfügbare Puls-/HRV-Werte; fehlende Nächte werden nicht als null Stunden gezählt." : "This is recorded sleep or estimated sleep need. Stages and waking periods are tracker estimates. Tap or drag in the sleep chart for timing, stages and available HR/HRV. Missing nights are not counted as zero hours."
        }
        if key.contains("alter") || key.contains("age") || key.contains("tempo") || key.contains("pace") {
            return de ? "Kalenderalter stammt aus dem Geburtsdatum. Henda-/Vital-Alter und Alterungstempo sind davon getrennte Modellschätzungen aus den eigenen Messdaten. Sie sind kein tatsächliches Lebensalter und keine Diagnose. Ohne eigene ausreichende Daten gibt es für diese Person keine Schätzung." : "Calendar age comes from the birthday. Henda/vital age and pace are separate model estimates from the person's own measurements, not actual age or a diagnosis. No estimate is shown without sufficient personal data."
        }
        if key.contains("puls") || key.contains("hr") || key.contains("bpm") {
            return de ? "Puls wird in Schlägen pro Minute angegeben. Ruhe-, Durchschnitts- und Maximalpuls beschreiben unterschiedliche Messsituationen. Der persönliche Normalbereich stammt aus der eigenen Vorgeschichte; ein hoher Einzelwert allein erklärt seine Ursache nicht." : "Heart rate is measured in beats per minute. Resting, average and maximum HR describe different situations. Personal ranges come from your own history; a high individual reading does not identify its cause."
        }
        if key.contains("bmi") {
            return de ? "BMI = Gewicht in Kilogramm geteilt durch Körpergröße in Metern zum Quadrat. Er unterscheidet nicht zwischen Muskeln und Fett. Henda verwendet nur Gewicht und Größe dieses Profils; fehlen Angaben, bleibt der Wert leer." : "BMI is weight in kilograms divided by squared height in metres. It does not distinguish muscle from fat. Only this profile's weight and height are used; missing inputs leave it blank."
        }
        if key.contains("körperfett") || key.contains("body fat") {
            return de ? "Körperfett ist der geschätzte Anteil des Körpergewichts in Prozent. Waagenmessungen schwanken unter anderem mit dem Wasserhaushalt; die Angaben stammen ausschließlich aus diesem Profil." : "Body fat is the estimated percentage of body weight. Scale estimates vary with hydration; these readings come only from this profile."
        }
        if key.contains("kcal") || key.contains("protein") || key.contains("eiweiß") || key.contains("fett") || key.contains("kohlen") || key.contains("salz") || key.contains("zucker") || key.contains("fibre") || key.contains("ballast") {
            return de ? "Nährwerte beziehen sich auf die angezeigte Mahlzeit, Portion oder Tagesmenge. kcal beschreibt Energie, Gramm die jeweilige Nährstoffmenge. Rezept- und Lebensmitteldaten sind Schätzungen; Mengenangaben und dokumentierte Portionen bestimmen das Ergebnis." : "Nutrition values refer to the displayed meal, serving or daily total. kcal measures energy; grams measure nutrient amounts. Recipe and food data are estimates based on recorded portions."
        }
        if key.contains("gewicht") || key.contains("weight") || key.contains("taille") || key.contains("waist") {
            return de ? "Der Wert stammt aus einer Messung oder einer Angabe dieses Profils. Einzelne Messungen schwanken; der Verlauf über mehrere Tage ist aussagekräftiger. Im Diagramm kannst du Datum und Messwert genau ablesen." : "The value comes from this profile's measurement or entered information. Single readings vary; trends over several days are more useful. The chart provides exact dates and readings."
        }
        return de ? "Hier siehst du den angezeigten Messwert oder die Zusammenfassung dieser Ansicht. Ø steht für den Mittelwert vorhandener Messungen; Minimum und Maximum sind die kleinste und größte vorhandene Beobachtung. Einheit, Zeitraum und Zusatzhinweis stehen bei der Zahl. Fehlende Werte werden nicht durch Daten einer anderen Person ersetzt." : "This is the measurement or summary for this screen. Average uses recorded measurements; minimum and maximum are the lowest and highest observations. Check its unit, period and note. Missing values are never filled with another person's data."
    }
}

struct PillBadge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.system(.caption, design: .rounded).weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(color.opacity(0.16)))
            .foregroundStyle(color)
    }
}

struct EmptyDataHint: View {
    let text: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "moon.zzz")
                .font(.title2)
                .foregroundStyle(Theme.textSecondary)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }
}

// MARK: - Tages-Übersicht (3 Ringe)

/// Konzentrische Ringe: außen Recovery, Mitte Schlaf-Performance, innen
/// Strain relativ zum Tagesziel. Einheitliche Skala: „% von dem, was heute
/// für dich richtig ist".
struct TripleRingView: View {
    var recovery: Double?      // 0–1
    var sleep: Double?         // 0–1
    var strainOfTarget: Double? // 0–1 (Strain / Tagesziel, gekappt)
    var recoveryColor: Color
    var lineWidth: CGFloat = 10
    @Environment(\.gaugesAnimate) private var animate
    @State private var grown = false

    var body: some View {
        ZStack {
            ring(recovery, color: recoveryColor, inset: 0)
            ring(sleep, color: Theme.sleepPurple, inset: lineWidth + 3)
            ring(strainOfTarget, color: Theme.strainBlue, inset: 2 * (lineWidth + 3))
        }
        .padding(lineWidth / 2)
        .onAppear { withAnimation(.spring(response: 1.1, dampingFraction: 0.85)) { grown = true } }
    }

    @ViewBuilder
    private func ring(_ value: Double?, color: Color, inset: CGFloat) -> some View {
        let factor = (!animate || grown) ? 1.0 : 0.0
        ZStack {
            Circle()
                .stroke(color.opacity(0.12), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(Stats.clamp((value ?? 0) * factor, 0.004, 1)))
                .stroke(
                    color.opacity(value == nil ? 0.25 : 1),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
        }
        .padding(inset)
    }
}

/// Kompakte „Heute"-Übersicht ganz oben im Dashboard (tippbar → große Ringe).
struct TodayOverviewCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationLink {
            OverviewDetailView()
        } label: {
            cardContent
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var cardContent: some View {
        let key = model.selectedDayKey
        let recovery = model.recovery(for: key)
        let sleep = model.sleep(for: key)
        let strain = model.strain(for: key)
        let target = recovery.map { StrainEngine.targetStrain(forRecovery: $0.score) }

        SectionCard {
            HStack(spacing: 18) {
                TripleRingView(
                    recovery: recovery.map { Double($0.score) / 100 },
                    sleep: (sleep?.hasData == true) ? (sleep.map { $0.performance / 100 }) : nil,
                    strainOfTarget: zip2(strain, target).map { min(1, $0.strain / max($1, 0.1)) },
                    recoveryColor: recovery.map { Theme.recoveryColor(zone: $0.zone) } ?? Theme.textSecondary
                )
                .frame(width: 116, height: 116)

                VStack(alignment: .leading, spacing: 9) {
                    overviewRow(
                        color: recovery.map { Theme.recoveryColor(zone: $0.zone) } ?? Theme.textSecondary,
                        label: "Recovery",
                        value: recovery.map { "\($0.score) %" } ?? "–"
                    )
                    overviewRow(
                        color: Theme.sleepPurple,
                        label: model.loc("Schlaf", "Sleep"),
                        value: (sleep?.hasData == true) ? "\(Int(sleep!.performance.rounded())) %" : "–"
                    )
                    overviewRow(
                        color: Theme.strainBlue,
                        label: "Strain",
                        value: strain.map { s in
                            target.map { String(format: model.loc("%.1f / Ziel %.1f", "%.1f / target %.1f"), s.strain, $0) }
                                ?? String(format: "%.1f", s.strain)
                        } ?? "–"
                    )
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func overviewRow(color: Color, label: String, value: String) -> some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 4)
            Text(value)
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
        }
    }
}

/// Kleines Helferlein: zip für zwei Optionals.
/// Recovery-Komponenten kommen mit deutschem Label aus der Engine — der
/// stabile key erlaubt die Übersetzung im UI.
func recoveryComponentLabel(_ key: String, fallback: String, _ lang: PulseLanguage) -> String {
    guard lang == .en else { return fallback }
    switch key {
    case "hrv": return "HRV"
    case "rhr": return "Resting HR"
    case "sleep": return "Sleep"
    case "resp": return "Respiration"
    default: return fallback
    }
}

func zip2<A, B>(_ a: A?, _ b: B?) -> (A, B)? {
    guard let a, let b else { return nil }
    return (a, b)
}

// MARK: - Journal

/// Faktor-Chips für einen Tag — genutzt von der Dashboard-Karte und dem
/// Morgen-Popup.
struct JournalFactorGrid: View {
    @Environment(AppModel.self) private var model
    let dayKey: String

    var body: some View {
        let entry = model.journalEntry(for: dayKey)
        VStack(alignment: .leading, spacing: 12) {
            group(model.loc("Gewohnheiten", "Habits"), JournalFactor.allCases.filter { !$0.isSymptom }, entry)
            group(model.loc("Beschwerden", "Symptoms"), JournalFactor.allCases.filter(\.isSymptom), entry)
        }
    }

    @ViewBuilder
    private func group(_ title: String, _ factors: [JournalFactor], _ entry: JournalEntry) -> some View {
        if !factors.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title.uppercased())
                    .font(.caption2.weight(.semibold))
                    .tracking(1.2)
                    .foregroundStyle(Theme.textTertiary)
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 108), spacing: 8)],
                    alignment: .leading,
                    spacing: 8
                ) {
                    ForEach(factors) { factor in
                        chip(factor, active: entry.factors.contains(factor))
                    }
                }
            }
        }
    }

    private func chip(_ factor: JournalFactor, active: Bool) -> some View {
        Button {
            Haptics.select()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                model.toggleJournal(factor, on: dayKey)
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: factor.symbol)
                    .font(.caption)
                    .symbolEffect(.bounce, value: active)
                Text(factor.label(model.language))
                    .font(.caption.weight(active ? .semibold : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(active ? (factor.isSymptom ? Theme.orange.opacity(0.9) : Theme.accent) : Theme.cardElevated)
            )
            .foregroundStyle(active ? Theme.onAccent : Theme.textSecondary)
        }
        .buttonStyle(PressableStyle())
    }
}

struct JournalCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        SectionCard("Journal") {
            VStack(alignment: .leading, spacing: 12) {
                Text(model.loc("Was war los? Wirkt sich auf die Recovery der nächsten Nacht aus.", "What happened? Affects the next night\u{2019}s recovery."))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                JournalFactorGrid(dayKey: model.selectedDayKey)
            }
        }
    }
}

/// Morgen-Popup: kurzer Check-in für gestern, sobald neue Daten da sind.
struct JournalPromptSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let dayKey: String

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(Fmt.dayTitle(dayKey))
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(model.loc("Kurzer Check-in: Was war los? Je vollständiger dein Journal, desto besser werden deine Korrelationen.", "Quick check-in: what happened? The more complete your journal, the better your correlations."))
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                    JournalFactorGrid(dayKey: dayKey)
                    Button {
                        dismiss()
                    } label: {
                        Text(model.loc("Fertig", "Done"))
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.teal))
                            .foregroundStyle(Color.black)
                    }
                    .padding(.top, 6)
                }
                .padding(20)
            }
            .background(Theme.bg)
            .navigationTitle("Journal")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
    }
}

// MARK: - Intensitätszonen

struct ZoneBarsView: View {
    let zoneMinutes: [Double]

    var body: some View {
        let maxMinutes = max(zoneMinutes.max() ?? 1, 1)
        VStack(spacing: 8) {
            ForEach(Array(zoneMinutes.enumerated().reversed()), id: \.offset) { index, minutes in
                HStack(spacing: 10) {
                    Text(StrainEngine.zoneLabels(Fmt.language)[index])
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 80, alignment: .leading)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.cardElevated)
                            Capsule()
                                .fill(zoneColor(index))
                                .frame(width: max(3, geo.size.width * CGFloat(minutes / maxMinutes)))
                        }
                    }
                    .frame(height: 8)
                    Text(minutes >= 1 ? "\(Int(minutes.rounded())) min" : "–")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 52, alignment: .trailing)
                }
            }
        }
    }

    private func zoneColor(_ index: Int) -> Color {
        [Theme.textSecondary, Theme.teal, Theme.green, Theme.yellow, Theme.orange, Theme.red][min(index, 5)]
    }
}

// MARK: - Schlafphasen-Timeline (Hypnogramm)

/// Hypnogramm im „fließenden" Stil: pro Phase eine Zeile mit Label + Dauer,
/// abgerundete Blöcke, verbunden durch dünne Übergangssäulen.
struct StagesTimelineView: View {
    let session: SleepSession

    private let lanes: [SleepStage] = [.awake, .rem, .light, .deep]
    private let rowHeight: CGFloat = 38
    private let blockHeight: CGFloat = 18

    private func laneIndex(_ stage: SleepStage) -> Int {
        lanes.firstIndex(of: stage == .unknown ? .light : stage) ?? 2
    }

    private var sortedStages: [StageSpan] {
        session.stages.sorted { $0.start < $1.start }
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                // Label-Spalte: Phase + Dauer, je Zeile so hoch wie eine Lane.
                VStack(spacing: 0) {
                    ForEach(lanes, id: \.self) { stage in
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 5) {
                                Circle().fill(Theme.stageColor(stage)).frame(width: 7, height: 7)
                                Text(Theme.stageName(stage))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                            }
                            Text(durationText(session.minutes(in: stage)))
                                .font(.system(size: 9).monospacedDigit())
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: rowHeight)
                    }
                }
                .frame(width: 74)

                hypnogram
                    .frame(height: CGFloat(lanes.count) * rowHeight)
            }

            HStack {
                Text(Fmt.clock(session.start))
                Spacer()
                Text(Fmt.clock(midTime))
                Spacer()
                Text(Fmt.clock(session.end))
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(Theme.textSecondary)
        }
    }

    private var hypnogram: some View {
        Canvas { context, size in
            let total = session.end.timeIntervalSince(session.start)
            guard total > 0, size.width > 0 else { return }

            func xPos(_ date: Date) -> CGFloat {
                CGFloat(date.timeIntervalSince(session.start) / total) * size.width
            }
            func laneCenter(_ i: Int) -> CGFloat {
                CGFloat(i) * rowHeight + rowHeight / 2
            }

            let spans = sortedStages
            let cornerRadius: CGFloat = 5

            // 1. Pill-Tracks je Lane (dezenter Hintergrund).
            for i in lanes.indices {
                let track = CGRect(x: 0, y: laneCenter(i) - blockHeight / 2, width: size.width, height: blockHeight)
                context.fill(Path(roundedRect: track, cornerRadius: blockHeight / 2), with: .color(Theme.cardElevated))
            }

            // 2. Übergangssäulen: EINE einheitliche, dezente Farbe. Sie docken
            //    Kante-an-Kante an und ragen 3 px in die Blöcke, die sie danach
            //    überdecken → nahtloser Anschluss ohne sichtbaren Versatz.
            for i in 0..<max(0, spans.count - 1) {
                let from = laneIndex(spans[i].stage)
                let to = laneIndex(spans[i + 1].stage)
                guard from != to else { continue }
                let x = xPos(spans[i + 1].start)
                let top = min(laneCenter(from), laneCenter(to)) + blockHeight / 2 - 3
                let bottom = max(laneCenter(from), laneCenter(to)) - blockHeight / 2 + 3
                guard bottom > top else { continue }
                let riser = CGRect(x: x - 1.25, y: top, width: 2.5, height: bottom - top)
                context.fill(Path(roundedRect: riser, cornerRadius: 1.25), with: .color(Theme.textSecondary.opacity(0.4)))
            }

            // 3. Blöcke je Phase: FESTER Eckradius → auch kurze Phasen bleiben
            //    saubere Rechtecke (keine Kreise).
            for span in spans {
                let i = laneIndex(span.stage)
                let x0 = xPos(span.start)
                let x1 = xPos(span.end)
                let block = CGRect(x: x0, y: laneCenter(i) - blockHeight / 2,
                                   width: max(6, x1 - x0), height: blockHeight)
                context.fill(Path(roundedRect: block, cornerRadius: cornerRadius),
                             with: .color(Theme.stageColor(span.stage)))
            }
        }
    }

    private var midTime: Date {
        Date(timeIntervalSince1970: (session.start.timeIntervalSince1970 + session.end.timeIntervalSince1970) / 2)
    }

    private func durationText(_ minutes: Double) -> String {
        let m = Int(minutes.rounded())
        if m < 60 { return Fmt.language == .de ? "\(m) Min." : "\(m) min" }
        return "\(m / 60) h \(m % 60) min"
    }
}

// MARK: - Phasen-Verteilung

struct StageDistributionView: View {
    let stageMinutes: [SleepStage: Double]

    private var orderedStages: [(SleepStage, Double)] {
        [SleepStage.deep, .rem, .light, .awake].compactMap { stage in
            guard let minutes = stageMinutes[stage], minutes > 0 else { return nil }
            return (stage, minutes)
        }
    }

    var body: some View {
        let total = max(orderedStages.reduce(0) { $0 + $1.1 }, 1)
        VStack(spacing: 12) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(orderedStages, id: \.0) { stage, minutes in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Theme.stageColor(stage))
                            .frame(width: max(2, geo.size.width * CGFloat(minutes / total)))
                    }
                }
            }
            .frame(height: 10)

            VStack(spacing: 6) {
                ForEach(orderedStages, id: \.0) { stage, minutes in
                    HStack {
                        Circle().fill(Theme.stageColor(stage)).frame(width: 8, height: 8)
                        Text(Theme.stageName(stage))
                            .font(.caption)
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Text("\(Fmt.hm(minutes)) h")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Theme.textPrimary)
                        Text("\(Int((minutes / total * 100).rounded())) %")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
            }
        }
    }
}
