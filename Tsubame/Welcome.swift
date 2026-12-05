import SwiftUI
import TsubameEngine

extension View {
    /// The welcome of the first launch (spec 3.3), as a sheet over the
    /// window, whose Test screen stands at Ready behind it. It is shown until
    /// it has been closed once.
    func welcomeSheet() -> some View {
        modifier(WelcomeSheet())
    }
}

/// Shows the welcome while the user default says so, and records that it was
/// closed, in whichever way: with Continue, or as the system closes a sheet,
/// by a swipe down, a tap beside it, or on the Mac by quitting the app.
private struct WelcomeSheet: ViewModifier {
    /// Whether the window shows the welcome. The user default is read once,
    /// as the window opens: a launch argument stays above what the app
    /// writes, so a run with `-showsWelcome YES` could not close a welcome
    /// that followed the default itself.
    @State private var isShown = Welcome.isDue(in: .standard)

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $isShown) {
                UserDefaults.standard.set(false, forKey: Welcome.showsKey)
            } content: {
                Welcome()
                    #if os(macOS)
                    // The welcome holds nothing to lose, so the Mac quits
                    // with it open. SwiftUI would otherwise let it block
                    // Quit, as it does any sheet without a single
                    // confirmation or cancellation item in its toolbar.
                    .presentationPreventsAppTermination(false)
                    #endif
            }
    }
}

/// The welcome (issue 72): the app introduces itself in its own language. The
/// instrument's line is drawn once as the sheet arrives, then come the title,
/// three short points and Continue. Nothing is asked of the user: Continue,
/// or any other way of closing the sheet, leads to the Test screen.
struct Welcome: View {
    /// The user default that is true until the welcome has been closed once.
    /// The launch argument `-showsWelcome` shows or hides the welcome for a
    /// run.
    nonisolated static let showsKey = "showsWelcome"

    /// Whether the welcome is still to be shown: until it has been closed
    /// once, and so on a first launch, when the default has no value yet.
    nonisolated static func isDue(in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: showsKey) == nil || defaults.bool(forKey: showsKey)
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Whether the window is the active one. On the Mac the buttons of an
    /// inactive window do not carry the accent colour.
    @Environment(\.appearsActive) private var appearsActive
    /// Whether the welcome has arrived: its line drawn and its parts in place.
    @State private var hasArrived = false
    /// Whether some of the points lie under Continue, where they do not fit.
    @State private var pointsAreUnderBar = false
    @State private var showsPolicy = false

    var body: some View {
        // With Reduce Motion everything is there at once.
        let arrived = hasArrived || reduceMotion
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                WelcomeLine(drawn: arrived ? 1 : 0)
                    .frame(height: 96)
                    .animation(.easeInOut(duration: 1).delay(0.15), value: arrived)
                    .accessibilityHidden(true)

                Text("Welcome to Tsubame", comment: "The title of the welcome on the app's first launch. Tsubame is the app's name.")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 36)
                    .modifier(Arrival(arrived: arrived, step: 0))

                VStack(alignment: .leading, spacing: 24) {
                    WelcomePoint(
                        symbol: Place.test.symbol,
                        title: LocalizedStringResource("Measure Your Connection", comment: "The title of the first point of the welcome, on what the app measures."),
                        sentence: LocalizedStringResource("Download and upload speed, and how quickly the connection reacts while it is busy.", comment: "The sentence of the first point of the welcome: the two speeds and responsiveness, the delay of a connection under load.")
                    )
                    .modifier(Arrival(arrived: arrived, step: 1))
                    WelcomePoint(
                        symbol: "chart.dots.scatter",
                        title: LocalizedStringResource("See Every Reading", comment: "The title of the second point of the welcome, on the evidence behind each number of a result."),
                        sentence: LocalizedStringResource("Each number opens to the readings behind it.", comment: "The sentence of the second point of the welcome: each number of a result opens its evidence, the raw readings it was worked out from.")
                    )
                    .modifier(Arrival(arrived: arrived, step: 2))
                    WelcomePoint(
                        symbol: "hand.raised",
                        title: LocalizedStringResource("Results Stay Here", comment: "The title of the third point of the welcome, on privacy."),
                        sentence: LocalizedStringResource("Your results stay on this device. The server you test against sees your IP address.", comment: "The sentence of the third point of the welcome, on privacy: the results are kept on the device only, and the server of a test sees the user's IP address, as any server reached over the internet does.")
                    ) {
                        policyButton
                    }
                    .modifier(Arrival(arrived: arrived, step: 3))
                }
                .padding(.top, 32)
            }
            // One column, in the middle of a wide sheet.
            .frame(maxWidth: 440, alignment: .leading)
            .padding(.horizontal, Column.margin)
            .padding(.top, 48)
            .padding(.bottom, Self.spaceBelow)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onScrollGeometryChange(for: Bool.self) { scroll in
            // The scroll view's bounds lie within its insets, so they end
            // where the bar begins. The points end above the space below
            // them.
            scroll.bounds.maxY < scroll.contentSize.height - Self.spaceBelow
        } action: { _, isUnder in
            pointsAreUnderBar = isUnder
        }
        // Continue stays at the bottom while the points scroll, where they do
        // not fit.
        .safeAreaBar(edge: .bottom) {
            continueButton
                .modifier(Arrival(arrived: arrived, step: 4))
        }
        // While points lie under Continue, an edge hides them: the system's
        // own leaves them legible beside it, and on the Mac shows nothing.
        // Over an empty sheet the hard edge would stand out, so it goes as
        // the points scroll clear of the bar. The style switches rather than
        // the edge being hidden, because a hard edge, once drawn, stays when
        // it is hidden later.
        .scrollEdgeEffectStyle(pointsAreUnderBar ? .hard : nil, for: .bottom)
        .sheet(isPresented: $showsPolicy) {
            PrivacyPolicySheet()
        }
        // The welcome is read: it follows the text size up to the third
        // accessibility size (issue 59), and so does the policy over it.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .onAppear {
            hasArrived = true
        }
    }

    /// The space between the last point and Continue, once the points have
    /// scrolled to their end.
    private static let spaceBelow: CGFloat = 24

    /// Opens the privacy policy in a sheet over the welcome, which it closes
    /// back to.
    private var policyButton: some View {
        Button {
            showsPolicy = true
        } label: {
            Text(PrivacyPolicyPage.name)
        }
        // In the manner of the Test screen's text buttons.
        .font(.subheadline.weight(.medium))
        .buttonStyle(.borderless)
        .foregroundStyle(.tint)
    }

    /// Closes the welcome: the button of the instrument, at the size of Start.
    private var continueButton: some View {
        Button {
            dismiss()
        } label: {
            Text("Continue", comment: "The button at the bottom of the welcome on the app's first launch, which closes it and leads to the Test screen.")
                .font(.headline)
                // Around a label that grows with the text: the Test screen
                // keeps Start's label within the standard sizes.
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(minWidth: 184, minHeight: 50)
        }
        .buttonStyle(InstrumentButtonStyle(isProminent: appearsActive))
        // Return presses it, as the default button of a sheet.
        .keyboardShortcut(.defaultAction)
        .padding(.top, 8)
        .padding(.bottom, 16)
    }
}

/// How a part of the welcome arrives after the line has begun: with a short
/// fade and rise, one after another, in steps. With the line, the arrival
/// takes about a second and a half.
private struct Arrival: ViewModifier {
    let arrived: Bool
    /// The part's place in the order: the title first, Continue last.
    let step: Int

    func body(content: Content) -> some View {
        content
            .opacity(arrived ? 1 : 0)
            .offset(y: arrived ? 0 : 16)
            .animation(.smooth(duration: 0.5).delay(0.35 + 0.15 * Double(step)), value: arrived)
    }
}

/// One point of the welcome: its symbol, a short title and one sentence,
/// which VoiceOver reads as one, and below them a control of the point's own,
/// if it has one.
private struct WelcomePoint<Control: View>: View {
    let symbol: String
    let title: LocalizedStringResource
    let sentence: LocalizedStringResource
    let control: Control

    /// The width of the symbols' column, which grows with the text, so that
    /// the points' titles stand in one line.
    @ScaledMetric(relativeTo: .title2) private var symbolWidth = 32

    init(symbol: String, title: LocalizedStringResource, sentence: LocalizedStringResource, @ViewBuilder control: () -> Control) {
        self.symbol = symbol
        self.title = title
        self.sentence = sentence
        self.control = control()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            // A symbol belongs to no direction, so it has no colour.
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.secondary)
                .frame(width: symbolWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                    Text(sentence)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                control
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension WelcomePoint where Control == EmptyView {
    init(symbol: String, title: LocalizedStringResource, sentence: LocalizedStringResource) {
        self.init(symbol: symbol, title: title, sentence: sentence) {
            EmptyView()
        }
    }
}

/// The instrument's line as a readout draws it (issue 61), in the download
/// colour above the readout's hairline, drawn once as the welcome arrives. It
/// draws a handful of readings of its own, which no test measured, so no
/// number stands beside it.
private struct WelcomeLine: View, Animatable {
    /// How much of the line is drawn, from 0 to 1.
    var drawn: Double

    var animatableData: Double {
        get { drawn }
        set { drawn = newValue }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Rectangle()
                .fill(.quaternary)
                .frame(height: 1)
            Canvas { context, size in
                // The canvas is larger than the line, so that the line's
                // ends are not cut off at its edges.
                context.translateBy(x: Self.margin, y: Self.margin)
                let size = CGSize(width: size.width - 2 * Self.margin, height: size.height - 2 * Self.margin)
                guard size.width > 0, size.height > 0 else { return }
                let shape = TraceShape(record: Self.record, now: nil, rest: 1, arrivesAtOnce: true, size: size, growth: 1)
                shape.draw(in: &context, color: TestDirection.download.color, drawn: drawn)
            }
            .padding(-Self.margin)
        }
    }

    private static let margin: CGFloat = 8

    /// The readings, one a second: a speed that rises for three seconds and
    /// then holds, unsteadily, as a download does. Only their shape is drawn,
    /// so they have no unit.
    private static let record: SpeedRecord = {
        var record = SpeedRecord(began: 0)
        for (second, speed) in [120, 340, 455, 430, 480, 465, 500, 490].enumerated() {
            record.add(Reading(time: Double(second + 1), value: Double(speed)))
        }
        return record
    }()
}

#Preview {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            Welcome()
        }
}
