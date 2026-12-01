import SwiftData
import SwiftUI
import TsubameEngine

/// The Test screen (spec 3.6 and issue 61): one instrument whose parts are
/// always there. Two readouts, Download above Upload, then a status line and
/// one button. A test changes the size and the content of these parts and
/// never swaps one for another, so that each change of state is a movement of
/// things already on the screen.
///
/// The test itself belongs to the app's `TestRunner`. The screen asks it to
/// start and to stop, and shows its state.
struct TestScreen: View {
    @Environment(TestRunner.self) private var runner
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \StoredServer.added) private var servers: [StoredServer]
    /// The `id` of the chosen server, or empty for Apple's servers.
    @AppStorage(StoredServer.chosenKey) private var chosenServerID = ""
    @AppStorage(Trial.showsLineKey) private var showsLine = true

    var body: some View {
        @Bindable var runner = runner
        let phase = runner.state.phase
        TestLayout {
            Instrument(state: runner.state, showsLine: showsLine)
        } controls: {
            TestControls(server: server)
        }
        // One spring carries every change of state. It does not bounce, and
        // a change that comes during it takes it over.
        .animation(reduceMotion ? .easeInOut(duration: 0.3) : phase.movement, value: phase)
        // The labels follow the text size through the standard sizes; the
        // numbers keep their size (issue 59).
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .sensoryFeedback(trigger: phase) { old, new in
            new.feedback(after: old)
        }
        .onChange(of: phase) {
            announce(phase)
        }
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
        // The title alone: the system's error text is not written for the
        // user. The result is still shown.
        .alert(
            Text("Couldn't Save Result", comment: "The title of the alert shown when the result of a test cannot be saved to History."),
            isPresented: $runner.saveFailed
        ) {}
        #if os(macOS)
        .focusedSceneValue(\.testMenu, TestMenu(runner: runner, server: server, isRunning: runner.isRunning))
        #endif
        #if DEBUG
        .task {
            if UserDefaults.standard.bool(forKey: SampleTest.startsKey) {
                runner.start(server)
            }
        }
        #endif
    }

    /// The server to test against: the chosen one among those the user
    /// added, or Apple's servers. A chosen server that was removed leaves
    /// Apple's servers chosen.
    private var server: Server {
        servers.first { $0.id.uuidString == chosenServerID }?.server ?? .apple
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

/// The trial switches of the redesign (issue 59), which the owner compares on
/// a device. They go when the redesign is done.
enum Trial {
    /// The user default for the line while a test runs. With it off, the
    /// readouts show their numbers alone during a test, and the lines appear
    /// with the result.
    static let showsLineKey = "trialShowsLine"
}

// MARK: - The instrument

/// The two readouts and, below them, what follows a test: the idle numbers
/// of a result, or why the test failed. It fits the space it has: where the
/// space is short, the sizes of its numbers and lines shrink in proportion.
private struct Instrument: View {
    let state: TestRunner.State
    let showsLine: Bool

    /// The heights of a label and of a caption at the text size, for fitting
    /// the instrument to its space.
    @ScaledMetric(relativeTo: .subheadline) private var labelHeight = 20
    @ScaledMetric(relativeTo: .footnote) private var captionHeight = 18
    /// The height of the note below the readouts, as it is laid out.
    @State private var noteHeight: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            let scale = scale(fitting: proxy.size.height - Self.topMargin)
            // The space that is left goes above and below the instrument,
            // more of it below: the readouts sit in the upper part.
            let spare = max(0, proxy.size.height - Self.topMargin - atRest(scale))
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: Self.gap * scale) {
                    readout(.download, scale: scale)
                    readout(.upload, scale: scale)
                }

                TestNote(state: state)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { height in
                        noteHeight = height
                    }
                    .padding(.top, Self.gap * scale)
            }
            .padding(.top, Self.topMargin + spare * Self.spareAbove)
        }
        .padding(.horizontal, Column.margin)
    }

    private func readout(_ direction: TestDirection, scale: CGFloat) -> Readout {
        let phase = state.phase
        var speed: Double?
        var record: SpeedRecord?
        var clock: Date?
        var caption: Measured?
        switch state {
        case .ready, .failed:
            break
        case .running(let test):
            record = direction == .download ? test.download : test.upload
            speed = record?.speed
            if phase == (direction == .download ? .download : .upload) {
                clock = test.started
            }
            // The trial: the numbers alone while a test runs.
            if !showsLine {
                record = nil
            }
        case .finished(let result, _):
            record = SpeedRecord(result.metrics[direction.speed], ended: result.duration)
            speed = result.metrics[direction.speed]?.value
            caption = direction.other(in: result)
        }
        return Readout(
            direction: direction,
            emphasis: phase.emphasis(of: direction),
            scale: scale,
            largeLine: largeLine,
            speed: speed,
            record: record,
            clock: clock,
            glints: phase == .reaching && direction == .download ? clockOfTest : nil,
            caption: caption
        )
    }

    /// The moment the running test started.
    private var clockOfTest: Date? {
        if case .running(let test) = state { test.started } else { nil }
    }

    /// The height of the line of the direction that is being measured. With
    /// the trial switch off, the hairline alone stays below the number.
    private var largeLine: CGFloat {
        showsLine ? ReadoutSizes.largeLine : ReadoutSizes.largeHairline
    }

    /// The scale at which the instrument fits a height in each of its two
    /// arrangements: both readouts at the middle size with a note below, and
    /// one large above or below a row. Each height grows evenly with the
    /// scale, so the scale that fits follows from the heights at 0 and at 1.
    private func scale(fitting height: CGFloat) -> CGFloat {
        let fits = [atRest, running].map { need in
            (height - need(0)) / (need(1) - need(0))
        }
        return min(1, max(Self.smallestScale, fits.min() ?? 1))
    }

    private func height(_ emphasis: Emphasis, _ scale: CGFloat) -> CGFloat {
        ReadoutSizes.height(emphasis, scale: scale, label: labelHeight, caption: captionHeight, largeLine: largeLine)
    }

    /// The height of the instrument at rest: both readouts at the middle
    /// size, and the note below them. The note keeps the height of a few
    /// lines in every state, so that the readouts have one size whatever
    /// follows a test, and more where a long failure needs it.
    private func atRest(_ scale: CGFloat) -> CGFloat {
        2 * height(.middle, scale) + 2 * Self.gap * scale + max(Self.noteLines * captionHeight, noteHeight)
    }

    /// The height of the instrument while a direction is measured: one
    /// readout large, the other a row.
    private func running(_ scale: CGFloat) -> CGFloat {
        height(.large, scale) + Self.gap * scale + height(.row, scale)
    }

    /// The least space above the readouts, and the space between them and
    /// above the note.
    private static let topMargin: CGFloat = 16
    private static let gap: CGFloat = 32
    /// The share of the spare space that goes above the instrument.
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
/// the title and the sentence of a failure.
private struct TestNote: View {
    let state: TestRunner.State

    var body: some View {
        ZStack(alignment: .topLeading) {
            switch state {
            case .finished(let result, _):
                IdleNumbers(result: result)
                    .transition(.arriving)
            case .failed(let failure, let server):
                VStack(alignment: .leading, spacing: 2) {
                    Text(failure.title(for: server))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(failure.message(for: server))
                }
                .accessibilityElement(children: .combine)
                .transition(.arriving)
            case .ready, .running:
                EmptyView()
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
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
private struct TestControls: View {
    @Environment(TestRunner.self) private var runner
    /// Whether the window is the active one. On the Mac the buttons of an
    /// inactive window do not carry the accent colour.
    @Environment(\.appearsActive) private var appearsActive
    /// The chosen server.
    let server: Server

    var body: some View {
        let isRunning = runner.isRunning
        VStack(spacing: 14) {
            status
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .contentTransition(.numericText())

            Button {
                if isRunning {
                    runner.stop()
                } else {
                    runner.start(server)
                }
            } label: {
                Text(isRunning ? Self.stop : Self.start)
                    .font(.headline)
                    .lineLimit(1)
                    .contentTransition(.numericText())
                    .padding(.horizontal, 16)
                    .frame(minWidth: isRunning ? 120 : 184, minHeight: 50)
            }
            .buttonStyle(InstrumentButtonStyle(isProminent: !isRunning && appearsActive))
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottomTrailing) {
            TrialMenu()
        }
        .padding(.horizontal, Column.margin)
        .padding(.bottom, 16)
    }

    private static let start = LocalizedStringResource("Start", comment: "Starts a speed test: the button on the Test screen, and on the Mac an item in the Test menu.")
    private static let stop = LocalizedStringResource("Stop", comment: "Stops the running speed test: the button on the Test screen, and on the Mac an item in the Test menu.")

    /// The server and the kind of connection of the test that is shown, or of
    /// the next one. While the server is reached, the line says so.
    private var status: Text {
        switch runner.state {
        case .running(let test) where test.group == .idle:
            Text("Connecting…", comment: "The status line on the Test screen from Start until the download begins, while the app reaches the server.")
        case .running(let test):
            Self.status(test.server, test.connection)
        case .finished(let result, let connection):
            Self.status(result.server, connection)
        case .ready, .failed:
            Self.status(server, runner.connection)
        }
    }

    private static func status(_ server: Server, _ connection: ConnectionKind?) -> Text {
        guard let connection else { return Text(server.shortName) }
        return .dotted(Text(server.shortName), Text(connection.name))
    }
}

/// The style of the instrument's one button: a capsule of glass in every
/// state, which carries the accent colour, with a white label, while it is
/// prominent. The colour is laid on the glass, because the glass of the Mac
/// takes no tint of its own. One style for both states, so that the button
/// changes in place.
private struct InstrumentButtonStyle: ButtonStyle {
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
        Text("\(first) · \(second)", comment: "Two things in one row on the Test screen, with a dot between them: the server and the kind of connection in the status line, such as Apple · Wi-Fi, or two numbers of a result, such as Ping 12.1 ms · Jitter 0.8 ms.")
    }
}

// MARK: - The layout

/// The Test screen's two parts, the instrument and its controls, in the
/// window. On iPhone the readouts are in the upper part of the screen and
/// the controls low, where the thumb is. In a wide window the same
/// instrument sits in a column in the middle. Where the screen folds, as an
/// iPhone Duo's does half open, each part keeps to its own side of the fold.
private struct TestLayout<Instrument: View, Controls: View>: View {
    @ViewBuilder let instrument: Instrument
    @ViewBuilder let controls: Controls

    var body: some View {
        GeometryReader { proxy in
            let fold = Self.fold(in: proxy)
            let isSideBySide = fold.map { $0.height > $0.width } ?? false
            let isStacked = fold != nil && !isSideBySide
            let isWide = proxy.size.width >= Column.wideWidth
            let layout = isSideBySide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))

            layout {
                instrument
                    .frame(maxWidth: Column.width, maxHeight: fold == nil ? .infinity : Column.height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .frame(width: isSideBySide ? fold?.minX : nil, height: isStacked ? fold?.minY : nil)
                Color.clear
                    .frame(width: isSideBySide ? fold?.width : nil, height: isSideBySide ? nil : fold?.height ?? 0)
                controls
                    .frame(maxWidth: Column.width)
                    .frame(maxWidth: .infinity, maxHeight: fold == nil ? nil : .infinity)
                    .frame(
                        width: isSideBySide ? fold.map { proxy.size.width - $0.maxX } : nil,
                        height: isStacked ? fold.map { proxy.size.height - $0.maxY } : nil
                    )
            }
            .frame(maxHeight: fold == nil && isWide ? Column.height : .infinity)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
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

/// The column that the instrument sits in.
private enum Column {
    /// The space beside the instrument.
    static let margin: CGFloat = 24
    /// The largest size of the column, with its margins.
    static let width: CGFloat = 520 + 2 * margin
    static let height: CGFloat = 660
    /// The width from which a window is wide: the instrument then sits in the
    /// middle, with its controls close below it.
    static let wideWidth: CGFloat = 600
}

// MARK: - The trial menu

/// The trial menu (issue 61), in every build until the redesign is done, with
/// one switch: the line while a test runs. In the debug build it also chooses
/// the sample test that Start plays. Its text is not translated.
private struct TrialMenu: View {
    @AppStorage(Trial.showsLineKey) private var showsLine = true
    #if DEBUG
    @AppStorage(SampleTest.key) private var sample = ""
    #endif

    var body: some View {
        Menu {
            Toggle(isOn: $showsLine) {
                Text(verbatim: "Line While Testing")
            }
            #if DEBUG
            Picker(selection: $sample) {
                Text(verbatim: "Real Test").tag("")
                ForEach(SampleTest.allCases, id: \.self) { sample in
                    Text(verbatim: "Sample: \(sample.rawValue.capitalized)").tag(sample.rawValue)
                }
            } label: {
                Text(verbatim: "Test")
            }
            #endif
        } label: {
            Label {
                Text(verbatim: "Trial")
            } icon: {
                Image(systemName: "flask")
            }
            .labelStyle(.iconOnly)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
        }
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .foregroundStyle(.tertiary)
    }
}

#Preview {
    let store = try! ModelContainer(for: StoredResult.self, StoredServer.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    TestScreen()
        .environment(TestRunner(store: store.mainContext))
        .modelContainer(store)
}
