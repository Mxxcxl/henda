import SwiftUI

struct LiveSessionDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let session: LiveSession
    @State private var confirmDelete = false

    var body: some View { DeviceProfileGate { deviceContent } }

    @ViewBuilder private var deviceContent: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    SectionCard {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Image(systemName: session.kind.symbol).foregroundStyle(Theme.teal)
                                Text(session.kind.label(model.language))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.textSecondary)
                                Spacer()
                                if let device = session.deviceName {
                                    PillBadge(text: device, color: device == "Simulation" ? Theme.yellow : Theme.teal)
                                }
                            }
                            Text("\(Fmt.dayTitle(session.dayKey)) · \(Fmt.clock(session.start))–\(Fmt.clock(session.end))")
                                .font(.subheadline)
                                .foregroundStyle(Theme.textPrimary)
                            Text(sessionSummary(session, model.language))
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }

                    if session.kind == .workout {
                        TrainingReportCard(session: session)
                    }

                    SectionCard(model.loc("Puls", "Heart rate")) {
                        LiveHRChart(
                            samples: session.samples.map { TimedBPM(t: $0.t, bpm: $0.bpm) },
                            restingHR: model.bodyProfile.restingHR,
                            height: 200
                        )
                        HStack {
                            StatCell(label: model.loc("Dauer", "Duration"), value: "\(Int(session.durationMinutes.rounded())) min")
                            StatCell(label: model.loc("Ø Puls", "Avg HR"), value: session.stats.averageBPM.map { "\(Int($0.rounded()))" } ?? "–")
                            StatCell(label: "Max", value: session.stats.peakBPM > 0 ? "\(Int(session.stats.peakBPM))" : "–")
                            StatCell(label: "kcal", value: "\(Int(session.stats.kcal.rounded()))")
                        }
                    }

                    SectionCard(model.loc("Zonen", "Zones")) {
                        ZoneBarsView(zoneMinutes: session.stats.zoneMinutes)
                        HStack {
                            StatCell(label: model.loc("Belastung", "Strain"), value: decimal(session.stats.strain), color: Theme.strainBlue)
                            StatCell(label: model.loc("In Ruhe", "At rest"), value: "\(Int((session.stats.restSeconds / 60).rounded())) min")
                        }
                    }

                    if session.rmssdStart != nil || session.rmssdEnd != nil {
                        SectionCard("HRV (RMSSD)") {
                            HStack {
                                StatCell(label: model.loc("Nach 1 Minute", "After 1 minute"), value: session.rmssdStart.map { "\(Int($0.rounded())) ms" } ?? "–")
                                StatCell(label: model.loc("Am Ende", "At the end"), value: session.rmssdEnd.map { "\(Int($0.rounded())) ms" } ?? "–", color: Theme.sleepPurple)
                            }
                            Text(model.loc("RMSSD über 60 s aus den Schlagabständen deines Sensors. Kurze Messungen schwanken stark – vergleiche nur ähnliche Situationen.", "RMSSD over 60 s from your sensor's beat intervals. Short readings vary a lot – only compare similar situations."))
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }

                    Text(model.loc("Kalorien sind eine Schätzung aus Puls, Alter, Gewicht und Geschlecht (Keytel-Formel), Belastung nach Herzfrequenz-Reserve – kein Laborwert.", "Calories are an estimate from heart rate, age, weight and sex (Keytel formula), strain from heart-rate reserve – not a lab value."))
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label(model.loc("Sitzung löschen", "Delete session"), systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GhostButtonStyle(compact: true))
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle(session.title)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(model.loc("Sitzung löschen?", "Delete session?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(model.loc("Löschen", "Delete"), role: .destructive) {
                model.deleteLiveSession(session.id)
                if model.live.lastFinished?.id == session.id { model.live.clearLastFinished() }
                dismiss()
            }
        }
    }
}
