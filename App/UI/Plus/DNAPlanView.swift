import SwiftUI

/// Gene → konkrete Vorteile: Handlungen je Bereich, Abgleich mit Blutwerten,
/// Medikamenten-Check und Selbst-Experimente, die prüfen, ob die Gene bei dir zutreffen.
struct DNAPlanView: View {
    @Environment(AppModel.self) private var model
    @State private var area: GeneArea?
    @State private var expanded: Set<String> = []
    @State private var drugQuery = ""

    var body: some View {
        let actions = model.geneActions
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    if !model.geneProfile.hasData {
                        noDNA
                    } else {
                        header(actions)
                        areaFilter(actions)
                        actionsList(actions.filter { area == nil || $0.area == area })
                        labChecks
                        drugCard
                    }
                    if model.isDeviceProfileActive { experimentsCard }
                    Text(model.loc("Gene verschieben Wahrscheinlichkeiten, sie entscheiden nichts. Deshalb prüft Henda jede Gen-Aussage, wo es geht, an deinen echten Messwerten. Keine Diagnose; Medikamente nie ohne Ärztin oder Arzt ändern.",
                                   "Genes shift odds, they don't decide. Henda checks gene claims against your real measurements where possible. Not a diagnosis; never change medication without your doctor."))
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
        }
        .navigationTitle(model.loc("DNA-Plan", "DNA plan"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var noDNA: some View {
        SectionCard {
            VStack(spacing: 12) {
                Image(systemName: "allergens")
                    .font(.system(size: 40))
                    .foregroundStyle(Theme.textPrimary)
                Text(model.loc("Noch keine DNA-Datei", "No DNA file yet"))
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                Text(model.loc("Importiere im Körper-Tab deine Rohdaten (z. B. 23andMe, AncestryDNA, MyHeritage). Die Datei bleibt auf dem iPhone; Henda liest nur ausgewählte, gut untersuchte Varianten.",
                               "Import your raw data in the Body tab (23andMe, AncestryDNA, MyHeritage…). The file stays on the iPhone; Henda reads only selected, well-studied variants."))
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func header(_ actions: [GeneAction]) -> some View {
        SectionCard {
            VStack(spacing: 8) {
                CountUpText(value: Double(actions.count), font: .system(size: 54, weight: .bold, design: .rounded))
                Text(model.loc("konkrete Schritte aus deinen Genen", "concrete steps from your genes"))
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                let applied = actions.filter { $0.applied != nil }.count
                Text(model.loc("\(applied) davon setzt Henda automatisch um – z. B. Koffein-Uhrzeit, Trainingsplan und Ernährungshinweise.",
                               "Henda applies \(applied) automatically – e.g. caffeine cutoff, training plan and food hints."))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func areaFilter(_ actions: [GeneAction]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(nil, model.loc("Alle", "All"), "square.grid.2x2.fill", count: actions.count)
                ForEach(GeneArea.allCases, id: \.self) { a in
                    let n = actions.filter { $0.area == a }.count
                    if n > 0 { chip(a, a.label(model.language), a.symbol, count: n) }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func chip(_ value: GeneArea?, _ label: String, _ symbol: String, count: Int) -> some View {
        let selected = area == value
        return Button {
            Haptics.select()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { area = value }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                Text("\(label) \(count)")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(selected ? Theme.onAccent : Theme.textPrimary)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Capsule().fill(selected ? Theme.accent : Color.white.opacity(0.06)))
        }
        .buttonStyle(.plain)
    }

    private func actionsList(_ actions: [GeneAction]) -> some View {
        VStack(spacing: 10) {
            ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                actionCard(action)
                    .appear(delay: min(0.3, Double(index) * 0.04))
            }
        }
    }

    private func actionCard(_ a: GeneAction) -> some View {
        let isOpen = expanded.contains(a.id)
        return Button {
            Haptics.select()
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                if isOpen { expanded.remove(a.id) } else { expanded.insert(a.id) }
            }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: a.area.symbol)
                        .font(.subheadline)
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Theme.accent))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(a.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .multilineTextAlignment(.leading)
                        Text("\(a.genes) · \(model.loc("Evidenz", "evidence")) \(a.evidence.label)")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.textTertiary)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                Text(a.text)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(isOpen ? nil : 2)
                if isOpen {
                    if let applied = a.applied {
                        infoRow("checkmark.seal.fill", model.loc("So nutzt Henda das", "How Henda uses it"), applied)
                    }
                    if let check = a.check {
                        infoRow("flask.fill", model.loc("So prüfst du es", "How to test it"), check)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20).fill(Theme.cardGradient))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.white.opacity(isOpen ? 0.25 : 0.06), lineWidth: 1))
        }
        .buttonStyle(PressableStyle())
    }

    private func infoRow(_ symbol: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.caption)
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(text)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.leading)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.05)))
    }

    @ViewBuilder
    private var labChecks: some View {
        let checks = model.geneLabChecks
        if !checks.isEmpty {
            SectionCard(model.loc("Gene × Blutwerte", "Genes × labs")) {
                VStack(spacing: 12) {
                    ForEach(checks) { check in
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(check.labLabel)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text(check.genes)
                                        .font(.caption2)
                                        .foregroundStyle(Theme.textTertiary)
                                }
                                Text(check.verdict)
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            Spacer(minLength: 6)
                            if let m = check.measured {
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(BodyFormat.compact(m.value))
                                        .font(.system(.subheadline, design: .rounded).weight(.bold).monospacedDigit())
                                        .foregroundStyle(labColor(m.status))
                                    Text(m.definition?.unit ?? "")
                                        .font(.caption2)
                                        .foregroundStyle(Theme.textTertiary)
                                }
                            } else if check.worthMeasuring {
                                PillBadge(text: model.loc("messen", "test"), color: Theme.yellow)
                            }
                        }
                        if check.id != checks.last?.id { Divider().overlay(Theme.stroke) }
                    }
                }
            }
        }
    }

    private func labColor(_ status: LabStatus?) -> Color {
        switch status {
        case .ok?: return Theme.textPrimary
        case .borderline?: return Theme.yellow
        case .high?, .low?: return Theme.orange
        case nil: return Theme.textPrimary
        }
    }

    private var drugCard: some View {
        SectionCard(model.loc("Medikamente × Gene", "Medication × genes")) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.textSecondary)
                    TextField(model.loc("Wirkstoff suchen, z. B. Clopidogrel", "Search a drug, e.g. clopidogrel"), text: $drugQuery)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .foregroundStyle(Theme.textPrimary)
                    if !drugQuery.isEmpty {
                        Button { drugQuery = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textTertiary) }
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.06)))
                let hits = drugQuery.count >= 3 ? PharmacoCheck.check(drugQuery, profile: model.geneProfile) : PharmacoCheck.relevant(model.geneProfile)
                if hits.isEmpty {
                    Text(drugQuery.count >= 3
                         ? model.loc("Keine bekannte Gen-Wechselwirkung in Hendas Liste. Das heißt nicht, dass es keine gibt.", "No known gene interaction in Henda's list. That doesn't mean there is none.")
                         : model.loc("Für deine Varianten ist keiner der geprüften Wirkstoffe auffällig.", "None of the checked drugs stand out for your variants."))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                } else {
                    ForEach(hits) { hit in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: hit.severity == .avoid ? "exclamationmark.octagon.fill" : (hit.severity == .adjust ? "exclamationmark.triangle.fill" : "info.circle.fill"))
                                .foregroundStyle(hit.severity == .avoid ? Theme.red : (hit.severity == .adjust ? Theme.yellow : Theme.textSecondary))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(hit.drug) · \(hit.genes)")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(hit.text)
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                }
                Text(model.loc("Zeig das deiner Ärztin oder Apotheke, bevor du etwas änderst. Verbrauchertests erfassen nur einen Teil der Varianten.",
                               "Show this to your doctor or pharmacist before changing anything. Consumer tests cover only some variants."))
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private var experimentsCard: some View {
        SectionCard(model.loc("Selbst-Experimente", "Self-experiments")) {
            VStack(spacing: 12) {
                Text(model.loc("Hake im Journal ab, was du getan hast. Ab je 5 Tagen mit und ohne vergleicht Henda deine eigenen Messwerte.",
                               "Tick what you did in the journal. With 5+ days with and without, Henda compares your own data."))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(model.experimentResults) { result in
                    ExperimentRow(result: result)
                }
            }
        }
    }
}

struct ExperimentRow: View {
    @Environment(AppModel.self) private var model
    let result: ExperimentResult
    @State private var open = false

    var body: some View {
        let def = result.definition
        Button {
            Haptics.select()
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { open.toggle() }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(def.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(def.question)
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 8)
                    verdictBadge
                }
                if case let .needMore(w, wo) = result.verdict {
                    HStack(spacing: 10) {
                        progress(model.loc("mit", "with"), w)
                        progress(model.loc("ohne", "without"), wo)
                    }
                } else if let mw = result.withMean, let mo = result.withoutMean {
                    HStack(spacing: 16) {
                        StatCell(label: model.loc("Mit (\(result.withDays) T.)", "With (\(result.withDays) d)"), value: String(format: "%.0f %@", mw, def.metric.unit))
                        StatCell(label: model.loc("Ohne (\(result.withoutDays) T.)", "Without (\(result.withoutDays) d)"), value: String(format: "%.0f %@", mo, def.metric.unit))
                    }
                }
                if open {
                    Text(def.howTo)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                    if let genes = def.genes {
                        Text(model.loc("Gen-Bezug: \(genes)", "Gene link: \(genes)"))
                            .font(.caption2)
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.04)))
        }
        .buttonStyle(PressableStyle())
    }

    private func progress(_ label: String, _ days: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(label): \(days)/\(ExperimentEngine.minDays)")
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
            MiniBar(fraction: Double(days) / Double(ExperimentEngine.minDays))
        }
    }

    @ViewBuilder
    private var verdictBadge: some View {
        switch result.verdict {
        case .needMore: PillBadge(text: model.loc("läuft", "running"), color: Theme.textSecondary)
        case .noClearEffect: PillBadge(text: model.loc("kein klarer Effekt", "no clear effect"), color: Theme.textPrimary)
        case .better: PillBadge(text: model.loc("hilft dir", "helps you"), color: Theme.green)
        case .worse: PillBadge(text: model.loc("schadet dir", "hurts you"), color: Theme.orange)
        }
    }
}
