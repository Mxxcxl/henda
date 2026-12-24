import SwiftUI
import Charts

// MARK: - Formatierung & Farben

/// Dezimalzahl in der App-Sprache (1,5 / 1.5).
func decimal(_ value: Double, _ digits: Int = 1) -> String {
    value.formatted(
        .number
            .precision(.fractionLength(digits))
            .locale(Locale(identifier: Fmt.language == .de ? "de_DE" : "en_US"))
    )
}

extension Theme {
    /// Farbe einer Herzfrequenz-Zone (nil = Ruhe).
    static func zoneColor(_ zone: Int?) -> Color {
        guard let zone else { return Theme.textSecondary }
        return [Theme.teal, Theme.teal, Theme.green, Theme.yellow, Theme.orange, Theme.red][min(max(zone, 0), 5)]
    }

    static func stressColor(_ value: Double?) -> Color {
        guard let value else { return Theme.textSecondary }
        switch StressBand.band(for: value) {
        case .low: return Theme.green
        case .medium: return Theme.yellow
        case .high: return Theme.red
        }
    }
}

extension HeartRateMonitor.State {
    func text(_ lang: PulseLanguage) -> String {
        let de = lang == .de
        switch self {
        case .off: return de ? "Bluetooth ist aus" : "Bluetooth is off"
        case .unauthorized: return de ? "Bluetooth-Zugriff nicht erlaubt" : "Bluetooth access not allowed"
        case .unsupported: return de ? "Bluetooth LE nicht unterstützt" : "Bluetooth LE not supported"
        case .idle: return de ? "Kein Sensor verbunden" : "No sensor connected"
        case .scanning: return de ? "Suche Sensoren …" : "Scanning for sensors …"
        case .connecting(let name): return de ? "Verbinde mit \(name) …" : "Connecting to \(name) …"
        case .connected(let name): return de ? "Verbunden mit \(name)" : "Connected to \(name)"
        case .reconnecting(let name): return de ? "Warte auf \(name) (verbindet automatisch)" : "Waiting for \(name) (reconnects automatically)"
        }
    }

    var color: Color {
        switch self {
        case .connected: return Theme.green
        case .connecting, .reconnecting, .scanning: return Theme.yellow
        case .off, .unauthorized, .unsupported: return Theme.red
        case .idle: return Theme.textSecondary
        }
    }
}

// MARK: - Live-Puls-Chart

struct LiveHRChart: View {
    let samples: [TimedBPM]
    let restingHR: Double
    var height: CGFloat = 170
    var showAxes = true

    var body: some View {
        let points = displayPoints
        if points.count < 2 {
            Text(Fmt.language == .de ? "Noch keine Live-Werte." : "No live values yet.")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, minHeight: height)
        } else if showAxes {
            chart(points)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine().foregroundStyle(Theme.stroke)
                        AxisValueLabel(format: .dateTime.hour().minute().locale(Fmt.locale))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine().foregroundStyle(Theme.stroke)
                        AxisValueLabel().foregroundStyle(Theme.textSecondary)
                    }
                }
                .interactiveChart("Live-Puls", readings: samples.map { ChartReading(date: $0.t, label: "Puls", value: decimal($0.bpm, 0) + " bpm") }, height: height, intraday: true)
        } else {
            chart(points)
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .interactiveChart("Live-Puls", readings: samples.map { ChartReading(date: $0.t, label: "Puls", value: decimal($0.bpm, 0) + " bpm") }, height: height, intraday: true)
        }
    }

    private func chart(_ points: [TimedBPM]) -> some View {
        let values = points.map(\.bpm)
        let lower = max(30, min(values.min() ?? 50, restingHR) - 6)
        let upper = max(values.max() ?? 100, restingHR + 10) + 6
        return Chart {
            RuleMark(y: .value("Ruhepuls", restingHR))
                .foregroundStyle(Theme.textSecondary.opacity(0.5))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            ForEach(points, id: \.t) { p in
                AreaMark(
                    x: .value("Zeit", p.t),
                    yStart: .value("Basis", lower),
                    yEnd: .value("Puls", p.bpm)
                )
                .foregroundStyle(LinearGradient(colors: [Theme.red.opacity(0.35), Theme.red.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.monotone)
                LineMark(x: .value("Zeit", p.t), y: .value("Puls", p.bpm))
                    .foregroundStyle(Theme.red)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    .interpolationMethod(.monotone)
            }
        }
        .chartYScale(domain: lower...upper)
    }

    /// Bei langen Fenstern auf ~360 Punkte verdichten (flüssiges Zeichnen).
    private var displayPoints: [TimedBPM] {
        guard samples.count > 400, let first = samples.first, let last = samples.last else { return samples }
        let span = last.t.timeIntervalSince(first.t)
        let bucket = max(2, span / 360)
        return SampleCompactor.compact(samples, bucketSeconds: bucket).map { TimedBPM(t: $0.t, bpm: $0.bpm) }
    }
}

// MARK: - Zonen-Leiste

/// Sechs Zonen als Segmente; die aktuelle ist hervorgehoben.
struct ZoneStrip: View {
    let zone: Int?
    let profile: BodyProfile

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                ForEach(0..<6, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Theme.zoneColor(index).opacity(zone == index ? 1 : 0.22))
                        .frame(height: zone == index ? 10 : 6)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: zone)
            HStack {
                Text("\(Int(profile.restingHR)) bpm")
                Spacer()
                if let zone {
                    let range = HeartZones.bpmRange(zone: zone, profile: profile)
                    Text("\(HeartZones.label(zone: zone, Fmt.language)): \(Int(range.lowerBound))–\(Int(range.upperBound)) bpm")
                        .foregroundStyle(Theme.zoneColor(zone))
                }
                Spacer()
                Text("\(Int(profile.maxHR)) bpm")
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(Theme.textSecondary)
        }
    }
}

// MARK: - Stress-Bogen (0–3)

/// 240°-Bogen mit Verlauf grün → gelb → rot und Markierung des aktuellen Werts.
struct StressGauge: View {
    let value: Double?
    var lineWidth: CGFloat = 14
    var showScaleLabels = true

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let radius = size / 2 - lineWidth / 2
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            ZStack {
                Circle()
                    .trim(from: 0, to: 2.0 / 3.0)
                    .stroke(
                        AngularGradient(
                            colors: [Theme.green, Theme.green, Theme.yellow, Theme.orange, Theme.red],
                            center: .center,
                            startAngle: .degrees(0),
                            endAngle: .degrees(240)
                        ),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .opacity(value == nil ? 0.25 : 0.9)
                    .rotationEffect(.degrees(150))
                    .frame(width: radius * 2, height: radius * 2)
                    .position(center)
                if let value {
                    let fraction = Stats.clamp(value / StressScale.maxValue, 0, 1)
                    let angle = Angle.degrees(150 + 240 * fraction).radians
                    Circle()
                        .fill(Theme.bg)
                        .overlay(Circle().stroke(Color.white, lineWidth: 3))
                        .frame(width: lineWidth + 8, height: lineWidth + 8)
                        .position(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
                        .animation(.easeInOut(duration: 0.6), value: value)
                }
                if showScaleLabels {
                    let leftAngle = Angle.degrees(150).radians
                    let rightAngle = Angle.degrees(30).radians
                    Text(decimal(0))
                        .position(x: center.x + radius * cos(leftAngle) + 6, y: center.y + radius * sin(leftAngle) + 22)
                    Text(decimal(3))
                        .position(x: center.x + radius * cos(rightAngle) - 6, y: center.y + radius * sin(rightAngle) + 22)
                }
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(Theme.textSecondary)
        }
    }
}

// MARK: - Gerätesuche

struct DevicePickerSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let live = model.live
        let monitor = live.monitor
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 10) {
                        Circle().fill(monitor.state.color).frame(width: 9, height: 9)
                        Text(monitor.state.text(model.language))
                        Spacer()
                        if monitor.state == .scanning { ProgressView() }
                    }
                }

                Section(model.loc("Gefundene Sensoren", "Sensors found")) {
                    if monitor.discovered.isEmpty {
                        Text(model.loc("Noch nichts gefunden. Der Sensor muss seine Herzfrequenz per Bluetooth teilen.", "Nothing found yet. The sensor must share its heart rate over Bluetooth."))
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    ForEach(monitor.discovered) { device in
                        Button {
                            monitor.connect(device)
                            dismiss()
                        } label: {
                            HStack {
                                Image(systemName: "heart.circle.fill").foregroundStyle(Theme.red)
                                VStack(alignment: .leading) {
                                    Text(device.name).foregroundStyle(Theme.textPrimary)
                                    Text(signalText(device.rssi)).font(.caption).foregroundStyle(Theme.textSecondary)
                                }
                                Spacer()
                                Text(model.loc("Verbinden", "Connect")).foregroundStyle(Theme.teal)
                            }
                        }
                    }
                }

                Section(model.loc("Fitbit Air einrichten", "Set up Fitbit Air")) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(model.loc("1. Google-Health-App öffnen → dein Air → „Herzfrequenz teilen“ einschalten (bei Bedarf „Immer sichtbar“).", "1. Open the Google Health app → your Air → turn on “Share heart rate” (“Always visible” if offered)."))
                        Text(model.loc("2. Hier auf „Suchen“ tippen und das Air auswählen.", "2. Tap “Scan” here and pick the Air."))
                        Text(model.loc("3. Fragt die Google-Health-App nach einer Bestätigung, dort zustimmen – erst dann kommen Werte.", "3. If the Google Health app asks for confirmation, accept it – values only arrive after that."))
                        Text(model.loc("Ehrlich: Das Air sendet nur den Puls (1×/s), keine Schlag-zu-Schlag-Intervalle. Live-HRV gibt es daher nur mit einem Brustgurt; nächtliche HRV kommt über Google.", "Honest note: the Air only sends heart rate (1×/s), no beat-to-beat intervals. Live HRV therefore needs a chest strap; overnight HRV comes via Google."))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .font(.footnote)
                }

                Section {
                    if monitor.hasSavedDevice {
                        Button(model.loc("Gespeicherten Sensor vergessen", "Forget saved sensor"), role: .destructive) {
                            monitor.disconnect(forget: true)
                        }
                    }
                    if live.simulating {
                        Button(model.loc("Simulation beenden", "Stop simulation")) { live.stopSimulation() }
                    } else {
                        Button(model.loc("Ohne Sensor ausprobieren (Simulation)", "Try without a sensor (simulation)")) {
                            live.startSimulation()
                            dismiss()
                        }
                    }
                } footer: {
                    Text(model.loc("Die Simulation erzeugt erfundene Werte und ist überall als „Simulation“ markiert.", "The simulation generates made-up values and is marked “Simulation” everywhere."))
                }
            }
            .navigationTitle(model.loc("Live-Sensor", "Live sensor"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(model.loc("Fertig", "Done")) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if monitor.state == .scanning {
                        Button(model.loc("Stopp", "Stop")) { monitor.stopScan() }
                    } else {
                        Button(model.loc("Suchen", "Scan")) {
                            live.activate()
                            monitor.startScan()
                        }
                    }
                }
            }
            .onAppear {
                live.activate()
                monitor.startScan()
            }
            .onDisappear { monitor.stopScan() }
        }
    }

    private func signalText(_ rssi: Int) -> String {
        let quality: String
        switch rssi {
        case (-60)...: quality = model.loc("sehr nah", "very close")
        case (-75)...: quality = model.loc("gut", "good")
        default: quality = model.loc("schwach", "weak")
        }
        return "\(model.loc("Signal", "Signal")) \(quality) (\(rssi) dBm)"
    }
}

// MARK: - Dashboard-Karte „Live“

struct LiveDashboardCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let live = model.live
        Button {
            model.selectedTab = .live
        } label: {
            SectionCard("Live") {
                if live.hasSignal, let bpm = live.bpm {
                    HStack(alignment: .center, spacing: 14) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Image(systemName: "heart.fill")
                                    .foregroundStyle(Theme.red)
                                    .symbolEffect(.pulse, isActive: true)
                                Text("\(bpm)")
                                    .font(.system(size: 38, weight: .bold, design: .rounded))
                                    .foregroundStyle(Theme.textPrimary)
                                    .contentTransition(.numericText())
                                Text("bpm").font(.caption).foregroundStyle(Theme.textSecondary)
                            }
                            Text(HeartZones.label(zone: live.zone, model.language))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.zoneColor(live.zone))
                            if let stress = live.stressValue {
                                Text(model.loc("Stress \(decimal(stress)) · \(StressBand.band(for: stress).label(model.language))", "Stress \(decimal(stress)) · \(StressBand.band(for: stress).label(model.language))"))
                                    .font(.caption)
                                    .foregroundStyle(Theme.stressColor(stress))
                            }
                            if live.simulating { PillBadge(text: "Simulation", color: Theme.yellow) }
                        }
                        LiveHRChart(samples: live.recentWindow(minutes: 10), restingHR: live.profile.restingHR, height: 80, showAxes: false)
                    }
                } else {
                    HStack(spacing: 12) {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(.title2)
                            .foregroundStyle(Theme.teal)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(live.monitor.state.text(model.language))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Text(model.loc("Tippen für Live-Puls, Live-Stress und Atemübung.", "Tap for live heart rate, live stress and breathing."))
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(Theme.textSecondary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }
}
