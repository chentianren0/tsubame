import SwiftData
import SwiftUI
import TsubameEngine
import UniformTypeIdentifiers

/// The History screen: the results of past tests, newest first, with a page
/// for each (spec 3.5). From here the user deletes one result or all, and
/// exports them as JSON.
struct HistoryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \StoredResult.date, order: .reverse) private var results: [StoredResult]

    @State private var exportFile: ResultsFile?
    @State private var isExporting = false
    @State private var isConfirmingDeleteAll = false
    @State private var exportError: (any Error)?
    @State private var deleteError: (any Error)?

    var body: some View {
        NavigationStack {
            List {
                ForEach(results) { stored in
                    // The page gets the result's values, not the stored
                    // result, so that it keeps working if the result is
                    // deleted while it is shown.
                    NavigationLink {
                        ResultView(result: stored.result, connection: stored.connection)
                    } label: {
                        ResultRow(result: stored.result, connection: stored.connection)
                    }
                    .contextMenu {
                        Button(role: .destructive) {
                            delete([stored])
                        } label: {
                            Label {
                                Text("Delete", comment: "An item in the menu of a result in History that deletes the result.")
                            } icon: {
                                Image(systemName: "trash")
                            }
                        }
                    }
                }
                .onDelete { offsets in
                    delete(offsets.map { results[$0] })
                }
            }
            .overlay {
                if results.isEmpty {
                    ContentUnavailableView {
                        Label {
                            Text("No Results", comment: "The title of History when it holds no result.")
                        } icon: {
                            Image(systemName: "clock")
                        }
                    } description: {
                        Text("The results of your tests appear here.", comment: "The description of History when it holds no result.")
                    }
                }
            }
            .navigationTitle("History")
            .toolbar {
                ToolbarItem {
                    moreMenu
                }
            }
            .fileExporter(
                isPresented: $isExporting,
                item: exportFile,
                contentTypes: [.json],
                defaultFilename: String(localized: "Tsubame Results", comment: "The suggested name of the file that History exports.")
            ) { outcome in
                exportFile = nil
                if case .failure(let error) = outcome {
                    exportError = error
                }
            } onCancellation: {
                exportFile = nil
            }
            .alert(
                LocalizedStringResource("Couldn't Export Results", comment: "The title of the alert shown when the results in History cannot be exported."),
                item: $exportError
            ) { _ in
            } message: { error in
                Text(error.localizedDescription)
            }
            .alert(
                LocalizedStringResource("Couldn't Delete", comment: "The title of the alert shown when results in History cannot be deleted."),
                item: $deleteError
            ) { _ in
            } message: { error in
                Text(error.localizedDescription)
            }
        }
    }

    /// The toolbar's menu: export, delete all, and in debug builds, load the sample results.
    private var moreMenu: some View {
        Menu {
            Button {
                exportResults()
            } label: {
                Label {
                    Text("Export…", comment: "An item in History's menu that exports every result as a JSON file.")
                } icon: {
                    Image(systemName: "square.and.arrow.up")
                }
            }
            .disabled(results.isEmpty)

            Button(role: .destructive) {
                isConfirmingDeleteAll = true
            } label: {
                Label {
                    Text("Delete All…", comment: "An item in History's menu that deletes every result, after a confirmation.")
                } icon: {
                    Image(systemName: "trash")
                }
            }
            .disabled(results.isEmpty)

            #if DEBUG
            Divider()
            Button {
                loadSampleResults()
            } label: {
                // Debug builds only, so not in the String Catalog.
                Text(verbatim: "Load Sample Results")
            }
            #endif
        } label: {
            Label {
                Text("More", comment: "The button that opens History's menu, which holds Export and Delete All.")
            } icon: {
                Image(systemName: "ellipsis")
            }
        }
        // On the menu's button, so that where the dialog is a popover, it points there.
        .confirmationDialog(
            Text("Delete all results?", comment: "The title of the dialog that confirms deleting every result in History."),
            isPresented: $isConfirmingDeleteAll
        ) {
            Button(role: .destructive) {
                deleteAll()
            } label: {
                Text("Delete All Results", comment: "The button in the dialog that confirms deleting every result in History.")
            }
        }
    }

    private func exportResults() {
        do {
            exportFile = ResultsFile(data: try ResultsExport(results).json())
            isExporting = true
        } catch {
            exportError = error
        }
    }

    private func delete(_ results: [StoredResult]) {
        do {
            try modelContext.deleteResults(results)
        } catch {
            deleteError = error
        }
    }

    private func deleteAll() {
        do {
            try modelContext.deleteAllResults()
        } catch {
            deleteError = error
        }
    }

    #if DEBUG
    private func loadSampleResults() {
        do {
            try SampleResults.insert(into: modelContext)
        } catch {
            assertionFailure("The sample results could not be loaded: \(error)")
        }
    }
    #endif
}

/// A result in History's list: when, where and on what connection it ran,
/// and its download and upload speeds.
private struct ResultRow: View {
    let result: TestResult
    let connection: ConnectionKind

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(result.date, format: .dateTime.day().month().year().hour().minute())
                .font(.headline)
            Text(
                "\(result.server.shortName) · \(String(localized: connection.name))",
                comment: "In History, below a result's date: the server, then the kind of connection, such as Apple · Wi-Fi."
            )
            .foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    speeds
                }
                VStack(alignment: .leading, spacing: 2) {
                    speeds
                }
            }
            .font(.subheadline)
        }
    }

    @ViewBuilder
    private var speeds: some View {
        speed(.downloadSpeed, group: .download, systemImage: "arrow.down")
        speed(.uploadSpeed, group: .upload, systemImage: "arrow.up")
    }

    /// The speed, if the test measured it.
    @ViewBuilder
    private func speed(_ metric: Metric, group: MetricGroup, systemImage: String) -> some View {
        if let measurement = result.metrics[metric] {
            let value = measurement.value.map(metric.text) ?? .noValue
            Label {
                value
            } icon: {
                Image(systemName: systemImage)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(group.title))
            .accessibilityValue(value)
        }
    }
}
