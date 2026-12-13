import SwiftUI

/// Chat mit dem Coach. Antworten beruhen auf deinen eigenen Kennzahlen
/// (Recovery, HRV, Schlaf, Belastung, Stress, Live-Puls, Vital-Alter).
struct CoachView: View {
    @Environment(AppModel.self) private var model
    @State private var draft = ""
    @State private var confirmClear = false
    @FocusState private var inputFocused: Bool

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.bg.ignoresSafeArea()
                VStack(spacing: 0) {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 12) {
                                CoachIntroCard()
                                ForEach(model.coachMessages) { message in
                                    CoachBubble(message: message)
                                        .id(message.id)
                                }
                                if model.coachBusy {
                                    HStack(spacing: 8) {
                                        ProgressView()
                                        Text(model.loc("Coach denkt nach …", "Coach is thinking …"))
                                            .font(.caption)
                                            .foregroundStyle(Theme.textSecondary)
                                    }
                                    .id("busy")
                                }
                                if let error = model.coachError {
                                    Label(error, systemImage: "exclamationmark.triangle.fill")
                                        .font(.caption)
                                        .foregroundStyle(Theme.yellow)
                                        .padding(10)
                                        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                        }
                        .scrollDismissesKeyboard(.interactively)
                        .onChange(of: model.coachMessages.count) { _, _ in
                            if let last = model.coachMessages.last {
                                withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                            }
                        }
                        .onChange(of: model.coachBusy) { _, busy in
                            if busy { withAnimation { proxy.scrollTo("busy", anchor: .bottom) } }
                        }
                    }
                    suggestions
                    inputBar
                }
            }
            .navigationTitle("Coach")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    PillBadge(text: model.effectiveCoachEngine.label(model.language), color: engineColor)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker(model.loc("Engine", "Engine"), selection: Binding(
                            get: { model.coachEngine },
                            set: { model.coachEngine = $0 }
                        )) {
                            ForEach(CoachEngine.allCases) { engine in
                                Text(engine.label(model.language)).tag(engine)
                            }
                        }
                        Button(model.loc("Verlauf löschen", "Clear history"), role: .destructive) {
                            confirmClear = true
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .confirmationDialog(model.loc("Gesamten Coach-Verlauf löschen?", "Delete the entire coach history?"), isPresented: $confirmClear, titleVisibility: .visible) {
                Button(model.loc("Löschen", "Delete"), role: .destructive) { model.clearCoach() }
            }
            .onAppear(perform: takePrefill)
            .onChange(of: model.coachPrefill) { _, _ in takePrefill() }
        }
    }

    private var engineColor: Color {
        switch model.effectiveCoachEngine {
        case .claude: return Theme.orange
        case .gemini: return Theme.strainBlue
        case .apple: return Theme.teal
        case .rules, .automatic: return Theme.textSecondary
        }
    }

    private func takePrefill() {
        if let prefill = model.coachPrefill {
            draft = prefill
            model.coachPrefill = nil
            inputFocused = true
        }
    }

    @ViewBuilder
    private var suggestions: some View {
        if model.coachMessages.count < 2 && !model.coachBusy {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CoachRules.suggestions(model.language), id: \.self) { suggestion in
                        Button {
                            send(suggestion)
                        } label: {
                            Text(suggestion)
                                .font(.caption)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(Theme.cardElevated))
                                .foregroundStyle(Theme.textPrimary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.bottom, 8)
        }
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField(model.loc("Frag etwas zu Training, Schlaf, Stress …", "Ask about training, sleep, stress …"), text: $draft, axis: .vertical)
                .lineLimit(1...5)
                .focused($inputFocused)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.card))
                .submitLabel(.send)
                .onSubmit { send(draft) }
            Button {
                send(draft)
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(canSend ? Theme.teal : Theme.textSecondary)
            }
            .disabled(!canSend)
            .accessibilityLabel(model.loc("Senden", "Send"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Theme.bg)
    }

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !model.coachBusy
    }

    private func send(_ text: String) {
        let message = text
        draft = ""
        Task { await model.sendCoach(message) }
    }
}

// MARK: - Einleitung

private struct CoachIntroCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles").foregroundStyle(Theme.teal)
                    Text(model.loc("Antworten zu deinen eigenen Daten", "Answers about your own data"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
                Text(engineNote)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(model.loc("Kein Ersatz für ärztlichen Rat. Bei Brustschmerz, Atemnot oder Ohnmacht sofort den Notruf (112) wählen.", "Not a substitute for medical advice. For chest pain, shortness of breath or fainting call emergency services immediately."))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary.opacity(0.8))
            }
        }
    }

    private var engineNote: String {
        switch model.effectiveCoachEngine {
        case .claude:
            return model.loc(
                "Claude (Anthropic) über deinen eigenen API-Schlüssel. Deine Frage und eine Zusammenfassung deiner Kennzahlen gehen dafür an Anthropic. Ist das Hauptmodell nicht verfügbar oder lehnt ab, darf Anthropic automatisch ein Ausweichmodell nutzen.",
                "Claude (Anthropic) via your own API key. Your question and a summary of your metrics are sent to Anthropic. If the main model is unavailable or declines, Anthropic may automatically use a fallback model."
            )
        case .gemini:
            return model.loc(
                "Gemini (Google) über deinen eigenen AI-Studio-Schlüssel, Gratisstufe mit Limits. Deine Frage und eine Zusammenfassung deiner Kennzahlen gehen dafür an Google. Außerhalb von EU/EWR, Schweiz und UK darf Google Gratis-Anfragen zum Training nutzen und von Menschen lesen lassen.",
                "Gemini (Google) via your own AI Studio key, free tier with limits. Your question and a summary of your metrics are sent to Google. Outside the EU/EEA, Switzerland and the UK, Google may use free-tier requests for training and have humans read them."
            )
        case .apple:
            return model.loc(
                "Apples Sprachmodell direkt auf dem iPhone – nichts verlässt das Gerät. Das Modell ist klein; für ausführliche Antworten kannst du unter Mehr → Coach einen Gemini-Schlüssel (gratis) oder Claude-Schlüssel hinterlegen.",
                "Apple's language model right on the iPhone – nothing leaves the device. The model is small; for detailed answers you can add a Gemini key (free) or Claude key under More → Coach."
            )
        case .rules, .automatic:
            return model.loc(
                "Offline-Coach mit festen Regeln aus deinen Kennzahlen – ohne KI, ohne Internet. Für freie Antworten: Gemini-Schlüssel (gratis) oder Claude-Schlüssel unter Mehr → Coach oder ein iPhone mit Apple Intelligence.",
                "Offline coach with fixed rules based on your metrics – no AI, no internet. For free-form answers: add a Gemini key (free) or Claude key under More → Coach or use an iPhone with Apple Intelligence."
            )
        }
    }
}

// MARK: - Sprechblase

private struct CoachBubble: View {
    let message: CoachMessage

    var body: some View {
        let isUser = message.role == .user
        HStack {
            if isUser { Spacer(minLength: 40) }
            VStack(alignment: isUser ? .trailing : .leading, spacing: 4) {
                Text(rendered)
                    .font(.subheadline)
                    .foregroundStyle(isUser ? Color.black : Theme.textPrimary)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(isUser ? Theme.teal : Theme.card)
                    )
                HStack(spacing: 4) {
                    Text(Fmt.clock(message.date))
                    if !isUser, let engine = message.engine.flatMap(CoachEngine.init(rawValue:)) {
                        Text("· \(engine.label(Fmt.language))")
                    }
                }
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
            }
            if !isUser { Spacer(minLength: 40) }
        }
    }

    /// Einfaches Markdown (fett, kursiv, Links), Zeilenumbrüche bleiben erhalten.
    private var rendered: AttributedString {
        (try? AttributedString(
            markdown: message.text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )) ?? AttributedString(message.text)
    }
}
