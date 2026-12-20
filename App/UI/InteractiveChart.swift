import Charts
import SwiftUI

/// Ein tatsächlicher Messwert inklusive Einheit für die gemeinsame Diagramm-Ablesung.
struct ChartReading {
    let date: Date
    let label: String
    let value: String
}

extension View {
    func interactiveChart(_ title: String, readings: [ChartReading], height: CGFloat = 150,
                          intraday: Bool = false, compact: Bool = false) -> some View {
        modifier(ChartInspection(title: title, readings: readings, height: height, intraday: intraday, compact: compact))
    }
}

/// Gleiche Bedienung für Linien, Balken und kleine Vorschauen: berühren, ziehen, groß anzeigen.
private struct ChartInspection: ViewModifier {
    @Environment(AppModel.self) private var model
    let title: String
    let readings: [ChartReading]
    let height: CGFloat
    let intraday: Bool
    let compact: Bool
    @State private var selectedDate: Date?
    @State private var expanded = false

    private var selected: [ChartReading] {
        guard let date = selectedDate ?? readings.map(\.date).max(),
              let nearest = readings.min(by: { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }) else { return [] }
        return readings.filter { $0.date == nearest.date }
    }

    func body(content: Content) -> some View {
        Group {
          if compact {
            content.frame(height: height).contentShape(Rectangle())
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
            plot(content, height: height)
            readout
            }
          }
        }
        .fullScreenCover(isPresented: $expanded) {
            ExpandedPanel(title: title) {
                plot(content, height: 380)
                readout
                Text(model.loc("Im Diagramm antippen oder ziehen: Datum und exakte Messwerte ablesen.", "Tap or drag in the chart to read the date and exact measurements."))
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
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

    private func plot(_ chart: Content, height: CGFloat) -> some View {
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
                                        let x = min(max(gesture.location.x, 0), frame.width)
                                        selectedDate = proxy.value(atX: x, as: Date.self)
                                    }
                                    .onEnded { gesture in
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
