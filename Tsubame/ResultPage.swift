import SwiftUI
import TsubameEngine

/// The full result of a test (issues 68 and 89): both speeds first, as the
/// Test screen shows them, then under a heading each the download's other
/// numbers, the upload's and the idle numbers, and last what the test was:
/// the server, the connection, the duration and the data used. It speaks the
/// instrument's language: a number leads, with its unit small beside it, a
/// label names it, and the line of its readings lies under it.
///
/// The page is the same wherever it is shown, made of the same two parts:
/// `PageSpeeds`, the instrument's two readouts at its middle size, and
/// `PageSections`, the rest. After a test it opens out of the Test screen's
/// instrument as a card (`ResultCard`), whose two speeds are the instrument's
/// own readouts. In History it opens out of a result's row as the same card
/// where the window is narrow, and stands beside the list where the window is
/// wide: there it is this view, with a title and a scroll view of its own.
///
/// Each number opens its evidence (`PageEvidence`): in the system's inspector
/// beside the page where the window is wide, in a sheet where it is narrow.
/// Choosing another number changes what the evidence shows, so the reader
/// never goes back and forth. A number chosen while the evidence shows a page
/// of readings brings back that number's evidence.
///
/// The page shows one result and knows nothing of where it comes from. What
/// it keeps, the chosen number and the open readings, belongs to its result,
/// so a host that shows another result gives it a page of its own, with an
/// identity of its own.
struct ResultPage: View {
    let result: TestResult
    /// The kind of connection the test ran on, or nil when it was none of
    /// the three.
    let connection: ConnectionKind?

    @State private var evidence = PageEvidence()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                #if os(macOS)
                PageTitle(date: result.date, subtitle: .testSubtitle(result.server, connection))
                    .padding(.bottom, PageTitle.gap)
                #endif
                PageSpeeds(result: result, evidence: $evidence)
                PageSections(result: result, connection: connection, evidence: $evidence)
                    .padding(.top, ReadoutSizes.gap)
            }
            .pageColumn()
        }
        .navigationTitle(Text(result.date.testTitle))
        .navigationSubtitle(Text.testSubtitle(result.server, connection))
        #if !os(macOS)
        // Inline, with its subtitle: a date and a time are too long for a
        // large title.
        .toolbarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem {
                InspectorButton(evidence: $evidence, result: result)
            }
        }
        .pageEvidence($evidence, of: result)
        // The page is read: it follows the text size up to the third
        // accessibility size, the first at which body text is more than
        // twice its default size. The speeds keep the instrument's.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    /// The space between the groups of numbers, and above the test's facts:
    /// on a failed test's page too.
    static let sectionGap: CGFloat = 36
    /// The least width of the page, beside the inspector too: that of the
    /// Mac's main window at its narrowest.
    static let leastWidth: CGFloat = 340
}

extension View {
    /// Lays out a page of a test in its column: the instrument's column in a
    /// narrow window, and one in the middle of a wide one.
    func pageColumn() -> some View {
        padding(.horizontal, Column.margin)
            .padding(.top, 8)
            .padding(.bottom, 32)
            .frame(maxWidth: Column.width + 2 * Column.margin, alignment: .leading)
            .frame(maxWidth: .infinity)
    }
}

// MARK: - The evidence

/// The evidence that the reader has open on a result's page (issues 68 and
/// 83): the number whose evidence shows, or showed last, whether it shows,
/// and the series whose readings are open over it. Each page has its own: a
/// page that opens begins with none.
struct PageEvidence: Equatable {
    /// The number whose evidence shows, or showed last.
    var chosen: Metric?
    var isShown = false
    /// The series whose readings the evidence shows on their own page, or
    /// nil for the chosen number's evidence.
    var readings: Metric?
    /// Where the evidence's sheet begins in the window, where it is a sheet,
    /// so that the page keeps the chosen number above it.
    var sheetTop: CGFloat = .infinity

    /// The number whose readout shows that its evidence is open.
    var shownChoice: Metric? {
        isShown ? chosen : nil
    }
}

extension Binding where Value == PageEvidence {
    /// Shows a number's evidence, at its beginning.
    @MainActor func choose(_ metric: Metric) {
        withAnimation(.smooth(duration: 0.3)) {
            wrappedValue.chosen = metric
            wrappedValue.isShown = true
            wrappedValue.readings = nil
        }
    }
}

extension TestResult {
    /// The number the evidence shows when the reader opens it without
    /// choosing one: the first on the page.
    var firstMetric: Metric {
        MetricGroup.allCases.lazy.flatMap { self.mainMetrics(of: $0) }.first ?? .downloadSpeed
    }
}

/// The toolbar's button that shows or hides the evidence beside a page, where
/// the window is wide. Where it is narrow the evidence is a sheet, which a
/// number opens and which closes itself.
struct InspectorButton: View {
    @Binding var evidence: PageEvidence
    let result: TestResult

    @Environment(\.evidenceIsSheet) private var evidenceIsSheet

    var body: some View {
        if !evidenceIsSheet {
            Button {
                if evidence.chosen == nil {
                    evidence.chosen = result.firstMetric
                }
                evidence.isShown.toggle()
            } label: {
                Label {
                    Text("Inspector", comment: "The toolbar button on a result's page, where the window is wide, that shows or hides the inspector beside the page: the evidence behind the chosen number.")
                } icon: {
                    Image(systemName: "sidebar.trailing")
                }
            }
        }
    }
}

extension EnvironmentValues {
    /// Whether a page's evidence is a sheet over the page, where the window
    /// is narrow, rather than a column beside it.
    var evidenceIsSheet: Bool {
        #if os(macOS)
        false
        #else
        horizontalSizeClass == .compact
        #endif
    }
}

extension View {
    /// Presents the evidence of a result's page: the system's inspector beside
    /// the page where the window is wide, a sheet over it where it is narrow.
    /// A card's host presents it outside the card, so that the card can go
    /// at any moment while its evidence closes.
    func pageEvidence(_ evidence: Binding<PageEvidence>, of result: TestResult?) -> some View {
        modifier(EvidencePresentation(evidence: evidence, result: result))
    }
}

private struct EvidencePresentation: ViewModifier {
    @Binding var evidence: PageEvidence
    let result: TestResult?

    /// Whether the host has room beside the page for the evidence as a
    /// column. A host that takes the room away closes the evidence.
    @Environment(\.roomForEvidence) private var roomForEvidence
    @Environment(\.evidenceIsSheet) private var isSheet

    func body(content: Content) -> some View {
        content
            .inspector(isPresented: shows(asSheet: false)) {
                shown
                    .inspectorColumnWidth(min: 300, ideal: Self.inspectorWidth, max: 440)
            }
            // While the evidence stands beside the page, the page needs room
            // for both: the Mac's window grows to it, and History's list
            // gives way to it in a window too narrow for all three. The
            // system's inspector would take its column from the page instead.
            .preference(key: LeastWidth.self, value: evidence.isShown && !isSheet ? ResultPage.leastWidth + Self.inspectorWidth : 0)
            #if !os(macOS)
            // Where the window is narrow the system's inspector is a sheet.
            // The page presents that sheet itself: in iOS 27.3 an inspector's
            // sheet that the reader swipes away never comes back.
            .sheet(isPresented: shows(asSheet: true)) {
                shown
                    .presentationDetents([.medium, .large])
                    .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                    .presentationContentInteraction(.scrolls)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.frame(in: .global).minY
                    } action: { top in
                        evidence.sheetTop = top
                    }
                    // A sheet that has closed covers nothing. Each opening
                    // then makes room below the page once the sheet is laid
                    // out, and the chosen number is scrolled into that room,
                    // as on the first opening.
                    .onDisappear {
                        evidence.sheetTop = .infinity
                    }
            }
            #endif
            .onChange(of: roomForEvidence) { _, hasRoom in
                if !hasRoom && !isSheet {
                    withAnimation(.smooth(duration: 0.3)) {
                        evidence.isShown = false
                    }
                }
            }
    }

    /// The evidence, built only while it shows: its charts can hold a
    /// thousand readings.
    @ViewBuilder private var shown: some View {
        if evidence.isShown, let result {
            Evidence(metric: evidence.chosen ?? result.firstMetric, result: result, openReadings: $evidence.readings, close: isSheet ? { evidence.isShown = false } : nil)
                // Read as the page is: up to the third accessibility size.
                .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        }
    }

    /// Whether the evidence shows in one of its two forms: a column beside
    /// the page where the window is wide, a sheet where it is narrow.
    private func shows(asSheet: Bool) -> Binding<Bool> {
        Binding {
            evidence.isShown && result != nil && isSheet == asSheet
        } set: { isShown in
            evidence.isShown = isShown
        }
    }

    /// The width of the inspector beside the page, where it is a column.
    private static let inspectorWidth: CGFloat = 340
}

extension EnvironmentValues {
    /// Whether a host has room beside a result's page for its evidence as a
    /// column. History takes the room away when the person brings its list
    /// back where the list, the page and the evidence don't fit side by side.
    @Entry var roomForEvidence = true
}

/// The least width that a view needs, such as a result's page with its
/// evidence beside it. The Mac's main window keeps to it, and History's list
/// gives way to it in a window too narrow for both.
struct LeastWidth: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

#if os(macOS)
extension View {
    /// Keeps the window at least this wide, and as wide as its views need
    /// (`LeastWidth`): the window keeps to its content's least size, and
    /// grows when that grows. A window that grows stays on its screen: it
    /// grows to the right where there is room, and to the left where there
    /// isn't. A window wide enough already stays where the person put it, on
    /// the screen or not. The window doesn't narrow by itself when the need
    /// goes; the person narrows it.
    func windowWidth(atLeast width: CGFloat) -> some View {
        modifier(WindowWidth(least: width))
    }
}

private struct WindowWidth: ViewModifier {
    let least: CGFloat
    @State private var needed: CGFloat = 0
    /// The window that holds the content.
    @State private var window: NSWindow?

    func body(content: Content) -> some View {
        content
            .onPreferenceChange(LeastWidth.self) { width in
                needed = width
            }
            .frame(minWidth: max(least, needed))
            .background(WindowReader(window: $window))
            .onChange(of: needed) { old, new in
                guard new > old else { return }
                // SwiftUI alone would grow the window to the right, past the
                // screen's edge where there is no room.
                window?.widen(toContentWidth: max(least, new))
            }
    }
}

extension NSWindow {
    /// Makes the window's content at least this wide. A window that grows
    /// grows to the right where the screen has room, and to the left where it
    /// hasn't, by no more than it grows and not past the screen's left edge.
    /// A window wide enough already, a full-screen one among them, stays as
    /// it is: where it stands is the person's.
    fileprivate func widen(toContentWidth width: CGFloat) {
        let wanted = frameRect(forContentRect: NSRect(x: 0, y: 0, width: width, height: 1)).width
        guard wanted > frame.width, let visible = screen?.visibleFrame else { return }
        var frame = self.frame
        let growth = wanted - frame.width
        frame.size.width = wanted
        let overflow = frame.maxX - visible.maxX
        frame.origin.x -= max(0, min(overflow, growth, frame.origin.x - visible.minX))
        setFrame(frame, display: true)
    }
}

/// Finds the window that holds a view: SwiftUI gives a view no way to its
/// window, and keeping a widened window on its screen needs it (spec 4).
private struct WindowReader: NSViewRepresentable {
    @Binding var window: NSWindow?

    func makeNSView(context: Context) -> WindowView {
        let view = WindowView()
        view.found = { window in
            // Not during the update in which the view joins its window.
            Task { @MainActor in
                self.window = window
            }
        }
        return view
    }

    func updateNSView(_ view: WindowView, context: Context) {}

    final class WindowView: NSView {
        var found: (NSWindow?) -> Void = { _ in }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            found(window)
        }
    }
}
#endif

extension TestResult {
    /// The main numbers of a group that the result holds, in the engine's
    /// order: those a test measured, whether or not they have a value. A
    /// number that the test does not hold is not shown.
    func mainMetrics(of group: MetricGroup) -> [Metric] {
        group.metrics.filter { metrics[$0] != nil }
    }

    /// All the data the test moved: what it sent and what it received.
    var dataUsed: Int64 {
        bytesSent + bytesReceived
    }
}

extension Text {
    /// Two texts in one row with a dot between them, or the first alone.
    static func dotted(_ first: Text, _ second: Text?) -> Text {
        second.map { dotted(first, $0) } ?? first
    }

    /// The server and the kind of connection of a test, below the title of
    /// its page.
    static func testSubtitle(_ server: Server, _ connection: ConnectionKind?) -> Text {
        .dotted(Text(server.shortName), connection.map { Text($0.name) })
    }
}

extension Date {
    /// The date and the time of a test that started at this moment, as the
    /// system writes them, such as "Today at 21:04": the title of its page.
    var testTitle: String {
        let format = DateFormatter()
        format.dateStyle = .medium
        format.timeStyle = .short
        format.doesRelativeDateFormatting = true
        return format.string(from: self)
    }
}

/// The title of a test's page, where the page shows its own: on the Mac,
/// whose window shows its tabs in the toolbar and no title. The date and the
/// time of the test, and below them the server and the kind of connection,
/// which iPhone and iPad show in the page's bar.
struct PageTitle: View {
    let date: Date
    let subtitle: Text

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(date.testTitle)
                .font(.title3.weight(.semibold))
            subtitle
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// The space between the title and what follows it.
    static let gap: CGFloat = 24
}

// MARK: - The numbers

/// The two speeds that lead a result's page, as the Test screen shows them:
/// the instrument's two readouts at its middle size, Download above Upload,
/// at the instrument's distance. Below each line is the place of the
/// instrument's caption, empty: the direction's other number is in its
/// section. Each speed opens its evidence. The instrument's numbers keep
/// their size, and its labels stop growing at the largest standard size, as
/// on the Test screen.
struct PageSpeeds: View {
    let result: TestResult
    @Binding var evidence: PageEvidence
    /// Whether the page has arrived, in a card that opens: its speeds open
    /// their evidence only then.
    var hasArrived = true

    var body: some View {
        VStack(spacing: ReadoutSizes.gap) {
            ForEach([TestDirection.download, .upload], id: \.self) { direction in
                Readout(
                    direction: direction,
                    emphasis: .middle,
                    scale: 1,
                    speed: result.metrics[direction.speed]?.value,
                    record: SpeedRecord(result.metrics[direction.speed], ended: result.duration),
                    clock: nil,
                    glints: nil,
                    caption: nil,
                    opening: ReadoutOpening(page: direction.speed, evidence: $evidence, hasArrived: hasArrived),
                    isChosen: evidence.shownChoice == direction.speed
                )
                // Where the page scrolls a chosen number into sight.
                .id(direction.speed)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

extension ReadoutOpening {
    /// A speed on a result's page, which opens its evidence once the page
    /// has arrived: a second tap that opened the page does not open it too.
    @MainActor init(page speed: Metric, evidence: Binding<PageEvidence>, hasArrived: Bool) {
        self.init(action: { if hasArrived { evidence.choose(speed) } }, hint: PageReadout.hint, isMarked: true)
    }
}

/// The page below its two speeds: under a heading each, the download's other
/// numbers, the upload's and the idle numbers, in the order of their
/// importance, then what the test was. After Apple's test a direction has its
/// responsiveness, after a classic test its loaded ping; the idle numbers are
/// the idle delay, or the ping and the jitter.
struct PageSections: View {
    let result: TestResult
    let connection: ConnectionKind?
    @Binding var evidence: PageEvidence

    var body: some View {
        VStack(alignment: .leading, spacing: ResultPage.sectionGap) {
            ForEach(MetricGroup.allCases, id: \.self) { group in
                let metrics = result.mainMetrics(of: group).filter { !$0.isSpeed }
                if !metrics.isEmpty {
                    GroupNumbers(group: group, metrics: metrics, result: result, evidence: $evidence)
                }
            }
            TestFacts(server: result.server, connection: connection, duration: result.duration, dataUsed: result.dataUsed, note: http2Note)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The sentence below the facts of a classic result from a server in
    /// Apple's format, or nil. The test knows only that the connection did
    /// not use HTTP/2: Apple's servers offer it, and something on the way,
    /// such as a proxy, may have ended the connection on HTTP/1.1.
    private var http2Note: Text? {
        guard result.isClassicInPlaceOfResponsiveness else { return nil }
        return Text("The connection to the server did not use HTTP/2, so responsiveness was not measured.", comment: "Below the facts of a classic result from Apple's servers or a server in Apple's format: the Responsiveness test needs HTTP/2, and the connection did not use it, because of the server or of something between the device and the server.")
    }
}

/// The numbers of one group under its heading: smaller readouts, in the
/// direction's colour or, for the idle numbers, in the neutral one.
private struct GroupNumbers: View {
    let group: MetricGroup
    let metrics: [Metric]
    let result: TestResult
    @Binding var evidence: PageEvidence

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(group.title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, -8)
            ForEach(metrics, id: \.self) { metric in
                PageReadout(
                    metric: metric,
                    measured: result.metrics[metric],
                    line: line(of: metric),
                    isChosen: evidence.shownChoice == metric
                ) {
                    $evidence.choose(metric)
                }
                // Where the page scrolls a chosen number into sight.
                .id(metric)
            }
        }
    }

    /// What the line of a number draws, or nil for none: a ping's many
    /// timings span their own time. A responsiveness has a handful of
    /// readings, one each second from the second its direction's speed
    /// became stable: on the page they would be a stub of a line, so they are
    /// in its evidence only.
    private func line(of metric: Metric) -> SpeedRecord? {
        guard !metric.isResponsiveness, let readings = result.metrics[metric]?.readings, !readings.isEmpty else { return nil }
        return SpeedRecord(readings)
    }
}

/// One of the smaller numbers on the page, in the instrument's language: its
/// label, its number with its unit, and under them the line of its readings
/// where it has one. It is a button that opens the number's evidence, with a
/// chevron at the end of its label.
private struct PageReadout: View {
    let metric: Metric
    let measured: MetricResult?
    let line: SpeedRecord?
    /// Whether the evidence shows the number.
    let isChosen: Bool
    let choose: () -> Void

    /// The sizes of the number and its unit, which follow the text size: the
    /// page is read.
    @ScaledMetric(relativeTo: .title) private var numberSize: CGFloat = 28
    @ScaledMetric(relativeTo: .subheadline) private var unitSize: CGFloat = 15

    var body: some View {
        Button(action: choose) {
            VStack(alignment: .leading, spacing: 0) {
                ReadoutLabel(metric.name, opens: true)
                number
                    .padding(.top, 1)
                if let line {
                    SpeedLine(record: line, clock: nil, glints: nil, color: metric.color, growth: 0.8, risesFromZero: false)
                        .frame(height: Self.lineHeight)
                        .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(ReadoutButtonStyle(isChosen: isChosen))
        // One element with the label and the value: the parts of the
        // readout as one button.
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, choose)
        .accessibilityLabel(Text(metric.name))
        .accessibilityValue(spokenValue)
        .accessibilityHint(Self.hint)
    }

    /// What VoiceOver says of a number on the page.
    static var hint: Text {
        Text("Shows the readings behind this number.", comment: "What VoiceOver says of a number on a result's page: choosing it shows its evidence beside the page.")
    }

    /// The number with its unit and, for a responsiveness, the time of one
    /// round trip beside it.
    private var number: some View {
        let font = Font.readoutNumber(size: numberSize, weight: 0.3)
        let value: Text = measured?.value.map { metric.text($0, numberFont: font) } ?? .noValue
        return Text.dotted(value, metric.roundTripText(measured?.value))
            .font(.readoutUnit(size: unitSize))
            .foregroundStyle(.secondary)
            .lineLimit(2)
            // A number without a value keeps the height of one with a value.
            .frame(minHeight: numberSize * ReadoutSizes.numberLineHeight, alignment: .bottomLeading)
    }

    private var spokenValue: Text {
        let value = metric.spokenText(measured?.value)
        guard let roundTrip = metric.roundTripText(measured?.value) else { return value }
        return Text("\(value), \(roundTrip) per round trip", comment: "What VoiceOver reads as the value of a responsiveness on a result's page: the responsiveness, then the time of one round trip, such as 1,153 round trips per minute, 52.0 milliseconds per round trip.")
    }

    private static let lineHeight: CGFloat = 32
}

/// A readout as a button: it dims while it is pressed, and while the
/// evidence shows its number it stands on a quiet ground. The line that
/// opens a number's readings in its evidence is pressed the same way.
struct ReadoutButtonStyle: ButtonStyle {
    let isChosen: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .background {
                RoundedRectangle(cornerRadius: 16)
                    .fill(.fill.tertiary)
                    .padding(.horizontal, -12)
                    .padding(.vertical, -8)
                    .opacity(isChosen ? 1 : 0)
            }
            .animation(.easeOut(duration: 0.2), value: isChosen)
    }
}

// MARK: - The test

/// What the test was: the server, the connection, the duration and the data
/// used, as rows of a label and a value, and a note below them where there is
/// one. A failed test's page shows them too, without the data used, which the
/// engine gives only with a result.
struct TestFacts: View {
    let server: Server
    let connection: ConnectionKind?
    /// How long the test ran, in seconds.
    let duration: TimeInterval
    /// All the data the test moved, or nil when it is not known.
    let dataUsed: Int64?
    /// A sentence below the facts, or nil.
    var note: Text? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            FactRow(Text("Server", comment: "A row on a result's page and on a failed test's page: the kind of server the test ran against, such as LibreSpeed.")) {
                Text(server.kindName)
            }
            // By position: a server may give the same address twice.
            ForEach(Array(server.addresses.enumerated()), id: \.offset) { _, address in
                // The address goes under its label, so that a long one has
                // the row's full width.
                VStack(alignment: .leading, spacing: 2) {
                    Text(address.label)
                        .foregroundStyle(.secondary)
                    Text(address.address.absoluteString)
                        .textSelection(.enabled)
                }
                .font(.subheadline)
            }
            if server.skipsCertificateCheck {
                FactRow(Text("Certificate", comment: "A row on a result's page and on a failed test's page: whether the server's certificate was checked.")) {
                    Text("Not Checked", comment: "The value of the Certificate row on a result's page and on a failed test's page: the user chose not to check the server's certificate.")
                }
            }
            if let connection {
                FactRow(Text("Connection", comment: "A row on a result's page and on a failed test's page: the kind of connection the test ran on, such as Wi-Fi.")) {
                    Text(connection.name)
                }
            }
            FactRow(Text("Duration", comment: "A row on a result's page and on a failed test's page: how long the test ran.")) {
                Text(Duration.seconds(duration), format: .units(allowed: durationUnits, width: .abbreviated))
            }
            if let dataUsed {
                FactRow(Text("Data Used", comment: "A row on a result's page: all the data the test sent and received.")) {
                    Text(dataUsed, format: .byteCount(style: .file))
                }
            }
            if let note {
                note
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension TestFacts {
    /// The units of the duration. A test that failed at once ran for less
    /// than a second, which reads in milliseconds rather than as 0 seconds.
    private var durationUnits: Set<Duration.UnitsFormatStyle.Unit> {
        duration < 1 ? [.milliseconds] : [.minutes, .seconds]
    }
}

/// A row of a label and a value. At the accessibility sizes the value goes
/// under its label.
struct FactRow<Value: View>: View {
    let label: Text
    @ViewBuilder let value: Value

    @Environment(\.dynamicTypeSize) private var textSize

    init(_ label: Text, @ViewBuilder value: () -> Value) {
        self.label = label
        self.value = value()
    }

    var body: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 16))
        layout {
            label
                .foregroundStyle(.secondary)
            if !textSize.isAccessibilitySize {
                Spacer(minLength: 0)
            }
            value
                .multilineTextAlignment(textSize.isAccessibilitySize ? .leading : .trailing)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview("Apple's test") {
    let sample = try! ResultsExport.samples().results[0]
    NavigationStack {
        ResultPage(result: sample.test, connection: sample.connection)
    }
}

#Preview("A classic test") {
    let sample = try! ResultsExport.samples().results[5]
    NavigationStack {
        ResultPage(result: sample.test, connection: sample.connection)
    }
}
#endif
