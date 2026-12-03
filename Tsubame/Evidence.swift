import Charts
import SwiftUI
import TsubameEngine

/// The evidence behind one number of a result (issue 68), the third level of
/// a result, in the inspector beside its page: the number with its full name
/// and one plain sentence, how sure it is, the chart of its readings, the
/// times behind it, and every reading. It scrolls, and nothing is pushed
/// over it.
struct Evidence: View {
    let metric: Metric
    let result: TestResult
    /// Closes the evidence, where it is a sheet, or nil where it is a column
    /// beside the page, which the page's toolbar closes.
    let close: (() -> Void)?

    var body: some View {
        ScrollView {
            // Lazy, because a number can have thousands of readings, and the
            // times behind a responsiveness thousands each.
            LazyVStack(alignment: .leading, spacing: 0) {
                EvidenceHeader(metric: metric, value: measured?.value, close: close)

                if hasFacts {
                    facts
                        .padding(.top, Self.gap)
                }

                if measured?.value == nil, readingsSource == nil {
                    Note(Text("The test measured this number but got no reading of it.", comment: "In the evidence of a number that a test measured but that has no value and no readings, such as a loaded ping whose requests all went unanswered."))
                        .padding(.top, 4)
                }

                if let source = readingsSource, source.readings.count >= ReadingsChart.leastReadings {
                    ReadingsChart(metric: source.metric, readings: source.readings, height: .main)
                        .padding(.top, Self.gap)
                    if metric == .jitter {
                        Note(Text("These are the readings of the ping, from which the jitter is worked out.", comment: "Below the chart in the evidence of the jitter, which has no readings of its own: the chart shows the readings of the ping."))
                            .padding(.top, 8)
                    }
                }

                let times = result.times(behind: metric)
                if !times.isEmpty {
                    Heading(Text("Times", comment: "The heading, in the evidence of a responsiveness or the idle delay, of the times the number combines."))
                        .padding(.top, Self.gap + 8)
                    Note(timesNote)
                        .padding(.top, 4)
                    // A time the system could not time is left out of the
                    // number, which then is not the times' own combination.
                    if times.contains(where: { time in result.metrics[time]?.value.map(time.isUntimed) ?? false }) {
                        Note(Text("A time too short for the system to measure, such as a handshake under 1 ms, is left out.", comment: "Below the heading Times in the evidence of a responsiveness or the idle delay, when one of the times was too short for the system to measure and the number leaves it out. The system times a handshake in whole milliseconds."))
                            .padding(.top, 4)
                    }
                    ForEach(times, id: \.self) { time in
                        TimeBehind(metric: time, measured: result.metrics[time])
                            .padding(.top, Self.gap - 8)
                        ReadingRows(metric: time, readings: result.metrics[time]?.readings ?? [], firstShown: 0)
                    }
                }

                if let source = readingsSource {
                    Heading(Text("Readings", comment: "The heading, in the evidence of a number, of the list of its readings, each with its time and its value."))
                        .padding(.top, Self.gap + 8)
                        .padding(.bottom, 4)
                    ReadingRows(metric: source.metric, readings: source.readings, firstShown: Self.firstReadings)
                }
            }
            .padding(.horizontal, Self.margin)
            .padding(.top, close == nil ? 12 : 20)
            .padding(.bottom, 24)
        }
        // Another number begins at its top, with its lists closed.
        .id(metric)
    }

    private var measured: MetricResult? {
        result.metrics[metric]
    }

    /// The readings the evidence charts and lists, with the metric they are
    /// of: the number's own, or for the jitter, which has none of its own,
    /// those of the ping. Nil for a number without readings, such as the
    /// idle delay, whose readings are in its times.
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

    /// The readings a list shows before the row that opens the rest.
    private static let firstReadings = 10
    private static let margin: CGFloat = 20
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
                    groupLabel
                    Text(metric.name)
                        .font(.title3.weight(.semibold))
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if let close {
                    Button(role: .close, action: close) {
                        Label {
                            Text("Close", comment: "The button that closes the evidence of a number, where it is a sheet over a result's page.")
                        } icon: {
                            Image(systemName: "xmark")
                        }
                        .labelStyle(.iconOnly)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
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

    @ViewBuilder private var groupLabel: some View {
        if let direction = metric.group.direction {
            ReadoutLabel(direction: direction)
        } else {
            ReadoutLabel(metric.group.title)
        }
    }
}

/// A time behind a responsiveness or the idle delay: its name and its value,
/// its sentence, and the chart of its own readings.
private struct TimeBehind: View {
    let metric: Metric
    let measured: MetricResult?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            FactRow(Text(metric.name).foregroundStyle(.primary).fontWeight(.medium)) {
                metric.text(measured?.value)
                    .monospacedDigit()
            }
            Note(Text(metric.sentence))
            if let readings = measured?.readings, readings.count >= ReadingsChart.leastReadings {
                ReadingsChart(metric: metric, readings: readings, height: .time)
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

/// The readings of a number in a list, each with its time and its value,
/// oldest first. The list shows the first ones, and one row opens the rest in
/// place, with their count, and closes them again. Its rows are rows of the evidence's lazy stack,
/// so that only those on the screen are made.
private struct ReadingRows: View {
    let metric: Metric
    let readings: [Reading]
    /// How many readings show before the row that opens the rest.
    let firstShown: Int

    @State private var showsAll = false

    /// How many readings a list shows rather than a row that opens them.
    private static let fewMore = 5

    var body: some View {
        // A row for a few more readings would be no shorter than they are.
        let opens = readings.count > firstShown + Self.fewMore
        let shown = showsAll || !opens ? readings.count : firstShown
        // The readings of a time, which can be a thousand, open below their
        // row, which stays where it is to close them; a number's own open
        // after its first ones, with the row at their end.
        if opens, firstShown == 0 {
            toggle
        }
        ForEach(0..<shown, id: \.self) { index in
            ReadingRow(metric: metric, reading: readings[index])
        }
        if opens, firstShown > 0 {
            toggle
        }
    }

    /// The row that opens the rest of the readings, or closes them.
    private var toggle: some View {
        Button {
            showsAll.toggle()
        } label: {
            label
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.tint)
        .padding(.top, firstShown == 0 ? 2 : 4)
    }

    /// The row's words: it opens the rest, with their count, or closes them.
    private var label: Text {
        let rest = readings.count - firstShown
        return switch (showsAll, firstShown == 0) {
        case (false, true):
            Text("Show \(rest) Readings", comment: "The row, below the chart of a time behind a number, that opens the list of all its readings in place. The number is their count.")
        case (false, false):
            Text("Show \(rest) More", comment: "The row at the end of the first readings of a number that opens the rest of them in place. The number is how many more there are.")
        case (true, true):
            Text("Hide Readings", comment: "The row, below the chart of a time behind a number, that closes the list of its readings that it opened.")
        case (true, false):
            Text("Show Fewer", comment: "The row at the end of all the readings of a number, opened in place, that closes them again to the first ones.")
        }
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
/// the readout; single timings are points that join nothing. A single reading
/// is nothing to chart: its list shows it.
private struct ReadingsChart: View {
    let metric: Metric
    let readings: [Reading]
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
        // that the chart keeps room to plot. Every value is in the list.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Chart", comment: "What VoiceOver calls the chart of a number's readings in its evidence. Its value is a summary in words."))
        .accessibilityValue(summary)
    }

    /// The time the chart spans: that of its readings, which may start well
    /// after the test, with a little room at each end, so that no mark sits
    /// on an edge.
    private var timeDomain: ClosedRange<Double> {
        let times = readings.map(\.time)
        let first = times.min() ?? 0, last = times.max() ?? 0
        let room = last > first ? (last - first) * 0.05 : 0.5
        return max(0, first - room)...(last + room)
    }

    /// The chart in words: how many readings, over which time, between which
    /// values.
    private var summary: Text {
        let times = readings.map(\.time)
        let values = readings.map(\.value)
        guard let firstTime = times.min(), let lastTime = times.max(), let low = values.min(), let high = values.max() else {
            return Text(verbatim: "")
        }
        let from = Text(Measurement(value: firstTime, unit: UnitDuration.seconds), format: .measurement(width: .wide, numberFormatStyle: .number.precision(.fractionLength(1))))
        let to = Text(Measurement(value: lastTime, unit: UnitDuration.seconds), format: .measurement(width: .wide, numberFormatStyle: .number.precision(.fractionLength(1))))
        return Text("\(readings.count) readings from \(from) to \(to), between \(metric.spokenReadingText(low)) and \(metric.spokenReadingText(high)).", comment: "The summary that VoiceOver reads of a chart of readings: their count, the times of the first and the last since the test started, and the lowest and the highest value.")
    }
}

private extension Text {
    /// The time of a reading, counted from the start of the test: the title of
    /// a chart's time axis.
    static var readingTime: Text {
        Text("Time Since the Test Started", comment: "The title of the time axis of a chart of readings: each reading's time is counted from the start of the test.")
    }
}
