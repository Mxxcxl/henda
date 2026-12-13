import SwiftUI

extension PulsoidLink.State {
    var color: Color {
        switch self {
        case .receiving: return Theme.green
        case .waiting, .connecting, .reconnecting: return Theme.yellow
        case .failed: return Theme.red
        case .off: return Theme.textSecondary
        }
    }
}

/// Apple Watch (oder andere Uhr) über Pulsoid: anmelden, verbinden, trennen.
struct PulsoidPanel: View {
    @Environment(AppModel.self) private var model
    var showIntro = true
    @State private var manualToken = ""
    @State private var showManual = false

    var body: some View {
        let live = model.live
        let pulsoid = live.pulsoid
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "applewatch")
                    .foregroundStyle(Theme.textPrimary)
                Text(model.loc("Apple Watch über Pulsoid", "Apple Watch via Pulsoid"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Circle().fill(pulsoid.state.color).frame(width: 8, height: 8)
            }
            Text(pulsoid.statusText(model.language))
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            if showIntro && !pulsoid.hasToken {
                Text(model.loc(
                    "Die kostenlose App „Pulsoid“ auf iPhone und Apple Watch installieren, dort anmelden und die Messung auf der Uhr starten. Dann hier mit demselben Pulsoid-Konto anmelden.",
                    "Install the free “Pulsoid” app on iPhone and Apple Watch, sign in there and start measuring on the watch. Then sign in here with the same Pulsoid account."
                ))
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            }
            if let error = pulsoid.lastError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(Theme.red)
            }
            HStack(spacing: 10) {
                if !pulsoid.hasToken || pulsoid.isExpired {
                    Button {
                        Task {
                            await pulsoid.signIn()
                            if pulsoid.hasToken { live.startPulsoid() }
                        }
                    } label: {
                        Label(pulsoid.signingIn ? model.loc("Öffne Pulsoid…", "Opening Pulsoid…") : model.loc("Mit Pulsoid anmelden", "Sign in with Pulsoid"), systemImage: "person.crop.circle.badge.checkmark")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle(compact: true))
                    .disabled(pulsoid.signingIn)
                } else {
                    switch pulsoid.state {
                    case .off, .failed:
                        Button {
                            live.startPulsoid()
                        } label: {
                            Label(model.loc("Verbinden", "Connect"), systemImage: "bolt.heart")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PillButtonStyle(compact: true))
                    default:
                        Button {
                            live.stopPulsoid()
                        } label: {
                            Label(model.loc("Trennen", "Disconnect"), systemImage: "xmark")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GhostButtonStyle(compact: true))
                    }
                }
            }
            DisclosureGroup(isExpanded: $showManual) {
                VStack(alignment: .leading, spacing: 8) {
                    SecureField(model.loc("Pulsoid-Token", "Pulsoid token"), text: $manualToken)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.footnote.monospaced())
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
                    Button(model.loc("Token übernehmen", "Use token")) {
                        if pulsoid.useManualToken(manualToken) {
                            manualToken = ""
                            showManual = false
                            live.startPulsoid()
                        }
                    }
                    .buttonStyle(GhostButtonStyle(compact: true))
                    .disabled(manualToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if let url = Pulsoid.authorizeURL(state: "copy", showToken: true) {
                        Link(model.loc("Token bei Pulsoid anzeigen lassen (kostenlos)", "Let Pulsoid show a token (free)"), destination: url)
                            .font(.caption)
                    }
                    Text(model.loc(
                        "Nur nötig, falls die Anmeldung nicht klappt: Link öffnen, anmelden, angezeigten Token kopieren und hier einfügen. Tokens von pulsoid.net/ui/keys gehen nur mit Pulsoid-Abo (BRO). Der Token bleibt im Schlüsselbund dieses iPhones.",
                        "Only needed if sign-in fails: open the link, sign in, copy the token shown and paste it here. Tokens from pulsoid.net/ui/keys need a Pulsoid subscription (BRO). The token stays in this iPhone's keychain."
                    ))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                }
                .padding(.top, 6)
            } label: {
                Text(model.loc("Token lieber selbst einfügen", "Paste token instead"))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            .tint(Theme.textSecondary)
        }
    }
}

/// Abschnitt in den Einstellungen.
struct PulsoidSettingsSection: View {
    @Environment(AppModel.self) private var model
    @State private var confirmSignOut = false

    var body: some View {
        @Bindable var pulsoid = model.live.pulsoid
        Section {
            PulsoidPanel(showIntro: true)
                .padding(.vertical, 4)
            if pulsoid.hasToken {
                Toggle(model.loc("Beim Öffnen automatisch verbinden", "Connect automatically on open"), isOn: $pulsoid.autoConnect)
                if let expires = pulsoid.expiresAt {
                    LabeledContent(model.loc("Zugang gültig bis", "Access valid until"), value: expires.formatted(date: .abbreviated, time: .shortened))
                }
                Button(model.loc("Bei Pulsoid abmelden", "Sign out of Pulsoid"), role: .destructive) { confirmSignOut = true }
                    .confirmationDialog(model.loc("Pulsoid trennen und Token löschen?", "Disconnect Pulsoid and delete token?"), isPresented: $confirmSignOut, titleVisibility: .visible) {
                        Button(model.loc("Abmelden", "Sign out"), role: .destructive) { pulsoid.signOut() }
                    }
            }
        } header: {
            Text(model.loc("Apple Watch live (Pulsoid)", "Apple Watch live (Pulsoid)"))
        } footer: {
            Text(model.loc(
                "Die Apple Watch gibt ihren Puls nicht direkt per Bluetooth frei. Pulsoid schickt ihn über das Internet an Henda. Das braucht Internet und klappt nur, solange Henda geöffnet ist; im Hintergrund trennt iOS die Verbindung, beim Öffnen verbindet Henda neu. Keine RR-Abstände, also keine Live-HRV. Der Puls läuft über Pulsoids Server.",
                "The Apple Watch does not share its heart rate over Bluetooth directly. Pulsoid sends it to Henda over the internet. This needs internet and only works while Henda is open; in the background iOS drops the connection and Henda reconnects when opened. No RR intervals, so no live HRV. Heart rate passes through Pulsoid's servers."
            ))
        }
    }
}
