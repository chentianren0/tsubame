import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// What is done with every test kept (spec 3.5), the results and the failed
/// tests: Export Results…, which gives them as the export's file, and Delete
/// All Results…, which asks first. Both take the failed tests also while
/// History hides them, because the file is the whole record and Delete All
/// leaves nothing behind; the question says how many of each go. Both are
/// dimmed while nothing is kept.
///
/// The window holds them, as it holds the test's alerts, so that they work in
/// every place: History's toolbar menu shows them, and on the Mac so do the
/// File and Edit menus, wherever the window is. The file goes through the
/// system's share sheet on iPhone and iPad, which History's menu presents
/// itself, and through a save panel on the Mac.
struct AllResults: Equatable {
    /// Whether any test is kept: a result or a failed test.
    let keepsAny: Bool
    /// The store that keeps the results.
    let store: ModelContainer
    fileprivate let requests: Requests

    /// Every test kept, as the export's file.
    var file: ResultsFile {
        ResultsFile(store: store)
    }

    /// Asks before every test kept is deleted, saying how many results and
    /// failed tests there are. The tests it counts are the ones that go: a
    /// test that ends while the question is open keeps what it ended with.
    func deleteAll() {
        let store = store.mainContext
        requests.deletion = Counted(
            results: (try? store.fetchIdentifiers(FetchDescriptor<StoredResult>())).map(Set.init) ?? [],
            failedTests: (try? store.fetchIdentifiers(FetchDescriptor<StoredFailure>())).map(Set.init) ?? []
        )
    }

    #if os(macOS)
    /// Opens the save panel for the export's file.
    func export() {
        requests.exports = true
    }
    #endif

    static func == (a: AllResults, b: AllResults) -> Bool {
        a.keepsAny == b.keepsAny && a.requests === b.requests && a.store === b.store
    }

    /// The tests that the question before Delete All counts, by kind.
    fileprivate struct Counted {
        let results: Set<PersistentIdentifier>
        let failedTests: Set<PersistentIdentifier>
    }

    /// What the window has been asked to present.
    @Observable fileprivate final class Requests {
        /// The tests that the question before Delete All counts, while it is
        /// asked.
        var deletion: Counted?
        var exports = false
        var exportFailed = false
    }

    static let exportTitle = LocalizedStringResource("Export Results…", comment: "Gives every result and failed test kept as a JSON file, through the share sheet on iPhone and iPad and a save panel on the Mac: an item in the menu of History's toolbar, and on the Mac in the File menu.")
    static let deleteAllTitle = LocalizedStringResource("Delete All Results…", comment: "Deletes every result and failed test kept, after a question: an item in the menu of History's toolbar, and on the Mac in the Edit menu.")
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
    /// One result and one failed test at most: whether there is any.
    @Query(FetchDescriptor<StoredResult>.first) private var anyResult: [StoredResult]
    @Query(FetchDescriptor<StoredFailure>.first) private var anyFailure: [StoredFailure]
    @State private var requests = AllResults.Requests()

    func body(content: Content) -> some View {
        @Bindable var requests = requests
        let actions = AllResults(keepsAny: !anyResult.isEmpty || !anyFailure.isEmpty, store: store.container, requests: requests)
        content
            .environment(\.allResults, actions)
            .alert(Text("Delete All Results?", comment: "The title of the question before every result and failed test kept is deleted."), isPresented: isAsking, presenting: requests.deletion) { counted in
                Button(role: .destructive) {
                    // A test that cannot be deleted stays, and so does its
                    // row: what the list shows is what is kept.
                    try? store.deleteTests(counted.results.union(counted.failedTests))
                } label: {
                    Text("Delete All Results", comment: "The button in the question before every result and failed test kept is deleted, which deletes them.")
                }
            } message: { counted in
                Self.message(counted)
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

    /// What the question before Delete All says: how many results and how
    /// many failed tests go, the failed tests also while History hides them.
    private static func message(_ counted: AllResults.Counted) -> Text {
        let results = counted.results.count
        let failedTests = counted.failedTests.count
        if failedTests == 0 {
            return Text("\(results) results on this device will be deleted, and can't be brought back.", comment: "The message of the question before every result kept is deleted, when no failed test is kept. The number is how many results there are.")
        } else if results == 0 {
            return Text("\(failedTests) failed tests on this device will be deleted, and can't be brought back.", comment: "The message of the question before every test kept is deleted, when only failed tests are kept, shown in History or hidden. The number is how many failed tests there are.")
        } else {
            return Text("\(results) results and \(failedTests) failed tests on this device will be deleted, and can't be brought back.", comment: "The message of the question before every result and failed test kept is deleted. The first number is how many results there are, the second how many failed tests, shown in History or hidden.")
        }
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

extension FetchDescriptor {
    /// One model at most: whether any is kept.
    fileprivate static var first: Self {
        var descriptor = Self()
        descriptor.fetchLimit = 1
        return descriptor
    }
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
            .disabled(all?.keepsAny != true)
        }
        CommandGroup(after: .pasteboard) {
            Divider()
            Button {
                all?.deleteAll()
            } label: {
                Text(AllResults.deleteAllTitle)
            }
            .disabled(all?.keepsAny != true)
        }
    }
}

extension FocusedValues {
    /// Export Results… and Delete All Results…, in the focused window.
    @Entry var allResults: AllResults?
}
#endif
