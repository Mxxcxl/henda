import SwiftUI
import UIKit

// MARK: - Daten des Arztberichts

struct DoctorReportVital: Identifiable {
    let label: String
    let value: String
    var id: String { label }
}

struct DoctorReportLab: Identifiable {
    let definition: LabDefinition
    let entry: LabEntry
    var id: String { entry.id }
}

struct DoctorReportData {
    let dateKey: String
    let basics: [DoctorReportVital]
    let labs: [DoctorReportLab]
    let vitals: [DoctorReportVital]
    let genes: [DNAFinding]
    let dnaFormat: String?
    let questions: [String]
    let notes: String
}

/// Gene, die im Bericht immer erscheinen, auch wenn sie unauffällig sind.
private let reportGeneRS: Set<String> = ["rs10455872", "rs3798220", "rs6025", "rs1799963", "rs4149056", "rs1800562"]

extension AppModel {
    /// Stellt den Arztbericht aus Körperdaten und den letzten 28 Tagen Tracker zusammen.
    func doctorReportData() -> DoctorReportData {
        let today = DayKey.today()
        let start = DayKey.addDays(today, -27)

        // Basisdaten
        let entries = bodyFile.body.sorted { $0.date < $1.date }
        let weights = entries.filter { $0.weight != nil }
        let sexText: String
        switch sex {
        case .male: sexText = "männlich"
        case .female: sexText = "weiblich"
        case .unspecified: sexText = "keine Angabe"
        }
        var basics: [DoctorReportVital] = [
            DoctorReportVital(label: "Alter / Geschlecht", value: "\(age) Jahre · \(sexText)"),
            DoctorReportVital(label: "Größe", value: "\(BodyFormat.de(heightCm, 0)) cm"),
        ]
        if let last = weights.last, let kg = last.weight {
            var text = "\(BodyFormat.de(kg, 1)) kg (\(Fmt.dayShort(last.date)))"
            if let first = weights.first, first.id != last.id, let firstKg = first.weight {
                let delta = kg - firstKg
                text += " · seit \(Fmt.dayShort(first.date)) \(delta >= 0 ? "+" : "")\(BodyFormat.de(delta, 1)) kg"
            }
            basics.append(DoctorReportVital(label: "Gewicht", value: text))
        } else {
            basics.append(DoctorReportVital(label: "Gewicht", value: "\(BodyFormat.de(weightKg, 1)) kg (Profilangabe)"))
        }
        basics.append(DoctorReportVital(label: "BMI", value: BodyFormat.de(bmi, 1)))
        if let waist = latestWaist {
            let ratio = BodyMath.waistToHeight(waistCm: waist, heightCm: heightCm)
            basics.append(DoctorReportVital(label: "Taille", value: "\(BodyFormat.de(waist, 1)) cm · Taille/Größe \(BodyFormat.de(ratio, 2))"))
        }
        if let fat = latestBodyFat {
            basics.append(DoctorReportVital(label: "Körperfett (Waage, ungenau)", value: "\(BodyFormat.de(fat, 1)) %"))
        }

        // Blutwerte (jeweils der neueste)
        let latest = latestLabs
        let labs = LabDefinition.all.compactMap { def in latest[def.key].map { DoctorReportLab(definition: def, entry: $0) } }

        // Vitalwerte der letzten 28 Tage
        let records = store.days.filter { $0.key >= start && $0.key <= today }.map(\.value)
        func stat(_ values: [Double]) -> (median: Double, min: Double, max: Double, count: Int)? {
            guard !values.isEmpty, let median = Stats.percentile(values, 0.5),
                  let lo = values.min(), let hi = values.max() else { return nil }
            return (median, lo, hi, values.count)
        }
        var vitals: [DoctorReportVital] = []
        if let s = stat(records.compactMap(\.restingHR)) {
            vitals.append(DoctorReportVital(label: "Ruhepuls", value: "Median \(BodyFormat.de(s.median, 0)) bpm (\(BodyFormat.de(s.min, 0))–\(BodyFormat.de(s.max, 0)), \(s.count) Nächte)"))
        }
        if let s = stat(records.compactMap(\.hrvRmssd)) {
            vitals.append(DoctorReportVital(label: "HRV (RMSSD)", value: "Median \(BodyFormat.de(s.median, 0)) ms (\(BodyFormat.de(s.min, 0))–\(BodyFormat.de(s.max, 0)))"))
        }
        let sleepMinutes = records.compactMap { record -> Double? in
            let minutes = record.mainSleep?.minutesAsleep ?? 0
            return minutes >= 120 ? minutes : nil
        }
        if let s = stat(sleepMinutes) {
            vitals.append(DoctorReportVital(label: "Schlafdauer", value: "Median \(Fmt.hm(s.median)) h (\(Fmt.hm(s.min))–\(Fmt.hm(s.max)))"))
        }
        if let onset = sleepOnsetMedian {
            var text = "Median \(BodyFormat.clock(onset)) Uhr"
            if let consistency = sleepConsistencyMedian {
                text += " · Regelmäßigkeit \(BodyFormat.de(consistency, 0)) %"
            }
            vitals.append(DoctorReportVital(label: "Einschlafen", value: text))
        }
        if let s = stat(records.compactMap(\.respiratoryRate)) {
            vitals.append(DoctorReportVital(label: "Atemfrequenz nachts", value: "Median \(BodyFormat.de(s.median, 1)) /min"))
        }
        if let s = stat(records.compactMap(\.spo2Avg)) {
            vitals.append(DoctorReportVital(label: "Sauerstoffsättigung nachts", value: "Median \(BodyFormat.de(s.median, 1)) %"))
        }
        let workoutCount = records.reduce(0) { $0 + $1.workouts.count }
        if workoutCount > 0 || trainingLoad?.ratio != nil {
            var text = "\(workoutCount) Einheiten in 28 Tagen"
            if let ratio = trainingLoad?.ratio {
                text += " · Belastungsverhältnis \(BodyFormat.de(ratio, 2))"
            }
            vitals.append(DoctorReportVital(label: "Training", value: text))
        }
        if let fitness = latestFitness, let vo2 = fitness.vo2max {
            let source = fitness.vo2maxEstimated ? "Schätzung aus Puls, ±10–15 %" : "vom Tracker"
            vitals.append(DoctorReportVital(label: "VO₂max", value: "~\(BodyFormat.de(vo2, 0)) ml/kg/min (\(source))"))
        }

        // Herz (Apple Watch) – nur, was die Uhr wirklich geliefert hat.
        if let s = stat(records.compactMap(\.hrvSdnn)) {
            vitals.append(DoctorReportVital(label: "HRV (SDNN, Apple Watch)", value: "Median \(BodyFormat.de(s.median, 0)) ms (\(BodyFormat.de(s.min, 0))–\(BodyFormat.de(s.max, 0)))"))
        }
        let heart = HeartInsights.overview(records: store.days, endKey: today, days: 28)
        if !heart.ecgs.isEmpty {
            var parts = ["\(heart.ecgs.count) Aufnahmen"]
            if heart.sinusECGCount > 0 { parts.append("\(heart.sinusECGCount)× Sinusrhythmus") }
            if heart.afibECGCount > 0 { parts.append("\(heart.afibECGCount)× Vorhofflimmern") }
            if heart.inconclusiveECGCount > 0 { parts.append("\(heart.inconclusiveECGCount)× uneindeutig") }
            let afibDates = heart.ecgs.filter { $0.classification == .atrialFibrillation }
                .map { "\(Fmt.dayShort(DayKey.string(from: $0.date))) \(Fmt.clock($0.date))" }
            if !afibDates.isEmpty { parts.append("AFib am " + afibDates.joined(separator: ", ")) }
            vitals.append(DoctorReportVital(label: "EKG (Apple Watch, Einstufung Apple)", value: parts.joined(separator: " · ")))
        }
        let eventParts = HeartEventKind.allCases.compactMap { kind -> String? in
            let count = heart.eventCount(kind)
            return count > 0 ? "\(kind.label(.de)) \(count)×" : nil
        }
        if !eventParts.isEmpty {
            vitals.append(DoctorReportVital(label: "Herz-Mitteilungen der Uhr", value: eventParts.joined(separator: " · ")))
        }
        if let burden = heart.latestAfibBurden {
            vitals.append(DoctorReportVital(label: "Vorhofflimmern-Anteil", value: "\(BodyFormat.de(burden.value, 0)) % der Tragezeit (Woche bis \(Fmt.dayShort(burden.date)))"))
        }
        if let recovery = heart.hrRecoveryMedian {
            vitals.append(DoctorReportVital(label: "Erholungspuls 1 min nach Training", value: "Median −\(BodyFormat.de(recovery, 0)) bpm"))
        }
        if let disturbances = heart.breathingDisturbancesMax {
            vitals.append(DoctorReportVital(label: "Atemaussetzer im Schlaf (max.)", value: "\(BodyFormat.de(disturbances, 0)) pro Stunde"))
        }

        let genes = dnaFindings.filter { $0.flag == .attention || (reportGeneRS.contains($0.variant.rs) && $0.flag != .unknown) }

        return DoctorReportData(
            dateKey: today,
            basics: basics,
            labs: labs,
            vitals: vitals,
            genes: genes,
            dnaFormat: bodyFile.dna?.format,
            questions: doctorQuestions,
            notes: bodyFile.notes
        )
    }
}

// MARK: - Ansicht

struct DoctorReportView: View {
    @Environment(AppModel.self) private var model
    @State private var notes = ""
    @State private var loadedNotes = false
    @State private var shareItem: ShareFile?
    @State private var pdfError: String?
    @FocusState private var notesFocused: Bool

    var body: some View {
        let report = model.doctorReportData()
        ScrollView {
            VStack(spacing: 14) {
                Text("Selbst zusammengestellt aus eigenen Messungen (Tracker, Waage) und abgetippten Laborwerten. Originalbefunde mitbringen. Gentest = Verbraucherchip, nicht klinisch validiert.")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                SectionCard("Fragen an Ärztin/Arzt") {
                    if report.questions.isEmpty {
                        Text("Keine automatischen Fragen – trag Blutwerte ein, dann entstehen hier gezielte Fragen.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(Array(report.questions.enumerated()), id: \.offset) { index, question in
                                HStack(alignment: .top, spacing: 10) {
                                    Text("\(index + 1).")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(Theme.teal)
                                    Text(question)
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }

                SectionCard("Eigene Notizen") {
                    VStack(alignment: .leading, spacing: 6) {
                        TextEditor(text: $notes)
                            .focused($notesFocused)
                            .frame(minHeight: 110)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.cardElevated))
                        Text("z. B. Beschwerden, Medikamente, eigene Fragen. Bleibt auf dem iPhone und kommt mit ins PDF.")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }

                SectionCard("Blutwerte") {
                    if report.labs.isEmpty {
                        Text("Keine eingetragen (Körper → + → Blutwert).")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    } else {
                        VStack(spacing: 10) {
                            ForEach(report.labs) { item in
                                let status = item.definition.status(item.entry.value)
                                HStack(alignment: .firstTextBaseline) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.definition.label)
                                            .font(.subheadline)
                                        Text("Ref. \(item.definition.reference) · \(Fmt.dayShort(item.entry.date))")
                                            .font(.caption2)
                                            .foregroundStyle(Theme.textSecondary)
                                    }
                                    Spacer()
                                    Text("\(BodyFormat.compact(item.entry.value)) \(item.definition.unit)")
                                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                                    PillBadge(text: status.label, color: LabRow.color(status))
                                }
                            }
                        }
                    }
                }

                SectionCard("Basisdaten") {
                    rows(report.basics)
                }

                SectionCard("Vitalwerte (28 Tage, Tracker)") {
                    if report.vitals.isEmpty {
                        Text("Noch keine Trackerdaten.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    } else {
                        rows(report.vitals)
                    }
                }

                if !report.genes.isEmpty {
                    SectionCard("Genetische Hinweise") {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(report.genes) { finding in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(finding.variant.gene) · \(finding.variant.rs) \(finding.genotype ?? "–")")
                                        .font(.subheadline.weight(.semibold))
                                    Text(finding.text)
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }

                if let pdfError {
                    Text(pdfError)
                        .font(.footnote)
                        .foregroundStyle(Theme.red)
                }

                Text("Kein ärztlicher Befund. Schätzwerte (VO₂max, Körperfett) sind ungenau.")
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("Arztbericht")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    saveNotes()
                    makePDF()
                } label: {
                    Label("PDF", systemImage: "square.and.arrow.up")
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(model.loc("Fertig", "Done")) {
                    notesFocused = false
                    saveNotes()
                }
            }
        }
        .onAppear {
            if !loadedNotes {
                notes = model.bodyFile.notes
                loadedNotes = true
            }
        }
        .onDisappear { saveNotes() }
        .sheet(item: $shareItem) { item in
            ActivityView(items: [item.url])
                .presentationDetents([.medium, .large])
        }
    }

    private func rows(_ items: [DoctorReportVital]) -> some View {
        VStack(spacing: 8) {
            ForEach(items) { item in
                HStack(alignment: .firstTextBaseline) {
                    Text(item.label)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer(minLength: 12)
                    Text(item.value)
                        .font(.subheadline)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
    }

    private func saveNotes() {
        guard loadedNotes, notes != model.bodyFile.notes else { return }
        model.setDoctorNotes(notes)
    }

    private func makePDF() {
        pdfError = nil
        let report = model.doctorReportData()
        let data = DoctorReportPDF.render(html: DoctorReportPDF.html(report))
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Henda-Arztbericht-\(report.dateKey).pdf")
        do {
            try data.write(to: url, options: .atomic)
            shareItem = ShareFile(url: url)
        } catch {
            pdfError = "PDF konnte nicht gespeichert werden: \(error.localizedDescription)"
        }
    }
}

// MARK: - Teilen

struct ShareFile: Identifiable {
    let url: URL
    var id: String { url.path }
}

/// Systemeigenes Teilen-Menü (Dateien, AirDrop, Mail, Drucken).
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

// MARK: - PDF

enum DoctorReportPDF {
    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    static func html(_ report: DoctorReportData) -> String {
        let e: (String) -> String = escape
        var html = """
        <html><head><meta charset="utf-8"><style>
        body { font-family: -apple-system, Helvetica, Arial, sans-serif; font-size: 10.5pt; color: #111; }
        h1 { font-size: 18pt; margin: 0 0 2pt 0; }
        h2 { font-size: 11.5pt; margin: 14pt 0 4pt 0; border-bottom: 1px solid #999; padding-bottom: 2pt; }
        .muted { color: #555; font-size: 9pt; }
        table { width: 100%; border-collapse: collapse; }
        td, th { text-align: left; vertical-align: top; padding: 3pt 4pt; border-bottom: 1px solid #ddd; }
        th { font-size: 9pt; color: #555; }
        .flag { color: #b34700; font-weight: bold; }
        ol { margin: 0; padding-left: 16pt; line-height: 1.45; }
        .notes { white-space: pre-wrap; border: 1px solid #ccc; padding: 6pt; min-height: 40pt; }
        </style></head><body>
        <div class="muted">Stand \(e(Fmt.dayLong(report.dateKey)))</div>
        <h1>Arztbericht</h1>
        <div class="muted">Selbst zusammengestellt mit der App Henda aus eigenen Messungen (Tracker, Waage) und abgetippten Laborwerten. Originalbefunde bitte mitbringen. Gentest = Verbraucherchip, nicht klinisch validiert.</div>
        <h2>Fragen an Ärztin/Arzt</h2>
        """
        if report.questions.isEmpty {
            html += "<div class=\"muted\">Keine automatischen Fragen.</div>"
        } else {
            html += "<ol>" + report.questions.map { "<li>\(e($0))</li>" }.joined() + "</ol>"
        }
        if !report.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            html += "<h2>Eigene Notizen</h2><div class=\"notes\">\(e(report.notes))</div>"
        }

        html += "<h2>Blutwerte</h2>"
        if report.labs.isEmpty {
            html += "<div class=\"muted\">Keine eingetragen.</div>"
        } else {
            html += "<table><tr><th>Wert</th><th>Ergebnis</th><th>Bewertung</th><th>Datum</th></tr>"
            for item in report.labs {
                let status = item.definition.status(item.entry.value)
                html += "<tr><td>\(e(item.definition.label))<div class=\"muted\">Ref. \(e(item.definition.reference))</div></td>"
                html += "<td><b>\(e(BodyFormat.compact(item.entry.value)))</b> \(e(item.definition.unit))</td>"
                html += "<td class=\"\(status == .ok ? "" : "flag")\">\(e(status.label))</td>"
                html += "<td>\(e(Fmt.dayShort(item.entry.date)))</td></tr>"
            }
            html += "</table>"
        }

        html += "<h2>Basisdaten</h2><table>"
        html += report.basics.map { "<tr><td>\(e($0.label))</td><td>\(e($0.value))</td></tr>" }.joined()
        html += "</table>"

        html += "<h2>Vitalwerte (letzte 28 Tage, Tracker)</h2>"
        if report.vitals.isEmpty {
            html += "<div class=\"muted\">Keine Trackerdaten.</div>"
        } else {
            html += "<table>" + report.vitals.map { "<tr><td>\(e($0.label))</td><td>\(e($0.value))</td></tr>" }.joined() + "</table>"
        }

        if !report.genes.isEmpty {
            html += "<h2>Genetische Hinweise\(report.dnaFormat.map { " (\(e($0)))" } ?? "")</h2><table>"
            for finding in report.genes {
                html += "<tr><td>\(e(finding.variant.gene))</td><td>\(e(finding.variant.rs)) \(e(finding.genotype ?? "–"))</td><td>\(e(finding.text))</td></tr>"
            }
            html += "</table>"
        }

        html += "<p class=\"muted\">Hinweis: Kein ärztlicher Befund. Schätzwerte (VO₂max, Körperfett) sind ungenau.</p></body></html>"
        return html
    }

    /// Rendert HTML in ein A4-PDF (UIKit-Druckpfad, läuft ohne Netz).
    @MainActor
    static func render(html: String) -> Data {
        let renderer = A4PageRenderer()
        renderer.addPrintFormatter(UIMarkupTextPrintFormatter(markupText: html), startingAtPageAt: 0)
        let data = NSMutableData()
        UIGraphicsBeginPDFContextToData(data, renderer.paperRect, [kCGPDFContextTitle as String: "Henda Arztbericht"])
        renderer.prepare(forDrawingPages: NSRange(location: 0, length: renderer.numberOfPages))
        let bounds = UIGraphicsGetPDFContextBounds()
        for page in 0..<renderer.numberOfPages {
            UIGraphicsBeginPDFPage()
            renderer.drawPage(at: page, in: bounds)
        }
        UIGraphicsEndPDFContext()
        return data as Data
    }
}

/// A4 mit Rand und Seitenzahl in der Fußzeile.
final class A4PageRenderer: UIPrintPageRenderer {
    private let page = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)

    override init() {
        super.init()
        footerHeight = 24
    }

    override var paperRect: CGRect { page }
    override var printableRect: CGRect { page.insetBy(dx: 40, dy: 36) }

    override func drawFooterForPage(at pageIndex: Int, in footerRect: CGRect) {
        let text = "Henda · Seite \(pageIndex + 1) von \(numberOfPages)" as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 8),
            .foregroundColor: UIColor.gray,
        ]
        let size = text.size(withAttributes: attributes)
        text.draw(at: CGPoint(x: footerRect.midX - size.width / 2, y: footerRect.midY - size.height / 2), withAttributes: attributes)
    }
}
