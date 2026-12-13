import SwiftUI

/// Live-Wetter (Open-Meteo, ohne Schlüssel): Vorhersage, Luft & Pollen, beste Trainingsstunde,
/// Tipps passend zu Plan, Vitamin D und Genen.
struct WeatherView: View {
    @Environment(AppModel.self) private var model
    @State private var showPlaces = false

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    if let w = model.weather {
                        hero(w)
                        if let best = WeatherCoach.bestTrainingHour(w) { bestHour(best) }
                        advice
                        hourly(w)
                        daily(w)
                        if let air = w.air { airCard(air) }
                    } else if model.weatherPlace == nil {
                        noPlace
                    } else {
                        SectionCard {
                            HStack { Spacer(); ProgressView().tint(.white); Spacer() }.padding(30)
                        }
                    }
                    if let error = model.weatherError {
                        Text(error).font(.caption).foregroundStyle(Theme.orange)
                    }
                    Text(model.loc("Wetterdaten: Open-Meteo.com (CC BY 4.0). An Open-Meteo geht nur der gewählte Ort, keine Gesundheitsdaten. Der eigene Standort wird auf etwa 1 km gerundet.",
                                   "Weather data: Open-Meteo.com (CC BY 4.0). Only the chosen place is sent, no health data. Your own location is rounded to about 1 km."))
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .refreshable { await model.refreshWeather(force: true) }
        }
        .navigationTitle(model.loc("Wetter", "Weather"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showPlaces = true } label: { Image(systemName: "location.magnifyingglass") }
            }
        }
        .sheet(isPresented: $showPlaces) {
            PlacePickerSheet().environment(model).presentationDetents([.medium, .large]).presentationBackground(Theme.bg)
        }
        .task { await model.refreshWeather() }
    }

    private var noPlace: some View {
        SectionCard {
            VStack(spacing: 14) {
                Image(systemName: "cloud.sun.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Theme.textPrimary)
                    .symbolRenderingMode(.hierarchical)
                Text(model.loc("Wo bist du?", "Where are you?"))
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                Text(model.loc("Wähle einen Ort, dann plant Henda Training, Sonne für Vitamin D und Hitze mit ein.",
                               "Pick a place and Henda factors in training, sun for vitamin D and heat."))
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                Button { showPlaces = true } label: { Label(model.loc("Ort wählen", "Choose place"), systemImage: "magnifyingglass") }
                    .buttonStyle(PillButtonStyle())
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func hero(_ w: WeatherReport) -> some View {
        SectionCard {
            VStack(spacing: 10) {
                Button { showPlaces = true } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "location.fill").font(.caption)
                        Text(w.place.name).font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(Theme.textSecondary)
                }
                Image(systemName: WeatherCode.symbol(w.code, isDay: w.isDay))
                    .font(.system(size: 58))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Theme.textPrimary)
                    .symbolEffect(.pulse, options: .repeating.speed(0.3))
                CountUpText(value: w.temperature, suffix: "°", font: .system(size: 64, weight: .bold, design: .rounded))
                Text(WeatherCode.text(w.code, model.language))
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                HStack(spacing: 16) {
                    if let a = w.apparent { Text(model.loc("gefühlt \(Int(a.rounded()))°", "feels \(Int(a.rounded()))°")) }
                    if let d = w.days.first { Text("H \(Int(d.high.rounded()))° · T \(Int(d.low.rounded()))°") }
                    if let uv = w.uv { Text("UV \(Int(uv.rounded()))") }
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                Text(model.loc("Stand \(Fmt.clock(w.fetchedAt)) Uhr", "Updated \(Fmt.clock(w.fetchedAt))"))
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func bestHour(_ h: WeatherHour) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "figure.run")
                .font(.title3)
                .foregroundStyle(Theme.onAccent)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Theme.accent))
            VStack(alignment: .leading, spacing: 2) {
                Text(model.loc("Beste Stunde für draußen", "Best hour outdoors"))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                Text("\(Fmt.clock(h.time)) \(model.loc("Uhr", "")) · \(Int(h.temperature.rounded()))° · \(Int((h.precipitationChance ?? 0).rounded())) % \(model.loc("Regen", "rain"))")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(Theme.textPrimary)
                if let today = model.todaysSession, today.kind != .rest {
                    Text(model.loc("Passt für: \(today.kind.title(.de))", "Fits: \(today.kind.title(.en))"))
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer()
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20).fill(Theme.cardGradient))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
    }

    @ViewBuilder
    private var advice: some View {
        let items = model.weatherAdvice
        if !items.isEmpty {
            SectionCard(model.loc("Für dich heute", "For you today")) {
                VStack(spacing: 12) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, a in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: a.symbol)
                                .font(.title3)
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(Theme.textPrimary)
                                .frame(width: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(a.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                                Text(a.text).font(.caption).foregroundStyle(Theme.textSecondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .appear(delay: Double(index) * 0.06)
                    }
                }
            }
        }
    }

    private func hourly(_ w: WeatherReport) -> some View {
        let now = Date().addingTimeInterval(-1800)
        let hours = Array(w.hours.filter { $0.time >= now }.prefix(24))
        return SectionCard(model.loc("Nächste 24 Stunden", "Next 24 hours")) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(hours, id: \.time) { h in
                        VStack(spacing: 8) {
                            Text(String(Fmt.clock(h.time).prefix(2)) + " h")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(Theme.textSecondary)
                            Image(systemName: WeatherCode.symbol(h.code, isDay: h.isDay))
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(Theme.textPrimary)
                                .frame(height: 22)
                            Text("\(Int(h.temperature.rounded()))°")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(Theme.textPrimary)
                            Text((h.precipitationChance ?? 0) >= 20 ? "\(Int((h.precipitationChance ?? 0).rounded()))%" : " ")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func daily(_ w: WeatherReport) -> some View {
        let lo = w.days.map(\.low).min() ?? 0
        let hi = w.days.map(\.high).max() ?? 1
        return SectionCard(model.loc("7 Tage", "7 days")) {
            VStack(spacing: 12) {
                ForEach(w.days, id: \.date) { d in
                    HStack(spacing: 12) {
                        Text(d.date == DayKey.today() ? model.loc("Heute", "Today") : Fmt.dayShort(d.date))
                            .font(.subheadline)
                            .foregroundStyle(Theme.textPrimary)
                            .frame(width: 72, alignment: .leading)
                        Image(systemName: WeatherCode.symbol(d.code))
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(Theme.textPrimary)
                            .frame(width: 26)
                        Text("\(Int(d.low.rounded()))°")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 30, alignment: .trailing)
                        GeometryReader { geo in
                            let span = max(1, hi - lo)
                            let x0 = (d.low - lo) / span * geo.size.width
                            let x1 = (d.high - lo) / span * geo.size.width
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.08))
                                Capsule()
                                    .fill(LinearGradient(colors: [Color.white.opacity(0.45), .white], startPoint: .leading, endPoint: .trailing))
                                    .frame(width: max(6, x1 - x0))
                                    .offset(x: x0)
                            }
                        }
                        .frame(height: 6)
                        Text("\(Int(d.high.rounded()))°")
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .frame(width: 30, alignment: .trailing)
                    }
                }
            }
        }
    }

    private func airCard(_ air: AirQuality) -> some View {
        SectionCard(model.loc("Luft & Pollen", "Air & pollen")) {
            HStack(spacing: 12) {
                if let aqi = air.europeanAQI {
                    StatCell(label: model.loc("Luftindex (EU)", "AQI (EU)"), value: "\(Int(aqi.rounded()))",
                             sub: aqi <= 40 ? model.loc("gut", "good") : (aqi <= 60 ? model.loc("mäßig", "moderate") : model.loc("schlecht", "poor")),
                             color: aqi > 60 ? Theme.orange : Theme.textPrimary)
                }
                if let pm = air.pm25 {
                    StatCell(label: "PM2,5", value: "\(Int(pm.rounded())) µg")
                }
                if let pollen = air.maxPollen {
                    StatCell(label: model.loc("Pollen (max.)", "Pollen (max)"), value: "\(Int(pollen.rounded()))",
                             sub: pollen >= 50 ? model.loc("hoch", "high") : (pollen >= 10 ? model.loc("mittel", "medium") : model.loc("gering", "low")),
                             color: pollen >= 50 ? Theme.orange : Theme.textPrimary)
                }
            }
        }
    }
}

/// Ort suchen oder ungefähren Standort verwenden.
struct PlacePickerSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [WeatherPlace] = []
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Capsule().fill(Color.white.opacity(0.2)).frame(width: 40, height: 5).frame(maxWidth: .infinity)
            Text(model.loc("Ort wählen", "Choose place")).font(.title3.weight(.bold)).foregroundStyle(Theme.textPrimary)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.textSecondary)
                TextField(model.loc("Stadt, z. B. Köln", "City, e.g. Berlin"), text: $query)
                    .foregroundStyle(Theme.textPrimary)
                    .submitLabel(.search)
                    .onSubmit { Task { await run() } }
                if busy { ProgressView().tint(.white) }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.06)))
            Button {
                Task {
                    busy = true
                    await model.useCurrentLocation()
                    busy = false
                    if model.weatherError == nil { dismiss() }
                }
            } label: {
                Label(model.loc("Ungefährer aktueller Standort", "Approximate current location"), systemImage: "location.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(GhostButtonStyle(compact: true))
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(results) { place in
                        Button {
                            model.setWeatherPlace(place)
                            Haptics.success()
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(place.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                                    if let c = place.country { Text(c).font(.caption2).foregroundStyle(Theme.textSecondary) }
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textTertiary)
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.04)))
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
            }
        }
        .padding(20)
        .task(id: query) {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await run()
        }
    }

    private func run() async {
        guard query.trimmingCharacters(in: .whitespaces).count >= 2 else { results = []; return }
        busy = true
        let found = await model.searchPlaces(query)
        busy = false
        withAnimation(.snappy) { results = found }
    }
}

/// Kompakte Wetterkarte fürs Heute-Dashboard.
struct WeatherMiniCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        SectionCard {
            HStack(spacing: 14) {
                if let w = model.weather {
                    Image(systemName: WeatherCode.symbol(w.code, isDay: w.isDay))
                        .font(.system(size: 34))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(Int(w.temperature.rounded()))° · \(WeatherCode.text(w.code, model.language))")
                            .font(.headline)
                            .foregroundStyle(Theme.textPrimary)
                        if let best = WeatherCoach.bestTrainingHour(w) {
                            Text(model.loc("Draußen am besten um \(Fmt.clock(best.time))", "Best outdoors at \(Fmt.clock(best.time))"))
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        } else if let first = model.weatherAdvice.first {
                            Text(first.title).font(.caption).foregroundStyle(Theme.textSecondary)
                        }
                    }
                } else {
                    Image(systemName: "cloud.sun.fill")
                        .font(.system(size: 30))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Theme.textPrimary)
                    Text(model.weatherPlace == nil ? model.loc("Wetter einrichten", "Set up weather") : model.loc("Wetter lädt …", "Loading weather …"))
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Theme.textTertiary)
            }
        }
        .task { await model.refreshWeather() }
    }
}
