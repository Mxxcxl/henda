import SwiftUI

/// Vollbild für „antippen → groß“: Diagramme und Karten in groß, mit Schließen-Knopf.
/// Inhalt bleibt interaktiv (Fadenkreuz, Zoom, Scrollen).
struct ExpandedPanel<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model
    let title: String
    var subtitle: String?
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(2)
                        if let subtitle {
                            Text(subtitle.uppercased())
                                .font(.system(.caption, design: .rounded).weight(.semibold))
                                .kerning(1.1)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .foregroundStyle(Theme.onAccent)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Theme.accent))
                    }
                    .accessibilityLabel(model.loc("Schließen", "Close"))
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 8)
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        content
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 32)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

/// Kleiner runder „Vergrößern“-Knopf für Kartenköpfe.
struct ExpandButton: View {
    @Environment(AppModel.self) private var model
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color.white.opacity(0.08)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(model.loc("Groß anzeigen", "Show large"))
    }
}
