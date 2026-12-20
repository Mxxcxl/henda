import SwiftUI

/// „KI fragen“: Gemini-Chat mit dem vollständigen Profil der aktiven Person als Kontext.
struct AskAIView: View {
    @Environment(AppModel.self) private var model
    @State private var input = ""
    @FocusState private var focused: Bool

    private var suggestions: [String] {
        [
            model.loc("Wie haben sich meine Laborwerte über die Jahre entwickelt?", "How have my lab values developed over the years?"),
            model.loc("Welche Werte haben sich zuletzt verschlechtert und was kann ich tun?", "Which values got worse recently and what can I do?"),
            model.loc("Welche Fragen sollte ich beim nächsten Arzttermin stellen?", "Which questions should I ask at my next doctor's appointment?"),
            model.loc("Was sollte ich wegen meiner Zuckerwerte beim Essen beachten?", "What should I watch in my diet because of my sugar values?"),
        ]
    }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 12) {
                            headerCard
                            if model.activeProfile.aiSharing && GeminiCredentials.hasKey {
                                if model.askMessages.isEmpty { suggestionList }
                                ForEach(model.askMessages) { message in bubble(message).id(message.id) }
                                if model.askBusy {
                                    HStack { ProgressView(); Text(model.loc("Gemini denkt …", "Gemini is thinking …")).font(.footnote).foregroundStyle(Theme.textSecondary); Spacer() }
                                }
                                if let error = model.askError {
                                    Label(error, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(Theme.orange)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                        .padding(16)
                    }
                    .onChange(of: model.askMessages.count) { _, _ in
                        if let last = model.askMessages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                }
                if model.activeProfile.aiSharing && GeminiCredentials.hasKey { inputBar }
            }
        }
        .navigationTitle(model.loc("KI fragen · \(model.activeProfile.name)", "Ask AI · \(model.activeProfile.name)"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !model.askMessages.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(model.loc("Leeren", "Clear")) { model.clearAsk() }
                }
            }
        }
    }

    @ViewBuilder
    private var headerCard: some View {
        if !GeminiCredentials.hasKey {
            SectionCard(model.loc("Gemini-Schlüssel fehlt", "Gemini key missing")) {
                Text(model.loc("„KI fragen“ nutzt Gemini mit deinem eigenen kostenlosen Schlüssel aus Google AI Studio. Eintragen unter Mehr → KI-Coach. Der Schlüssel bleibt im Schlüsselbund dieses iPhones.", "“Ask AI” uses Gemini with your own free key from Google AI Studio. Add it under More → AI coach. The key stays in this iPhone's keychain."))
                    .font(.footnote).foregroundStyle(Theme.textSecondary)
            }
        } else if !model.activeProfile.aiSharing {
            SectionCard(model.loc("Einmal zustimmen", "Agree once")) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(model.loc("Für gute Antworten schickt Henda das Profil von \(model.activeProfile.name) mit: Laborverlauf mit Datum, Gene, Diagnosen, Medikamente, Allergien, Ziele und – beim iPhone-Profil – Schlaf und Henda-Alter. Das geht an Google (Gemini).", "For good answers Henda sends the profile of \(model.activeProfile.name): lab history with dates, genes, diagnoses, medication, allergies, goals and – for the iPhone profile – sleep and Henda age. This goes to Google (Gemini)."))
                        .font(.footnote).foregroundStyle(Theme.textPrimary)
                    NavigationLink(model.loc("Genau ansehen, was gesendet wird", "See exactly what is sent")) { AIContextPreviewView() }
                        .font(.footnote.weight(.semibold))
                    Button {
                        model.setAISharing(true)
                    } label: {
                        Text(model.loc("Einverstanden – senden erlauben", "Agree – allow sending")).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle(compact: true))
                    Text(model.loc("Jederzeit im Profil wieder abschaltbar.", "Can be switched off any time in the profile."))
                        .font(.caption2).foregroundStyle(Theme.textSecondary)
                }
            }
        } else {
            HStack {
                Image(systemName: "lock.open").foregroundStyle(Theme.textSecondary)
                Text(model.loc("Profil wird an Gemini gesendet · \(model.geminiModelName)", "Profile is sent to Gemini · \(model.geminiModelName)"))
                    .font(.caption).foregroundStyle(Theme.textSecondary)
                Spacer()
                NavigationLink(model.loc("Was?", "What?")) { AIContextPreviewView() }.font(.caption.weight(.semibold))
            }
        }
    }

    private var suggestionList: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(suggestions, id: \.self) { s in
                Button {
                    Task { await model.askAI(s) }
                } label: {
                    Text(s).font(.footnote).foregroundStyle(Theme.textPrimary).multilineTextAlignment(.leading)
                        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func bubble(_ m: CoachMessage) -> some View {
        HStack {
            if m.role == .user { Spacer(minLength: 40) }
            Text(LocalizedStringKey(m.text))
                .font(.subheadline)
                .foregroundStyle(m.role == .user ? Theme.onAccent : Theme.textPrimary)
                .textSelection(.enabled)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(m.role == .user ? Theme.accent : Theme.card))
            if m.role != .user { Spacer(minLength: 20) }
        }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            TextField(model.loc("Frage zu \(model.activeProfile.name) …", "Question about \(model.activeProfile.name) …"), text: $input, axis: .vertical)
                .lineLimit(1...4)
                .focused($focused)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card))
            Button {
                let text = input
                input = ""
                Task { await model.askAI(text) }
            } label: {
                Image(systemName: "arrow.up.circle.fill").font(.title)
            }
            .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || model.askBusy)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Theme.bg)
    }
}
