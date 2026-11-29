import Charts
import SwiftUI
import TsubameEngine

/// One number of a result, leading to its page when there is more to see
/// there: the times behind it, or its readings. A speed is shown large, as the
/// focus of its direction.
struct MetricRow: View {
    let metric: Metric
    let result: TestResult

    var body: some View {
        if let measurement = result.metrics[metric] {
            if measurement.readings.isEmpty && result.times(behind: metric).isEmpty {
                // Jitter has no readings of its own.
                row(measurement)
            } else {
                NavigationLink {
                    MetricView(metric: metric, measurement: measurement, result: result)
                } label: {
                    row(measurement)
                }
            }
        }
    }

    private func row(_ measurement: MetricResult) -> some View {
        MetricValueRow(metric: metric, value: measurement.value)
    }
}

/// One number in a row of its own: a speed large, as the focus of its
/// direction, and any other number beside its name. A result's page shows its
/// numbers so, and the Test screen its readings while the test runs.
struct MetricValueRow: View {
    let metric: Metric
    /// The value in the metric's unit, or nil when it has none.
    let value: Double?

    var body: some View {
        if metric.isSpeed {
            metric.text(value)
                .font(.prominentValue)
        } else {
            LabeledContent {
                metric.text(value)
            } label: {
                Text(metric.name)
            }
        }
    }
}

/// The page for one number of a result: its value and how sure it is, a chart
/// of its readings that leads to all of them, and the times behind it.
private struct MetricView: View {
    let metric: Metric
    let measurement: MetricResult
    let result: TestResult

    var body: some View {
        Form {
            Section {
                metric.text(measurement.value)
                    .font(.prominentValue)
                if let roundTrip = metric.roundTripText(measurement.value) {
                    LabeledContent {
                        roundTrip
                    } label: {
                        Text("Time per Round Trip", comment: "A row on the page of a responsiveness: the same number as the time one round trip takes, in milliseconds.")
                    }
                }
                if let confidence = measurement.confidence {
                    LabeledContent {
                        Text(confidence.name)
                    } label: {
                        Text("Confidence", comment: "A row on the page of a speed or a responsiveness: how sure the number is, high, medium or low.")
                    }
                }
                if let data = result.data(of: metric) {
                    LabeledContent {
                        Text(data.bytes, format: .byteCount(style: .file))
                    } label: {
                        Text(data.name)
                    }
                }
            }

            if !measurement.readings.isEmpty {
                Section {
                    ReadingsChart(metric: metric, readings: measurement.readings)
                        // The axes' text stops growing before the accessibility
                        // sizes, so that the chart keeps room to plot; every
                        // value is readable at any size in its row and list.
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    NavigationLink {
                        ReadingsView(metric: metric, readings: measurement.readings)
                    } label: {
                        LabeledContent {
                            Text(measurement.readings.count, format: .number)
                        } label: {
                            Text("All Readings", comment: "A row below the chart of a number's readings, with their count, that leads to the list of every reading.")
                        }
                    }
                } header: {
                    Text("Readings", comment: "The heading of the readings behind one number of a result.")
                }
            }

            let times = result.times(behind: metric)
            if !times.isEmpty {
                Section {
                    ForEach(times, id: \.self) { time in
                        MetricRow(metric: time, result: result)
                    }
                } header: {
                    Text("Times", comment: "The heading, on the page of a responsiveness or the idle delay, of the times the number combines.")
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(Text(metric.name))
        .navigationSubtitle(Text(metric.group.title))
        .toolbarTitleDisplayMode(.inline)
    }
}

/// A number's readings over the time of the test, each a point.
private struct ReadingsChart: View {
    let metric: Metric
    let readings: [Reading]

    /// Taller as the axes' text grows.
    @ScaledMetric private var height = 180.0

    var body: some View {
        Chart {
            PointPlot(
                readings,
                x: .value(Text.readingTime, \.time),
                y: .value(Text(metric.name), \.value)
            )
            .symbolSize(12)
        }
        // The time axis spans the readings, which may start well after the test.
        .chartXScale(domain: .automatic(includesZero: false))
        .chartXAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel {
                    if let seconds = value.as(Double.self) {
                        Text(Measurement(value: seconds, unit: UnitDuration.seconds), format: .measurement(width: .narrow))
                    }
                }
            }
        }
        .chartXAxisLabel(alignment: .center) {
            Text.readingTime
        }
        .chartYAxisLabel {
            Text(metric.unit)
        }
        .frame(height: height)
        .padding(.vertical, 8)
    }
}

/// Every reading behind one number of a result, oldest first: its time, as on
/// the chart's axis, and its value.
private struct ReadingsView: View {
    let metric: Metric
    let readings: [Reading]

    var body: some View {
        // A list, not a form: a time's readings can be about a thousand,
        // and a list makes only the rows on screen, on the Mac as well.
        List {
            ForEach(readings.indices, id: \.self) { index in
                let reading = readings[index]
                LabeledContent {
                    metric.text(reading.value)
                } label: {
                    Text(
                        Measurement(value: reading.time, unit: UnitDuration.seconds),
                        format: .measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(3)))
                    )
                }
            }
        }
        .navigationTitle(Text(metric.name))
        .navigationSubtitle(Text(metric.group.title))
        .toolbarTitleDisplayMode(.inline)
    }
}

private extension Text {
    /// The time of a reading, counted from the start of the test: the title of
    /// a chart's time axis.
    static var readingTime: Text {
        Text("Time Since the Test Started", comment: "The title of the time axis of a chart of readings: each reading's time is counted from the start of the test.")
    }
}

private extension Font {
    /// A number that is the focus of its row: a speed on a result's page, and
    /// the number at the top of its own page.
    static var prominentValue: Font {
        .largeTitle.weight(.semibold)
    }
}
