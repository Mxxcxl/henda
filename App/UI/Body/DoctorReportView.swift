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
    // Henda 0.5
    let person: String
    let medical: [DoctorReportVital]
    let labSeries: [LabSeries]
    let hendaAge: String?
    let isDeviceProfile: Bool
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
        let device = isDeviceProfileActive
        let sexText: String
        switch personSex {
        case .male: sexText = "männlich"
        case .female: sexText = "weiblich"
        case .unspecified: sexText = "keine Angabe"
        }
        var basics: [DoctorReportVital] = [
            DoctorReportVital(label: "Alter / Geschlecht", value: "\(personAge.map { "\($0) Jahre" } ?? "Alter unbekannt") · \(sexText)"),
            DoctorReportVital(label: "Größe", value: personHeight.map { "\(BodyFormat.de($0, 0)) cm" } ?? "–"),
        ]
        if let birthday = activeProfile.birthday {
            basics.insert(DoctorReportVital(label: "Geburtsdatum", value: Fmt.dayLong(birthday)), at: 0)
        }
        if let bp = BodyEntry.latestBP(bodyFile.body) {
            basics.append(DoctorReportVital(label: "Blutdruck (zuletzt)", value: "\(BodyFormat.de(bp.sys, 0))/\(BodyFormat.de(bp.dia, 0)) mmHg (\(Fmt.dayShort(bp.date)))"))
        }
        if let last = weights.last, let kg = last.weight {
            var text = "\(BodyFormat.de(kg, 1)) kg (\(Fmt.dayShort(last.date)))"
            if let first = weights.first, first.id != last.id, let firstKg = first.weight {
                let delta = kg - firstKg
                text += " · seit \(Fmt.dayShort(first.date)) \(delta >= 0 ? "+" : "")\(BodyFormat.de(delta, 1)) kg"
            }
            basics.append(DoctorReportVital(label: "Gewicht", value: text))
        } else {
            basics.append(DoctorReportVital(label: "Gewicht", value: personWeight.map { "\(BodyFormat.de($0, 1)) kg (Profilangabe)" } ?? "–"))
        }
        basics.append(DoctorReportVital(label: "BMI", value: BodyFormat.de(bmi, 1)))
        if let waist = latestWaist {
            let ratio = BodyMath.waistToHeight(waistCm: waist, heightCm: personHeight)
            basics.append(DoctorReportVital(label: "Taille", value: "\(BodyFormat.de(waist, 1)) cm · Taille/Größe \(BodyFormat.de(ratio, 2))"))
        }
        if let fat = latestBodyFat {
            basics.append(DoctorReportVital(label: "Körperfett (Waage, ungenau)", value: "\(BodyFormat.de(fat, 1)) %"))
        }
        if let analysis = bodyFile.body.last(where: { $0.visceralFat != nil || $0.muscleKg != nil }) {
            var parts: [String] = []
            if let v = analysis.visceralFat { parts.append("Viszeralfett \(BodyFormat.de(v, 0))") }
            if let m = analysis.muscleKg { parts.append("Muskel \(BodyFormat.de(m, 1)) kg") }
            if let l = analysis.leanKg { parts.append("fettfrei \(BodyFormat.de(l, 1)) kg") }
            basics.append(DoctorReportVital(label: "Körperanalyse \(Fmt.dayShort(analysis.date))\(analysis.source.map { " (\($0))" } ?? "")", value: parts.joined(separator: " · ")))
        }

        // Blutwerte (jeweils der neueste)
        let latest = latestLabs
        let labs = LabDefinition.all.compactMap { def in latest[def.key].map { DoctorReportLab(definition: def, entry: $0) } }

        // Vitalwerte der letzten 28 Tage
        // Tracker-Werte gehören nur zum Profil auf diesem iPhone.
        let records = device ? store.days.filter { $0.key >= start && $0.key <= today }.map(\.value) : []
        func stat(_ values: [Double]) -> (median: Double, min: Double, max: Double, count: Int)? {
            guard !values.isEmpty, let median = Stats.percentile(values, 0.5),
                  let lo = values.min(), let hi = values.max() else { return nil }
            return (median, lo, hi, values.count)
        }
        var vitals: [DoctorReportVital] = []
        if let s = stat(records.compactMap(\.restingHR)) {
            vitals.append(DoctorReportVital(label: "Ruhepuls", value: "Median \(BodyFormat.de(s.median, 0)) bpm (\(BodyFormat.de(s.min, 0))–\(BodyFormat.de(s.max, 0)), \(s.count) Nächte)"))
        }
        for sdnn in [false, true] {
            let values = records.filter { ($0.hrvIsSDNN == true) == sdnn }.compactMap(\.hrvRmssd)
            if let s = stat(values) {
                vitals.append(DoctorReportVital(label: sdnn ? "HRV (SDNN)" : "HRV (RMSSD)", value: "Median \(BodyFormat.de(s.median, 0)) ms (\(BodyFormat.de(s.min, 0))–\(BodyFormat.de(s.max, 0)))"))
            }
        }
        let sleepMinutes = records.compactMap { record -> Double? in
            let minutes = record.mainSleep?.minutesAsleep ?? 0
            return minutes >= 120 ? minutes : nil
        }
        if let s = stat(sleepMinutes) {
            vitals.append(DoctorReportVital(label: "Schlafdauer", value: "Median \(Fmt.hm(s.median)) h (\(Fmt.hm(s.min))–\(Fmt.hm(s.max)))"))
        }
        if device, let onset = sleepOnsetMedian {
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
        if device, workoutCount > 0 || trainingLoad?.ratio != nil {
            var text = "\(workoutCount) Einheiten in 28 Tagen"
            if let ratio = trainingLoad?.ratio {
                text += " · Belastungsverhältnis \(BodyFormat.de(ratio, 2))"
            }
            vitals.append(DoctorReportVital(label: "Training", value: text))
        }
        if device, let fitness = latestFitness, let vo2 = fitness.vo2max {
            let source = fitness.vo2maxEstimated ? "Schätzung aus Puls, ±10–15 %" : "vom Tracker"
            vitals.append(DoctorReportVital(label: "VO₂max", value: "~\(BodyFormat.de(vo2, 0)) ml/kg/min (\(source))"))
        }

        if device, let regularity = sleepRegularity {
            vitals.append(DoctorReportVital(label: "Schlafregelmäßigkeit (14 Tage)", value: "\(BodyFormat.de(regularity, 0)) % (Näherung)"))
        }
        var hendaAgeText: String?
        if device, let result = hendaAgeResult {
            hendaAgeText = "\(BodyFormat.de(result.displayAge, 1)) Jahre bei Kalenderalter \(BodyFormat.de(result.chronoAge, 1)) (Schätzung aus \(result.availableCount) von 9 Lebensstil-Werten"
                + (hendaPace.map { ", Tempo \(BodyFormat.de($0, 2)) Jahre/Jahr" } ?? "") + ")"
        }
        let p = activeProfile
        var medical: [DoctorReportVital] = []
        if !p.conditions.isEmpty { medical.append(DoctorReportVital(label: "Erkrankungen", value: p.conditions.map(\.label).joined(separator: ", "))) }
        if !p.restrictions.isEmpty { medical.append(DoctorReportVital(label: "Einschränkungen", value: p.restrictions.map(\.label).joined(separator: ", "))) }
        if !p.diagnoses.isEmpty { medical.append(DoctorReportVital(label: "Diagnosen", value: p.diagnoses)) }
        if !p.medicationsText.isEmpty { medical.append(DoctorReportVital(label: "Medikamente", value: p.medicationsText)) }
        let allergies = (p.avoid.map(\.label) + [p.allergiesNote]).filter { !$0.isEmpty }.joined(separator: ", ")
        if !allergies.isEmpty { medical.append(DoctorReportVital(label: "Allergien/Unverträglichkeiten", value: allergies)) }
        if !p.goals.isEmpty { medical.append(DoctorReportVital(label: "Ziele", value: p.goals.map(\.label).joined(separator: ", "))) }
        if !p.notes.isEmpty { medical.append(DoctorReportVital(label: "Profil-Notizen", value: p.notes)) }
        medical += complaintReportRows

        let genes = dnaFindings.filter { $0.flag == .attention || (reportGeneRS.contains($0.variant.rs) && $0.flag != .unknown) }

        return DoctorReportData(
            dateKey: today,
            basics: basics,
            labs: labs,
            vitals: vitals,
            genes: genes,
            dnaFormat: bodyFile.dna?.format,
            questions: doctorQuestions,
            notes: bodyFile.notes,
            person: p.name,
            medical: medical,
            labSeries: labSeries,
            hendaAge: hendaAgeText,
            isDeviceProfile: device
        )
    }
}

// MARK: - Ansicht

struct DoctorReportView: View {
    @Environment(AppModel.self) private var model
    @State private var notes = ""
    @State private var loadedNotes = false
    @State private var notesProfileID: String?
    @State private var shareItem: ShareFile?
    @State private var selectedVital: DoctorReportVital?
    @State private var pdfError: String?
    @FocusState private var notesFocused: Bool

    var body: some View {
        let report = model.doctorReportData()
        ScrollView {
            LazyVStack(spacing: 14) {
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

                if !report.medical.isEmpty {
                    SectionCard("Diagnosen, Medikamente, Allergien, Beschwerden") {
                        rows(report.medical)
                    }
                }

                SectionCard("Laborverlauf (\(report.labSeries.count) Werte)") {
                    if report.labSeries.isEmpty {
                        Text("Keine eingetragen (Körper → + → Blutwert oder Datei einlesen).")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    } else {
                        VStack(spacing: 10) {
                            ForEach(report.labSeries.prefix(40)) { series in
                                LabSeriesRow(series: series)
                            }
                            if report.labSeries.count > 40 {
                                Text("… und \(report.labSeries.count - 40) weitere im PDF.")
                                    .font(.caption).foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                }

                if let age = report.hendaAge {
                    SectionCard("Henda-Alter (Schätzung)") {
                        Text(age).font(.subheadline).foregroundStyle(Theme.textPrimary)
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
                notesProfileID = model.activeProfileID
                loadedNotes = true
            }
        }
        .onDisappear { saveNotes() }
        .sheet(item: $shareItem) { item in
            ActivityView(items: [item.url])
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $selectedVital) { item in
            ExpandedPanel(title: item.label) {
                Text(item.value).font(.body).lineSpacing(5).textSelection(.enabled)
                Text(model.loc("Angaben aus diesem Profil und den eingelesenen Befunden. Herkunft und Datum stehen, soweit vorhanden, im Text. Originalbefunde zum Arzttermin mitbringen.", "Information from this profile and imported reports. Source and date are included where available. Bring the original reports to your appointment."))
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
        }
        .onChange(of: model.activeProfileID) { _, _ in selectedVital = nil }
    }

    private func rows(_ items: [DoctorReportVital]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.label)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                    Text(item.value)
                        .font(.body)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(4)
                        .textSelection(.enabled)
                        .onTapGesture { selectedVital = item }
                }
            }
        }
    }

    private func saveNotes() {
        guard loadedNotes, let id = notesProfileID,
              let profile = model.profiles.first(where: { $0.id == id }) else { return }
        let store = model.profileStore.bodyStore(for: profile)
        guard notes != store.file.notes else { return }
        store.setNotes(notes)
        if model.activeProfileID == id { model.bodyFile = store.file }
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
        <h1>Gesundheitsbericht \(e(report.person))</h1>
        <div class="muted">Selbst zusammengestellt mit der App Henda aus eigenen Messungen (Tracker, Waage) und abgetippten Laborwerten. Originalbefunde bitte mitbringen. Gentest = Verbraucherchip, nicht klinisch validiert.</div>
        <h2>Fragen an Ärztin/Arzt</h2>
        """
        if report.questions.isEmpty {
            html += "<div class=\"muted\">Keine automatischen Fragen.</div>"
        } else {
            html += "<ol>" + report.questions.map { "<li>\(e($0))</li>" }.joined() + "</ol>"
        }
        if !report.medical.isEmpty {
            html += "<h2>Diagnosen, Medikamente, Allergien, Beschwerden</h2><table>"
            html += report.medical.map { "<tr><td>\(e($0.label))</td><td style=\"white-space: pre-wrap\">\(e($0.value))</td></tr>" }.joined()
            html += "</table>"
        }
        if !report.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            html += "<h2>Eigene Notizen</h2><div class=\"notes\">\(e(report.notes))</div>"
        }

        html += "<h2>Laborverlauf</h2>"
        if report.labSeries.isEmpty {
            html += "<div class=\"muted\">Keine eingetragen.</div>"
        } else {
            html += "<div class=\"muted\">Je Wert bis zu 6 Messungen (neueste rechts). Markiert = außerhalb der Referenz laut Labor. Trend = neueste gegen vorherige Messung.</div>"
            var lastGroup = ""
            html += "<table><tr><th>Wert</th><th>Verlauf (Datum: Ergebnis)</th><th>Trend</th></tr>"
            for s in report.labSeries {
                if s.group != lastGroup {
                    html += "<tr><td colspan=\"3\"><b>\(e(s.group))</b></td></tr>"
                    lastGroup = s.group
                }
                let cells = s.points.suffix(6).map { p -> String in
                    let flagged = p.status == .high || p.status == .low
                    let value = "\(e(Fmt.dayShort(p.date))): <span class=\"\(flagged ? "flag" : "")\">\(e(p.valueText))</span>"
                    return value
                }.joined(separator: " · ")
                let trend = s.changeVsPrevious.map { $0.kind.label } ?? "–"
                html += "<tr><td>\(e(s.name)) <span class=\"muted\">\(e(s.unit))</span><div class=\"muted\">Ref. \(e(s.referenceText ?? "–"))</div></td>"
                html += "<td>\(cells)</td><td>\(e(trend))</td></tr>"
            }
            html += "</table>"
        }

        html += "<h2>Basisdaten</h2><table>"
        html += report.basics.map { "<tr><td>\(e($0.label))</td><td>\(e($0.value))</td></tr>" }.joined()
        html += "</table>"

        if let age = report.hendaAge {
            html += "<h2>Henda-Alter (Schätzung)</h2><div>\(e(age))</div>"
        }
        html += "<h2>Vitalwerte (letzte 28 Tage, Tracker)</h2>"
        if report.vitals.isEmpty {
            html += "<div class=\"muted\">\(report.isDeviceProfile ? "Keine Trackerdaten." : "Für diese Person gibt es keine Tracker-Daten in Henda (Uhr gehört zu einem anderen Profil).")</div>"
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
