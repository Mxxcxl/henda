import SwiftUI

/// Einzelbild eines Lebensmittels (App/Food, Fluent Emoji 3D).
struct FoodImage: View {
    let name: String?

    var body: some View {
        if let name, let image = Self.load(name) {
            Image(uiImage: image).resizable().scaledToFit()
        } else {
            Image(systemName: "fork.knife").resizable().scaledToFit().padding(8).foregroundStyle(Theme.textTertiary)
        }
    }

    private static let cache = NSCache<NSString, UIImage>()

    static func load(_ name: String) -> UIImage? {
        if let hit = cache.object(forKey: name as NSString) { return hit }
        guard let url = Bundle.main.url(forResource: "food-\(name)", withExtension: "png"), let image = UIImage(contentsOfFile: url.path) else { return nil }
        cache.setObject(image, forKey: name as NSString)
        return image
    }
}

/// Bild eines Gerichts: Zutaten auf Teller, in der Schüssel oder auf dem Brett.
struct DishPicture: View {
    let pictures: [String]
    let vessel: DishArt.Vessel
    var background = true

    init(recipe: Recipe, background: Bool = true) {
        pictures = DishArt.pictures(for: recipe)
        vessel = DishArt.vessel(for: recipe)
        self.background = background
    }

    /// (x, y, Größe) relativ zur Bildhöhe, von hinten nach vorn; das letzte gehört zur Hauptzutat.
    private var layout: [(CGFloat, CGFloat, CGFloat)] {
        switch pictures.count {
        case 1: return [(0, 0, 0.62)]
        case 2: return [(0.20, -0.06, 0.44), (-0.13, 0.03, 0.52)]
        case 3: return [(-0.24, -0.08, 0.40), (0.25, -0.07, 0.40), (0, 0.05, 0.50)]
        case 4: return [(0, -0.17, 0.36), (-0.29, -0.03, 0.38), (0.29, -0.02, 0.38), (0, 0.08, 0.47)]
        default: return [(-0.15, -0.17, 0.34), (0.17, -0.17, 0.34), (-0.33, 0.01, 0.36), (0.33, 0.02, 0.36), (0, 0.07, 0.46)]
        }
    }

    var body: some View {
        GeometryReader { geo in
            let h = min(geo.size.height, geo.size.width * 0.86)
            ZStack {
                if background {
                    LinearGradient(colors: [tone.opacity(0.34), tone.opacity(0.10)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Circle().fill(.white.opacity(0.10)).blur(radius: h * 0.16).frame(width: h * 0.9, height: h * 0.9).offset(x: -h * 0.4, y: -h * 0.45)
                }
                dish(h)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .accessibilityHidden(true)
    }

    private var tone: Color {
        switch pictures.first ?? "" {
        case "broccoli", "leafy-green", "green-salad", "cucumber", "avocado", "pea-pod", "herb", "green-apple": return Color(hex: 0x4CC38A)
        case "fish", "sushi", "shrimp", "blueberries", "glass-of-milk", "bowl-with-spoon": return Color(hex: 0x5AA9FF)
        case "tomato", "strawberry", "red-apple", "bell-pepper", "hot-pepper", "cut-of-meat", "beans": return Color(hex: 0xFF7B6B)
        case "eggplant", "grapes", "onion": return Color(hex: 0x9D8CFF)
        default: return Theme.foodOrange
        }
    }

    @ViewBuilder
    private func dish(_ h: CGFloat) -> some View {
        switch vessel {
        case .plate:
            ZStack {
                Ellipse().fill(.black.opacity(0.35)).frame(width: h * 1.12, height: h * 0.62).blur(radius: h * 0.05).offset(y: h * 0.17)
                Ellipse().fill(LinearGradient(colors: [Color(hex: 0xF4F4F8), Color(hex: 0xC9CBD6)], startPoint: .top, endPoint: .bottom)).frame(width: h * 1.1, height: h * 0.62).offset(y: h * 0.12)
                Ellipse().fill(LinearGradient(colors: [Color(hex: 0xD9DBE4), Color(hex: 0xF1F2F7)], startPoint: .top, endPoint: .bottom)).frame(width: h * 0.82, height: h * 0.42).offset(y: h * 0.12)
                items(h, dy: -h * 0.02, k: 0.86)
            }
        case .bowl:
            ZStack {
                Ellipse().fill(.black.opacity(0.35)).frame(width: h * 0.86, height: h * 0.2).blur(radius: h * 0.05).offset(y: h * 0.42)
                Ellipse().fill(Color(hex: 0x23252E)).frame(width: h * 1.02, height: h * 0.34).offset(y: h * 0.06)
                items(h, dy: -h * 0.08, k: 0.8)
                BowlShape().fill(LinearGradient(colors: [Color(hex: 0xF6F6FA), Color(hex: 0xB9BCCB)], startPoint: .top, endPoint: .bottom))
                    .frame(width: h * 1.02, height: h * 0.36).offset(y: h * 0.24)
            }
        case .board:
            ZStack {
                RoundedRectangle(cornerRadius: h * 0.12).fill(.black.opacity(0.35)).frame(width: h * 1.18, height: h * 0.4).blur(radius: h * 0.05).offset(y: h * 0.24)
                RoundedRectangle(cornerRadius: h * 0.1).fill(LinearGradient(colors: [Color(hex: 0xC98F5A), Color(hex: 0x8E5B34)], startPoint: .top, endPoint: .bottom)).frame(width: h * 1.2, height: h * 0.4).offset(y: h * 0.2)
                RoundedRectangle(cornerRadius: h * 0.09).strokeBorder(.white.opacity(0.18), lineWidth: 1).frame(width: h * 1.2, height: h * 0.4).offset(y: h * 0.2)
                items(h, dy: 0, k: 0.9)
            }
        }
    }

    private func items(_ h: CGFloat, dy: CGFloat, k: CGFloat) -> some View {
        let spots = layout
        // Hauptzutat steht in `pictures` vorn, gezeichnet wird sie zuletzt.
        let order = Array(pictures.dropFirst().prefix(spots.count - 1)) + [pictures.first ?? "green-salad"]
        return ZStack {
            ForEach(Array(zip(order, spots).enumerated()), id: \.offset) { _, item in
                FoodImage(name: item.0)
                    .frame(width: h * item.1.2 * k * 1.05, height: h * item.1.2 * k * 1.05)
                    .shadow(color: .black.opacity(0.28), radius: h * 0.025, y: h * 0.02)
                    .offset(x: h * item.1.0 * k * 1.1, y: h * item.1.1 * k + dy)
            }
        }
    }
}

private struct BowlShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.midX, y: r.minY + r.height * 0.42))
        p.addCurve(to: CGPoint(x: r.midX + r.width * 0.2, y: r.maxY), control1: CGPoint(x: r.maxX, y: r.minY + r.height * 0.55), control2: CGPoint(x: r.midX + r.width * 0.36, y: r.maxY))
        p.addLine(to: CGPoint(x: r.midX - r.width * 0.2, y: r.maxY))
        p.addCurve(to: CGPoint(x: r.minX, y: r.minY), control1: CGPoint(x: r.midX - r.width * 0.36, y: r.maxY), control2: CGPoint(x: r.minX, y: r.minY + r.height * 0.55))
        p.closeSubpath()
        return p
    }
}
