import SwiftData
import SwiftUI
import TsubameEngine

/// History (spec 3.5 and 3.6, issues 71 and 90): the tests that were kept,
/// each as a glance, and the way into one. A test that finished kept its
/// result, and one that failed kept why.
///
/// The tests are listed by day, newest first, under the day as the system
/// writes it. A result's row is its glance (`ResultGlance`), and opens the
/// result's page, the same page as after a test. A failed test's row is a
/// quieter glance (`FailureGlance`), with the reason where the speeds would
/// be, and opens a page that says what the Test screen said (`FailurePage`).
/// The failed tests are shown until the user turns off Show Failed Tests in
/// History's menu, which is remembered. Where the window is wide,
/// the list and the page are a split view: the list stands at the leading
/// side and the chosen test's page beside it, with a result's evidence as a
/// third column when it is open, and a test is always chosen, the newest when
/// History opens. Where the window is narrow, as on iPhone, a test's page
/// opens out of its row as the card that rises from the Test screen
/// (`ResultCard`, issue 89), and goes back onto the row. A row's numbers are
/// smaller than the page's, so they don't travel: the card covers the row as
/// it lifts, and the page arrives in it once it has grown, so that no number
/// is on the screen twice. Behind the card the list dims but does not
/// recede: a list drawn smaller lays itself out anew, and its rows would
/// jump.
///
/// In the split view the list is the system's sidebar, and the system's
/// sidebar button is always there. The list stands beside the page where the
/// window has room for both, and for the page's evidence while it is open,
/// and gives way where it hasn't, as on an upright iPad with the evidence
/// open; the sidebar button brings it back. History doesn't resize the
/// window for the evidence: on the Mac it asks the window only for the list
/// beside a page, and the evidence asks for its own room, as on the Test
/// screen.
///
/// A test is deleted by a swipe, by its context menu, or on the Mac with the
/// Delete key. A shown test that is deleted, or hidden, leaves the screen: in
/// a wide window the test that takes its place in the list is chosen, and
/// where the list stands alone its page closes. With nothing to list, History
/// is the system's empty state. The toolbar's menu holds Show Failed Tests,
/// and Export Results… and Clear History…, which the window holds
/// (`AllResults`).
///
/// The list reads only what `StoredResult` keeps for it, never a result's
/// readings: only the page of the shown result reads them.
struct HistoryScreen: View {
    /// A test that is kept or deleted takes or leaves its place in the list
    /// with the list's own movement.
    @Query(sort: \StoredResult.date, order: .reverse, animation: .default) private var results: [StoredResult]
    @Query(sort: \StoredFailure.date, order: .reverse, animation: .default) private var failures: [StoredFailure]
    @AppStorage(HistoryScreen.showsFailuresKey) private var showsFailures = true
    @Environment(\.modelContext) private var store
    /// The test whose page is shown, or nil while none is: in a wide window
    /// the one chosen in the list, in a narrow one the one whose page is
    /// open.
    @State private var chosen: PersistentIdentifier?
    /// Where the window is narrow, the test whose page the card holds: the
    /// open one, or the one whose page closed last, which the card goes back
    /// onto.
    @State private var carded: PersistentIdentifier?
    /// The result of that test, read from the store once as the card opens:
    /// the card is drawn at each moment of its movement, and a result holds
    /// thousands of readings. Nil for a failed test.
    @State private var cardedResult: TestResult?
    /// The evidence open on the page of the card.
    @State private var evidence = PageEvidence()
    /// How many times the person has tapped History's tab while in History.
    @Environment(\.placeReturns) private var returns
    /// Whether the split view shows the list: History's choice when the list
    /// starts or stops fitting, the person's with the sidebar button.
    @State private var columns = NavigationSplitViewVisibility.all
    /// Whether the list gave way because it stopped fitting, and so comes
    /// back when it fits again. A list the person hid stays hidden.
    @State private var listGaveWay = false
    /// The width of History, of the list beside the page in a wide window,
    /// and the least width that the shown page asks for: more while its
    /// evidence stands beside it.
    @State private var width = CGFloat.infinity
    @State private var listWidth: CGFloat = 300
    @State private var pageWidth: CGFloat = 0
    /// The day the headings are written on. When it changes, at midnight or
    /// as the device wakes on a later day, the headings are written anew, so
    /// that yesterday's Today says Yesterday.
    @State private var today = Calendar.current.startOfDay(for: .now)

    #if os(macOS)
    private let isNarrow = false
    #else
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// Whether the window is narrow: the list then stands alone, and a
    /// test's page opens over it as a card.
    private var isNarrow: Bool { sizeClass == .compact }
    #endif

    var body: some View {
        let tests = self.tests
        Group {
            if tests.isEmpty {
                NavigationStack {
                    NoResults()
                        .navigationTitle(Text(Place.history.title))
                        .toolbar {
                            HistoryMenu()
                        }
                }
            } else if isNarrow {
                CardHost(RowPlaces.self, isOpen: chosen != nil, evidence: $evidence, result: cardedResult) { _ in
                    NavigationStack {
                        list(tests)
                    }
                } card: { rows, canvas, insets in
                    card(for: listed(carded, in: tests), from: rows, canvas: canvas, insets: insets)
                }
            } else {
                NavigationSplitView(columnVisibility: $columns) {
                    list(tests)
                } detail: {
                    page(listed(chosen, in: tests))
                        .environment(\.roomForEvidence, !listCrowdsEvidence)
                        .onPreferenceChange(LeastWidth.self) { least in
                            withAnimation {
                                fitColumns { pageWidth = least }
                            }
                        }
                }
                // The list and the page each keep their own width.
                .navigationSplitViewStyle(.balanced)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.width
                } action: { width in
                    fitColumns { self.width = width }
                }
                #if os(macOS)
                .asksWindowForList(listWidth)
                #endif
            }
        }
        // History is read: it follows the text size up to the third
        // accessibility size, as a result's page does.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .onChange(of: tests.map(\.id), initial: true) { old, new in
            keepChoice(among: new, after: old)
        }
        // A tap on History's tab while in History goes back from a page.
        .onChange(of: returns) {
            if isNarrow {
                closeCard()
            }
        }
        .onChange(of: isNarrow) {
            let ids = tests.map(\.id)
            keepChoice(among: ids, after: ids)
            // A test chosen beside the list stays open in the card.
            if let test = listed(chosen, in: tests) {
                carded = test.id
                cardedResult = test.testResult
            }
        }
        .task {
            // The task ends while another place is shown, and the day may
            // have changed meanwhile.
            today = Calendar.current.startOfDay(for: .now)
            for await _ in NotificationCenter.default.messages(of: Calendar.self, for: .calendarDayChanged) {
                today = Calendar.current.startOfDay(for: .now)
            }
        }
    }

    private func list(_ tests: [KeptTest]) -> some View {
        // Where the list stands alone, a row opens its page and stays
        // unchosen.
        List(selection: isNarrow ? nil : choice) {
            ForEach(Self.days(of: tests), id: \.start) { day in
                Section {
                    ForEach(day.tests) { test in
                        row(test)
                        .swipeActions(edge: .trailing) {
                            deleteButton(test)
                        }
                        .contextMenu {
                            deleteButton(test)
                        }
                    }
                } header: {
                    // Written anew when the day changes: an identity of its
                    // own for each day, and for each day it is written on.
                    Text(day.title)
                        .id([day.start, today])
                }
            }
        }
        .navigationTitle(Text(Place.history.title))
        .toolbar {
            HistoryMenu()
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            // A list that has given way keeps the width it had.
            if width > 0 {
                fitColumns { listWidth = width }
            }
        }
        #if os(macOS)
        .navigationSplitViewColumnWidth(min: 260, ideal: 300, max: 420)
        .onDeleteCommand {
            if let test = listed(chosen, in: tests) {
                delete(test)
            }
        }
        #endif
    }

    /// A test's row: in a wide window a link that chooses it, in a narrow
    /// one a button that opens its page as a card, which grows out of the
    /// row and goes back onto it.
    @ViewBuilder private func row(_ test: KeptTest) -> some View {
        if isNarrow {
            Button {
                open(test)
            } label: {
                HStack(spacing: 8) {
                    glance(test)
                    Spacer(minLength: 0)
                    // The system's sign of a row that opens a page.
                    Image(systemName: "chevron.forward")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .contentShape(.rect)
                .anchorPreference(key: RowPlaces.self, value: .bounds) { [test.id: $0] }
            }
            .buttonStyle(.plain)
        } else {
            NavigationLink(value: test.id) {
                glance(test)
            }
        }
    }

    @ViewBuilder private func glance(_ test: KeptTest) -> some View {
        switch test {
        case .result(let result): ResultGlance(result: result)
        case .failure(let failure): FailureGlance(failure: failure)
        }
    }

    /// Opens a test's page out of its row. A card that lay on another row,
    /// or on none, first moves to this one, unseen, so that it rises from
    /// it: in the opening's own movement it would rise from where it lay.
    private func open(_ test: KeptTest) {
        guard carded != test.id else {
            chosen = test.id
            return
        }
        carded = test.id
        cardedResult = test.testResult
        Task { @MainActor in
            chosen = test.id
        }
    }

    /// Closes the page of the card.
    private func closeCard() {
        chosen = nil
    }

    /// The card of a narrow window, which holds the page of a test: open
    /// while the test is chosen, and otherwise lying unseen on the test's
    /// row, where it went back. With no row to go back onto, as when the
    /// test was deleted, it goes back where it is.
    @ViewBuilder private func card(for test: KeptTest?, from rows: [PersistentIdentifier: Anchor<CGRect>], canvas: GeometryProxy, insets: EdgeInsets) -> some View {
        let isOpen = test != nil && chosen == test?.id
        let row = test.flatMap { rows[$0.id] }.map { canvas[$0] } ?? CGRect(x: canvas.size.width / 2, y: canvas.size.height / 2, width: 0, height: 0)
        ResultCard(
            isOpen: isOpen,
            restShape: row.insetBy(dx: -Self.cardMargin, dy: -Self.cardMargin / 2),
            restFrame: row,
            canvas: canvas,
            insets: insets,
            title: Text(test?.date.testTitle ?? ""),
            subtitle: test.map(\.subtitle) ?? Text(verbatim: ""),
            result: cardedResult,
            evidence: $evidence,
            coversGlance: true,
            reopen: { if let test { open(test) } },
            close: closeCard
        ) { space in
            // The page's own column, in the middle of a wider window.
            let width = min(Column.width, space.pageRoom.width)
            space.place(
                Group {
                    switch test {
                    case .result(let stored):
                        if let result = cardedResult {
                            VStack(alignment: .leading, spacing: 0) {
                                PageSpeeds(result: result, evidence: $evidence, hasArrived: space.hasArrived)
                                PageSections(result: result, connection: stored.connection, evidence: $evidence)
                                    .padding(.top, ReadoutSizes.gap)
                            }
                        }
                    case .failure(let failure):
                        FailureSections(failure: failure)
                    case nil:
                        EmptyView()
                    }
                }
                .dynamicTypeSize(...DynamicTypeSize.accessibility3)
                .cardPart(.page, shown: isOpen)
                // The page's numbers open their evidence once the page has
                // arrived.
                .allowsHitTesting(space.hasArrived),
                x: space.pageRoom.midX - width / 2,
                y: space.pageTop,
                width: width
            )
        }
        // The card takes touches while it is open; going back, a tap on a
        // row reaches the list at once.
        .allowsHitTesting(isOpen)
        .accessibilityHidden(!isOpen)
    }

    /// The page of a test that is kept. Each test has a page of its own, so
    /// that the number chosen on a result's page, and the readings open in
    /// its evidence, do not carry over to the next.
    @ViewBuilder private func page(_ test: KeptTest?) -> some View {
        switch test {
        case .result(let result):
            ResultPage(result: result.result, connection: result.connection)
                .id(result.persistentModelID)
        case .failure(let failure):
            FailurePage(failure: failure)
                .id(failure.persistentModelID)
        case nil:
            EmptyView()
        }
    }

    /// Whether the list fits beside the shown page, which asks for its least
    /// width, and for room for its evidence while it is open.
    private var listFits: Bool {
        width >= listWidth + max(ResultPage.leastWidth, pageWidth)
    }

    /// Makes a change to the widths, and folds the list when it stops
    /// fitting, or shows it again when it fits again after giving way. In
    /// between, the sidebar button is the person's.
    private func fitColumns(_ change: () -> Void) {
        let fitted = listFits
        change()
        guard listFits != fitted else { return }
        if !listFits, columns != .detailOnly {
            columns = .detailOnly
            listGaveWay = true
        } else if listFits, listGaveWay {
            columns = .all
            listGaveWay = false
        }
    }

    /// Whether the person brought the list back with the sidebar button
    /// where it doesn't fit beside the page and its evidence. Beside the page
    /// there is then room for one of the two, and the one opened last stays:
    /// the evidence closes.
    private var listCrowdsEvidence: Bool {
        columns != .detailOnly && !listFits
    }

    /// The choice of the list, in a wide window. A test stays chosen: a click
    /// beside the rows leaves the page as it is.
    private var choice: Binding<PersistentIdentifier?> {
        Binding {
            chosen
        } set: { id in
            if id != nil {
                chosen = id
            }
        }
    }


    /// The tests the list shows, newest first: the results, and the failed
    /// tests while they are shown.
    private var tests: [KeptTest] {
        let kept = results.map(KeptTest.result)
        guard showsFailures, !failures.isEmpty else { return kept }
        return (kept + failures.map(KeptTest.failure)).sorted { $0.date > $1.date }
    }

    /// A test, if the list shows it.
    private func listed(_ id: PersistentIdentifier?, in tests: [KeptTest]) -> KeptTest? {
        guard let id else { return nil }
        return tests.first { $0.id == id }
    }

    /// Keeps the choice on a test that the list shows. In a wide window a test
    /// is always chosen: the newest when History opens, and when the chosen
    /// test leaves the list, deleted or hidden, the first test below it that
    /// the list still shows, or the last one where none is. Hiding the failed
    /// tests takes those above the chosen one too, so its old place in the
    /// list is no guide. Where the list stands alone, the page of a test that
    /// leaves closes.
    private func keepChoice(among ids: [PersistentIdentifier], after old: [PersistentIdentifier]) {
        if let chosen, ids.contains(chosen) {
            return
        }
        guard !isNarrow, !ids.isEmpty else {
            chosen = nil
            return
        }
        guard let place = chosen.flatMap({ old.firstIndex(of: $0) }) else {
            chosen = ids.first
            return
        }
        let shown = Set(ids)
        chosen = old[place...].first(where: shown.contains) ?? ids.last
    }

    private func deleteButton(_ test: KeptTest) -> some View {
        Button(role: .destructive) {
            delete(test)
        } label: {
            Label {
                Text("Delete", comment: "Deletes one result or failed test in History: the button of a row's swipe and the item of its context menu.")
            } icon: {
                Image(systemName: "trash")
            }
        }
    }

    private func delete(_ test: KeptTest) {
        // A test that cannot be deleted stays, and so does its row: what the
        // list shows is what is kept.
        try? store.deleteTest(test)
    }

    /// The tests by the day they ran, newest first, as the device's calendar
    /// counts days.
    private static func days(of tests: [KeptTest]) -> [Day] {
        var days: [Day] = []
        for test in tests {
            let start = Calendar.current.startOfDay(for: test.date)
            if days.last?.start == start {
                days[days.count - 1].tests.append(test)
            } else {
                days.append(Day(start: start, tests: [test]))
            }
        }
        return days
    }
}

extension HistoryScreen {
    /// The user default that remembers whether History shows the failed
    /// tests: Show Failed Tests in History's menu, on until the user turns it
    /// off.
    static let showsFailuresKey = "showsFailedTests"

    /// The room the card leaves around a row while it lies on it.
    private static let cardMargin: CGFloat = 12
}

extension KeptTest {
    /// The result of a test that finished, or nil for a failed test.
    fileprivate var testResult: TestResult? {
        if case .result(let result) = self { result.result } else { nil }
    }

    /// The server and the kind of connection of the test, below the title of
    /// its page.
    fileprivate var subtitle: Text {
        switch self {
        case .result(let result): .testSubtitle(result.server, result.connection)
        case .failure(let failure): .testSubtitle(failure.server, failure.connection)
        }
    }
}

/// Where the rows of a narrow window's list lie, for the card that grows out
/// of one of them.
private struct RowPlaces: PreferenceKey {
    static let defaultValue: [PersistentIdentifier: Anchor<CGRect>] = [:]

    static func reduce(value: inout [PersistentIdentifier: Anchor<CGRect>], nextValue: () -> [PersistentIdentifier: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

/// The tests of one day.
private struct Day {
    /// The day's first moment.
    let start: Date
    var tests: [KeptTest]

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

/// History with nothing to list: the system's empty state. While Show Failed
/// Tests is off, failed tests may be kept behind it; the menu's checkmark
/// says so.
private struct NoResults: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text("No Results", comment: "The title of History while it lists nothing.")
            } icon: {
                Image(systemName: Place.history.symbol)
            }
        } description: {
            Text("The results of your tests are kept here, on this device.", comment: "The sentence of History while it holds no result: the results are kept on the device only (spec 4).")
        }
    }
}

/// The menu of History's toolbar: Show Failed Tests, then Export Results… and
/// Clear History…, which the window holds (`AllResults`), and in the
/// debug build the sample results.
private struct HistoryMenu: View {
    @Environment(\.allResults) private var all
    @AppStorage(HistoryScreen.showsFailuresKey) private var showsFailures = true
    #if DEBUG
    @Environment(\.modelContext) private var store
    #endif

    var body: some View {
        Menu {
            Toggle(isOn: $showsFailures) {
                Label {
                    Text("Show Failed Tests", comment: "Shows the failed tests in History among the results, or hides them when it is turned off: an item with a checkmark in the menu of History's toolbar, on until the user turns it off.")
                } icon: {
                    Image(systemName: FailureGlance.symbol)
                }
            }
            Divider()
            export
                .disabled(all?.keepsAny != true)
            Button(role: .destructive) {
                all?.clearHistory()
            } label: {
                Label {
                    Text(AllResults.clearHistoryTitle)
                } icon: {
                    Image(systemName: "trash")
                }
            }
            .disabled(all?.keepsAny != true)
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
                Text("More", comment: "The menu in History's toolbar, which holds Show Failed Tests, Export Results… and Clear History…: what VoiceOver says of its button.")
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
    /// Asks the Mac's window for room for the list beside a page: the Mac's
    /// split view never becomes a stack. A page's evidence asks for its own
    /// room, and the list gives way to it rather than widen the window.
    fileprivate func asksWindowForList(_ listWidth: CGFloat) -> some View {
        transformPreference(LeastWidth.self) { width in
            width = max(width, listWidth + ResultPage.leastWidth)
        }
    }
}
#endif

#if DEBUG
#Preview("Sample results") {
    let store = try! ModelContainer(for: .app, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    try! store.mainContext.keepSampleResults()
    return HistoryScreen()
        .offersAllResults()
        .modelContainer(store)
}

#Preview("Nothing kept") {
    let store = try! ModelContainer(for: .app, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    HistoryScreen()
        .offersAllResults()
        .modelContainer(store)
}
#endif
