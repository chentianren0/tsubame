import SwiftUI
import TsubameEngine

/// The full result of a test (issue 68): every main number with the line of
/// its readings, then the server, the connection, the duration and the data
/// used. It speaks the instrument's language: a number leads, with its unit
/// small beside it, a label names it, and the line of its readings lies under
/// it.
///
/// Each number opens its evidence in the system's inspector, beside the page:
/// a trailing column in a wide window, a sheet where the window is narrow.
/// Choosing another number changes what the inspector shows, so the reader
/// never goes back and forth. A number chosen while the evidence shows a page
/// of readings brings back that number's evidence.
///
/// The page shows one result and knows nothing of where it comes from: the
/// Test screen after a test, and History, where it is the detail of a split
/// view and its inspector the third column. What the page keeps, the chosen
/// number and the open readings, belongs to its result, so a host that shows
/// another result gives it a page of its own, with an identity of its own.
struct ResultPage: View {
    let result: TestResult
    /// The kind of connection the test ran on, or nil when it was none of
    /// the three.
    let connection: ConnectionKind?

    /// The number whose evidence the inspector shows, or last showed.
    @State private var chosen: Metric?
    @State private var showsEvidence = false
    /// The series whose readings the evidence shows on their own page, or
    /// nil for the chosen number's evidence.
    @State private var openReadings: Metric?
    /// Where the evidence's sheet begins in the window, where it is a sheet.
    @State private var sheetTop: CGFloat = .infinity
    /// Whether the host has room beside the page for the evidence as a
    /// column. A host that takes the room away closes the evidence.
    @Environment(\.roomForEvidence) private var roomForEvidence

    #if os(macOS)
    private let isSheet = false
    #else
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var isSheet: Bool { sizeClass == .compact }
    #endif

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Self.sectionGap) {
                #if os(macOS)
                PageTitle(date: result.date, subtitle: subtitle)
                #endif
                ForEach(MetricGroup.allCases, id: \.self) { group in
                    let metrics = result.mainMetrics(of: group)
                    if !metrics.isEmpty {
                        GroupNumbers(group: group, metrics: metrics, result: result, chosen: shownChoice, choose: choose)
                    }
                }
                TestFacts(server: result.server, connection: connection, duration: result.duration, dataUsed: result.dataUsed) {
                    if result.isClassicInPlaceOfResponsiveness {
                        // The test knows only that the connection did not
                        // use HTTP/2: Apple's servers offer it, and something
                        // on the way, such as a proxy, may have ended the
                        // connection on HTTP/1.1.
                        Text("The connection to the server did not use HTTP/2, so responsiveness was not measured.", comment: "Below the facts of a classic result from Apple's servers or a server in Apple's format: the Responsiveness test needs HTTP/2, and the connection did not use it, because of the server or of something between the device and the server.")
                    }
                }
            }
            .padding(.horizontal, Column.margin)
            .padding(.top, 8)
            .padding(.bottom, 32)
            .frame(maxWidth: Column.width + 2 * Column.margin, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .modifier(SheetClearance(choice: isSheet ? shownChoice : nil, sheetTop: sheetTop))
        #if !os(macOS)
        // At the sheet's half height, a swipe from the screen's edge starts
        // here, beside the sheet.
        .swipeBackFromReadings(isActive: isSheet && showsEvidence && openReadings != nil) {
            withAnimation(Evidence.slide) {
                openReadings = nil
            }
        }
        #endif
        .navigationTitle(Text(result.date.testTitle))
        .navigationSubtitle(subtitle)
        #if !os(macOS)
        // Inline, with its subtitle: a date and a time are too long for a
        // large title.
        .toolbarTitleDisplayMode(.inline)
        #endif
        .inspector(isPresented: shows(asSheet: false)) {
            evidence
                .inspectorColumnWidth(min: 300, ideal: Self.inspectorWidth, max: 440)
        }
        // While the evidence stands beside the page, the page needs room for
        // both: the Mac's window grows to it, and History's list gives way to
        // it in a window too narrow for all three. The system's inspector
        // would take its column from the page instead.
        .preference(key: LeastWidth.self, value: showsEvidence && !isSheet ? Self.leastWidth + Self.inspectorWidth : 0)
        #if !os(macOS)
        // Where the window is narrow the system's inspector is a sheet. The
        // page presents that sheet itself: in iOS 27.3 an inspector's sheet
        // that the reader swipes away never comes back.
        .sheet(isPresented: shows(asSheet: true)) {
            evidence
                .presentationDetents([.medium, .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                .presentationContentInteraction(.scrolls)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.frame(in: .global).minY
                } action: { top in
                    sheetTop = top
                }
                // A sheet that has closed covers nothing. Each opening then
                // makes room below the page once the sheet is laid out, and
                // the chosen number is scrolled into that room, as on the
                // first opening.
                .onDisappear {
                    sheetTop = .infinity
                }
        }
        #endif
        .toolbar {
            if !isSheet {
                ToolbarItem {
                    Button {
                        if chosen == nil {
                            chosen = firstMetric
                        }
                        showsEvidence.toggle()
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
        .onChange(of: roomForEvidence) { _, hasRoom in
            if !hasRoom && !isSheet {
                withAnimation(.smooth(duration: 0.3)) {
                    showsEvidence = false
                }
            }
        }
        // The page is read: it follows the text size up to the third
        // accessibility size (spec 3.6). The speeds keep their size.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    /// The server and the kind of connection, below the title.
    private var subtitle: Text {
        .testSubtitle(result.server, connection)
    }

    private var evidence: some View {
        Evidence(metric: chosen ?? firstMetric, result: result, openReadings: $openReadings, close: isSheet ? { showsEvidence = false } : nil)
    }

    /// Whether the evidence shows in one of its two forms: a column beside
    /// the page where the window is wide, a sheet where it is narrow.
    private func shows(asSheet: Bool) -> Binding<Bool> {
        Binding {
            showsEvidence && isSheet == asSheet
        } set: { isShown in
            showsEvidence = isShown
        }
    }

    /// The number whose readout shows that its evidence is open.
    private var shownChoice: Metric? {
        showsEvidence ? chosen : nil
    }

    /// The number the inspector shows when the reader opens it without
    /// choosing one: the first on the page.
    private var firstMetric: Metric {
        MetricGroup.allCases.lazy.flatMap { result.mainMetrics(of: $0) }.first ?? .downloadSpeed
    }

    private func choose(_ metric: Metric) {
        withAnimation(.smooth(duration: 0.3)) {
            chosen = metric
            showsEvidence = true
            openReadings = nil
        }
    }

    /// The space between the groups of numbers, and above the test's facts.
    private static let sectionGap: CGFloat = 36
    /// The width of the inspector beside the page, where it is a column.
    private static let inspectorWidth: CGFloat = 340
    /// The least width of the page, beside the inspector too: that of the
    /// Mac's main window at its narrowest.
    static let leastWidth: CGFloat = 340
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

/// Keeps the chosen number of a page in sight above the evidence's sheet,
/// which covers the lower part of the page. What the sheet covers is the
/// page's safe area, so that every number can be scrolled above the sheet,
/// and the system scrolls a chosen number that the sheet would hide, or that
/// is under the page's bar, as little as it takes to show it whole.
private struct SheetClearance: ViewModifier {
    /// The chosen number, while the evidence is a sheet; nil otherwise.
    let choice: Metric?
    /// Where the sheet begins in the window.
    let sheetTop: CGFloat

    /// Where the page's visible part ends in the window, above the tab bar.
    @State private var pageBottom: CGFloat = 0

    func body(content: Content) -> some View {
        ScrollViewReader { reader in
            content
                .safeAreaPadding(.bottom, covered)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.frame(in: .global).maxY
                } action: { bottom in
                    pageBottom = bottom
                }
                // The number is scrolled once the scroll view has the room
                // that the sheet covers, and when another is chosen. Asked
                // before the scroll view has that room, the system finds
                // the number in sight and does not scroll.
                .onScrollGeometryChange(for: CGFloat.self) { geometry in
                    geometry.contentInsets.bottom
                } action: { _, _ in
                    reveal(with: reader)
                }
                .onChange(of: choice) {
                    reveal(with: reader)
                }
        }
    }

    /// Scrolls the chosen number into sight, if the sheet or the bar hides
    /// any of it.
    private func reveal(with reader: ScrollViewProxy) {
        guard let choice else { return }
        withAnimation(.smooth(duration: 0.35)) {
            reader.scrollTo(choice)
        }
    }

    /// How much of the page's visible part the sheet covers, with the space
    /// that a chosen number keeps from the sheet.
    private var covered: CGFloat {
        guard choice != nil, sheetTop < pageBottom else { return 0 }
        return pageBottom - sheetTop + Self.air
    }

    /// The space a chosen number keeps from the sheet.
    private static let air: CGFloat = 16
}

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

#if os(macOS)
/// The title of a test's page on the Mac, whose window shows its tabs in the
/// toolbar and no title, so the page shows its own: the date and the time of
/// the test, and below them the server and the kind of connection, which
/// iPhone and iPad show in the page's bar.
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
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .padding(.bottom, -12)
    }
}
#endif

// MARK: - The numbers

/// The numbers of one group. A direction is led by its speed at the
/// instrument's middle size, with its other numbers smaller below it. The
/// idle numbers are smaller readouts under a heading, in the neutral colour.
private struct GroupNumbers: View {
    let group: MetricGroup
    let metrics: [Metric]
    let result: TestResult
    let chosen: Metric?
    let choose: (Metric) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if group.direction == nil {
                Text(group.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, -8)
            }
            ForEach(metrics, id: \.self) { metric in
                PageReadout(
                    metric: metric,
                    measured: result.metrics[metric],
                    leads: metric.isSpeed,
                    line: line(of: metric),
                    isChosen: chosen == metric
                ) {
                    choose(metric)
                }
                // Where the page scrolls a chosen number into sight.
                .id(metric)
            }
        }
    }

    /// What the line of a number draws, or nil for none. A speed rises from
    /// zero over the time of its direction; a ping's many timings span their
    /// own time. A responsiveness has a handful of readings, one each second
    /// from the second its direction's speed became stable: on the page they
    /// would be a stub of a line, so they are in its evidence only.
    private func line(of metric: Metric) -> SpeedRecord? {
        if metric.isSpeed {
            return SpeedRecord(result.metrics[metric], ended: result.duration)
        }
        guard !metric.isResponsiveness, let readings = result.metrics[metric]?.readings, !readings.isEmpty else { return nil }
        return SpeedRecord(readings)
    }
}

/// One number on the page, in the instrument's language: its label, its
/// number with its unit, and under them the line of its readings. A speed
/// leads its direction at the instrument's middle size; the other numbers are
/// smaller. It is a button that opens the number's evidence, with a chevron
/// at the end of its label.
private struct PageReadout: View {
    let metric: Metric
    let measured: MetricResult?
    /// Whether the number leads its direction: a speed.
    let leads: Bool
    let line: SpeedRecord?
    /// Whether the inspector shows the number's evidence.
    let isChosen: Bool
    let choose: () -> Void

    /// The sizes of a smaller readout's number and unit, which follow the
    /// text size: the page is read. A speed keeps the instrument's size.
    @ScaledMetric(relativeTo: .title) private var smallNumber: CGFloat = 28
    @ScaledMetric(relativeTo: .subheadline) private var smallUnit: CGFloat = 15

    var body: some View {
        Button(action: choose) {
            VStack(alignment: .leading, spacing: 0) {
                label
                number
                    .padding(.top, leads ? ReadoutSizes.labelGap : 1)
                if let line {
                    SpeedLine(record: line, clock: nil, glints: nil, color: metric.color, growth: leads ? 1 : 0.8, risesFromZero: metric.isSpeed)
                        .frame(height: leads ? Self.speed.line : Self.smallLine)
                        .padding(.top, leads ? Self.speed.lineGap : 4)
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
        .accessibilityLabel(Text(leads ? metric.group.title : metric.name))
        .accessibilityValue(spokenValue)
        .accessibilityHint(Text("Shows the readings behind this number.", comment: "What VoiceOver says of a number on a result's page: choosing it shows its evidence beside the page."))
    }

    @ViewBuilder private var label: some View {
        if leads, let direction = metric.group.direction {
            ReadoutLabel(direction: direction, opens: true)
        } else {
            ReadoutLabel(metric.name, opens: true)
        }
    }

    /// The number with its unit and, for a responsiveness, the time of one
    /// round trip beside it.
    private var number: some View {
        let font = Font.readoutNumber(size: leads ? Self.speed.number : smallNumber, weight: Self.speed.weight)
        let value: Text = measured?.value.map { metric.text($0, numberFont: font) } ?? .noValue
        return Text.dotted(value, metric.roundTripText(measured?.value))
            .font(.readoutUnit(size: leads ? Self.speed.unit : smallUnit))
            .foregroundStyle(.secondary)
            .lineLimit(leads ? 1 : 2)
            .minimumScaleFactor(leads ? 0.5 : 1)
            // A number without a value keeps the height of one with a value.
            .frame(minHeight: (leads ? Self.speed.number : smallNumber) * ReadoutSizes.numberLineHeight, alignment: .bottomLeading)
    }

    private var spokenValue: Text {
        let value = metric.spokenText(measured?.value)
        guard let roundTrip = metric.roundTripText(measured?.value) else { return value }
        return Text("\(value), \(roundTrip) per round trip", comment: "What VoiceOver reads as the value of a responsiveness on a result's page: the responsiveness, then the time of one round trip, such as 1,153 round trips per minute, 52.0 milliseconds per round trip.")
    }

    /// A speed's sizes: the instrument's middle size, at rest.
    private static let speed = ReadoutSizes(emphasis: Emphasis.middle.rawValue, scale: 1)
    private static let smallLine: CGFloat = 32
}

/// A readout as a button: it dims while it is pressed, and while the
/// inspector shows its evidence it stands on a quiet ground. The line that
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
struct TestFacts<Note: View>: View {
    let server: Server
    let connection: ConnectionKind?
    /// How long the test ran, in seconds.
    let duration: TimeInterval
    /// All the data the test moved, or nil when it is not known.
    let dataUsed: Int64?
    @ViewBuilder let note: Note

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
            note
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.top, 4)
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

extension TestFacts where Note == EmptyView {
    /// The facts without a note.
    init(server: Server, connection: ConnectionKind?, duration: TimeInterval, dataUsed: Int64? = nil) {
        self.init(server: server, connection: connection, duration: duration, dataUsed: dataUsed) {
            EmptyView()
        }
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
