import Charts
import SwiftUI
import TsubameEngine

/// The evidence behind one number of a result (issues 68 and 83), the third
/// level of a result: beside its page in a wide window, and as a sheet over it
/// in a narrow one.
///
/// It begins with the number: its full name and one plain sentence, how sure
/// it is, and the chart of its readings. For a responsiveness or the idle
/// delay the times behind it follow, each with its value, its sentence and its
/// chart. Under each chart one line gives how many readings there are and
/// between which values, and opens them on a page of their own: every reading
/// with its time, oldest first. So the evidence stays one page to read, and
/// every reading the test took is one step away (spec 3.5 and 3.6).
///
/// The page of readings takes the evidence's place, in the sheet as in the
/// column, and a button leads back. The evidence does this itself: the result's
/// page is in a navigation stack already, and on the Mac a stack inside its
/// inspector pushes onto that one, over the whole window.
struct Evidence: View {
    let metric: Metric
    let result: TestResult
    /// The series whose readings are open over the number's evidence, or nil.
    /// The result's page keeps it, so that choosing a number there always
    /// shows that number's evidence.
    @Binding var openReadings: Metric?
    /// Closes the evidence, where it is a sheet, or nil where it is a column
    /// beside the page, which the page's toolbar closes.
    let close: (() -> Void)?

    var body: some View {
        ZStack {
            // Hidden while readings are open, not removed, so that the way
            // back finds the evidence where the reader left it.
            NumberEvidence(metric: metric, result: result, close: close) { series in
                openReadings = series
            }
            .offset(x: openReadings == nil ? 0 : -40)
            .opacity(openReadings == nil ? 1 : 0)
            .allowsHitTesting(openReadings == nil)
            .accessibilityHidden(openReadings != nil)

            if let series = openReadings {
                ReadingsPage(metric: series, readings: result.metrics[series]?.readings ?? [], number: metric, close: close) {
                    openReadings = nil
                }
                // In from the trailing edge, and back out to it.
                .transition(.asymmetric(insertion: .push(from: .trailing), removal: .push(from: .leading)))
            }
        }
        .clipped()
        .animation(.smooth(duration: 0.35), value: openReadings)
    }

    fileprivate static let margin: CGFloat = 20
    /// The space above the evidence's first line: more in the sheet, below
    /// its rounded top.
    fileprivate static func top(inSheet: Bool) -> CGFloat {
        inSheet ? 20 : 12
    }
}

/// The evidence of the number itself. Its header names the number and holds
/// the sheet's close button.
private struct NumberEvidence: View {
    let metric: Metric
    let result: TestResult
    let close: (() -> Void)?
    /// Opens the readings of a series on their own page.
    let open: (Metric) -> Void

    var body: some View {
        ScrollView {
            // Lazy, so that the charts of the times, each of up to a thousand
            // readings, are drawn as they come into sight.
            LazyVStack(alignment: .leading, spacing: 0) {
                EvidenceHeader(metric: metric, value: measured?.value, close: close)

                if hasFacts {
                    facts
                        .padding(.top, Self.gap)
                }

                if let source = readingsSource {
                    if metric == .jitter {
                        Note(Text("These are the readings of the ping, from which the jitter is worked out.", comment: "Above the chart in the evidence of the jitter, which has no readings of its own: the chart shows the readings of the ping, and the line below it opens them."))
                            .padding(.top, Self.gap)
                    }
                    ReadingsSeries(metric: source.metric, readings: source.readings, height: .main, open: open)
                        .padding(.top, metric == .jitter ? 8 : Self.gap)
                } else if measured?.value == nil {
                    Note(Text("The test measured this number but got no reading of it.", comment: "In the evidence of a number that a test measured but that has no value and no readings, such as a loaded ping whose requests all went unanswered."))
                        .padding(.top, 4)
                }

                let times = result.times(behind: metric)
                if !times.isEmpty {
                    Heading(Text("Times", comment: "The heading, in the evidence of a responsiveness or the idle delay, of the times the number combines."))
                        .padding(.top, Self.gap)
                    Note(timesNote)
                        .padding(.top, 4)
                    // A time the system could not time is left out of the
                    // number, which then is not the times' own combination.
                    if times.contains(where: { time in result.metrics[time]?.value.map(time.isUntimed) ?? false }) {
                        Note(Text("A time too short for the system to measure, such as a handshake under 1 ms, is left out.", comment: "Below the heading Times in the evidence of a responsiveness or the idle delay, when one of the times was too short for the system to measure and the number leaves it out. The system times a handshake in whole milliseconds."))
                            .padding(.top, 4)
                    }
                    ForEach(times, id: \.self) { time in
                        TimeBehind(metric: time, measured: result.metrics[time], open: open)
                            .padding(.top, Self.gap - 8)
                    }
                }
            }
            .padding(.horizontal, Evidence.margin)
            .padding(.top, Evidence.top(inSheet: close != nil))
            .padding(.bottom, 24)
        }
        // Another number begins at its top.
        .id(metric)
    }

    private var measured: MetricResult? {
        result.metrics[metric]
    }

    /// The readings the evidence charts, with the metric they are of: the
    /// number's own, or for the jitter, which has none of its own, those of
    /// the ping. Nil for a number without readings, such as the idle delay,
    /// whose readings are in its times.
    private var readingsSource: (metric: Metric, readings: [Reading])? {
        let source = metric == .jitter ? Metric.ping : metric
        guard let readings = result.metrics[source]?.readings, !readings.isEmpty else { return nil }
        return (source, readings)
    }

    /// How sure the number is, and for a responsiveness the time of one round
    /// trip, or for a speed the data the test moved in its direction.
    private var facts: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let confidence = measured?.confidence {
                FactRow(Text("Confidence", comment: "A row in the evidence of a speed or a responsiveness: how sure the number is, High, Medium or Low.")) {
                    Text(confidence.name)
                }
            }
            if let roundTrip = metric.roundTripText(measured?.value) {
                FactRow(Text("Round Trip", comment: "A row in the evidence of a responsiveness: the same number as the time one round trip takes, in milliseconds.")) {
                    roundTrip
                }
            }
            if let data = result.data(of: metric) {
                FactRow(Text(data.name)) {
                    Text(data.bytes, format: .byteCount(style: .file))
                }
            }
        }
    }

    private var hasFacts: Bool {
        measured?.confidence != nil || metric.roundTrip(measured?.value) != nil || result.data(of: metric) != nil
    }

    private var timesNote: Text {
        metric == .idleDelay
            ? Text("The idle delay is the average of these times, measured before the test loaded the connection.", comment: "Below the heading Times in the evidence of the idle delay.")
            : Text("Responsiveness combines these times, measured while the test loaded the connection.", comment: "Below the heading Times in the evidence of a responsiveness.")
    }

    private static let gap: CGFloat = 20
}

/// The top of the evidence: the number's full name, its group above its name,
/// then the number and its sentence.
private struct EvidenceHeader: View {
    let metric: Metric
    let value: Double?
    let close: (() -> Void)?

    @ScaledMetric(relativeTo: .title) private var number: CGFloat = 34
    @ScaledMetric(relativeTo: .subheadline) private var unit: CGFloat = 17

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    GroupLabel(group: metric.group)
                    Text(metric.name)
                        .font(.title3.weight(.semibold))
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if let close {
                    CloseButton(close: close)
                }
            }

            (value.map { metric.text($0, numberFont: .readoutNumber(size: number, weight: 0.3)) } ?? .noValue)
                .font(.readoutUnit(size: unit))
                .foregroundStyle(.secondary)
                .padding(.top, 6)

            Text(metric.sentence)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
    }
}

/// The group of a number above its name, as a readout labels it: a
/// direction with its arrow, or Idle.
private struct GroupLabel: View {
    let group: MetricGroup

    var body: some View {
        if let direction = group.direction {
            ReadoutLabel(direction: direction)
        } else {
            ReadoutLabel(group.title)
        }
    }
}

/// The button that closes the evidence where it is a sheet.
private struct CloseButton: View {
    let close: () -> Void

    var body: some View {
        RoundButton(Text("Close", comment: "The button that closes the evidence of a number, where it is a sheet over a result's page."), systemImage: "xmark", role: .close, action: close)
    }
}

/// A round glass button at the top of the evidence, with an icon alone. Its
/// icon has a square of its own, so that every such button is one size. Like
/// the buttons of the system's bars, it stops growing with the text size
/// before the accessibility sizes, and shows its name in the large content
/// viewer instead.
private struct RoundButton: View {
    let title: Text
    let systemImage: String
    var role: ButtonRole?
    let action: () -> Void

    init(_ title: Text, systemImage: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.role = role
        self.action = action
    }

    var body: some View {
        Button(role: role, action: action) {
            Label {
                title
            } icon: {
                SquareIcon(systemName: systemImage)
            }
            .labelStyle(.iconOnly)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityShowsLargeContentViewer()
        #if os(macOS)
        // The Mac's regular size is too small beside the window's toolbar.
        .controlSize(.large)
        #endif
    }
}

/// A symbol in a square that grows with the text size, up to the size the
/// round button stops at.
private struct SquareIcon: View {
    let systemName: String

    @ScaledMetric private var side: CGFloat = 20

    var body: some View {
        Image(systemName: systemName)
            .frame(width: side, height: side)
    }
}

/// A time behind a responsiveness or the idle delay: its name and its value,
/// its sentence, and its readings.
private struct TimeBehind: View {
    let metric: Metric
    let measured: MetricResult?
    let open: (Metric) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            FactRow(Text(metric.name).foregroundStyle(.primary).fontWeight(.medium)) {
                metric.text(measured?.value)
                    .monospacedDigit()
            }
            Note(Text(metric.sentence))
            if let readings = measured?.readings, !readings.isEmpty {
                ReadingsSeries(metric: metric, readings: readings, height: .time, open: open)
                    .padding(.top, 8)
            }
        }
    }
}

/// The heading of a part of the evidence, in the style of a readout's label.
private struct Heading: View {
    let text: Text

    init(_ text: Text) {
        self.text = text
    }

    var body: some View {
        text
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A quiet sentence that explains what is next to it.
private struct Note: View {
    let text: Text

    init(_ text: Text) {
        self.text = text
    }

    var body: some View {
        text
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - The readings

/// The readings of a number or of a time in its evidence: their chart, and
/// under it the line that opens them. A single reading is nothing to chart,
/// and has the line alone.
private struct ReadingsSeries: View {
    let metric: Metric
    let readings: [Reading]
    let height: ReadingsChart.Height
    let open: (Metric) -> Void

    var body: some View {
        if let summary = ReadingsSummary(readings) {
            VStack(alignment: .leading, spacing: 0) {
                if readings.count >= ReadingsChart.leastReadings {
                    ReadingsChart(metric: metric, readings: readings, summary: summary, height: height)
                }
                ReadingsLink(metric: metric, summary: summary) {
                    open(metric)
                }
            }
        }
    }
}

/// What a series of readings comes to: how many there are, between which
/// values, and over which time.
private struct ReadingsSummary {
    let count: Int
    let values: ClosedRange<Double>
    let times: ClosedRange<TimeInterval>

    /// Nil for no readings.
    init?(_ readings: [Reading]) {
        let values = readings.map(\.value), times = readings.map(\.time)
        guard let low = values.min(), let high = values.max(), let first = times.min(), let last = times.max() else { return nil }
        count = readings.count
        self.values = low...high
        self.times = first...last
    }

    /// The count, such as "494 readings".
    var countText: Text {
        Text("\(count) readings", comment: "How many readings a number or a time behind it has, in its evidence, as in 494 readings · 22 to 81 ms.")
    }
}

/// The line under a chart of readings, such as "494 readings · 22 to 81 ms",
/// which opens them on a page of their own. It gives no middle value: the
/// value above it is already one, a mean that leaves out the slowest
/// readings, and a second would ask why the two differ. It is set as a
/// number's label is on the result's page, which opens the number's evidence:
/// quiet, with a chevron after it.
private struct ReadingsLink: View {
    let metric: Metric
    let summary: ReadingsSummary
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            // The chevron follows the last word, also when the line wraps.
            Text("\(summary.countText) · \(metric.rangeText(summary.values))\u{00A0}\(chevron)", comment: "The line below the chart of a number's readings, or of a time behind it, in its evidence, which opens the list of the readings: their count, from the lowest to the highest value, and a chevron, as in 494 readings · 22 to 81 ms ›.")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                // Close below its chart, which it belongs to: the rest of
                // its height is below it.
                .padding(.top, 6)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
                .contentShape(.rect)
        }
        .buttonStyle(ReadoutButtonStyle(isChosen: false))
        .accessibilityLabel(summary.countText)
        .accessibilityValue(metric.spokenRangeText(summary.values))
        .accessibilityHint(Text("Lists each reading with its time.", comment: "What VoiceOver says of the line below a chart of readings in the evidence of a number: it opens the list of the readings, each with its time since the test started."))
    }

    private var chevron: Text {
        Text(Image(systemName: "chevron.forward"))
            .font(.caption.weight(.semibold))
            .foregroundStyle(.tertiary)
    }
}

/// The readings of a number or of a time on a page of their own, in the
/// evidence's place: every reading with its time since the test started,
/// oldest first, below the series' name and what its readings come to. Lazy,
/// as a series can hold a thousand. Its bar stays while the list scrolls: the
/// way back, and the sheet's close button.
private struct ReadingsPage: View {
    let metric: Metric
    let readings: [Reading]
    /// The number whose evidence the page was opened from.
    let number: Metric
    let close: (() -> Void)?
    let back: () -> Void

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    GroupLabel(group: metric.group)
                    Text(metric.name)
                        .font(.title3.weight(.semibold))
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                if let summary = ReadingsSummary(readings) {
                    Text.dotted(summary.countText, metric.rangeText(summary.values))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(Text.dotted(summary.countText, metric.spokenRangeText(summary.values)))
                        .padding(.top, 8)
                }
                Note(Text("Each reading with its time since the test started, oldest first.", comment: "At the top of the list of a number's readings, or of a time's, on its own page in the evidence."))
                    .padding(.top, 4)
                    .padding(.bottom, 8)
                ForEach(readings.indices, id: \.self) { index in
                    ReadingRow(metric: metric, reading: readings[index])
                }
            }
            .padding(.horizontal, Evidence.margin)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .safeAreaBar(edge: .top) {
            HStack {
                RoundButton(Text("Back to \(Text(number.name))", comment: "The button at the top of the list of readings in the evidence of a number that leads back to the number's evidence, as VoiceOver reads it. The placeholder is the number's name, such as Responsiveness."), systemImage: "chevron.backward", action: back)
                    .keyboardShortcut("[", modifiers: .command)
                Spacer()
                if let close {
                    CloseButton(close: close)
                }
            }
            .padding(.horizontal, Evidence.margin)
            .padding(.top, Evidence.top(inSheet: close != nil))
        }
        // VoiceOver's gesture for going back.
        .accessibilityAction(.escape, back)
    }
}

/// One reading: its time since the test started, and its value.
private struct ReadingRow: View {
    let metric: Metric
    let reading: Reading

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                time
                Spacer(minLength: 16)
                value
            }
            VStack(alignment: .leading, spacing: 0) {
                time
                value
            }
        }
        .font(.subheadline.monospacedDigit())
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(.separator)
                .frame(height: 1 / 3)
        }
        .accessibilityElement(children: .combine)
    }

    private var time: some View {
        Text(Measurement(value: reading.time, unit: UnitDuration.seconds), format: .readingTime)
            .foregroundStyle(.secondary)
    }

    private var value: some View {
        metric.readingText(reading.value)
    }
}

extension FormatStyle where Self == Measurement<UnitDuration>.FormatStyle {
    /// The time of a reading since the test started, to the millisecond, as
    /// the chart's time axis writes it.
    static var readingTime: Self {
        .measurement(width: .narrow, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(3)))
    }
}

// MARK: - The chart

/// The chart of a number's readings, which leads its evidence: an axis of the
/// time since the test started, an axis in the number's unit, and a mark for
/// each reading. A series, one reading each step, is joined by a line, as on
/// the readout; single timings are points that join nothing.
private struct ReadingsChart: View {
    let metric: Metric
    let readings: [Reading]
    let summary: ReadingsSummary
    let height: Height

    /// The fewest readings that make a chart.
    static let leastReadings = 2

    enum Height {
        /// The chart of the number itself.
        case main
        /// The chart of a time behind it.
        case time
    }

    /// Taller as the axes' text grows.
    @ScaledMetric private var mainHeight: CGFloat = 190
    @ScaledMetric private var timeHeight: CGFloat = 110

    var body: some View {
        Chart {
            if metric.readingsAreSeries {
                // A series has a reading each second: a few dozen at most.
                ForEach(readings.indices, id: \.self) { index in
                    LineMark(x: .value(Text.readingTime, readings[index].time), y: .value(Text(metric.name), readings[index].value))
                        .interpolationMethod(.monotone)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    PointMark(x: .value(Text.readingTime, readings[index].time), y: .value(Text(metric.name), readings[index].value))
                        .symbolSize(28)
                }
            } else {
                // Single timings can be a thousand: a plot drawn as one.
                PointPlot(readings, x: .value(Text.readingTime, \.time), y: .value(Text(metric.name), \.value))
                    .symbolSize(height == .main ? 16 : 10)
            }
        }
        .foregroundStyle(metric.color)
        .chartXScale(domain: timeDomain)
        .chartXAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel {
                    if let seconds = value.as(Double.self) {
                        Text(Measurement(value: seconds, unit: UnitDuration.seconds), format: .measurement(width: .narrow))
                    }
                }
            }
        }
        .chartXAxisLabel(alignment: .center) {
            if height == .main {
                Text.readingTime
            }
        }
        .chartYAxisLabel {
            Text(metric.unit)
        }
        .frame(height: height == .main ? mainHeight : timeHeight)
        // The axes' text stops growing before the accessibility sizes, so
        // that the chart keeps room to plot. Every value is on the page of
        // readings.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Chart", comment: "What VoiceOver calls the chart of a number's readings in its evidence. Its value is a summary in words."))
        .accessibilityValue(spokenSummary)
    }

    /// The time the chart spans: that of its readings, which may start well
    /// after the test, with a little room at each end, so that no mark sits
    /// on an edge.
    private var timeDomain: ClosedRange<Double> {
        let first = summary.times.lowerBound, last = summary.times.upperBound
        let room = last > first ? (last - first) * 0.05 : 0.5
        return max(0, first - room)...(last + room)
    }

    /// The chart in words: how many readings, over which time, between which
    /// values.
    private var spokenSummary: Text {
        let from = Text(Measurement(value: summary.times.lowerBound, unit: UnitDuration.seconds), format: .measurement(width: .wide, numberFormatStyle: .number.precision(.fractionLength(1))))
        let to = Text(Measurement(value: summary.times.upperBound, unit: UnitDuration.seconds), format: .measurement(width: .wide, numberFormatStyle: .number.precision(.fractionLength(1))))
        return Text("\(summary.count) readings from \(from) to \(to), between \(metric.spokenReadingText(summary.values.lowerBound)) and \(metric.spokenReadingText(summary.values.upperBound)).", comment: "The summary that VoiceOver reads of a chart of readings: their count, the times of the first and the last since the test started, and the lowest and the highest value.")
    }
}

private extension Text {
    /// The time of a reading, counted from the start of the test: the title of
    /// a chart's time axis.
    static var readingTime: Text {
        Text("Time Since the Test Started", comment: "The title of the time axis of a chart of readings: each reading's time is counted from the start of the test.")
    }
}
