import Charts
import SwiftUI
import TsubameEngine

/// One number of a result, leading to its page when there is more to see
/// there: the times behind it, or its readings.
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
                    MetricView(metric: metric, result: result)
                } label: {
                    row(measurement)
                }
            }
        }
    }

    private func row(_ measurement: MetricResult) -> some View {
        LabeledContent {
            if let value = measurement.value {
                metric.text(value)
            } else {
                Text.noValue
            }
        } label: {
            Text(metric.name)
        }
    }
}

/// The page for one number of a result: its value and how sure it is, the
/// times behind it, and a chart of its readings that leads to all of them.
private struct MetricView: View {
    let metric: Metric
    let result: TestResult

    var body: some View {
        if let measurement = result.metrics[metric] {
            Form {
                Section {
                    LabeledContent {
                        if let value = measurement.value {
                            metric.text(value)
                        } else {
                            Text.noValue
                        }
                    } label: {
                        Text(metric.name)
                    }
                    if let milliseconds = measurement.value.flatMap(metric.millisecondsText) {
                        LabeledContent {
                            milliseconds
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

                if !measurement.readings.isEmpty {
                    Section {
                        ReadingsChart(metric: metric, readings: measurement.readings)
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
                    } footer: {
                        Text.readingsTime
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(Text(metric.name))
            .navigationSubtitle(Text(metric.group.title))
            .toolbarTitleDisplayMode(.inline)
        }
    }
}

/// A number's readings over the time of the test, each a point.
private struct ReadingsChart: View {
    let metric: Metric
    let readings: [Reading]

    var body: some View {
        Chart {
            PointPlot(
                readings,
                x: .value(Text("Time", comment: "The horizontal axis of a chart of readings, for VoiceOver: when each reading was taken."), \.time),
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
        .chartYAxisLabel {
            Text(metric.unit)
        }
        .frame(height: 180)
        .padding(.vertical, 8)
    }
}

/// Every reading behind one number of a result, oldest first.
private struct ReadingsView: View {
    let metric: Metric
    let readings: [Reading]

    var body: some View {
        // A list, not a form: a time's readings can be about a thousand,
        // and a list makes only the rows on screen, on the Mac as well.
        List {
            Section {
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
            } footer: {
                Text.readingsTime
            }
        }
        .navigationTitle(Text(metric.name))
        .navigationSubtitle(Text(metric.group.title))
        .toolbarTitleDisplayMode(.inline)
    }
}

private extension Text {
    /// Below a number's readings: where their times count from.
    static var readingsTime: Text {
        Text("Each reading's time is counted from the start of the test.", comment: "Below the readings behind one number of a result.")
    }
}
