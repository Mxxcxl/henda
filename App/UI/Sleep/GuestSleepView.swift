import SwiftUI
import UniformTypeIdentifiers

/// Knopf: neuen Apple-Health-Export dieser Person auswählen.
private struct ExportButton: View {
    @Environment(AppModel.self) private var model
    let title: String
    @State private var choosing = false

    var body: some View {
        Button { choosing = true } label: {
            HStack(spacing: 10) {
                if model.importingExport { ProgressView().tint(Theme.onAccent) } else { Image(systemName: "square.and.arrow.down") }
                Text(model.importingExport ? model.loc("Wird gelesen …", "Reading …") : title)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PillButtonStyle(compact: true))
        .disabled(model.importingExport)
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.zip, .json]) { result in
            guard case .success(let url) = result else { return }
            Task { model.openFileFeedback = await model.importBodyFile(at: url) }
        }
    }
}

private struct ExportSteps: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let name = model.activeProfile.name
        VStack(alignment: .leading, spacing: 12) {
            step(1, model.loc("Auf dem iPhone von \(name): Health öffnen, oben rechts aufs Profilbild tippen.", "On \(name)'s iPhone: open Health and tap the profile picture."))
            step(2, model.loc("Ganz unten „Alle Gesundheitsdaten exportieren“ antippen. Das dauert ein paar Minuten.", "Tap “Export All Health Data” at the bottom. This takes a few minutes."))
            step(3, model.loc("Die ZIP-Datei per AirDrop an dein iPhone schicken und hier auswählen.", "Send the ZIP file to your iPhone via AirDrop and pick it here."))
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)").font(.system(.footnote, design: .rounded).weight(.bold)).foregroundStyle(Theme.sleepPurple)
                .frame(width: 26, height: 26).background(Circle().fill(Theme.sleepPurple.opacity(0.16)))
            Text(text).font(.subheadline).foregroundStyle(Theme.textPrimary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

/// Unter „Schlaf“ bei einer Person, für die noch nichts eingelesen ist.
struct GuestSleepStart: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "moon.zzz.fill").font(.system(size: 44)).foregroundStyle(Theme.sleepPurple).padding(.top, 36)
                Text(model.loc("Keine Uhr-Daten für \(model.activeProfile.name)", "No watch data for \(model.activeProfile.name)"))
                    .font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(Theme.textPrimary).multilineTextAlignment(.center)
                Text(model.loc("Du kannst den Schlaf aus Apple Health dieser Person einlesen. Deine eigenen Nächte bleiben getrennt.", "You can import this person's sleep from Apple Health. Your own nights stay separate."))
                    .font(.subheadline).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
                SectionCard { ExportSteps() }
                ExportButton(title: model.loc("Export auswählen", "Choose export"))
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Theme.bg)
    }
}

/// Woher die Nächte kommen und wie neue dazukommen.
struct GuestSleepSource: View {
    @Environment(AppModel.self) private var model
    @State private var showSteps = false

    var body: some View {
        if let guest = model.guestDays {
            SectionCard(model.loc("Datenquelle", "Data source")) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(model.loc("\(guest.nightCount) Nächte aus dem Apple-Health-Export von \(model.activeProfile.name)", "\(guest.nightCount) nights from \(model.activeProfile.name)'s Apple Health export")
                         + (guest.firstNight.flatMap { a in guest.lastNight.map { ", \(Fmt.dayLong(a)) – \(Fmt.dayLong($0))" } } ?? "") + ".")
                        .font(.subheadline).foregroundStyle(Theme.textPrimary)
                    Text(model.loc("Neue Nächte kommen nicht von allein. Lies ab und zu einen neuen Export ein; alte Nächte bleiben erhalten.", "New nights don't arrive by themselves. Import a new export now and then; old nights are kept."))
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                    if showSteps { ExportSteps() }
                    ExportButton(title: model.loc("Neuen Export einlesen", "Import new export"))
                    Button(showSteps ? model.loc("Anleitung ausblenden", "Hide steps") : model.loc("So geht der Export", "How to export")) { withAnimation(.snappy) { showSteps.toggle() } }
                        .font(.footnote.weight(.semibold)).foregroundStyle(Theme.sleepPurple).frame(maxWidth: .infinity)
                }
            }
        }
    }
}

/// Sauerstoff und Atemstörungen über die letzten Nächte – bei Schlafapnoe das Wichtigste.
struct GuestBreathingCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let days = (model.shownStore?.chronological(upTo: model.selectedDayKey, count: 30) ?? [])
        let oxygen = days.compactMap(\.spo2Avg), lows = days.compactMap(\.spo2Min), breaks = days.compactMap(\.breathingDisturbances)
        if oxygen.count >= 5 {
            let mean = Stats.mean(oxygen)
            let low = BodyNorms.nightOxygen(age: model.personAge).state(mean) == .below
            SectionCard(model.loc("Atmung im Schlaf · 30 Tage", "Breathing during sleep · 30 days")) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        StatCell(label: model.loc("Sauerstoff Ø", "Oxygen avg"), value: "\(BodyFormat.de(mean, 1)) %", color: low ? Theme.orange : Theme.textPrimary)
                        StatCell(label: model.loc("Tiefster Wert", "Lowest"), value: lows.min().map { "\(BodyFormat.de($0, 0)) %" } ?? "–")
                        if !breaks.isEmpty { StatCell(label: model.loc("Atemstörungen Ø", "Disturbances avg"), value: BodyFormat.de(Stats.mean(breaks), 1)) }
                    }
                    Text(low
                         ? model.loc("Das ist niedriger als üblich. Gesunde liegen nachts im Mittel bei etwa 96 bis 97 %, über 60 Jahre bei etwa 95 %. Zeig den Verlauf in der Schlafmedizin oder Hausarztpraxis. Die Uhr misst ungenauer als ein Gerät am Finger.", "This is lower than usual. Healthy adults average about 96 to 97 % at night. Show the trend to a doctor. The watch is less accurate than a finger device.")
                         : model.loc("Gesunde liegen nachts im Mittel bei etwa 96 bis 97 %, über 60 Jahre bei etwa 95 %. Die Uhr misst ungenauer als ein Gerät am Finger.", "Healthy adults average about 96 to 97 % at night. The watch is less accurate than a finger device."))
                        .font(.footnote).foregroundStyle(Theme.textSecondary).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 10) {
                        NavigationLink { VitalDetailView(kind: .spo2) } label: { Text(model.loc("Sauerstoff-Verlauf", "Oxygen trend")).frame(maxWidth: .infinity) }.buttonStyle(GhostButtonStyle(compact: true))
                        if !breaks.isEmpty { NavigationLink { VitalDetailView(kind: .breathing) } label: { Text(model.loc("Atemstörungen", "Disturbances")).frame(maxWidth: .infinity) }.buttonStyle(GhostButtonStyle(compact: true)) }
                    }
                }
            }
        }
    }
}
