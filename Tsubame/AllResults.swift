import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// What is done with every test kept (spec 3.5), the results and the failed
/// tests: Export Results…, which gives them as the export's file, and Clear
/// History…, which asks first. Both take the failed tests also while
/// History hides them, because the file is the whole record and Clear History
/// leaves nothing behind; the question says how many of each go. Both are
/// dimmed while nothing is kept.
///
/// The window holds them, as it holds the test's alerts, so that they work in
/// every place: History's toolbar menu shows them, and on the Mac so do the
/// File and Edit menus, wherever the window is. The window writes the file
/// first, showing that it does and offering to stop, and then gives it to the
/// system's share sheet on iPhone and iPad and to a save panel on the Mac.
struct AllResults: Equatable {
    /// Whether any test is kept: a result or a failed test.
    let keepsAny: Bool
    /// The store that keeps the results.
    let store: ModelContainer
    fileprivate let requests: Requests

    /// Asks before every test kept is deleted, saying how many results and
    /// failed tests there are. The tests it counts are the ones that go: a
    /// test that ends while the question is open keeps what it ended with.
    func clearHistory() {
        let store = store.mainContext
        requests.deletion = Counted(
            results: (try? store.fetchIdentifiers(FetchDescriptor<StoredResult>())).map(Set.init) ?? [],
            failedTests: (try? store.fetchIdentifiers(FetchDescriptor<StoredFailure>())).map(Set.init) ?? []
        )
    }

    /// Writes the export's file, then gives it to the share sheet or the save
    /// panel. While a file is written or given, another export does nothing.
    func export() {
        guard requests.writing == nil, requests.written == nil else { return }
        requests.writing = Task { [requests, store] in
            defer { requests.writing = nil }
            do {
                requests.written = try await ResultsFile.write(store)
            } catch is CancellationError {
            } catch {
                requests.exportFailed = true
            }
        }
    }

    static func == (a: AllResults, b: AllResults) -> Bool {
        a.keepsAny == b.keepsAny && a.requests === b.requests && a.store === b.store
    }

    /// The tests that the question before Clear History counts, by kind.
    fileprivate struct Counted {
        let results: Set<PersistentIdentifier>
        let failedTests: Set<PersistentIdentifier>
    }

    /// What the window has been asked to present.
    @Observable fileprivate final class Requests {
        /// The tests that the question before Clear History counts, while it is
        /// asked.
        var deletion: Counted?
        /// The writing of the export's file, while it runs.
        var writing: Task<Void, Never>?
        /// The export's file, while the share sheet or the save panel has it.
        /// The file is removed when they let it go: when this is cleared,
        /// before another export can begin.
        var written: ResultsFile? {
            didSet {
                if written == nil {
                    ResultsFile.remove()
                }
            }
        }
        /// Whether the export's file could not be written or saved.
        var exportFailed = false
    }

    static let exportTitle = LocalizedStringResource("Export Results…", comment: "Gives every result and failed test kept as a JSON file, through the share sheet on iPhone and iPad and a save panel on the Mac: an item in the menu of History's toolbar, and on the Mac in the File menu.")
    static let clearHistoryTitle = LocalizedStringResource("Clear History…", comment: "Deletes every result and failed test kept in History, after a question: an item in the menu of History's toolbar, and on the Mac in the Edit menu.")
}

extension EnvironmentValues {
    /// Export Results… and Clear History…, for the window's views.
    @Entry var allResults: AllResults?
}

extension View {
    /// Holds Export Results… and Clear History… for the window, and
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
            .alert(Text("Clear History?", comment: "The title of the question before every result and failed test kept in History is deleted."), isPresented: isAsking, presenting: requests.deletion) { counted in
                Button(role: .destructive) {
                    // A test that cannot be deleted stays, and so does its
                    // row: what the list shows is what is kept.
                    try? store.deleteTests(results: counted.results, failedTests: counted.failedTests)
                } label: {
                    Text("Clear History", comment: "The button in the question before every result and failed test kept in History is deleted, which deletes them.")
                }
            } message: { counted in
                Self.message(counted)
            }
            .overlay(alignment: WritingFile.alignment) {
                Group {
                    if let writing = requests.writing {
                        WritingFile {
                            writing.cancel()
                        }
                        .transition(.opacity)
                    }
                }
                .animation(.default, value: requests.writing == nil)
            }
            #if os(macOS)
            .focusedSceneValue(\.allResults, actions)
            .fileExporter(isPresented: isSaving, item: requests.written, contentTypes: [.json], defaultFilename: ResultsFile.name) { outcome in
                requests.written = nil
                if case .failure = outcome {
                    requests.exportFailed = true
                }
            } onCancellation: {
                requests.written = nil
            }
            #else
            .sheet(item: $requests.written) { file in
                ShareSheet(file: file)
                    .ignoresSafeArea()
                    .presentationDetents([.medium, .large])
            }
            #endif
            .alert(Text("Couldn't Export Results", comment: "The title of the alert shown when the file of exported results cannot be written, or on the Mac saved."), isPresented: $requests.exportFailed) {
            } message: {
                Text("Try again.", comment: "The message of the alert shown when the file of exported results cannot be written, or on the Mac saved.")
            }
    }

    #if os(macOS)
    /// Whether the save panel is open: while it has the export's file. The
    /// panel's own completion and cancellation end the export.
    private var isSaving: Binding<Bool> {
        Binding {
            requests.written != nil
        } set: { _ in
        }
    }
    #endif

    /// What the question before Clear History says: how many results and how
    /// many failed tests go.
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

    /// Whether the question before Clear History is asked.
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

/// What the window shows while the export's file is written, with a way to
/// stop: in a corner on the Mac, clear of a page's heading and of Start, and
/// at the top on iPhone and iPad, clear of the tab bar.
private struct WritingFile: View {
    let stop: () -> Void

    #if os(macOS)
    static let alignment = Alignment.bottomTrailing
    #else
    static let alignment = Alignment.top
    #endif

    var body: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text("Exporting Results…", comment: "Shown while the file of exported results is written, before the share sheet or the save panel opens, beside a button that stops it.")
                .foregroundStyle(.secondary)
            Button(role: .cancel, action: stop)
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
        #if os(macOS)
        .padding(20)
        #endif
    }
}

#if !os(macOS)
/// The system's share sheet, with the export's file. It closes when the
/// person has shared the file or chosen not to.
private struct ShareSheet: UIViewControllerRepresentable {
    let file: ResultsFile
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let sheet = UIActivityViewController(activityItems: [file.url], applicationActivities: nil)
        sheet.completionWithItemsHandler = { _, _, _, _ in
            dismiss()
        }
        return sheet
    }

    func updateUIViewController(_ sheet: UIActivityViewController, context: Context) {}
}
#endif

extension FetchDescriptor {
    /// One model at most: whether any is kept.
    fileprivate static var first: Self {
        var descriptor = Self()
        descriptor.fetchLimit = 1
        return descriptor
    }
}

#if os(macOS)
/// Export Results… in the File menu and Clear History… in the Edit menu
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
                all?.clearHistory()
            } label: {
                Text(AllResults.clearHistoryTitle)
            }
            .disabled(all?.keepsAny != true)
        }
    }
}

extension FocusedValues {
    /// Export Results… and Clear History…, in the focused window.
    @Entry var allResults: AllResults?
}
#endif
