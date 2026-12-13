import SwiftUI
import CoreImage.CIFilterBuiltins

/// „Henda teilen“: Link und QR-Code. Ehrlich, was beim Gegenüber dann geht.
struct ShareAppView: View {
    @Environment(AppModel.self) private var model
    static let webURL = URL(string: "https://mxxcxl.github.io/henda/")!
    static let releasesURL = URL(string: "https://github.com/Mxxcxl/henda/releases/latest")!

    @State private var showQR = true

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 12) {
                    if let qr = Self.qrImage(Self.webURL.absoluteString) {
                        Image(uiImage: qr)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 220, height: 220)
                            .padding(14)
                            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.white))
                            .shadow(color: .white.opacity(0.15), radius: 24)
                            .scaleEffect(showQR ? 1 : 0.85)
                            .opacity(showQR ? 1 : 0)
                    }
                    Text("mxxcxl.github.io/henda")
                        .font(.system(.headline, design: .monospaced))
                        .foregroundStyle(Theme.textPrimary)
                    Text(model.loc("Kamera aufs QR halten – öffnet die Web-App.", "Point a camera at the QR – opens the web app."))
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)

                ShareLink(item: Self.webURL,
                          subject: Text("Henda"),
                          message: Text(model.loc("Henda – Recovery, Schlaf, Herz und Coach. Läuft im Browser, auf dem iPhone über Teilen → Zum Home-Bildschirm.", "Henda – recovery, sleep, heart and coach. Runs in the browser; on iPhone use Share → Add to Home Screen."))) {
                    Label(model.loc("Web-App-Link teilen", "Share web app link"), systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle())

                ShareLink(item: Self.releasesURL,
                          message: Text(model.loc("Henda als iPhone-App (IPA zum Selbst-Installieren mit Sideloadly oder SideStore):", "Henda as an iPhone app (IPA to install yourself with Sideloadly or SideStore):"))) {
                    Label(model.loc("iPhone-App (IPA) teilen", "Share iPhone app (IPA)"), systemImage: "iphone")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(GhostButtonStyle())

                SectionCard(model.loc("Was der andere bekommt", "What the other person gets")) {
                    VStack(alignment: .leading, spacing: 10) {
                        point("globe", model.loc("Web-App: sofort, kostenlos, auf jedem Handy. Daten bleiben auf deren Gerät. Kein Apple Health (das kann nur eine echte App).", "Web app: instant, free, on any phone. Data stays on their device. No Apple Health (only a real app can do that)."))
                        point("iphone", model.loc("iPhone-App: Sie müssen die IPA selbst mit ihrer eigenen Apple-ID installieren (Sideloadly oder SideStore) – auch bei ihnen läuft sie dann 7 Tage und muss erneuert werden.", "iPhone app: they must install the IPA themselves with their own Apple ID (Sideloadly or SideStore) – it then also lasts 7 days and must be refreshed."))
                        point("checkmark.seal", model.loc("Einfach per Link installieren (TestFlight) geht nur mit einem Apple-Entwicklerkonto (99 €/Jahr).", "One-tap install by link (TestFlight) requires an Apple Developer account (€99/year)."))
                        point("lock.shield", model.loc("Geteilt wird nur der Link – nie deine Daten.", "Only the link is shared – never your data."))
                    }
                }
            }
            .padding(16)
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle(model.loc("Henda teilen", "Share Henda"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            showQR = false
            withAnimation(.spring(response: 0.6, dampingFraction: 0.7)) { showQR = true }
        }
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .frame(width: 22)
                .foregroundStyle(Theme.textPrimary)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    static func qrImage(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
