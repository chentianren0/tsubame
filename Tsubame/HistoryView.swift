import SwiftData
import SwiftUI
import TsubameEngine
import UniformTypeIdentifiers

/// The History screen: the results of past tests, newest first, with a page
/// for each (spec 3.5). From here the user deletes one result or all, and
/// exports them as JSON.
struct HistoryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(StoredResult.list) private var results: [StoredResult]

    @State private var exportFile: ResultsExport?
    @State private var isExporting = false
    @State private var isConfirmingDeleteAll = false
    @State private var exportError: (any Error)?
    @State private var deleteError: (any Error)?

    var body: some View {
        NavigationStack {
            List {
                ForEach(results) { stored in
                    NavigationLink(value: stored) {
                        ResultRow(stored: stored)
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
            // The result is read and decoded here, when its page opens. A
            // result that another window deletes while its page is open
            // keeps the values it was read with.
            .navigationDestination(for: StoredResult.self) { stored in
                ResultView(result: stored.result, connection: stored.connection)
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
                #if os(macOS)
                // The Mac has no overflow menu of the system's, so History has a menu of its own.
                ToolbarItem {
                    Menu {
                        menuItems
                    } label: {
                        Label {
                            Text("More", comment: "The button on the Mac that opens History's menu, which holds Export and Delete All.")
                        } icon: {
                            Image(systemName: "ellipsis")
                        }
                    }
                }
                #else
                ToolbarOverflowMenu {
                    menuItems
                }
                #endif
            }
            // An alert, not a dialog: a dialog that is a popover would point
            // at the menu's button, which the system's overflow menu does
            // not let it reach.
            .alert(
                Text("Delete all results?", comment: "The title of the alert that confirms deleting every result in History."),
                isPresented: $isConfirmingDeleteAll
            ) {
                Button(role: .destructive) {
                    delete(results)
                } label: {
                    Text("Delete All Results", comment: "The button in the alert that confirms deleting every result in History.")
                }
                Button(role: .cancel) {}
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

    /// History's menu: export, delete all, and in debug builds, load the sample results.
    @ViewBuilder
    private var menuItems: some View {
        Button {
            exportFile = ResultsExport(results)
            isExporting = true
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
    }

    private func delete(_ results: [StoredResult]) {
        do {
            try modelContext.deleteResults(results)
        } catch {
            deleteError = error
        }
    }

    #if DEBUG
    private func loadSampleResults() {
        do {
            for entry in try ResultsExport.samples().results {
                modelContext.insert(StoredResult(entry.test, connection: entry.connection))
            }
            try modelContext.save()
        } catch {
            assertionFailure("The sample results could not be loaded: \(error)")
        }
    }
    #endif
}

/// A result in History's list: when, where and on what connection it ran,
/// and its download and upload speeds.
private struct ResultRow: View {
    let stored: StoredResult

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(stored.date, format: .dateTime.day().month().year().hour().minute())
                .font(.headline)
            Group {
                if let connection = stored.connection {
                    Text(
                        "\(stored.server.shortName) · \(String(localized: connection.name))",
                        comment: "In History, below a result's date: the server, then the kind of connection, such as Apple · Wi-Fi."
                    )
                } else {
                    Text(stored.server.shortName)
                }
            }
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
        speed(stored.downloadSpeed, of: .downloadSpeed, systemImage: "arrow.down")
        speed(stored.uploadSpeed, of: .uploadSpeed, systemImage: "arrow.up")
    }

    private func speed(_ speed: Double?, of metric: Metric, systemImage: String) -> some View {
        let value = speed.map(metric.text) ?? .noValue
        return Label {
            value
        } icon: {
            Image(systemName: systemImage)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(metric.group.title))
        .accessibilityValue(value)
    }
}
