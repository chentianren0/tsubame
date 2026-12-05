import SwiftData
import SwiftUI
import TsubameEngine

/// The Test screen (spec 3.6 and issue 61): one instrument whose parts are
/// always there. Two readouts, Download above Upload, then a status line and
/// one button. A test changes the size and the content of these parts and
/// never swaps one for another, so that each change of state is a movement of
/// things already on the screen.
///
/// After a test the result's page opens out of the instrument (issue 89) in
/// the same way. The instrument lives in the card of the page
/// (`ResultCard`), which lies on it unseen until the page opens: the card
/// then lifts off and grows until it covers the screen, and the instrument's
/// two readouts are the page's two speeds. The readouts' captions and the
/// note below them leave as the page arrives, since the page shows their
/// numbers in its sections, and come back as it goes. The status line and the
/// button stay behind the card, which recedes and dims.
///
/// The test itself belongs to the app's `TestRunner`. The screen asks it to
/// start and to stop, and shows its state. The server is chosen where it is
/// named, in the status line, which opens the Servers sheet.
struct TestScreen: View {
    @Environment(TestRunner.self) private var runner
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The reader's text size: the instrument stops at the largest standard
    /// size, the result's page follows it further.
    @Environment(\.dynamicTypeSize) private var textSize
    @ChosenServer private var server
    /// Whether the result's page is open over the instrument.
    @State private var isOpen = false
    /// The evidence open on the result's page.
    @State private var evidence = PageEvidence()
    /// The width of the Test place when the page opened, while the page is
    /// open or still going back: the instrument sizes itself from no more
    /// than that, so that the page's speeds keep their size when the Mac's
    /// window widens for their evidence.
    @State private var widthWhenOpened: CGFloat?
    /// The Servers sheet, while it is open, and where it opened.
    @State private var serversSheet: ServersSheet.Opening?
    /// The height of the note below the readouts, as it is laid out.
    @State private var noteHeight: CGFloat = 0
    /// How many times the person has tapped the Test tab while on Test,
    /// which goes back from the page.
    @Environment(\.placeReturns) private var returns

    var body: some View {
        let phase = runner.state.phase
        CardHost(InstrumentPlace.self, isOpen: isOpen, evidence: $evidence, result: runner.state.result) { width in
            // The width of the whole Test place, beside the evidence too, so
            // that the instrument keeps its size where the evidence stands
            // beside the page.
            TestLayout(placeWidth: min(width, widthWhenOpened ?? width)) { fit in
                // The instrument's place. The instrument itself is drawn
                // above the controls, in the card of the result's page.
                Color.clear
                    .anchorPreference(key: InstrumentPlace.self, value: .bounds) { bounds in
                        InstrumentPlace.Place(bounds: bounds, fit: fit)
                    }
            } controls: { fit in
                TestControls(server: server, growth: fit.growth) { opening in
                    serversSheet = opening
                }
                // Behind the card of the result's page the screen recedes.
                .recedes(behindCard: isOpen, isPart: true)
            }
            // The labels follow the text size through the standard sizes;
            // the numbers keep their size (issue 59).
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .onChange(of: isOpen) { _, isOpen in
                // A page that turns round on its way back keeps the width it
                // opened with, which the Mac's window may have outgrown.
                if isOpen && widthWhenOpened == nil {
                    widthWhenOpened = width
                }
            }
        } card: { instrument, canvas, insets in
            if let instrument {
                Instrument(
                    state: runner.state,
                    slot: canvas[instrument.bounds],
                    fit: instrument.fit,
                    canvas: canvas,
                    insets: insets,
                    noteHeight: $noteHeight,
                    isOpen: isOpen,
                    evidence: $evidence,
                    pageTextSize: min(textSize, .accessibility3),
                    open: openPage,
                    close: closePage
                ) { opening in
                    serversSheet = opening
                }
                // The instrument's labels follow the text size through the
                // standard sizes, as the controls' do.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
        }
        // One spring carries every change of state. It does not bounce, and
        // a change that comes during it takes it over.
        .animation(reduceMotion ? .easeInOut(duration: 0.3) : phase.movement, value: phase)
        // Outside the limit of the text size: the sheet is read, at the
        // user's text size.
        .sheet(item: $serversSheet) { opening in
            ServersSheet(opening: opening)
        }
        .sensoryFeedback(trigger: phase) { old, new in
            new.feedback(after: old)
        }
        .onChange(of: phase) {
            announce(phase)
            // A new test returns to the instrument: the page showed the
            // result that the instrument no longer shows. On the Mac, Start
            // in the Test menu does so while the page is open.
            if phase != .finished {
                closePage()
            }
        }
        .onChange(of: returns) {
            closePage()
        }
        #if DEBUG
        .task {
            if SampleTest.startsAtLaunch() {
                runner.start(server)
            } else if let sample = SampleTest.resultAtLaunch() {
                runner.show(sample)
                // Open already, without the movement.
                var opened = Transaction()
                opened.disablesAnimations = true
                withTransaction(opened) {
                    isOpen = true
                }
            }
        }
        #endif
    }

    /// Opens the page of the result that the instrument shows. A page on its
    /// way back turns round.
    private func openPage() {
        guard runner.state.result != nil, !isOpen else { return }
        isOpen = true
    }

    /// Closes the page. Once it lies on the instrument again, the instrument
    /// takes the width of its place as it is now, which the Mac's window may
    /// have widened for the evidence meanwhile.
    private func closePage() {
        guard isOpen else { return }
        withAnimation(reduceMotion ? CardPace.fade : CardPace.close) {
            isOpen = false
        } completion: {
            guard !isOpen else { return }
            withAnimation(.smooth) {
                widthWhenOpened = nil
            }
        }
    }

    /// Tells VoiceOver when a direction begins and when the test ends.
    private func announce(_ phase: TestPhase) {
        let words: LocalizedStringResource? = switch runner.state {
        case .running where phase == .download: TestDirection.download.title
        case .running where phase == .upload: TestDirection.upload.title
        case .finished: LocalizedStringResource("Test finished", comment: "What VoiceOver says when a speed test ends with a result.")
        case .failed(let failure, let server): failure.title(for: server)
        case .ready, .running: nil
        }
        if let words {
            AccessibilityNotification.Announcement(String(localized: words)).post()
        }
    }
}

/// Where the instrument lies on the Test screen, and how it fits there: what
/// the screen's layout tells the card that holds the instrument.
private struct InstrumentPlace: PreferenceKey {
    struct Place {
        let bounds: Anchor<CGRect>
        let fit: Fit
    }

    static let defaultValue: Place? = nil

    static func reduce(value: inout Place?, nextValue: () -> Place?) {
        value = nextValue() ?? value
    }
}

extension TestRunner.State {
    /// The result the state shows, once a test has finished.
    var result: TestResult? {
        if case .finished(let result, _) = self { result } else { nil }
    }

    /// The kind of connection of the result the state shows.
    var connection: ConnectionKind? {
        if case .finished(_, let connection) = self { connection } else { nil }
    }
}

extension View {
    /// The alerts of the app's test: the question before a test on mobile
    /// data, and the alert of a result that could not be saved. They belong to
    /// the window, not to the Test screen, because a test runs on and ends
    /// while the user is in another place.
    func testAlerts() -> some View {
        modifier(TestAlerts())
    }
}

private struct TestAlerts: ViewModifier {
    @Environment(TestRunner.self) private var runner

    func body(content: Content) -> some View {
        @Bindable var runner = runner
        content
            .alert(
                LocalizedStringResource("Test on Mobile Data?", comment: "The title of the question before a test on mobile data, which includes an iPhone's Personal Hotspot. Its buttons are Cancel and Run."),
                item: $runner.question
            ) { server in
                Button(role: .cancel) {}
                Button {
                    runner.run(server)
                } label: {
                    Text("Run", comment: "The button in the question before a test on mobile data that runs the test.")
                }
            } message: { _ in
                Text(MobileData.dataUse)
            }
            // The title alone: the system's error text is not written for
            // the user. The result is still shown.
            .alert(
                Text("Couldn't Save Result", comment: "The title of the alert shown when the result of a test cannot be saved to History."),
                isPresented: $runner.saveFailed
            ) {}
    }
}

/// Where the Test screen is (issue 61).
enum TestPhase: Equatable {
    /// Nothing to show: no test has run, or the last one was stopped.
    case ready
    /// From Start until the download begins.
    case reaching
    case download
    case upload
    case finished
    case failed

    /// The movement into the phase. Stop, the only way to Ready, is quicker
    /// than the others.
    var movement: Animation {
        .smooth(duration: self == .ready ? 0.38 : 0.5)
    }

    /// The haptic that marks the change into the phase, on iPhone: a light
    /// one for the start, each direction and the stop, the system's own for
    /// success and for an error.
    func feedback(after old: TestPhase) -> SensoryFeedback? {
        switch self {
        case .reaching, .download, .upload: .impact(weight: .light)
        case .ready: old == .failed ? nil : .impact(weight: .light)
        case .finished: .success
        case .failed: .error
        }
    }
}

extension TestRunner.State {
    var phase: TestPhase {
        switch self {
        case .ready: .ready
        case .running(let test):
            switch test.group {
            case .idle: .reaching
            case .download: .download
            case .upload: .upload
            }
        case .finished: .finished
        case .failed: .failed
        }
    }
}

// MARK: - The instrument

/// The two readouts and, below them, what follows a test: the idle numbers
/// of a result, or why the test failed. It fits its place on the screen:
/// where the place is short, the sizes of its numbers and lines shrink in
/// proportion.
///
/// It lives in the card of the result's page, which lies on it unseen until
/// the page opens. Open, its readouts lead the page, at the top of the
/// page's column, which is the instrument's: the readouts move up together
/// and keep their size, and the page's sections take the note's place below
/// them.
private struct Instrument: View {
    let state: TestRunner.State
    /// The instrument's place on the screen, in the canvas.
    let slot: CGRect
    let fit: Fit
    /// The screen behind the card, which the open card covers, and its safe
    /// area.
    let canvas: GeometryProxy
    let insets: EdgeInsets
    /// The height of the note below the readouts, as it is laid out.
    @Binding var noteHeight: CGFloat
    /// Whether the result's page is open.
    let isOpen: Bool
    @Binding var evidence: PageEvidence
    /// The text size of the result's page, which is read: the reader's, up
    /// to the third accessibility size, as on every page that is read. The
    /// instrument itself stops at the largest standard size.
    let pageTextSize: DynamicTypeSize
    let open: () -> Void
    let close: () -> Void
    /// Opens the Servers sheet, from the button after a failed test.
    let openServers: (ServersSheet.Opening) -> Void

    /// The heights of a label and of a caption at the text size, for fitting
    /// the instrument to its space.
    @ScaledMetric(relativeTo: .subheadline) private var labelHeight = 20
    @ScaledMetric(relativeTo: .footnote) private var captionHeight = 18
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // The readouts begin below what covers the window's top there, such
        // as the controls of an iPad window. Where they are clear of it
        // already, nothing changes.
        let placed = placement(in: slot.height, clearing: covered)
        let scale = placed.scale
        // The instrument at rest, in the canvas: the card lies around it.
        let instrument = CGRect(
            x: slot.minX + Column.margin,
            y: slot.minY + placed.top,
            width: max(0, slot.width - 2 * Column.margin),
            height: atRest(scale)
        )
        let result = state.result
        ResultCard(
            isOpen: isOpen,
            restShape: instrument.insetBy(dx: -Self.cardMargin, dy: -Self.cardMargin),
            restFrame: slot,
            canvas: canvas,
            insets: insets,
            title: Text(result?.date.testTitle ?? ""),
            subtitle: result.map { Text.testSubtitle($0.server, state.connection) } ?? Text(verbatim: ""),
            result: result,
            evidence: $evidence,
            reopen: open,
            close: close
        ) { space in
            // The page's column is the instrument's, within the room that
            // the open card has, which the evidence narrows where it stands
            // beside the page.
            let width = min(instrument.width, space.pageRoom.width)
            let x = min(max(instrument.minX, space.pageRoom.minX), space.pageRoom.maxX - width)
            if reduceMotion {
                // Nothing travels: the readouts stay where they are while the
                // page fades in around them, unless the page's header would
                // cover them. They then fade out and back in below it.
                let top = max(instrument.minY, space.pageTop)
                let isPast = space.progress >= 0.5
                space.place(
                    content(scale: scale, readoutsOpacity: top > instrument.minY ? abs(1 - 2 * space.progress) : 1, space: space),
                    x: isPast ? x : instrument.minX,
                    y: isPast ? top : instrument.minY,
                    width: width
                )
            } else {
                // The readouts move up together to the page's top.
                space.place(
                    content(scale: scale, readoutsOpacity: 1, space: space),
                    x: space.blend(instrument.minX, x),
                    y: space.blend(instrument.minY, space.pageTop),
                    width: width
                )
            }
        }
    }

    /// The readouts and what follows them: the note on the instrument, the
    /// page's sections in the open card, in the same place.
    private func content(scale: CGFloat, readoutsOpacity: Double, space: CardSpace) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            #if os(macOS)
            // The Mac's window shows no title, so the page shows its own,
            // above the speeds, where the instrument has none. With Reduce
            // Motion the speeds stay where they are, just below the toolbar,
            // and the page leaves the title out: there is no room for it.
            if let result = state.result, !reduceMotion {
                PageTitle(date: result.date, subtitle: .testSubtitle(result.server, state.connection))
                    .padding(.bottom, PageTitle.gap)
                    .frame(height: isOpen ? nil : 0, alignment: .top)
                    .clipped()
                    .cardPart(.page, shown: isOpen)
                    .dynamicTypeSize(pageTextSize)
            }
            #endif
            VStack(spacing: ReadoutSizes.gap * scale) {
                readout(.download, scale: scale, hasArrived: space.hasArrived)
                readout(.upload, scale: scale, hasArrived: space.hasArrived)
            }
            .opacity(readoutsOpacity)
            ZStack(alignment: .topLeading) {
                TestNote(state: state, isShown: !isOpen, growth: max(1, scale), opens: open, openServers: openServers)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { height in
                        noteHeight = height
                    }
                if case .finished(let result, let connection) = state {
                    PageSections(result: result, connection: connection, evidence: $evidence)
                        .dynamicTypeSize(pageTextSize)
                        .cardPart(.page, shown: isOpen)
                        // The page's numbers open their evidence once the
                        // page has arrived.
                        .allowsHitTesting(space.hasArrived)
                }
            }
            .padding(.top, ReadoutSizes.gap * scale)
        }
    }

    private func readout(_ direction: TestDirection, scale: CGFloat, hasArrived: Bool) -> some View {
        let phase = state.phase
        var speed: Double?
        var record: SpeedRecord?
        var clock: Date?
        var caption: Measured?
        var opening: ReadoutOpening?
        switch state {
        case .ready, .failed:
            break
        case .running(let test):
            record = direction == .download ? test.download : test.upload
            speed = record?.speed
            if phase == (direction == .download ? .download : .upload) {
                clock = test.started
            }
        case .finished(let result, _):
            record = SpeedRecord(result.metrics[direction.speed], ended: result.duration)
            speed = result.metrics[direction.speed]?.value
            caption = direction.other(in: result)
            opening = isOpen ? ReadoutOpening(page: direction.speed, evidence: $evidence, hasArrived: hasArrived) : ReadoutOpening(action: open, hint: Readout.opensHint)
        }
        return Readout(
            direction: direction,
            emphasis: phase.emphasis(of: direction),
            scale: scale,
            speed: speed,
            record: record,
            clock: clock,
            glints: phase == .reaching && direction == .download ? clockOfTest : nil,
            caption: caption,
            opening: opening,
            isChosen: isOpen && evidence.shownChoice == direction.speed,
            // On the page the direction's other number is in its section.
            showsCaption: !isOpen
        )
        // Where the page scrolls a chosen number into sight.
        .id(direction.speed)
    }

    /// The moment the running test started.
    private var clockOfTest: Date? {
        if case .running(let test) = state { test.started } else { nil }
    }

    /// The scale of the instrument and the space above its readouts, in a
    /// height of which the system covers some at the top. The space that is
    /// left goes above and below the instrument, more of it below: the
    /// readouts sit in the upper part.
    private func placement(in height: CGFloat, clearing covered: CGFloat) -> (scale: CGFloat, top: CGFloat) {
        func placement(below margin: CGFloat) -> (scale: CGFloat, top: CGFloat) {
            let scale = scale(fitting: height - margin)
            let spare = max(0, height - margin - atRest(scale))
            return (scale, margin + spare * (fit.isFolded ? 0.5 : Self.spareAbove))
        }
        let free = placement(below: Self.topMargin)
        return free.top >= covered ? free : placement(below: covered)
    }

    /// How far down from its top the instrument's place is covered by
    /// something of the system's, such as the controls of an iPad window.
    /// The system says where, with the space to keep around it. The first
    /// 27.0 systems cannot say.
    private var covered: CGFloat {
        guard #available(iOS 27.1, macOS 27.1, *) else { return 0 }
        return canvas.reservedRegions(kind: .occlusion)
            .map(\.frame)
            .filter { $0.minY < slot.midY && $0.maxX > slot.minX && $0.minX < slot.maxX }
            .map { $0.maxY + Self.clearance - slot.minY }
            .max() ?? 0
    }

    /// The air between what covers the window's top and the readouts below
    /// it, beside the space the system keeps: its own ends at the shadow of
    /// an iPad window's controls.
    private static let clearance: CGFloat = 8

    /// The scale at which the instrument fits a height in each of its two
    /// arrangements: both readouts at the middle size with a note below, and
    /// one large above or below a row. Each height grows evenly with the
    /// scale, so the scale that fits follows from the heights at 0 and at 1.
    private func scale(fitting height: CGFloat) -> CGFloat {
        // Where there is room to spare, the instrument grows, as far as its
        // window lets it: from 1 on, every size grows evenly with the scale.
        if height >= atRest(1) {
            return min(fit.growth, height / atRest(1))
        }
        let fits = [atRest, running].map { need in
            (height - need(0)) / (need(1) - need(0))
        }
        return min(1, max(Self.smallestScale, fits.min() ?? 1))
    }

    private func height(_ emphasis: Emphasis, _ scale: CGFloat) -> CGFloat {
        ReadoutSizes.height(emphasis, scale: scale, label: labelHeight, caption: captionHeight)
    }

    /// The height of the instrument at rest: both readouts at the middle
    /// size, and the note below them. The note keeps the height of a few
    /// lines in every state, so that the readouts have one size whatever
    /// follows a test, and more where a long failure needs it.
    private func atRest(_ scale: CGFloat) -> CGFloat {
        2 * height(.middle, scale) + 2 * ReadoutSizes.gap * scale + max(Self.noteLines * captionHeight * max(1, scale), noteHeight)
    }

    /// The height of the instrument while a direction is measured: one
    /// readout large, the other a row.
    private func running(_ scale: CGFloat) -> CGFloat {
        height(.large, scale) + ReadoutSizes.gap * scale + height(.row, scale)
    }

    /// The least space above the readouts.
    private static let topMargin: CGFloat = 16
    /// The room the card leaves around the instrument while it lies on it,
    /// so that its rounded corners clip nothing of the readouts.
    private static let cardMargin: CGFloat = 16
    /// The share of the spare space that goes above the instrument. Where the
    /// screen folds, the instrument sits in the middle of its side, as the
    /// controls do in theirs.
    private static let spareAbove: CGFloat = 0.45
    /// The lines of text that the note below the readouts keeps room for: the
    /// title of a failure and its sentence.
    private static let noteLines: CGFloat = 4
    private static let smallestScale: CGFloat = 0.4
}

extension TestPhase {
    /// The size of a direction's readout in the phase. At rest both have the
    /// middle size. While a direction is measured, its readout is large and
    /// the other is a row.
    func emphasis(of direction: TestDirection) -> Emphasis {
        switch self {
        case .ready, .finished, .failed: .middle
        case .reaching, .download: direction == .download ? .large : .row
        case .upload: direction == .upload ? .large : .row
        }
    }
}

/// What follows a test, below the readouts: the idle numbers of a result, or
/// the title and the sentence of a failure, with the way to another server
/// below them.
private struct TestNote: View {
    let state: TestRunner.State
    /// Whether the note shows a result's numbers: not while the result's
    /// page, which shows them in its sections, is open.
    let isShown: Bool
    let growth: CGFloat
    /// Opens the result's page.
    let opens: () -> Void
    let openServers: (ServersSheet.Opening) -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            switch state {
            case .finished(let result, _):
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    IdleNumbers(result: result)
                    Spacer(minLength: 0)
                    details
                }
                .cardPart(.glance, shown: isShown)
                .transition(.arriving)
            case .failed(let failure, let server):
                VStack(alignment: .leading, spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(failure.title(for: server))
                            .fontWeight(.semibold)
                            .foregroundStyle(.primary)
                        Text(failure.message(for: server))
                    }
                    .accessibilityElement(children: .combine)
                    AnotherServer(failed: server, open: openServers)
                }
                .transition(.arriving)
            case .ready, .running:
                EmptyView()
            }
        }
        .font(.footnote.scaled(by: growth))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The button that opens the result's page, at the end of the row of idle
    /// numbers, in the accent colour.
    private var details: some View {
        Button(action: opens) {
            HStack(spacing: 3 * growth) {
                Text("Details", comment: "The button on the Test screen, after a test, that opens the full result: every number, the server, the connection and the data used.")
                Image(systemName: "chevron.forward")
                    .imageScale(.small)
            }
            .fontWeight(.medium)
            .lineLimit(1)
            .fixedSize()
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.tint)
        .accessibilityHint(Readout.opensHint)
    }
}

/// The way on after a failed test (spec 2): Choose Another Server when there
/// is another one, or Add a Server when there is none, which opens the
/// Servers sheet on the page that adds a server.
private struct AnotherServer: View {
    /// The server whose test failed.
    let failed: Server
    let open: (ServersSheet.Opening) -> Void
    @Query private var servers: [StoredServer]

    var body: some View {
        // Apple's servers are always there to choose, unless they failed.
        let hasAnother = !servers.isEmpty || ServerKind(failed.kind) != nil
        Button {
            open(hasAnother ? .list : .newServer)
        } label: {
            if hasAnother {
                Text("Choose Another Server", comment: "The button below the message of a failed test on the Test screen, when there is another server to choose: it opens the Servers sheet.")
            } else {
                Text("Add a Server", comment: "The button below the message of a failed test against Apple's servers on the Test screen, when the user has added no server: it opens the Servers sheet on the page that adds a server.")
            }
        }
        // In the manner of the Details button of a result's row.
        .fontWeight(.medium)
        .buttonStyle(.borderless)
        .foregroundStyle(.tint)
        // Reachable by a finger, without a taller note.
        .contentShape(.rect.inset(by: -8))
    }
}

/// The numbers a result measured before it loaded the connection: the idle
/// delay of Apple's test, or the ping and the jitter of a classic test.
private struct IdleNumbers: View {
    let result: TestResult

    var body: some View {
        if let delay = Measured(.idleDelay, in: result) {
            delay.text
                .monospacedDigit()
        } else if let ping = Measured(.ping, in: result), let jitter = Measured(.jitter, in: result) {
            Text.dotted(ping.text, jitter.text)
                .monospacedDigit()
        }
    }
}

// MARK: - The status line and the button

/// The status line and, below it, the one button. Both stay in their place in
/// every state. The button is Start, prominent in the accent colour, or Stop,
/// plain glass: it changes in place.
///
/// At rest the status line is a button, with a small chevron after its text,
/// which opens the Servers sheet. During a test it is plain text.
private struct TestControls: View {
    @Environment(TestRunner.self) private var runner
    /// Whether the window is the active one. On the Mac the buttons of an
    /// inactive window do not carry the accent colour.
    @Environment(\.appearsActive) private var appearsActive
    /// The chosen server.
    let server: Server
    /// The factor by which the instrument is larger than its first size.
    let growth: CGFloat
    /// Opens the Servers sheet, from the status line.
    let openServers: (ServersSheet.Opening) -> Void

    var body: some View {
        let isRunning = runner.isRunning
        VStack(spacing: 14 * growth) {
            Button {
                if !runner.isRunning {
                    openServers(.list)
                }
            } label: {
                HStack(spacing: 3 * growth) {
                    status
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .contentTransition(.numericText())
                    if !isRunning {
                        Image(systemName: "chevron.forward")
                            .imageScale(.small)
                            .fontWeight(.semibold)
                            .transition(.opacity)
                    }
                }
                .font(.footnote.scaled(by: growth))
                .foregroundStyle(.secondary)
            }
            .buttonStyle(StatusLineStyle())
            .accessibilityIdentifier("statusLine")
            // During a test the line is plain text, to the touch and to
            // VoiceOver.
            .allowsHitTesting(!isRunning)
            .accessibilityRemoveTraits(isRunning ? .isButton : [])
            .accessibilityHint(isRunning ? Text(verbatim: "") : Text("Chooses the server to test against.", comment: "What VoiceOver says of the status line on the Test screen at rest, a button that opens the Servers sheet."))
            // A choice made in the sheet changes the line as a test does.
            .animation(.smooth, value: server)

            Button {
                if isRunning {
                    runner.stop()
                } else {
                    runner.start(server)
                }
            } label: {
                Text(isRunning ? Self.stop : Self.start)
                    .font(.headline.scaled(by: growth))
                    .lineLimit(1)
                    .contentTransition(.numericText())
                    .padding(.horizontal, 16 * growth)
                    .frame(minWidth: (isRunning ? 120 : 184) * growth, minHeight: 50 * growth)
            }
            .buttonStyle(InstrumentButtonStyle(isProminent: !isRunning && appearsActive))
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Column.margin)
        .padding(.bottom, 16)
    }

    private static let start = LocalizedStringResource("Start", comment: "Starts a speed test: the button on the Test screen, and on the Mac an item in the Test menu.")
    private static let stop = LocalizedStringResource("Stop", comment: "Stops the running speed test: the button on the Test screen, and on the Mac an item in the Test menu.")

    /// The server and the kind of connection of the test that is shown, or of
    /// the next one: after a test, the test's, until the user chooses another
    /// server. While the server is reached, the line says so.
    private var status: Text {
        switch runner.state {
        case .running(let test) where test.group == .idle:
            Text("Connecting…", comment: "The status line on the Test screen from Start until the download begins, while the app reaches the server.")
        case .running(let test):
            Self.status(test.server, test.connection)
        case .finished(let result, let connection) where result.server == server:
            Self.status(result.server, connection)
        case .ready, .finished, .failed:
            Self.status(server, runner.connection)
        }
    }

    private static func status(_ server: Server, _ connection: ConnectionKind?) -> Text {
        guard let connection else { return Text(server.shortName) }
        return .dotted(Text(server.shortName), Text(connection.name))
    }
}

/// The style of the status line at rest: the line as it is, dimmed while it
/// is pressed, and reachable by a finger without being taller.
private struct StatusLineStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.5 : 1)
            .contentShape(.rect.inset(by: -10))
    }
}

/// The style of the instrument's one button: a capsule of glass in every
/// state, which carries the accent colour, with a white label, while it is
/// prominent. The colour is laid on the glass, because the glass of the Mac
/// takes no tint of its own. One style for both states, so that the button
/// changes in place. The welcome's Continue takes the style of Start.
struct InstrumentButtonStyle: ButtonStyle {
    let isProminent: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isProminent ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .background {
                Capsule()
                    .fill(.tint)
                    .opacity(isProminent ? 1 : 0)
            }
            .glassEffect(.regular.interactive(), in: .capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(.capsule)
    }
}

extension Text {
    /// Two texts in one row, with a dot between them.
    static func dotted(_ first: Text, _ second: Text) -> Text {
        Text("\(first) · \(second)", comment: "Two things in one row, with a dot between them: the server and the kind of connection, such as Apple · Wi-Fi, in the status line on the Test screen and below the title of a result's page; two numbers of a result, such as Ping 12.1 ms · Jitter 0.8 ms; a responsiveness and the time of one round trip, such as 1,153 RPM · 52.0 ms; how many readings a number has and between which values, such as 494 readings · 22 to 81 ms.")
    }
}

// MARK: - The layout

/// The Test screen's two parts, the instrument and its controls, in the
/// window. On iPhone the readouts are in the upper part of the screen and
/// the controls low, where the thumb is. In a wide window the same
/// instrument sits in a column in the middle. Where the screen folds, as an
/// iPhone Duo's does half open, each part keeps to its own side of the fold.
private struct TestLayout<Slot: View, Controls: View>: View {
    /// The width of the Test place, which the evidence of the result's page
    /// shares while it stands beside the page. The instrument's size and its
    /// arrangement follow the place, so that the page's two speeds keep
    /// their size beside the evidence.
    let placeWidth: CGFloat
    @ViewBuilder let instrument: (Fit) -> Slot
    @ViewBuilder let controls: (Fit) -> Controls

    var body: some View {
        GeometryReader { proxy in
            let fold = Self.fold(in: proxy)
            let isSideBySide = fold.map { $0.height > $0.width } ?? false
            let isStacked = fold != nil && !isSideBySide
            let isWide = placeWidth >= Column.wideWidth
            let layout = isSideBySide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            // In a large window the instrument grows, by one factor for all
            // its sizes, as far as the window's width and height both allow.
            let room = min((placeWidth - 2 * Column.margin) / Column.width, proxy.size.height / Column.height)
            let growth = fold == nil && isWide ? min(Column.largestGrowth, max(1, room)) : 1
            let fit = Fit(growth: growth, isFolded: fold != nil)
            let width = Column.width * growth + 2 * Column.margin

            layout {
                instrument(fit)
                    .frame(maxWidth: width, maxHeight: fold == nil ? .infinity : Column.height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .frame(width: isSideBySide ? fold?.minX : nil, height: isStacked ? fold?.minY : nil)
                Color.clear
                    .frame(width: isSideBySide ? fold?.width : nil, height: isSideBySide ? nil : fold?.height ?? 0)
                controls(fit)
                    .frame(maxWidth: width)
                    .frame(maxWidth: .infinity, maxHeight: fold == nil ? nil : .infinity)
                    .frame(
                        width: isSideBySide ? fold.map { proxy.size.width - $0.maxX } : nil,
                        height: isStacked ? fold.map { proxy.size.height - $0.maxY } : nil
                    )
            }
            .frame(maxHeight: fold == nil && isWide ? Column.height * growth : .infinity)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .coordinateSpace(.named(CardPace.screen))
    }

    /// Where the screen folds, in the proxy's space, when it does now: an
    /// iPhone Duo half open. Open flat, or on any other device, it does not.
    /// The first 27.0 systems cannot say, and no iPhone Duo runs them.
    private static func fold(in proxy: GeometryProxy) -> CGRect? {
        if #available(iOS 27.1, macOS 27.1, *) {
            proxy.reservedRegions(kind: .division).first?.frame
        } else {
            nil
        }
    }

}

/// How the instrument fits its window.
struct Fit: Equatable {
    /// The factor by which the instrument may be larger than its first size:
    /// 1, and more in a large window.
    let growth: CGFloat
    /// Whether the screen folds between the instrument and its controls.
    let isFolded: Bool
}

/// The column that the instrument sits in, and a result's page.
enum Column {
    /// The space beside the instrument.
    static let margin: CGFloat = 24
    /// The size of the column in a wide window, before any growth and without
    /// its margins, and the most it grows by in a large one.
    static let width: CGFloat = 520
    static let height: CGFloat = 660
    static let largestGrowth: CGFloat = 1.3
    /// The width from which a window is wide: the instrument then sits in the
    /// middle, with its controls close below it.
    static let wideWidth: CGFloat = 600
}

#Preview {
    let store = try! ModelContainer(for: .app, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    TestScreen()
        .environment(TestRunner(store: store.mainContext))
        .modelContainer(store)
}
