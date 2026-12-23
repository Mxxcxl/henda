import Foundation

/// Herkunft aus der DNA als fertiges Ergebnis aus einer Profil-Datei (Feld `herkunft`, siehe docs/PROFIL-FORMAT.md).
/// Henda rechnet hier nichts und wertet keine Rohdatei aus. Alles sind Schätzungen: Sie sagen, welchen heutigen
/// Gruppen die DNA ähnelt, nicht, in welchem Land die Vorfahren lebten.
public struct OriginData: Codable, Sendable, Equatable {
    public var date: String?
    public var source = ""
    public var headline = ""
    public var summary = ""
    public var limits = ""
    public var regions: [Region] = []
    public var countries: [Country] = []
    public var places: [Place] = []
    public var parts: [Part] = []
    public var lines: [Line] = []
    public var facts: [Fact] = []
    public var parents: [Half] = []

    /// Heutige Region mit Anteil; die Fläche ist eine grobe Ellipse (Mitte in Grad, Maße in Längengraden).
    public struct Region: Codable, Sendable, Equatable, Identifiable {
        public var name: String
        public var group: String?
        public var percent: Double
        public var note: String?
        public var lon: Double
        public var lat: Double
        public var width: Double
        public var height: Double
        public var turn: Double?
        public var id: String { name }

        var isValid: Bool {
            !name.isEmpty && (0...100).contains(percent) && abs(lon) <= 180 && abs(lat) < 80
                && (0.5...90).contains(width) && (0.5...90).contains(height) && (turn ?? 0).isFinite
        }
    }

    /// Land mit Stufe: 4 am ähnlichsten (bzw. besonders häufig) … 1 kleine, alte Spur (bzw. selten).
    public struct Country: Codable, Sendable, Equatable, Identifiable {
        public var code: String
        public var level: Int
        public var note: String?
        public var id: String { code }
    }

    public struct Place: Codable, Sendable, Equatable, Identifiable {
        public var name: String
        public var lon: Double
        public var lat: Double
        public var id: String { name }
    }

    public struct Part: Codable, Sendable, Equatable, Identifiable {
        public var name: String
        public var percent: Double
        public var plusMinus: Double?
        public var note: String?
        public var id: String { name }
    }

    public enum Side: String, Codable, Sendable { case father, mother }

    public struct Line: Codable, Sendable, Equatable, Identifiable {
        public var side: Side
        public var group: String
        public var title: String?
        public var note: String?
        public var countries: [Country]
        public var id: String { side.rawValue }

        public init(side: Side, group: String, title: String? = nil, note: String? = nil, countries: [Country] = []) {
            self.side = side
            self.group = group
            self.title = title
            self.note = note
            self.countries = countries
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            side = try c.decode(Side.self, forKey: .side)
            group = (try? c.decode(String.self, forKey: .group)) ?? ""
            title = try? c.decode(String.self, forKey: .title)
            note = try? c.decode(String.self, forKey: .note)
            countries = OriginData.clean(c.lossyList(Country.self, forKey: .countries))
        }
    }

    /// Was ein Elternteil beigetragen hat. `side` fehlt, solange offen ist, ob es Vater oder Mutter ist.
    /// Anteile beziehen sich auf die ganze eigene DNA; Fläche und Farbe stehen bei der gleichnamigen Region.
    public struct Half: Codable, Sendable, Equatable, Identifiable {
        public struct Share: Codable, Sendable, Equatable, Identifiable {
            public var name: String
            public var percent: Double
            public var id: String { name }
        }

        public var name: String
        public var side: Side?
        public var note: String?
        public var regions: [Share]
        public var id: String { name }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = try c.decode(String.self, forKey: .name)
            side = try? c.decode(Side.self, forKey: .side)
            note = try? c.decode(String.self, forKey: .note)
            regions = c.lossyList(Share.self, forKey: .regions).filter { $0.percent > 0 && $0.percent <= 100 }.sorted { $0.percent > $1.percent }
        }
    }

    public enum Parent: String, Codable, Sendable, CaseIterable { case both, mother, father }
    public enum Certainty: String, Codable, Sendable { case high, medium, low }

    public struct Fact: Codable, Sendable, Equatable, Identifiable {
        public var from: Parent
        public var title: String
        public var value: String?
        public var note: String?
        public var sure: Certainty
        public var id: String { from.rawValue + title }

        public init(from parent: Parent, title: String, value: String? = nil, note: String? = nil, sure: Certainty = .low) {
            from = parent
            self.title = title
            self.value = value
            self.note = note
            self.sure = sure
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            title = try c.decode(String.self, forKey: .title)
            from = (try? c.decode(Parent.self, forKey: .from)) ?? .both
            value = try? c.decode(String.self, forKey: .value)
            note = try? c.decode(String.self, forKey: .note)
            sure = (try? c.decode(Certainty.self, forKey: .sure)) ?? .low
        }
    }

    public init() {}

    enum CodingKeys: String, CodingKey { case date, source, headline, summary, limits, regions, countries, places, parts, lines, facts, parents }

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
        regions = c.lossyList(Region.self, forKey: .regions).filter(\.isValid).sorted { $0.percent > $1.percent }
        countries = Self.clean(c.lossyList(Country.self, forKey: .countries))
        places = c.lossyList(Place.self, forKey: .places).filter { !$0.name.isEmpty && abs($0.lon) <= 180 && abs($0.lat) < 80 }
        parts = c.lossyList(Part.self, forKey: .parts).filter { !$0.name.isEmpty && (0...100).contains($0.percent) }
        var sides = Set<String>()
        lines = c.lossyList(Line.self, forKey: .lines).filter { !$0.group.isEmpty && sides.insert($0.id).inserted }
        facts = c.lossyList(Fact.self, forKey: .facts).filter { !$0.title.isEmpty }
        let known = Set(regions.map(\.name))
        var names = Set<String>()
        parents = c.lossyList(Half.self, forKey: .parents).prefix(2).map { half in
            var half = half
            half.regions.removeAll { !known.contains($0.name) }
            return half
        }
        .filter { !$0.name.isEmpty && !$0.regions.isEmpty && names.insert($0.name).inserted }
    }

    static func clean(_ list: [Country]) -> [Country] {
        var seen = Set<String>()
        return list.map { Country(code: $0.code.uppercased(), level: $0.level, note: $0.note) }
            .filter { (1...4).contains($0.level) && WorldMap.has($0.code) && seen.insert($0.code).inserted }
            .sorted { $0.level != $1.level ? $0.level > $1.level : $0.code < $1.code }
    }

    public var isEmpty: Bool { regions.isEmpty && countries.isEmpty && parts.isEmpty && lines.isEmpty && facts.isEmpty }

    public func line(_ side: Side) -> Line? { lines.first { $0.side == side } }

    /// Region mit fester Farbnummer; mit Elternteil nur dessen Regionen und Anteile.
    public struct Shown: Sendable, Equatable, Identifiable {
        public var index: Int
        public var region: Region
        public var id: String { region.name }
    }

    public func shown(for parent: String?) -> [Shown] {
        let all = regions.enumerated().map { Shown(index: $0.offset, region: $0.element) }
        guard let half = parents.first(where: { $0.name == parent }) else { return all }
        return all.compactMap { item in
            guard let share = half.regions.first(where: { $0.name == item.region.name }) else { return nil }
            var item = item
            item.region.percent = share.percent
            return item
        }
    }
}

struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

extension KeyedDecodingContainer {
    /// Liste lesen, einzelne kaputte Einträge überspringen.
    func lossyList<T: Decodable>(_ type: T.Type, forKey key: Key) -> [T] {
        ((try? decode([Lossy<T>].self, forKey: key)) ?? []).compactMap(\.value)
    }
}

// MARK: - Kartengeometrie

/// Weltkarte in Mercator-Einheiten (ganze Welt = `width` breit). Liegt in der App, lädt nichts nach.
public enum WorldMap {
    public struct Point: Sendable, Equatable {
        public var x: Double
        public var y: Double
        public init(x: Double, y: Double) { self.x = x; self.y = y }
    }

    public struct Box: Sendable, Equatable {
        public var x: Double, y: Double, width: Double, height: Double
        public init(x: Double, y: Double, width: Double, height: Double) {
            self.x = x; self.y = y; self.width = width; self.height = height
        }
        public func contains(_ p: Point) -> Bool { p.x >= x && p.x <= x + width && p.y >= y && p.y <= y + height }
        func union(_ o: Box) -> Box {
            let x0 = min(x, o.x), y0 = min(y, o.y)
            return Box(x: x0, y: y0, width: max(x + width, o.x + o.width) - x0, height: max(y + height, o.y + o.height) - y0)
        }
    }

    public struct Shape: Sendable {
        public let rings: [[Point]]
        /// Rahmen und Mitte der größten Fläche (für Ausschnitt und Schrift).
        public let box: Box
        public let center: Point
    }

    public static let width = WorldMapData.width
    /// Verhältnis Breite zu Höhe der Nahansicht.
    public static let ratio = 1.12
    public static let world = Box(x: 0, y: 560, width: 4000, height: 2130)

    public static func has(_ code: String) -> Bool { WorldMapData.land[code] != nil }

    public static let shapes: [String: Shape] = WorldMapData.land.compactMapValues { shape(parse($0)) }
    public static let otherRings: [[Point]] = parse(WorldMapData.other)

    public static func project(lon: Double, lat: Double) -> Point {
        Point(x: (lon + 180) / 360 * width,
              y: width / 2 - width / (2 * Double.pi) * log(tan(Double.pi / 4 + lat * Double.pi / 360)))
    }

    /// Pfad „M x yl dx dy…z“ in absolute Punkte; Zahlen sind durch Leerzeichen oder das Minus getrennt.
    static func parse(_ path: String) -> [[Point]] {
        path.split(separator: "z").compactMap { part in
            var numbers: [Double] = []
            var value = 0
            var negative = false
            var open = false
            func close() { if open { numbers.append(Double(negative ? -value : value)); value = 0; negative = false; open = false } }
            for byte in part.utf8 {
                switch byte {
                case 48...57: value = value * 10 + Int(byte - 48); open = true
                case 45: close(); negative = true
                default: close()
                }
            }
            close()
            guard numbers.count >= 6 else { return nil }
            var x = numbers[0], y = numbers[1]
            var ring = [Point(x: x, y: y)]
            var i = 2
            while i + 1 < numbers.count {
                x += numbers[i]
                y += numbers[i + 1]
                ring.append(Point(x: x, y: y))
                i += 2
            }
            return ring
        }
    }

    static func shape(_ rings: [[Point]]) -> Shape? {
        var best: (area: Double, box: Box, center: Point)?
        for ring in rings {
            var area = 0.0, cx = 0.0, cy = 0.0
            for (i, p) in ring.enumerated() {
                let q = ring[(i + 1) % ring.count]
                let k = p.x * q.y - q.x * p.y
                area += k
                cx += (p.x + q.x) * k
                cy += (p.y + q.y) * k
            }
            guard area != 0, abs(area) > (best?.area ?? 0) else { continue }
            let xs = ring.map(\.x), ys = ring.map(\.y)
            let x0 = xs.min() ?? 0, y0 = ys.min() ?? 0
            best = (abs(area), Box(x: x0, y: y0, width: (xs.max() ?? 0) - x0, height: (ys.max() ?? 0) - y0),
                    Point(x: cx / (3 * area), y: cy / (3 * area)))
        }
        return best.map { Shape(rings: rings, box: $0.box, center: $0.center) }
    }

    /// Ausschnitt rund um die Länder ab Stufe 3 (sonst alle); ohne Länder die ganze Welt.
    public static func window(for countries: [OriginData.Country]) -> Box {
        let top = countries.filter { $0.level >= 3 }
        return fit((top.isEmpty ? countries : top).compactMap { shapes[$0.code]?.box }, minimum: 460)
    }

    /// Ausschnitt rund um die Flächen der Regionen.
    public static func window(for regions: [OriginData.Region]) -> Box {
        fit(regions.map { region in
            let c = project(lon: region.lon, lat: region.lat)
            let turn = (region.turn ?? 0) * Double.pi / 180
            let a = region.width / 2 * width / 360, b = region.height / 2 * width / 360
            let w = (a * a * cos(turn) * cos(turn) + b * b * sin(turn) * sin(turn)).squareRoot()
            let h = (a * a * sin(turn) * sin(turn) + b * b * cos(turn) * cos(turn)).squareRoot()
            return Box(x: c.x - w, y: c.y - h, width: 2 * w, height: 2 * h)
        }, minimum: 300)
    }

    private static func fit(_ boxes: [Box], minimum: Double) -> Box {
        guard let first = boxes.first else { return world }
        let b = boxes.dropFirst().reduce(first) { $0.union($1) }
        let w = min(width, max(minimum, b.width * 1.12, b.height * 1.12 * ratio))
        let h = w / ratio
        return Box(x: b.x + b.width / 2 - w / 2, y: b.y + b.height / 2 - h / 2, width: w, height: h)
    }
}
