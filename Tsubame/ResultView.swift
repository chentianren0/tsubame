import SwiftUI
import TsubameEngine

/// The page for one result: every number it holds, each with the readings
/// behind it, then the test, the connection, the duration, the data used and
/// the server (spec 3.5).
struct ResultView: View {
    let result: TestResult
    let connection: ConnectionKind

    var body: some View {
        Form {
            ForEach(MetricGroup.allCases, id: \.self) { group in
                let metrics = group.metrics.filter { result.metrics[$0] != nil }
                if !metrics.isEmpty {
                    Section {
                        ForEach(metrics, id: \.self) { metric in
                            if let measurement = result.metrics[metric] {
                                MetricRow(metric: metric, measurement: measurement)
                            }
                        }
                    } header: {
                        Text(group.title)
                    }
                }
            }

            Section {
                LabeledContent {
                    Text(result.server.test.name)
                } label: {
                    Text("Test Type", comment: "A row on a result's page: which of the two tests ran, Responsiveness or Classic.")
                }
                LabeledContent {
                    Text(connection.name)
                } label: {
                    Text("Connection", comment: "A row on a result's page: the kind of connection the test ran on, such as Wi-Fi.")
                }
                LabeledContent {
                    Text(Duration.seconds(result.duration), format: .units(allowed: [.minutes, .seconds], width: .abbreviated))
                } label: {
                    Text("Duration", comment: "A row on a result's page: how long the test took.")
                }
                LabeledContent {
                    Text(result.bytesReceived, format: .byteCount(style: .file))
                } label: {
                    Text("Downloaded", comment: "A row on a result's page: the data the test received.")
                }
                LabeledContent {
                    Text(result.bytesSent, format: .byteCount(style: .file))
                } label: {
                    Text("Uploaded", comment: "A row on a result's page: the data the test sent.")
                }
            }

            Section {
                LabeledContent {
                    Text(result.server.kindName)
                } label: {
                    Text("Type", comment: "A row on a result's page, under Server: the kind of server, such as LibreSpeed.")
                }
                // By position: a server may give the same address twice.
                ForEach(Array(result.server.addresses.enumerated()), id: \.offset) { _, address in
                    // The address goes under its label, so that a long one
                    // has the row's full width.
                    VStack(alignment: .leading, spacing: 2) {
                        Text(address.label)
                        Text(address.address.absoluteString)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                if result.server.skipsCertificateCheck {
                    LabeledContent {
                        Text("Not Checked", comment: "On a result's page, under Server: the server's certificate was not checked, as the user chose.")
                    } label: {
                        Text("Certificate", comment: "A row on a result's page, under Server: whether the server's certificate was checked.")
                    }
                }
            } header: {
                Text("Server", comment: "The heading, on a result's page, of the details of the server the test ran against.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle(Text(result.date, format: .dateTime.day().month().year().hour().minute()))
        .toolbarTitleDisplayMode(.inline)
    }
}

/// One number of a result: its name, its value and how sure it is, leading to
/// the readings behind it.
private struct MetricRow: View {
    let metric: Metric
    let measurement: MetricResult

    var body: some View {
        if measurement.readings.isEmpty {
            // Jitter and idle delay have no readings of their own.
            content
        } else {
            NavigationLink {
                ReadingsView(metric: metric, readings: measurement.readings)
            } label: {
                content
            }
        }
    }

    private var content: some View {
        LabeledContent {
            VStack(alignment: .trailing, spacing: 2) {
                if let value = measurement.value {
                    metric.text(value)
                    if let milliseconds = metric.millisecondsText(value) {
                        milliseconds
                            .font(.footnote)
                    }
                } else {
                    Text.noValue
                }
                if let confidence = measurement.confidence {
                    Text(confidence.name)
                        .font(.footnote)
                }
            }
            .multilineTextAlignment(.trailing)
        } label: {
            Text(metric.name)
        }
    }
}

/// The readings behind one number of a result, oldest first.
private struct ReadingsView: View {
    let metric: Metric
    let readings: [Reading]

    var body: some View {
        Form {
            Section {
                ForEach(readings.indices, id: \.self) { index in
                    let reading = readings[index]
                    LabeledContent {
                        metric.text(reading.value)
                    } label: {
                        Text(
                            Measurement(value: reading.time, unit: UnitDuration.seconds),
                            format: .measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0...3)))
                        )
                    }
                }
            } header: {
                Text("Readings", comment: "The heading of the list of readings behind one number of a result.")
            } footer: {
                Text("Each reading's time is counted from the start of the test.", comment: "Below the list of readings behind one number of a result.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle(Text(metric.name))
        .toolbarTitleDisplayMode(.inline)
    }
}
