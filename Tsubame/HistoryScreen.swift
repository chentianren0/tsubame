import SwiftData
import SwiftUI

/// History (spec 3.5 and 3.6, issue 71): the results that were kept, each as
/// a glance, and the way into one.
///
/// The results are listed by day, newest first, under the day as the system
/// writes it. A row is a result's glance (`ResultGlance`), and opens the
/// result's page, the same page as after a test. Where the window is wide,
/// the list and the page are a split view: the list stands at the leading
/// side and the chosen result beside it, with its evidence as a third column
/// when it is open, and a result is always chosen, the newest when History
/// opens. Where the window is narrow, as on iPhone, they are a stack, and a
/// result's page grows out of its row and closes back into it. A split view
/// that collapses into a stack pushes its page without the system's zoom, so
/// History holds the stack itself, as the Test screen does. Where the list,
/// the page and the evidence don't fit side by side, as on an upright iPad,
/// the list gives way while the evidence is open. The Mac's window is kept
/// wide enough for all three instead.
///
/// A result is deleted by a swipe, by its context menu, or on the Mac with
/// the Delete key. A shown result that is deleted leaves the screen: in a
/// wide window the result that takes its place in the list is chosen, and
/// where the list stands alone its page closes. With no result, History is
/// the system's empty state. The toolbar's menu holds Export Results… and
/// Delete All Results…, which the window holds (`AllResults`).
///
/// The list reads only what `StoredResult` keeps for it, never a result's
/// readings: only the page of the shown result reads them.
struct HistoryScreen: View {
    /// A result that is kept or deleted takes or leaves its place in the
    /// list with the list's own movement.
    @Query(sort: \StoredResult.date, order: .reverse, animation: .default) private var results: [StoredResult]
    @Environment(\.modelContext) private var store
    /// The result whose page is shown, or nil while none is: in a wide window
    /// the one chosen in the list, in a narrow one the one whose page is
    /// open.
    @State private var chosen: PersistentIdentifier?
    /// Where a result's page grows out of its row, and returns into it.
    @Namespace private var zoom
    /// The width of History, of the list beside the result in a wide window,
    /// and the least width that the shown page needs: more while its evidence
    /// stands beside it.
    @State private var width: CGFloat = 0
    @State private var listWidth: CGFloat = 300
    @State private var pageWidth: CGFloat = 0

    #if os(macOS)
    private let isNarrow = false
    #else
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// Whether the window is narrow: the list then stands alone, and a
    /// result's page is pushed over it.
    private var isNarrow: Bool { sizeClass == .compact }
    #endif

    var body: some View {
        Group {
            if results.isEmpty {
                NavigationStack {
                    NoResults()
                        .navigationTitle(Text(Place.history.title))
                        .toolbar {
                            HistoryMenu()
                        }
                }
            } else if isNarrow {
                NavigationStack(path: path) {
                    list
                        .navigationDestination(for: PersistentIdentifier.self) { id in
                            page(id)
                                #if !os(macOS)
                                .navigationTransition(.zoom(sourceID: id, in: zoom))
                                #endif
                        }
                }
            } else {
                NavigationSplitView(columnVisibility: .constant(listGivesWay ? .detailOnly : .all)) {
                    list
                } detail: {
                    page(chosen)
                        .onPreferenceChange(LeastWidth.self) { least in
                            withAnimation {
                                pageWidth = least
                            }
                        }
                }
                // The list and the result each keep their own width.
                .navigationSplitViewStyle(.balanced)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.width
                } action: { width in
                    self.width = width
                }
                #if os(macOS)
                .keepsWindowWide(besideList: listWidth)
                #endif
            }
        }
        // History is read: it follows the text size up to the third
        // accessibility size (spec 3.6).
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .onChange(of: results.map(\.persistentModelID), initial: true) { old, new in
            keepChoice(among: new, after: old)
        }
        .onChange(of: isNarrow) {
            let ids = results.map(\.persistentModelID)
            keepChoice(among: ids, after: ids)
        }
    }

    private var list: some View {
        // Where the list stands alone, a row opens its page and stays
        // unchosen.
        List(selection: isNarrow ? nil : choice) {
            ForEach(days, id: \.start) { day in
                Section {
                    ForEach(day.results) { result in
                        NavigationLink(value: result.persistentModelID) {
                            ResultGlance(result: result)
                                .matchedTransitionSource(id: result.persistentModelID, in: zoom)
                        }
                        .swipeActions(edge: .trailing) {
                            deleteButton(result)
                        }
                        .contextMenu {
                            deleteButton(result)
                        }
                    }
                } header: {
                    Text(day.title)
                }
            }
        }
        .navigationTitle(Text(Place.history.title))
        // In a wide window the list stands beside the result, and gives way
        // only to the result's evidence.
        .toolbar(removing: .sidebarToggle)
        .toolbar {
            HistoryMenu()
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            // A list that has given way keeps the width it had.
            if width > 0 {
                listWidth = width
            }
        }
        #if os(macOS)
        .navigationSplitViewColumnWidth(min: 260, ideal: 300, max: 420)
        .onDeleteCommand {
            if let result = kept(chosen) {
                delete(result)
            }
        }
        #endif
    }

    /// The page of a result, if it is still kept. Each result has a page of
    /// its own, so that the number chosen on one, and the readings open in its
    /// evidence, do not carry over to the next.
    @ViewBuilder private func page(_ id: PersistentIdentifier?) -> some View {
        if let result = kept(id) {
            ResultPage(result: result.result, connection: result.connection)
                .id(result.persistentModelID)
        }
    }

    /// Whether the list gives way to the shown result: while its evidence is
    /// open, in a window too narrow for the list beside the page and the
    /// evidence, as on an upright iPad. The Mac's window grows instead.
    private var listGivesWay: Bool {
        #if os(macOS)
        false
        #else
        width < listWidth + pageWidth
        #endif
    }

    /// The choice of the list, in a wide window. A result stays chosen: a
    /// click beside the rows leaves the page as it is.
    private var choice: Binding<PersistentIdentifier?> {
        Binding {
            chosen
        } set: { id in
            if id != nil {
                chosen = id
            }
        }
    }

    /// The stack of a narrow window: the list, and the page of the chosen
    /// result over it.
    private var path: Binding<[PersistentIdentifier]> {
        Binding {
            chosen.map { [$0] } ?? []
        } set: { ids in
            chosen = ids.last
        }
    }

    /// A result, if it is still kept.
    private func kept(_ id: PersistentIdentifier?) -> StoredResult? {
        guard let id else { return nil }
        return results.first { $0.persistentModelID == id }
    }

    /// Keeps the choice on a result that is kept. In a wide window a result is
    /// always chosen: the newest when History opens, and the one that takes
    /// the place of a chosen result that is deleted. Where the list stands
    /// alone, the page of a deleted result closes.
    private func keepChoice(among ids: [PersistentIdentifier], after old: [PersistentIdentifier]) {
        if let chosen, ids.contains(chosen) {
            return
        }
        guard !isNarrow, !ids.isEmpty else {
            chosen = nil
            return
        }
        let place = chosen.flatMap { old.firstIndex(of: $0) } ?? 0
        chosen = ids[min(place, ids.count - 1)]
    }

    private func deleteButton(_ result: StoredResult) -> some View {
        Button(role: .destructive) {
            delete(result)
        } label: {
            Label {
                Text("Delete", comment: "Deletes one result in History: the button of a row's swipe and the item of its context menu.")
            } icon: {
                Image(systemName: "trash")
            }
        }
    }

    private func delete(_ result: StoredResult) {
        // A result that cannot be deleted stays, and so does its row: what
        // the list shows is what is kept.
        try? store.deleteResult(result)
    }

    /// The results by the day of their test, newest first, as the device's
    /// calendar counts days.
    private var days: [Day] {
        var days: [Day] = []
        for result in results {
            let start = Calendar.current.startOfDay(for: result.date)
            if days.last?.start == start {
                days[days.count - 1].results.append(result)
            } else {
                days.append(Day(start: start, results: [result]))
            }
        }
        return days
    }
}

/// The results of one day.
private struct Day {
    /// The day's first moment.
    let start: Date
    var results: [StoredResult]

    /// The day as the system writes it: "Today", "Yesterday", then the date.
    var title: String {
        Self.format.string(from: start)
    }

    private static let format: DateFormatter = {
        let format = DateFormatter()
        format.dateStyle = .long
        format.timeStyle = .none
        format.doesRelativeDateFormatting = true
        return format
    }()
}

/// History with no result: the system's empty state.
private struct NoResults: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text("No Results", comment: "The title of History while it holds no result.")
            } icon: {
                Image(systemName: Place.history.symbol)
            }
        } description: {
            Text("The results of your tests are kept here, on this device.", comment: "The sentence of History while it holds no result: the results are kept on the device only (spec 4).")
        }
    }
}

/// The menu of History's toolbar: Export Results… and Delete All Results…,
/// which the window holds (`AllResults`), and in the debug build the sample
/// results.
private struct HistoryMenu: View {
    @Environment(\.allResults) private var all
    #if DEBUG
    @Environment(\.modelContext) private var store
    #endif

    var body: some View {
        Menu {
            export
                .disabled(all?.hasResults != true)
            Button(role: .destructive) {
                all?.deleteAll()
            } label: {
                Label {
                    Text(AllResults.deleteAllTitle)
                } icon: {
                    Image(systemName: "trash")
                }
            }
            .disabled(all?.hasResults != true)
            #if DEBUG
            Divider()
            Button {
                try? store.keepSampleResults()
            } label: {
                // Not in the String Catalog: the release build has no sample.
                Label {
                    Text(verbatim: "Load Sample Results")
                } icon: {
                    Image(systemName: "tray.and.arrow.down")
                }
            }
            #endif
        } label: {
            Label {
                Text("More", comment: "The menu in History's toolbar, which holds Export Results… and Delete All Results…: what VoiceOver says of its button.")
            } icon: {
                Image(systemName: "ellipsis")
            }
        }
    }

    @ViewBuilder private var export: some View {
        let label = Label {
            Text(AllResults.exportTitle)
        } icon: {
            Image(systemName: "square.and.arrow.up")
        }
        #if os(macOS)
        Button {
            all?.export()
        } label: {
            label
        }
        #else
        if let all {
            ShareLink(item: all.file, preview: SharePreview(ResultsFile.name)) {
                label
            }
        }
        #endif
    }
}

#if os(macOS)
extension View {
    /// Keeps the Mac's window wide enough for the list and the result side
    /// by side, and for the result's evidence beside them when it is open:
    /// the Mac's split view does not become a stack in a narrow window. What
    /// the result's page needs, it needs beside the list.
    fileprivate func keepsWindowWide(besideList listWidth: CGFloat) -> some View {
        transformPreference(LeastWidth.self) { width in
            width = max(HistoryScreen.wideWidth, listWidth + width)
        }
    }
}
#endif

extension HistoryScreen {
    /// The width from which a window is wide: the list and the result then
    /// stand side by side.
    static let wideWidth: CGFloat = 700
}

#if DEBUG
#Preview("Sample results") {
    let store = try! ModelContainer(for: StoredResult.self, StoredServer.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    try! store.mainContext.keepSampleResults()
    return HistoryScreen()
        .offersAllResults()
        .modelContainer(store)
}

#Preview("No result") {
    let store = try! ModelContainer(for: StoredResult.self, StoredServer.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    HistoryScreen()
        .offersAllResults()
        .modelContainer(store)
}
#endif
