import Charts
import LabCore
import LabKit
import SwiftUI

/// R3: the daily series as one line; the day under the pointer is read out above it.
struct SeriesChart: View {
    let points: [SeriesPoint]

    @State private var selection: Date?
    @Environment(\.labTheme) private var theme

    private static let day = Date.ISO8601FormatStyle().year().month().day()

    var body: some View {
        let days = points.compactMap { point in
            (try? Self.day.parse(point.date)).map { (date: $0, value: point.value) }
        }
        let selected = selection.flatMap { at in
            days.min { abs($0.date.timeIntervalSince(at)) < abs($1.date.timeIntervalSince(at)) }
        }
        VStack(alignment: .leading, spacing: BasaltTokens.rhythm1) {
            HStack {
                Text("Daily series")
                    .font(.headline)
                Spacer()
                if let selected {
                    Text(
                        "\(selected.date.formatted(Self.day)): \(selected.value, format: .number.precision(.fractionLength(2)))"
                    )
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                }
            }
            Chart {
                ForEach(days, id: \.date) { point in
                    LineMark(x: .value("Day", point.date), y: .value("Value", point.value))
                }
                .foregroundStyle(theme.color(.reading("viz.chart-1")))
                if let selected {
                    RuleMark(x: .value("Day", selected.date))
                        .foregroundStyle(theme.color(.reading("viz.line")))
                    PointMark(x: .value("Day", selected.date), y: .value("Value", selected.value))
                        .foregroundStyle(theme.color(.reading("viz.chart-1")))
                }
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .chartXSelection(value: $selection)
            .frame(height: 220)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Line chart of the daily series, \(days.count) days")
        }
    }
}
