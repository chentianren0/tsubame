import SwiftUI
import TsubameEngine

/// The page for one result (spec 3.5): the test's main numbers first, then
/// the test, the server, the connection, the duration and the data used.
/// Each number opens to the times behind it and its readings.
struct ResultView: View {
    let result: TestResult
    let connection: ConnectionKind?

    var body: some View {
        Form {
            ForEach(MetricGroup.allCases, id: \.self) { group in
                let metrics = group.metrics.filter { result.metrics[$0] != nil }
                if !metrics.isEmpty {
                    Section {
                        ForEach(metrics, id: \.self) { metric in
                            MetricRow(metric: metric, result: result)
                        }
                    } header: {
                        Text(group.title)
                    }
                }
            }

            Section {
                LabeledContent {
                    Text(result.test.name)
                } label: {
                    Text("Test Type", comment: "A row on a result's page: which of the two tests ran, Responsiveness or Classic.")
                }
                ServerRow(server: result.server)
                if let connection {
                    LabeledContent {
                        Text(connection.name)
                    } label: {
                        Text("Connection", comment: "A row on a result's page: the kind of connection the test ran on, such as Wi-Fi.")
                    }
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
            } footer: {
                if result.isClassicInPlaceOfResponsiveness {
                    Text("The server did not offer HTTP/2, so responsiveness was not measured.", comment: "Below the details of a classic result from Apple's servers or a server in Apple's format, which need HTTP/2 for the Responsiveness test.")
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(Text(result.date, format: .dateTime.day().month().year().hour().minute()))
        .toolbarTitleDisplayMode(.inline)
    }
}

/// The server of a result, leading to its kind and addresses when it has any.
private struct ServerRow: View {
    let server: Server

    var body: some View {
        if server.addresses.isEmpty {
            content
        } else {
            NavigationLink {
                ServerView(server: server)
            } label: {
                content
            }
        }
    }

    private var content: some View {
        LabeledContent {
            Text(server.shortName)
        } label: {
            Text("Server", comment: "A row on a result's page: the server the test ran against.")
        }
    }
}

/// The details of a result's server: its kind, the addresses the user gave,
/// and whether its certificate was checked.
private struct ServerView: View {
    let server: Server

    var body: some View {
        Form {
            LabeledContent {
                Text(server.kindName)
            } label: {
                Text("Type", comment: "A row on the page of a result's server: the kind of server, such as LibreSpeed.")
            }
            // By position: a server may give the same address twice.
            ForEach(Array(server.addresses.enumerated()), id: \.offset) { _, address in
                // The address goes under its label, so that a long one has
                // the row's full width.
                VStack(alignment: .leading, spacing: 2) {
                    Text(address.label)
                    Text(address.address.absoluteString)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            if server.skipsCertificateCheck {
                LabeledContent {
                    Text("Not Checked", comment: "On the page of a result's server: the server's certificate was not checked, as the user chose.")
                } label: {
                    Text("Certificate", comment: "A row on the page of a result's server: whether the server's certificate was checked.")
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(Text("Server", comment: "The title of the page with the details of a result's server."))
        .toolbarTitleDisplayMode(.inline)
    }
}
