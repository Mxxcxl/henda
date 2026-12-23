import SwiftUI

/// DNA-Übersicht aus der Profil-Datei: Abschnitte zum Auf- und Zuklappen mit Punkte-Bildern, Tendenzen und Hinweisen.
struct GeneReportView: View {
    @Environment(AppModel.self) private var model
    @State private var open: Set<Int> = [0]
    @State private var confirmRemove = false

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    if let report = model.bodyFile.genbericht, !report.isEmpty {
                        content(report)
                    } else {
                        SectionCard(model.loc("Noch keine DNA-Übersicht", "No DNA overview yet")) {
                            Text(model.loc("Für \(model.activeProfile.name) ist noch nichts da. Die Übersicht kommt aus einer Profil-Datei. Einzelne Varianten aus der Rohdatei stehen unter „Gene“.", "Nothing here for \(model.activeProfile.name) yet. The overview comes from a profile file. Single variants from the raw file are under Genes."))
                                .font(.subheadline)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle(model.loc("DNA-Übersicht", "DNA overview"))
        .onChange(of: model.activeProfileID) { _, _ in open = [0] }
        .confirmationDialog(model.loc("DNA-Übersicht von diesem iPhone entfernen?", "Remove the DNA overview from this iPhone?"), isPresented: $confirmRemove, titleVisibility: .visible) {
            Button(model.loc("Entfernen", "Remove"), role: .destructive) { model.removeGeneReport() }
            Button(model.loc("Abbrechen", "Cancel"), role: .cancel) {}
        }
    }

    @ViewBuilder
    private func content(_ report: GeneReport) -> some View {
        if !report.headline.isEmpty || !report.summary.isEmpty {
            SectionCard {
                VStack(alignment: .leading, spacing: 8) {
                    if !report.headline.isEmpty { Text(report.headline).font(.title3.weight(.bold)) }
                    if !report.summary.isEmpty { Text(report.summary).font(.subheadline) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        ForEach(Array(report.sections.enumerated()), id: \.offset) { index, section in
            sectionCard(section, index: index)
        }
        SectionCard(model.loc("Wie genau ist das?", "How accurate is this?")) {
            VStack(alignment: .leading, spacing: 8) {
                Text(report.limits.isEmpty ? model.loc("Schätzungen aus einem Verbraucher-Gentest, keine Diagnose.", "Estimates from a consumer gene test, not a diagnosis.") : report.limits)
                    .font(.footnote)
                Text([report.source, report.date.map { model.loc("Stand \($0)", "As of \($0)") } ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                Button(model.loc("DNA-Übersicht entfernen", "Remove DNA overview"), role: .destructive) { confirmRemove = true }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.red)
                    .padding(.top, 4)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func sectionCard(_ section: GeneReport.Section, index: Int) -> some View {
        let isOpen = open.contains(index)
        return SectionCard {
            VStack(alignment: .leading, spacing: 14) {
                Button {
                    withAnimation(.snappy) {
                        if isOpen { open.remove(index) } else { open.insert(index) }
                    }
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(section.title)
                            .font(.headline)
                            .foregroundStyle(Theme.textPrimary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.down")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                            .rotationEffect(.degrees(isOpen ? 180 : 0))
                    }
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(isOpen ? model.loc("offen", "expanded") : model.loc("zu", "collapsed"))
                if isOpen { details(section) }
            }
        }
    }

    @ViewBuilder
    private func details(_ section: GeneReport.Section) -> some View {
        if let intro = section.intro, !intro.isEmpty {
            Text(intro).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
        ForEach(Array(section.compare.enumerated()), id: \.offset) { _, compare in
            compareRow(compare)
        }
        if !section.scale.isEmpty { scaleChart(section.scale) }
        ForEach(Array(section.items.enumerated()), id: \.offset) { _, item in
            itemRow(item)
        }
        if let note = section.note, !note.isEmpty {
            Text(note).font(.footnote).foregroundStyle(Theme.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func itemRow(_ item: GeneReport.Item) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(color(item.status))
                .frame(width: 8, height: 8)
                .padding(.top, 6)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.subheadline.weight(.semibold))
                if let text = item.text, !text.isEmpty { Text(text).font(.subheadline).foregroundStyle(Theme.textSecondary) }
                if let tag = item.tag, !tag.isEmpty { Text(tag).font(.caption2).foregroundStyle(Theme.textTertiary) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func color(_ status: GeneReport.Status?) -> Color {
        switch status {
        case .high: return Theme.red
        case .watch: return Theme.orange
        case .good: return Theme.green
        case nil: return Theme.textTertiary
        }
    }

    // MARK: - Bilder

    private func compareRow(_ compare: GeneReport.Compare) -> some View {
        let columns = compare.of > 100 ? 40 : 10
        let rows = (compare.of + columns - 1) / columns
        let small = compare.of <= 100
        let layout = small ? AnyLayout(HStackLayout(alignment: .center, spacing: 14)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        return layout {
            Canvas { context, size in
                let step = size.width / CGFloat(columns)
                let dot = step * 0.74
                for index in 0..<compare.of {
                    let x = (CGFloat(index % columns) + 0.5) * step
                    let y = (CGFloat(index / columns) + 0.5) * step
                    let rect = CGRect(x: x - dot / 2, y: y - dot / 2, width: dot, height: dot)
                    context.fill(Path(ellipseIn: rect), with: .color(index < compare.count ? Theme.red : Color(hex: 0x3A3A40)))
                }
            }
            .aspectRatio(CGFloat(columns) / CGFloat(rows), contentMode: .fit)
            .frame(maxWidth: small ? 116 : .infinity)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.loc("\(compare.count) von \(compare.of)", "\(compare.count) of \(compare.of)")).font(.title2.weight(.bold).monospacedDigit())
                Text(compare.label).font(.subheadline).foregroundStyle(Theme.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    /// Jede Zeile ein Punkt zwischen „niedriger“ und „höher“; das helle Band ist der normale Bereich.
    private func scaleChart(_ points: [GeneReport.Point]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Color.clear.frame(width: 132, height: 1)
                HStack {
                    Text(model.loc("niedriger", "lower"))
                    Spacer()
                    Text("normal")
                    Spacer()
                    Text(model.loc("höher", "higher"))
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
            }
            .padding(.bottom, 4)
            ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                HStack(spacing: 10) {
                    Text(point.name)
                        .font(.caption)
                        .frame(width: 132, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    GeometryReader { geo in
                        let value = min(3, max(-3, point.value))
                        let middle = geo.size.width / 2
                        let x = middle + CGFloat(value / 3) * (middle - 6)
                        let tone = value >= 1 ? Theme.red : value <= -1 ? Color(hex: 0x4A9BF0) : Theme.textSecondary
                        ZStack(alignment: .topLeading) {
                            Rectangle().fill(Color.white.opacity(0.06))
                                .frame(width: (middle - 6) * 2 / 3, height: geo.size.height)
                                .position(x: middle, y: geo.size.height / 2)
                            Rectangle().fill(tone)
                                .frame(width: max(1, abs(x - middle)), height: 2)
                                .position(x: (x + middle) / 2, y: geo.size.height / 2)
                            Circle().fill(tone)
                                .frame(width: 10, height: 10)
                                .position(x: x, y: geo.size.height / 2)
                        }
                    }
                    .frame(minHeight: 24)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(point.name): \(word(point.value))")
            }
        }
    }

    private func word(_ value: Double) -> String {
        value >= 1 ? model.loc("höher", "higher") : value <= -1 ? model.loc("niedriger", "lower") : "normal"
    }
}
