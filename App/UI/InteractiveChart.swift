import Charts
import SwiftUI

/// Ein tatsächlicher Messwert inklusive Einheit für die gemeinsame Diagramm-Ablesung.
struct ChartReading {
    let date: Date
    let label: String
    let value: String
}

/// Entscheidet am Anfang jeder Berührung, ob sie seitlich gemeint ist. Beim Scrollen der Seite bleibt das Diagramm still.
struct SidewaysDrag {
    private var start: CGPoint?
    private var sideways = false

    mutating func accepts(_ g: DragGesture.Value) -> Bool {
        if g.startLocation != start {
            start = g.startLocation
            sideways = abs(g.translation.width) > abs(g.translation.height) * 1.5
        }
        return sideways
    }
}

extension View {
    func interactiveChart(_ title: String, readings: [ChartReading], height: CGFloat = 150,
                          intraday: Bool = false, compact: Bool = false) -> some View {
        ChartInspection(chart: self, title: title, readings: readings, height: height, intraday: intraday, compact: compact)
    }
}

/// Gleiche Bedienung für Linien, Balken und kleine Vorschauen: berühren, ziehen, groß anzeigen.
/// Eine eigene Ansicht statt eines ViewModifiers: Dessen `content` bleibt in einem Vollbild leer,
/// deshalb zeigte „Groß anzeigen“ früher kein Diagramm.
private struct ChartInspection<ChartView: View>: View {
    @Environment(AppModel.self) private var model
    let chart: ChartView
    let title: String
    let readings: [ChartReading]
    let height: CGFloat
    let intraday: Bool
    let compact: Bool
    @State private var selectedDate: Date?
    @State private var expanded = false
    @State private var drag = SidewaysDrag()

    private var selected: [ChartReading] {
        guard let date = selectedDate ?? readings.map(\.date).max(),
              let nearest = readings.min(by: { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }) else { return [] }
        return readings.filter { $0.date == nearest.date }
    }

    var body: some View {
        Group {
          if compact {
            chart.frame(height: height).contentShape(Rectangle())
                .onTapGesture { expanded = true }
                .accessibilityLabel(title + model.loc(". Antippen zum Vergrößern", ". Tap to enlarge"))
          } else {
            VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(model.loc("Antippen oder ziehen", "Tap or drag"))
                    .font(.caption2).foregroundStyle(Theme.textSecondary)
                Spacer()
                ExpandButton { expanded = true }
            }
            plot(height: height)
            readout
            }
          }
        }
        .fullScreenCover(isPresented: $expanded) {
            ExpandedPanel(title: title) {
                plot(height: 430)
                readout
                Text(model.loc("Im Diagramm antippen oder ziehen: Datum und exakte Messwerte ablesen.", "Tap or drag in the chart to read the date and exact measurements."))
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
            .environment(model)
        }
        .onChange(of: model.activeProfileID) { _, _ in
            selectedDate = nil
            expanded = false
        }
    }

    private var readout: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let date = selected.first?.date {
                Text(Fmt.dayLong(DayKey.string(from: date)) + (intraday ? " · " + Fmt.clock(date) : ""))
                    .font(.caption.weight(.semibold))
                ForEach(Array(selected.enumerated()), id: \.offset) { _, item in
                    Text("\(item.label): \(item.value)")
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                }
            } else {
                Text(model.loc("Messwert auswählen", "Select a measurement"))
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .frame(minHeight: 40, alignment: .topLeading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("chart-readout")
    }

    private func plot(height: CGFloat) -> some View {
        chart
            .frame(height: height)
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    if let anchor = proxy.plotFrame {
                        let frame = geometry[anchor]
                        ZStack(alignment: .topLeading) {
                            if let date = selected.first?.date, let x = proxy.position(forX: date) {
                                Rectangle().fill(Theme.textPrimary.opacity(0.65))
                                    .frame(width: 1, height: frame.height)
                                    .position(x: frame.minX + x, y: frame.midY)
                                    .allowsHitTesting(false)
                            }
                            Rectangle().fill(.clear).contentShape(Rectangle())
                                .frame(width: frame.width, height: frame.height)
                                .position(x: frame.midX, y: frame.midY)
                                .simultaneousGesture(SpatialTapGesture().onEnded { gesture in
                                    let x = min(max(gesture.location.x, 0), frame.width)
                                    selectedDate = proxy.value(atX: x, as: Date.self)
                                })
                                .simultaneousGesture(DragGesture(minimumDistance: 8)
                                    .onChanged { gesture in
                                        guard drag.accepts(gesture) else { return }
                                        let x = min(max(gesture.location.x, 0), frame.width)
                                        selectedDate = proxy.value(atX: x, as: Date.self)
                                    }
                                    .onEnded { gesture in
                                        guard drag.accepts(gesture) else { return }
                                        let x = min(max(gesture.location.x, 0), frame.width)
                                        selectedDate = proxy.value(atX: x, as: Date.self)
                                    })
                                .accessibilityLabel(title)
                                .accessibilityIdentifier("chart-interaction")
                                .accessibilityAdjustableAction { direction in
                                    let dates = Array(Set(readings.map(\.date))).sorted()
                                    guard !dates.isEmpty else { return }
                                    let index = dates.firstIndex(of: selected.first?.date ?? dates[0]) ?? 0
                                    selectedDate = dates[min(max(index + (direction == .increment ? 1 : -1), 0), dates.count - 1)]
                                }
                        }
                    }
                }
            }
    }
}
