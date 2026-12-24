import SwiftUI
import UIKit

// Henda 0.4: Effekte, die das Benutzen angenehm machen – Druck-Feedback,
// Haptik, hochzählende Zahlen, Konfetti. Alles schwarz-weiß.

// MARK: - Haptik

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func soft() { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
    static func rigid() { UIImpactFeedbackGenerator(style: .rigid).impactOccurred() }
    static func select() { UISelectionFeedbackGenerator().selectionChanged() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

// MARK: - Animierte Anzeigen abschaltbar (für ImageRenderer)

private struct GaugesAnimateKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// false = Ringe sofort voll zeichnen (Bilder zum Teilen haben kein onAppear).
    var gaugesAnimate: Bool {
        get { self[GaugesAnimateKey.self] }
        set { self[GaugesAnimateKey.self] = newValue }
    }
}

// MARK: - Knöpfe

/// Weißer Pillen-Knopf mit schwarzer Schrift, gibt beim Drücken nach.
struct PillButtonStyle: ButtonStyle {
    var fill: Color = Theme.accent
    var text: Color = Theme.onAccent
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? .subheadline.weight(.semibold) : .headline)
            .foregroundStyle(text)
            .padding(.horizontal, compact ? 14 : 20)
            .padding(.vertical, compact ? 8 : 13)
            .background(Capsule().fill(fill))
            .shadow(color: fill.opacity(configuration.isPressed ? 0.1 : 0.22), radius: 12, y: 2)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { Haptics.tap() }
            }
    }
}

/// Umriss-Knopf (zweite Wahl neben einem weißen Knopf).
struct GhostButtonStyle: ButtonStyle {
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? .subheadline.weight(.semibold) : .headline)
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, compact ? 14 : 20)
            .padding(.vertical, compact ? 8 : 13)
            .background(Capsule().fill(Color.white.opacity(configuration.isPressed ? 0.12 : 0.05)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { Haptics.soft() }
            }
    }
}

/// Karten und Kacheln: sinken beim Drücken leicht ein.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .brightness(configuration.isPressed ? 0.05 : 0)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { Haptics.soft() }
            }
    }
}

// MARK: - Scroll-Effekt

extension View {
    /// Auch lange Karten bleiben beim Scrollen vollständig scharf und lesbar.
    func scrollReveal() -> some View {
        self
    }

    /// Erscheinen mit leichtem Hochgleiten (für Listen mit Verzögerung je Zeile).
    func appear(delay: Double = 0) -> some View {
        modifier(AppearModifier(delay: delay))
    }
}

private struct AppearModifier: ViewModifier {
    let delay: Double
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 12)
            .onAppear {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.85).delay(delay)) { shown = true }
            }
    }
}

// MARK: - Zahlen

/// Zahlen werden sofort scharf angezeigt; kein verwaschener Zwischenstand.
struct CountUpText: View {
    let value: Double
    var format: String = "%.0f"
    var suffix: String = ""
    var font: Font = .system(size: 48, weight: .bold, design: .rounded)
    var color: Color = Theme.textPrimary

    var body: some View {
        Text(String(format: format, value) + suffix)
            .font(font)
            .monospacedDigit()
            .foregroundStyle(color)
    }
}

// MARK: - Konfetti (für Abzeichen und Serien)

/// Schwarz-weißes Konfetti. `trigger` ändern → neue Salve.
struct ConfettiView: View {
    var trigger: Int
    @State private var start: Date?

    private struct Piece {
        let x: Double, vx: Double, vy: Double, spin: Double, size: Double, gray: Double, round: Bool
    }

    private static let pieces: [Piece] = {
        var rng = SystemRandomNumberGenerator()
        return (0..<70).map { _ in
            Piece(x: Double.random(in: 0.2...0.8, using: &rng),
                  vx: Double.random(in: -0.55...0.55, using: &rng),
                  vy: Double.random(in: -1.25 ... -0.7, using: &rng),
                  spin: Double.random(in: -8...8, using: &rng),
                  size: Double.random(in: 5...10, using: &rng),
                  gray: Double.random(in: 0.55...1, using: &rng),
                  round: Bool.random(using: &rng))
        }
    }()

    var body: some View {
        TimelineView(.animation(paused: start == nil)) { timeline in
            Canvas { ctx, size in
                guard let start else { return }
                let t = timeline.date.timeIntervalSince(start)
                guard t < 2.4 else { return }
                for p in Self.pieces {
                    let x = (p.x + p.vx * t) * size.width
                    let y = size.height * (0.75 + p.vy * t + 0.9 * t * t)
                    let alpha = max(0, 1 - t / 2.4)
                    var c = ctx
                    c.translateBy(x: x, y: y)
                    c.rotate(by: .radians(p.spin * t))
                    let rect = CGRect(x: -p.size / 2, y: -p.size / 4, width: p.size, height: p.round ? p.size : p.size / 2)
                    let path = p.round ? Path(ellipseIn: rect) : Path(rect)
                    c.fill(path, with: .color(Color(white: p.gray).opacity(alpha)))
                }
            }
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) { _, _ in
            start = Date()
            Haptics.success()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { start = nil }
        }
    }
}

// MARK: - Segment-Auswahl (Pillen)

/// Pillen-Umschalter wie bei Bevel (z. B. HF · HRV · Atmung · SpO₂).
struct PillPicker<Value: Hashable>: View {
    let options: [(value: Value, label: String)]
    @Binding var selection: Value
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options.indices, id: \.self) { i in
                let option = options[i]
                let selected = option.value == selection
                Button {
                    Haptics.select()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { selection = option.value }
                } label: {
                    Text(option.label)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selected ? Theme.onAccent : Theme.textSecondary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background {
                            if selected {
                                Capsule().fill(Theme.accent).matchedGeometryEffect(id: "pill", in: ns)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(Color.white.opacity(0.06)))
    }
}

// MARK: - Kopfzeile großer Kennzahlen (Bevel-Stil)

/// Große Prozentzahl mit Bewertung und Untertitel – Kopf der Detailseiten.
struct HeroScore: View {
    let value: Double
    var suffix: String = "%"
    let rating: String
    var ratingColor: Color = Theme.textPrimary
    var caption: String? = nil

    var body: some View {
        VStack(spacing: 6) {
            CountUpText(value: value, suffix: suffix, font: .system(size: 64, weight: .bold, design: .rounded))
            Text(rating)
                .font(.headline)
                .foregroundStyle(ratingColor)
            if let caption {
                Text(caption)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Kleiner Balken 0–1 (für Komponenten-Kacheln).
struct MiniBar: View {
    let fraction: Double
    var color: Color = Theme.accent
    @State private var shown = 0.0

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule().fill(color).frame(width: max(4, geo.size.width * shown))
            }
        }
        .frame(height: 5)
        .onAppear { withAnimation(.easeOut(duration: 0.9)) { shown = Stats.clamp(fraction, 0, 1) } }
        .onChange(of: fraction) { _, f in withAnimation(.spring) { shown = Stats.clamp(f, 0, 1) } }
    }
}

// MARK: - Bildschirmfotos

extension View {
    /// Nur für automatische Simulator-Fotos (`-hendaScroll 800`): Seite nach dem Laden nach unten schieben.
    @ViewBuilder
    func screenshotScroll() -> some View {
        if ProcessInfo.processInfo.arguments.contains("-hendaScreenshotDemo"), #available(iOS 18.0, *) {
            modifier(ScreenshotScroll())
        } else {
            self
        }
    }
}

@available(iOS 18.0, *)
private struct ScreenshotScroll: ViewModifier {
    @State private var position = ScrollPosition()

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .task {
                let y = UserDefaults.standard.double(forKey: "hendaScroll")
                guard y > 0 else { return }
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                position.scrollTo(y: y)
            }
    }
}
