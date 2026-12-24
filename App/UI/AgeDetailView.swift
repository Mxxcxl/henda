import SwiftUI
import Charts

struct AgeDetailView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let result = model.ageResult(for: model.selectedDayKey) {
                    heroCard(result)
                    PaceOfAgingCard()
                    if result.pulseAge != nil {
                        breakdownCard(result)
                    }
                    vo2Card(result)
                    methodCard
                } else {
                    SectionCard {
                        EmptyDataHint(text: model.loc("Noch keine Daten für das Vital-Alter.", "No data for Vital Age yet."))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle(model.loc("Vital-Alter", "Vital Age"))
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Hero

    private func heroCard(_ result: AgeResult) -> some View {
        SectionCard {
            if let pulseAge = result.pulseAge, let delta = result.deltaYears {
                VStack(spacing: 10) {
                    Text(decimal(pulseAge))
                        .font(.system(size: 72, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text(DashboardView.deltaText(delta))
                        .font(.system(.headline, design: .rounded))
                        .foregroundStyle(DashboardView.deltaColor(delta))
                    Text(model.loc("Dein biologisches Alter aus VO₂max, HRV, Ruhepuls, Schlaf und Aktivität – verglichen mit deinem chronologischen Alter von \(result.chronoAge) Jahren.", "Your biological age from VO₂max, HRV, resting HR, sleep and activity – compared to your chronological age of \(result.chronoAge) years."))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                    if result.calibrating {
                        PillBadge(text: model.loc("kalibriert noch · Tag \(result.calibrationHave)/\(result.calibrationNeed)", "calibrating · day \(result.calibrationHave)/\(result.calibrationNeed)"), color: Theme.yellow)
                    }
                }
                .frame(maxWidth: .infinity)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "hourglass")
                        .font(.largeTitle)
                        .foregroundStyle(Theme.teal)
                    Text(model.loc("Wird kalibriert", "Calibrating"))
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(model.loc("Henda braucht rund \(result.calibrationNeed) Tage mit nächtlichen Messwerten, um dein Alter stabil zu schätzen. Aktuell: Tag \(result.calibrationHave)/\(result.calibrationNeed).", "Henda needs about \(result.calibrationNeed) days of overnight data to estimate your age reliably. Currently: day \(result.calibrationHave)/\(result.calibrationNeed)."))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                    ProgressView(value: Double(result.calibrationHave), total: Double(result.calibrationNeed))
                        .tint(Theme.teal)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Aufschlüsselung

    private func breakdownCard(_ result: AgeResult) -> some View {
        SectionCard(model.loc("So setzt es sich zusammen", "How it is composed")) {
            VStack(spacing: 12) {
                ForEach(result.components) { component in
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(component.label)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                if component.kind == .equivalent {
                                    Text(model.loc("Äquivalenzalter", "Equivalent age"))
                                        .font(.caption2)
                                        .foregroundStyle(Theme.textSecondary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(Theme.cardElevated))
                                }
                            }
                            Text(component.detail)
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        Text(deltaBadge(component.deltaYears))
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(DashboardView.deltaColor(component.deltaYears))
                    }
                }
                Divider().background(Theme.stroke)
                Text(model.loc("VO₂max und HRV liefern je ein eigenes Äquivalenzalter (gewichtet 70 / 30). Ruhepuls, Schlaf und Aktivität sind gedeckelte Korrekturen (zusammen max. ±5 Jahre).", "VO₂max and HRV each yield an equivalent age (weighted 70 / 30). Resting HR, sleep and activity are capped corrections (max. ±5 years combined)."))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    // MARK: - VO₂max

    private func vo2Card(_ result: AgeResult) -> some View {
        SectionCard(model.loc("Cardio-Fitness", "Cardio fitness")) {
            if let vo2 = result.vo2max {
                HStack(spacing: 16) {
                    StatCell(
                        label: "VO₂max",
                        value: String(format: "%.0f", vo2),
                        sub: "ml/kg/min",
                        color: Theme.teal
                    )
                    if let fitnessAge = result.fitnessAge {
                        StatCell(
                            label: model.loc("Fitness-Alter", "Fitness age"),
                            value: "\(Int(fitnessAge.rounded()))",
                            sub: model.loc("aus VO₂max", "from VO₂max"),
                            color: Theme.textPrimary
                        )
                    }
                    StatCell(
                        label: model.loc("Quelle", "Source"),
                        value: result.vo2maxEstimated ? model.loc("Geschätzt", "Estimated") : model.loc("Gemessen", "Measured"),
                        sub: result.vo2maxEstimated ? model.loc("HF-Ratio", "HR ratio") : "Google Health",
                        color: result.vo2maxEstimated ? Theme.orange : Theme.green
                    )
                }
                if result.vo2maxEstimated {
                    Text(model.loc("Kein gemessener VO₂max verfügbar – geschätzt über die Herzfrequenz-Ratio (15,3 × Maxpuls/Ruhepuls). Sobald die Fitbit Air per GPS-Lauf einen Cardio-Fitness-Wert liefert, nutzt Henda diesen automatisch.", "No measured VO₂max available – estimated via the heart-rate ratio (15.3 × max HR / resting HR). Once the Fitbit Air provides a cardio fitness value from a GPS run, Henda uses it automatically."))
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
            } else {
                EmptyDataHint(text: model.loc("Noch kein VO₂max – weder gemessen noch schätzbar (dafür braucht es Ruhepuls-Daten).", "No VO₂max yet – neither measured nor estimable (requires resting HR data)."))
            }
        }
    }

    // MARK: - Methodik

    private var methodCard: some View {
        SectionCard(model.loc("Wie wird das gerechnet?", "How is this calculated?")) {
            VStack(alignment: .leading, spacing: 10) {
                methodRow("1.", model.loc("VO₂max → Fitness-Alter", "VO₂max → fitness age"), model.loc("VO₂max ist der stärkste Einzelprädiktor der Lebenserwartung. Der Messwert wird über die FRIEND-Normwerte (50. Perzentil, geschlechtsspezifisch) in ein Alter übersetzt.", "VO₂max is the strongest single predictor of life expectancy. The value is translated into an age via the FRIEND reference norms (50th percentile, sex-specific)."))
                methodRow("2.", model.loc("HRV → HRV-Alter", "HRV → HRV age"), model.loc("Der nächtliche RMSSD wird gegen alterstypische Referenzwerte verglichen.", "Nightly RMSSD is compared against age-typical reference values."))
                methodRow("3.", model.loc("Korrekturen", "Corrections"), model.loc("Ruhepuls (Mortalitäts-Gradient), Schlafperformance und Aktivität justieren das Ergebnis gedeckelt nach.", "Resting HR (mortality gradient), sleep performance and activity adjust the result within caps."))
                Divider().background(Theme.stroke)
                Text(model.loc("Geschlecht (\(model.sex.label(model.language))) und Alter (\(model.age)) fließen in die Normkurven ein – anpassbar im Tab Mehr.", "Sex (\(model.sex.label(model.language))) and age (\(model.age)) feed the reference curves – adjustable in the More tab."))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                Text(model.loc("Quellen: FRIEND-Register (Kaminsky 2015) · Mandsager, JAMA Netw Open 2018 · Uth, Eur J Appl Physiol 2004 · Zhang, CMAJ 2016. Orientierung, kein medizinischer Befund.", "Sources: FRIEND registry (Kaminsky 2015) · Mandsager, JAMA Netw Open 2018 · Uth, Eur J Appl Physiol 2004 · Zhang, CMAJ 2016. Orientation, not a medical finding."))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary.opacity(0.8))
            }
        }
    }

    private func methodRow(_ number: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(number)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.teal)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(text)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func deltaBadge(_ delta: Double) -> String {
        let rounded = Int(delta.rounded())
        if rounded == 0 { return "±0 J" }
        return rounded < 0 ? "\(rounded) J" : "+\(rounded) J"
    }
}

// MARK: - Alterungstempo

/// Wie schnell sich dein Vital-Alter im Verhältnis zur Kalenderzeit ändert.
struct PaceOfAgingCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        SectionCard(model.loc("Alterungstempo", "Pace of aging")) {
            if let pace = model.paceOfAging {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(decimal(pace.pace))x")
                            .font(.system(size: 44, weight: .bold, design: .rounded))
                            .foregroundStyle(color(pace.pace))
                        Text(verdict(pace.pace))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        if pace.calibrating {
                            PillBadge(text: model.loc("kalibriert · \(pace.weeks)/\(PaceOfAgingEngine.calibrationWeeks) Wochen", "calibrating · \(pace.weeks)/\(PaceOfAgingEngine.calibrationWeeks) weeks"), color: Theme.yellow)
                        }
                    }
                    PaceRuler(pace: pace.pace)
                    if pace.weekly.count >= 2 {
                        Chart(pace.weekly) { week in
                            LineMark(x: .value("Woche", DayKey.date(from: week.weekEnd) ?? Date()), y: .value("Alter", week.age))
                                .foregroundStyle(Theme.teal)
                                .interpolationMethod(.monotone)
                            PointMark(x: .value("Woche", DayKey.date(from: week.weekEnd) ?? Date()), y: .value("Alter", week.age))
                                .foregroundStyle(Theme.teal)
                                .symbolSize(18)
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                        .chartYAxis {
                            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in
                                AxisGridLine().foregroundStyle(Theme.stroke)
                                AxisValueLabel().foregroundStyle(Theme.textSecondary)
                            }
                        }
                        .chartXAxis {
                            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                                AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(Fmt.locale))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                        .interactiveChart("Vital-Alter im Verlauf", readings: pace.weekly.map { ChartReading(date: DayKey.date(from: $0.weekEnd) ?? Date(), label: "Vital-Alter", value: decimal($0.age, 1) + " Jahre") }, height: 150)
                    }
                    Text(model.loc(
                        "Über \(pace.weeks) Wochen hat sich dein Vital-Alter um \(signed(pace.changeYears)) Jahre verändert. Wird wöchentlich (Sonntag) neu berechnet.",
                        "Over \(pace.weeks) weeks your Vital Age changed by \(signed(pace.changeYears)) years. Recalculated weekly (Sunday)."
                    ))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    Text(model.loc(
                        "1,0x heißt: ein Jahr biologisches Altern pro Kalenderjahr. Unter 1,0x verbessern sich deine Werte (VO₂max, HRV, Ruhepuls, Schlaf, Aktivität), darüber verschlechtern sie sich. Ehrlich: Das ist ein Trend deiner eigenen Tracker-Werte, kein validierter Biomarker wie ein Bluttest – wenige Wochen sind stark verrauscht und werden deshalb zur 1,0x hin gedämpft.",
                        "1.0x means one year of biological aging per calendar year. Below 1.0x your values (VO₂max, HRV, resting HR, sleep, activity) are improving, above they are getting worse. Honestly: this is a trend of your own tracker values, not a validated biomarker like a blood test – a few weeks are very noisy and are therefore damped towards 1.0x."
                    ))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                EmptyDataHint(text: model.loc(
                    "Das Alterungstempo braucht mindestens \(PaceOfAgingEngine.minimumWeeks) Wochen mit Vital-Alter-Werten.",
                    "Pace of aging needs at least \(PaceOfAgingEngine.minimumWeeks) weeks of Vital Age values."
                ))
            }
        }
    }

    private func color(_ pace: Double) -> Color {
        if pace < 0.95 { return Theme.green }
        if pace <= 1.05 { return Theme.textPrimary }
        if pace <= 1.5 { return Theme.yellow }
        return Theme.red
    }

    private func verdict(_ pace: Double) -> String {
        if pace < 0.95 { return model.loc("langsamer als die Zeit", "slower than time") }
        if pace <= 1.05 { return model.loc("im Takt der Zeit", "in step with time") }
        return model.loc("schneller als die Zeit", "faster than time")
    }

    private func signed(_ value: Double) -> String {
        (value > 0 ? "+" : value < 0 ? "−" : "") + decimal(abs(value))
    }
}

/// Lineal von −1,0x bis 3,0x mit Markierung.
struct PaceRuler: View {
    let pace: Double

    var body: some View {
        let range = PaceOfAgingResult.range
        VStack(spacing: 6) {
            GeometryReader { geo in
                let width = geo.size.width
                let x = { (v: Double) -> CGFloat in
                    CGFloat((v - range.lowerBound) / (range.upperBound - range.lowerBound)) * width
                }
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(LinearGradient(colors: [Theme.green, Theme.green, Theme.textSecondary, Theme.yellow, Theme.red],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(height: 6)
                        .opacity(0.8)
                    ForEach([-1.0, 0.0, 1.0, 2.0, 3.0], id: \.self) { tick in
                        Rectangle()
                            .fill(Color.white.opacity(tick == 1 ? 0.9 : 0.35))
                            .frame(width: tick == 1 ? 2 : 1, height: tick == 1 ? 16 : 10)
                            .offset(x: x(tick) - (tick == 1 ? 1 : 0.5))
                    }
                    Circle()
                        .fill(Theme.bg)
                        .overlay(Circle().stroke(Color.white, lineWidth: 3))
                        .frame(width: 18, height: 18)
                        .offset(x: x(Stats.clamp(pace, range.lowerBound, range.upperBound)) - 9)
                }
                .frame(height: 18)
            }
            .frame(height: 18)
            HStack {
                ForEach([-1.0, 0.0, 1.0, 2.0, 3.0], id: \.self) { tick in
                    Text("\(decimal(tick))x")
                    if tick < 3 { Spacer() }
                }
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(Theme.textSecondary)
        }
    }
}
