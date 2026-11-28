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

    @State private var exportFile: ResultsExport?
    @State private var isExporting = false
    @State private var isConfirmingDeleteAll = false
    @State private var exportFailed = false
    @State private var deleteFailed = false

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
            // Delete All confirms in an alert, not a dialog: a dialog that is a
            // popover would point at the menu's button, which the system's
            // overflow menu does not let it reach.
            .alert(
                Text("Delete all results?", comment: "The title of the alert that confirms deleting every result in History."),
                isPresented: $isConfirmingDeleteAll
            ) {
                // Not in the destructive style: the user chose to delete all
                // (HIG, Alerts).
                Button {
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
                if case .failure = outcome {
                    exportFailed = true
                }
            } onCancellation: {
                exportFile = nil
            }
            // The titles alone: the system's error text is not written for
            // the user.
            .alert(
                Text("Couldn't Export Results", comment: "The title of the alert shown when the results in History cannot be exported."),
                isPresented: $exportFailed
            ) {}
            .alert(
                Text("Couldn't Delete Results", comment: "The title of the alert shown when results in History cannot be deleted."),
                isPresented: $deleteFailed
            ) {}
            #if os(macOS)
            .focusedSceneValue(\.history, HistoryCommandActions(
                hasResults: !results.isEmpty,
                export: export,
                deleteAll: { isConfirmingDeleteAll = true }
            ))
            #endif
        }
    }

    /// History's menu: export, delete all, and in debug builds, load the sample results.
    @ViewBuilder
    private var menuItems: some View {
        Button {
            export()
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

    private func export() {
        exportFile = ResultsExport(results)
        isExporting = true
    }

    /// Deletes results. If the deletion cannot be saved, it is discarded, so
    /// that what History shows stays what the store holds.
    private func delete(_ results: [StoredResult]) {
        for result in results {
            modelContext.delete(result)
        }
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            deleteFailed = true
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

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(stored.date, format: .dateTime.day().month().year().hour().minute())
                .font(.headline)
            Group {
                if let connection = stored.connection {
                    let server = stored.server.shortName
                    let kind = String(localized: connection.name)
                    Text(
                        "\(server) · \(kind)",
                        comment: "In History, below a result's date: the server, then the kind of connection, such as Apple · Wi-Fi."
                    )
                    // A list, so that VoiceOver pauses between the two and
                    // does not read the dot.
                    .accessibilityLabel(Text([server, kind].formatted(.list(type: .and, width: .narrow))))
                } else {
                    Text(stored.server.shortName)
                }
            }
            .foregroundStyle(.secondary)
            // Side by side, each on one line, so that no number breaks
            // across lines; one above the other at the accessibility sizes,
            // where two do not fit on a line. (A ViewThatFits here chooses
            // before the row's width is known.)
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 2) {
                        speeds
                    }
                    .fixedSize(horizontal: false, vertical: true)
                } else {
                    HStack(spacing: 12) {
                        speeds
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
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
        let value = metric.text(speed)
        // Not a Label: in a list row at the accessibility sizes, a label
        // wraps its title under its icon.
        return HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: systemImage)
                .foregroundStyle(.tint)
            value
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(metric.group.title))
        .accessibilityValue(value)
    }
}
