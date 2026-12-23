import Foundation

/// Fertige DNA-Übersicht aus einer Profil-Datei (Feld `genbericht`, siehe docs/PROFIL-FORMAT.md).
/// Henda zeigt nur, was darin steht, und rechnet nichts. Alles sind Schätzungen, keine Diagnosen.
public struct GeneReport: Codable, Sendable, Equatable {
    public var date: String?
    public var source = ""
    public var headline = ""
    public var summary = ""
    public var limits = ""
    public var sections: [Section] = []

    public struct Section: Codable, Sendable, Equatable {
        public var title: String
        public var intro: String?
        public var compare: [Compare]
        public var scale: [Point]
        public var items: [Item]
        public var note: String?

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            title = try c.decode(String.self, forKey: .title)
            intro = try? c.decode(String.self, forKey: .intro)
            note = try? c.decode(String.self, forKey: .note)
            compare = c.lossyList(Compare.self, forKey: .compare).filter { (1...1000).contains($0.of) && (0...$0.of).contains($0.count) }
            scale = c.lossyList(Point.self, forKey: .scale).filter { !$0.name.isEmpty && $0.value.isFinite }
            items = c.lossyList(Item.self, forKey: .items).filter { !$0.title.isEmpty }
        }

        public var isEmpty: Bool {
            compare.isEmpty && scale.isEmpty && items.isEmpty && (intro ?? "").isEmpty && (note ?? "").isEmpty
        }
    }

    /// „23 von 100“ als Punkte-Bild.
    public struct Compare: Codable, Sendable, Equatable {
        public var label: String
        public var count: Int
        public var of: Int
    }

    /// Lage im Vergleich zu anderen in Standardabweichungen: unter −1 niedriger, über 1 höher.
    public struct Point: Codable, Sendable, Equatable {
        public var name: String
        public var value: Double
    }

    public enum Status: String, Codable, Sendable { case high, watch, good }

    public struct Item: Codable, Sendable, Equatable {
        public var title: String
        public var text: String?
        /// Kurzer Zusatz, z. B. wie gut etwas belegt ist.
        public var tag: String?
        public var status: Status?

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            title = try c.decode(String.self, forKey: .title)
            text = try? c.decode(String.self, forKey: .text)
            tag = try? c.decode(String.self, forKey: .tag)
            status = try? c.decode(Status.self, forKey: .status)
        }
    }

    public init() {}

    enum CodingKeys: String, CodingKey { case date, source, headline, summary, limits, sections }

    /// Tolerant: kaputte oder unbekannte Einträge fallen einzeln weg.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func text(_ key: CodingKeys) -> String { ((try? c.decode(String.self, forKey: key)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        let day = text(.date)
        date = day.isEmpty ? nil : day
        source = text(.source)
        headline = text(.headline)
        summary = text(.summary)
        limits = text(.limits)
        sections = c.lossyList(Section.self, forKey: .sections).filter { !$0.title.isEmpty && !$0.isEmpty }
    }

    public var isEmpty: Bool { sections.isEmpty }
}
