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

/// Echte, mitgelieferte Fotos; jede Rezept-ID hat eine feste Zuordnung im Fotokatalog.
/// Keine Netzabfrage und keine profilabhängigen Suchbegriffe.
struct DishPicture: View {
    let recipe: Recipe

    var body: some View {
        GeometryReader { geo in
            let photos = DishPhotoStore.catalog[recipe.id] ?? []
            let count = max(1, photos.count)
            let width = max(0, (geo.size.width - CGFloat(count - 1) * 2) / CGFloat(count))
            HStack(spacing: 2) {
                if photos.isEmpty {
                    Text("Foto nicht verfügbar")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.cardElevated)
                }
                ForEach(Array(photos.enumerated()), id: \.offset) { _, photo in
                    if let image = DishPhotoStore.image(photo.file) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: width, height: geo.size.height)
                            .clipped()
                    } else {
                        Text("Foto nicht verfügbar")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Theme.cardElevated)
                    }
                }
            }
        }
        .accessibilityLabel("Gerichtsfoto: \(recipe.name), Serviervorschlag")
    }
}

private struct DishPhoto: Decodable {
    let file: String
    let author: String
    let source: String
    let license: String
    let licenseURL: String
}

private enum DishPhotoStore {
    static let catalog: [String: [DishPhoto]] = {
        guard let url = Bundle.main.url(forResource: "catalog", withExtension: "json", subdirectory: "photos"),
              let data = try? Data(contentsOf: url),
              let photos = try? JSONDecoder().decode([String: [DishPhoto]].self, from: data) else { return [:] }
        return photos
    }()
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 32 * 1024 * 1024
        return cache
    }()

    static func image(_ file: String) -> UIImage? {
        if let hit = cache.object(forKey: file as NSString) { return hit }
        guard let url = Bundle.main.url(forResource: file, withExtension: nil, subdirectory: "photos"),
              let image = UIImage(contentsOfFile: url.path) else { return nil }
        cache.setObject(image, forKey: file as NSString, cost: image.cgImage.map { $0.bytesPerRow * $0.height } ?? 0)
        return image
    }
}

struct DishPhotoCredit: View {
    let recipe: Recipe

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Serviervorschlag · Zubereitung, Beilagen und Mengen können abweichen.")
            ForEach(Array((DishPhotoStore.catalog[recipe.id] ?? []).enumerated()), id: \.offset) { _, photo in
                if let source = URL(string: photo.source), let license = URL(string: photo.licenseURL) {
                    HStack(spacing: 4) {
                        Link("Foto: " + photo.author, destination: source)
                        Text("·")
                        Link(photo.license, destination: license)
                    }
                }
            }
            Text("Skaliert und für die Ansicht zugeschnitten.")
        }
        .font(.caption2)
        .foregroundStyle(Theme.textTertiary)
    }
}
