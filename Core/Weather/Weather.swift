import Foundation

// Wetter von Open-Meteo (kostenlos, ohne Schlüssel): aktuell, stündlich, 5 Tage,
// dazu UV, Luftqualität und Pollen. Daraus: beste Trainingszeit und Hinweise
// passend zu deinem Körper (Hitze → Puls, UV + Vitamin D, Pollen, Luft).

public struct WeatherPlace: Codable, Sendable, Hashable, Identifiable {
    public var name: String
    public var latitude: Double
    public var longitude: Double
    public var country: String?
    public var id: String { "\(latitude),\(longitude)" }

    public init(name: String, latitude: Double, longitude: Double, country: String? = nil) {
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
        self.country = country
    }
}

public struct WeatherHour: Sendable, Hashable {
    public let time: Date
    public let temperature: Double
    public let apparent: Double?
    public let precipitationChance: Double?
    public let uv: Double?
    public let code: Int
    public let isDay: Bool
}

public struct WeatherDay: Sendable, Hashable {
    public let date: String
    public let high: Double
    public let low: Double
    public let code: Int
    public let uvMax: Double?
    public let precipitationChance: Double?
    public let sunrise: Date?
    public let sunset: Date?
}

public struct AirQuality: Sendable, Hashable {
    public var europeanAQI: Double?
    public var pm25: Double?
    public var grassPollen: Double?
    public var birchPollen: Double?
    public var alderPollen: Double?
    public var ragweedPollen: Double?

    public init() {}

    public var maxPollen: Double? {
        [grassPollen, birchPollen, alderPollen, ragweedPollen].compactMap { $0 }.max()
    }
}

public struct WeatherReport: Sendable {
    public var place: WeatherPlace
    public var fetchedAt: Date
    public var temperature: Double
    public var apparent: Double?
    public var humidity: Double?
    public var wind: Double?
    public var uv: Double?
    public var code: Int
    public var isDay: Bool
    public var hours: [WeatherHour]
    public var days: [WeatherDay]
    public var air: AirQuality?
}

public enum WeatherCode {
    public static func symbol(_ code: Int, isDay: Bool = true) -> String {
        switch code {
        case 0: return isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: return isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 61...67, 80...82: return "cloud.rain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    public static func text(_ code: Int, _ lang: PulseLanguage) -> String {
        let de = lang == .de
        switch code {
        case 0: return de ? "Klar" : "Clear"
        case 1: return de ? "Überwiegend klar" : "Mostly clear"
        case 2: return de ? "Teils bewölkt" : "Partly cloudy"
        case 3: return de ? "Bewölkt" : "Overcast"
        case 45, 48: return de ? "Nebel" : "Fog"
        case 51...57: return de ? "Niesel" : "Drizzle"
        case 61...67: return de ? "Regen" : "Rain"
        case 71...77: return de ? "Schnee" : "Snow"
        case 80...82: return de ? "Schauer" : "Showers"
        case 85, 86: return de ? "Schneeschauer" : "Snow showers"
        case 95...99: return de ? "Gewitter" : "Thunderstorm"
        default: return "–"
        }
    }

    public static func isWet(_ code: Int) -> Bool { code >= 51 }
}

public enum OpenMeteo {
    public static func forecastURL(_ p: WeatherPlace) -> URL? {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        c?.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", p.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", p.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,uv_index,weather_code,is_day"),
            URLQueryItem(name: "hourly", value: "temperature_2m,apparent_temperature,precipitation_probability,uv_index,weather_code,is_day"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min,weather_code,uv_index_max,precipitation_probability_max,sunrise,sunset"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "5"),
        ]
        return c?.url
    }

    public static func airURL(_ p: WeatherPlace) -> URL? {
        var c = URLComponents(string: "https://air-quality-api.open-meteo.com/v1/air-quality")
        c?.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", p.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", p.longitude)),
            URLQueryItem(name: "current", value: "european_aqi,pm2_5,grass_pollen,birch_pollen,alder_pollen,ragweed_pollen"),
            URLQueryItem(name: "timezone", value: "auto"),
        ]
        return c?.url
    }

    public static func geocodeURL(_ name: String) -> URL? {
        var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
        c?.queryItems = [
            URLQueryItem(name: "name", value: name),
            URLQueryItem(name: "count", value: "8"),
            URLQueryItem(name: "language", value: "de"),
            URLQueryItem(name: "format", value: "json"),
        ]
        return c?.url
    }

    /// Open-Meteo liefert Ortszeit ohne Zone ("2026-12-13T14:00") plus utc_offset_seconds.
    static func date(_ s: String, offset: Int) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: offset)
        f.dateFormat = s.count > 10 ? "yyyy-MM-dd'T'HH:mm" : "yyyy-MM-dd"
        return f.date(from: s)
    }

    static func d(_ a: Any?) -> Double? {
        if let v = a as? Double { return v }
        if let v = a as? Int { return Double(v) }
        return nil
    }

    public static func parseForecast(_ data: Data, place: WeatherPlace, now: Date = Date()) -> WeatherReport? {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let current = json["current"] as? [String: Any],
              let temp = d(current["temperature_2m"]) else { return nil }
        let offset = (json["utc_offset_seconds"] as? Int) ?? 0
        var hours: [WeatherHour] = []
        if let h = json["hourly"] as? [String: Any], let times = h["time"] as? [String] {
            let t = h["temperature_2m"] as? [Any] ?? []
            let a = h["apparent_temperature"] as? [Any] ?? []
            let p = h["precipitation_probability"] as? [Any] ?? []
            let u = h["uv_index"] as? [Any] ?? []
            let c = h["weather_code"] as? [Any] ?? []
            let day = h["is_day"] as? [Any] ?? []
            for (i, s) in times.enumerated() {
                guard let date = date(s, offset: offset), i < t.count, let temp = d(t[i]) else { continue }
                hours.append(WeatherHour(time: date, temperature: temp,
                                         apparent: i < a.count ? d(a[i]) : nil,
                                         precipitationChance: i < p.count ? d(p[i]) : nil,
                                         uv: i < u.count ? d(u[i]) : nil,
                                         code: i < c.count ? Int(d(c[i]) ?? 0) : 0,
                                         isDay: i < day.count ? (d(day[i]) ?? 1) > 0 : true))
            }
        }
        var days: [WeatherDay] = []
        if let dd = json["daily"] as? [String: Any], let times = dd["time"] as? [String] {
            let hi = dd["temperature_2m_max"] as? [Any] ?? []
            let lo = dd["temperature_2m_min"] as? [Any] ?? []
            let c = dd["weather_code"] as? [Any] ?? []
            let uv = dd["uv_index_max"] as? [Any] ?? []
            let p = dd["precipitation_probability_max"] as? [Any] ?? []
            let rise = dd["sunrise"] as? [String] ?? []
            let set = dd["sunset"] as? [String] ?? []
            for (i, s) in times.enumerated() {
                guard i < hi.count, i < lo.count, let h = d(hi[i]), let l = d(lo[i]) else { continue }
                days.append(WeatherDay(date: s, high: h, low: l, code: i < c.count ? Int(d(c[i]) ?? 0) : 0,
                                       uvMax: i < uv.count ? d(uv[i]) : nil, precipitationChance: i < p.count ? d(p[i]) : nil,
                                       sunrise: i < rise.count ? date(rise[i], offset: offset) : nil,
                                       sunset: i < set.count ? date(set[i], offset: offset) : nil))
            }
        }
        return WeatherReport(place: place, fetchedAt: now, temperature: temp, apparent: d(current["apparent_temperature"]),
                             humidity: d(current["relative_humidity_2m"]), wind: d(current["wind_speed_10m"]),
                             uv: d(current["uv_index"]), code: Int(d(current["weather_code"]) ?? 0),
                             isDay: (d(current["is_day"]) ?? 1) > 0, hours: hours, days: days, air: nil)
    }

    public static func parseAir(_ data: Data) -> AirQuality? {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let c = json["current"] as? [String: Any] else { return nil }
        var a = AirQuality()
        a.europeanAQI = d(c["european_aqi"])
        a.pm25 = d(c["pm2_5"])
        a.grassPollen = d(c["grass_pollen"])
        a.birchPollen = d(c["birch_pollen"])
        a.alderPollen = d(c["alder_pollen"])
        a.ragweedPollen = d(c["ragweed_pollen"])
        return a
    }

    public static func parseGeocode(_ data: Data) -> [WeatherPlace] {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let results = json["results"] as? [[String: Any]] else { return [] }
        return results.compactMap { r in
            guard let name = r["name"] as? String, let lat = d(r["latitude"]), let lon = d(r["longitude"]) else { return nil }
            let region = (r["admin1"] as? String).map { ", \($0)" } ?? ""
            return WeatherPlace(name: name + region, latitude: lat, longitude: lon, country: r["country"] as? String)
        }
    }
}

public struct WeatherAdvice: Sendable, Identifiable {
    public let id: String
    public let symbol: String
    public let title: String
    public let text: String
}

public enum WeatherCoach {
    /// Bestes 1-Stunden-Fenster zum Draußen-Training (heute, ab jetzt, 6–21 Uhr).
    public static func bestTrainingHour(_ r: WeatherReport, now: Date = Date()) -> WeatherHour? {
        let cal = Calendar.current
        let candidates = r.hours.filter {
            $0.time >= now.addingTimeInterval(-1800) && cal.isDate($0.time, inSameDayAs: now)
                && (6...21).contains(cal.component(.hour, from: $0.time))
        }
        func cost(_ h: WeatherHour) -> Double {
            let t = h.apparent ?? h.temperature
            var c = abs(t - 14) // angenehm um 10–18 °C
            c += (h.precipitationChance ?? 0) / 8
            if !h.isDay { c += 6 }
            if (h.uv ?? 0) >= 6 { c += 4 }
            return c
        }
        return candidates.min { cost($0) < cost($1) }
    }

    public static func advice(_ r: WeatherReport, vitDLow: Bool, vitDGene: Bool, plannedHard: Bool, language: PulseLanguage = .de) -> [WeatherAdvice] {
        let de = language == .de
        var out: [WeatherAdvice] = []
        let feels = r.apparent ?? r.temperature
        if feels >= 27 {
            out.append(WeatherAdvice(id: "heat", symbol: "thermometer.sun.fill", title: de ? "Hitze" : "Heat",
                                     text: de ? "Dein Puls liegt bei Hitze 10–20 Schläge höher. Tempo nach Puls statt nach Uhr, früh morgens trainieren, vorher 500 ml trinken." : "Heat raises your HR 10–20 bpm. Pace by HR, train early, drink 500 ml before."))
        } else if feels <= 0 {
            out.append(WeatherAdvice(id: "cold", symbol: "snowflake", title: de ? "Kälte" : "Cold",
                                     text: de ? "Länger einlaufen (10–15 min), Zwiebellook, harte Intervalle lieber drinnen – kalte Luft reizt die Atemwege." : "Longer warm-up, layers; hard intervals indoors."))
        }
        let uvMax = r.days.first?.uvMax ?? r.uv ?? 0
        if uvMax >= 3 {
            if vitDLow || vitDGene {
                let why = vitDLow ? (de ? "Dein Vitamin D ist niedrig" : "Your vitamin D is low") : (de ? "Deine Gene (GC) senken Vitamin D eher" : "Your GC genes lower vitamin D")
                out.append(WeatherAdvice(id: "vitd", symbol: "sun.max.fill", title: de ? "Sonne für Vitamin D" : "Sun for vitamin D",
                                         text: de ? "\(why). Heute UV \(Int(uvMax.rounded())): 10–20 Minuten mittags mit freien Unterarmen reichen vielen – nicht rot werden." : "\(why). UV \(Int(uvMax.rounded())) today: 10–20 min midday sun on forearms; don't burn."))
            }
            if uvMax >= 6 {
                out.append(WeatherAdvice(id: "uv", symbol: "sun.max.trianglebadge.exclamationmark.fill", title: de ? "Hoher UV-Index" : "High UV",
                                         text: de ? "UV \(Int(uvMax.rounded())): 11–15 Uhr Sonnenschutz, draußen lieber morgens oder abends." : "UV \(Int(uvMax.rounded())): sun protection 11–15 h."))
            }
        } else if (vitDLow || vitDGene) && uvMax < 3 {
            out.append(WeatherAdvice(id: "vitd-winter", symbol: "sun.min", title: de ? "Kaum Vitamin-D-Sonne" : "Little vitamin D sun",
                                     text: de ? "UV unter 3: Die Haut bildet jetzt kaum Vitamin D. Ergänzung mit dem Arzt besprechen, im Spätwinter messen." : "UV below 3: skin makes little vitamin D now."))
        }
        if let aqi = r.air?.europeanAQI, aqi > 60 {
            out.append(WeatherAdvice(id: "air", symbol: "aqi.medium", title: de ? "Luft schlecht" : "Poor air",
                                     text: de ? "Luftqualitätsindex \(Int(aqi)): harte Einheiten heute drinnen." : "AQI \(Int(aqi)): hard sessions indoors today."))
        }
        if let pollen = r.air?.maxPollen, pollen >= 50 {
            out.append(WeatherAdvice(id: "pollen", symbol: "leaf.fill", title: de ? "Viel Pollen" : "High pollen",
                                     text: de ? "Pollenflug hoch. Bei Heuschnupfen draußen eher nach Regen oder abends." : "High pollen; outdoors after rain or in the evening."))
        }
        if plannedHard, WeatherCode.isWet(r.code) {
            out.append(WeatherAdvice(id: "wet", symbol: "cloud.rain.fill", title: de ? "Nass" : "Wet",
                                     text: de ? "Intervalle auf nasser Strecke: Rutschgefahr – Laufband oder Rad drinnen ist heute die sichere Wahl." : "Wet roads: treadmill or indoor bike for intervals."))
        }
        return out
    }
}
