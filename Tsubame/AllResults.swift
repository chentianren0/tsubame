import SwiftData
import SwiftUI
import TsubameEngine
import UniformTypeIdentifiers

/// What is done with every result kept (spec 3.5): Export Results…, which
/// gives them as the export's file, and Delete All Results…, which asks first.
/// Both are dimmed while there is no result.
///
/// The window holds them, as it holds the test's alerts, so that they work in
/// every place: History's toolbar menu shows them, and on the Mac so do the
/// File and Edit menus, wherever the window is. The file goes through the
/// system's share sheet on iPhone and iPad, which History's menu presents
/// itself, and through a save panel on the Mac.
struct AllResults: Equatable {
    /// Whether any result is kept.
    let hasResults: Bool
    /// Every result kept, as the export's file.
    let file: ResultsFile
    fileprivate let requests: Requests

    /// Asks before every result is deleted, saying how many there are.
    func deleteAll() {
        requests.deletion = (try? file.store.mainContext.fetchCount(FetchDescriptor<StoredResult>())) ?? 0
    }

    #if os(macOS)
    /// Opens the save panel for the export's file.
    func export() {
        requests.exports = true
    }
    #endif

    static func == (a: AllResults, b: AllResults) -> Bool {
        a.hasResults == b.hasResults && a.requests === b.requests && a.file.store === b.file.store
    }

    /// What the window has been asked to present.
    @Observable fileprivate final class Requests {
        /// How many results the question before Delete All counts, while it
        /// is asked.
        var deletion: Int?
        var exports = false
        var exportFailed = false
    }

    static let exportTitle = LocalizedStringResource("Export Results…", comment: "Gives every result kept as a JSON file, through the share sheet on iPhone and iPad and a save panel on the Mac: an item in the menu of History's toolbar, and on the Mac in the File menu.")
    static let deleteAllTitle = LocalizedStringResource("Delete All Results…", comment: "Deletes every result kept, after a question: an item in the menu of History's toolbar, and on the Mac in the Edit menu.")
}

extension EnvironmentValues {
    /// Export Results… and Delete All Results…, for the window's views.
    @Entry var allResults: AllResults?
}

extension View {
    /// Holds Export Results… and Delete All Results… for the window, and
    /// offers them to its views and, on the Mac, to the menus.
    func offersAllResults() -> some View {
        modifier(AllResultsHost())
    }
}

private struct AllResultsHost: ViewModifier {
    @Environment(\.modelContext) private var store
    /// One result at most: whether there is any.
    @Query(FetchDescriptor.anyResult) private var anyResult: [StoredResult]
    @State private var requests = AllResults.Requests()

    func body(content: Content) -> some View {
        @Bindable var requests = requests
        let actions = AllResults(hasResults: !anyResult.isEmpty, file: ResultsFile(store: store.container), requests: requests)
        content
            .environment(\.allResults, actions)
            .alert(Text("Delete All Results?", comment: "The title of the question before every result kept is deleted."), isPresented: isAsking, presenting: requests.deletion) { _ in
                Button(role: .destructive) {
                    // A result that cannot be deleted stays, and so does its
                    // row: what the list shows is what is kept.
                    try? store.deleteAllResults()
                } label: {
                    Text("Delete All Results", comment: "The button in the question before every result kept is deleted, which deletes them.")
                }
            } message: { count in
                Text("\(count) results on this device will be deleted, and can't be brought back.", comment: "The message of the question before every result kept is deleted. The number is how many results there are.")
            }
            #if os(macOS)
            .focusedSceneValue(\.allResults, actions)
            .fileExporter(isPresented: $requests.exports, item: actions.file, contentTypes: [.json], defaultFilename: ResultsFile.name) { outcome in
                if case .failure = outcome {
                    requests.exportFailed = true
                }
            }
            .alert(Text("Couldn't Export Results", comment: "The title of the alert shown on the Mac when the file of exported results cannot be written."), isPresented: $requests.exportFailed) {
            } message: {
                Text("Try again, or choose another place for the file.", comment: "The message of the alert shown on the Mac when the file of exported results cannot be written.")
            }
            #endif
    }

    /// Whether the question before Delete All is asked.
    private var isAsking: Binding<Bool> {
        Binding {
            requests.deletion != nil
        } set: { isAsked in
            if !isAsked {
                requests.deletion = nil
            }
        }
    }
}

extension FetchDescriptor<StoredResult> {
    /// One result at most: whether any is kept.
    fileprivate static var anyResult: Self {
        var descriptor = Self()
        descriptor.fetchLimit = 1
        return descriptor
    }
}

extension ModelContext {
    /// Deletes a result kept in History for good, with what it measured. If
    /// it cannot be deleted, it stays.
    func deleteResult(_ result: StoredResult) throws {
        delete(result)
        try saveOrRollBack()
    }

    /// Deletes every result kept in History for good, with what they
    /// measured. If they cannot be deleted, they stay.
    func deleteAllResults() throws {
        for result in try fetch(FetchDescriptor<StoredResult>()) {
            delete(result)
        }
        try saveOrRollBack()
    }

    private func saveOrRollBack() throws {
        do {
            try save()
        } catch {
            rollback()
            throw error
        }
    }

    #if DEBUG
    /// Keeps the sample results (spec 4), for judging History without
    /// running tests: History's menu offers them in the debug build.
    func keepSampleResults() throws {
        for sample in try ResultsExport.samples().results {
            insert(StoredResult(sample.test, connection: sample.connection))
        }
        try saveOrRollBack()
    }
    #endif
}

#if os(macOS)
/// Export Results… in the File menu and Delete All Results… in the Edit menu
/// (issue 71), for the focused window, in whichever place it shows.
struct ResultsCommands: Commands {
    @FocusedValue(\.allResults) private var all

    var body: some Commands {
        CommandGroup(replacing: .importExport) {
            Button {
                all?.export()
            } label: {
                Text(AllResults.exportTitle)
            }
            .disabled(all?.hasResults != true)
        }
        CommandGroup(after: .pasteboard) {
            Divider()
            Button {
                all?.deleteAll()
            } label: {
                Text(AllResults.deleteAllTitle)
            }
            .disabled(all?.hasResults != true)
        }
    }
}

extension FocusedValues {
    /// Export Results… and Delete All Results…, in the focused window.
    @Entry var allResults: AllResults?
}
#endif
