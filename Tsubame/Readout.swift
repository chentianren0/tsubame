import SwiftUI
import TsubameEngine

/// One of a test's two directions, as the Test screen shows it.
enum TestDirection {
    case download
    case upload

    var title: LocalizedStringResource {
        switch self {
        case .download: MetricGroup.download.title
        case .upload: MetricGroup.upload.title
        }
    }

    /// The arrow beside the title, so that a direction never depends on its
    /// colour alone.
    var symbol: String {
        switch self {
        case .download: "arrow.down"
        case .upload: "arrow.up"
        }
    }

    /// The colour that the direction's data carries: its line, and its arrow
    /// once there is data.
    var color: Color {
        switch self {
        case .download: Color(.download)
        case .upload: Color(.upload)
        }
    }

    var speed: Metric {
        switch self {
        case .download: .downloadSpeed
        case .upload: .uploadSpeed
        }
    }

    /// The direction's other main number in a result: its responsiveness
    /// after Apple's test, its loaded ping after a classic test.
    func other(in result: TestResult) -> Measured? {
        let metrics: [Metric] = switch self {
        case .download: [.downloadResponsiveness, .downloadBusyPing]
        case .upload: [.uploadResponsiveness, .uploadBusyPing]
        }
        return metrics.lazy.compactMap { Measured($0, in: result) }.first
    }
}

/// A number of a result with its metric, for a caption on the Test screen.
struct Measured: Equatable {
    let metric: Metric
    /// The number, or nil when the test measured it but it has no value.
    let value: Double?

    /// The number, or nil when the result does not hold the metric.
    init?(_ metric: Metric, in result: TestResult) {
        guard let measured = result.metrics[metric] else { return nil }
        self.metric = metric
        value = measured.value
    }

    /// The number after its name, such as "Responsiveness 1,250 RPM".
    var text: Text {
        Self.named(Text(metric.name), metric.text(value).foregroundStyle(.primary))
    }

    /// The number after its name, as VoiceOver reads it.
    var spokenText: Text {
        Self.named(Text(metric.name), metric.spokenText(value))
    }

    private static func named(_ name: Text, _ number: Text) -> Text {
        Text("\(name) \(number)", comment: "A number of a result after its name, such as Responsiveness 1,250 RPM or Idle Delay 14.0 ms: below a readout on the Test screen. The first placeholder is the name, the second the number with its unit.")
    }
}

/// How much of the instrument a readout takes (issue 61): a small row, the
/// middle size of a readout at rest, or the large size of the direction that
/// is being measured. A readout moves between them along one number, so that
/// a change of state is one movement that the next can take over at any
/// moment.
enum Emphasis: Double {
    case row = 0
    case middle = 1
    case large = 2
}

/// The sizes of a readout. All of them follow from its emphasis, from the
/// scale of the instrument, which is 1 where there is room, and from the two
/// heights that follow the text size.
nonisolated struct ReadoutSizes {
    /// The size of the number, and the size of its unit.
    let number: CGFloat
    let unit: CGFloat
    /// The weight of the number: lighter as the number grows.
    let weight: CGFloat
    /// The height of the line, and the space between the number and it.
    let line: CGFloat
    let lineGap: CGFloat
    /// How far the number has come down from the label's row, where it
    /// trails, to its own line below the label, where it leads: 0 in a row,
    /// 1 from the middle size on.
    let drop: CGFloat
    /// How much of the caption's height the readout keeps below its line: all
    /// of it at the middle size, none in a row or at the large size.
    let captionShare: CGFloat

    /// - Parameter largeLine: The height of the line at the large size.
    init(emphasis: Double, scale: CGFloat, largeLine: CGFloat = Self.largeLine) {
        // A movement that is taken over at speed may pass its end a little.
        let emphasis = min(max(emphasis, 0), 2)
        func value(_ row: CGFloat, _ middle: CGFloat, _ large: CGFloat) -> CGFloat {
            emphasis < 1 ? row + (middle - row) * emphasis : middle + (large - middle) * (emphasis - 1)
        }
        // The row's number is read beside its label, so it keeps its size
        // where the instrument is scaled down.
        number = value(20, 56 * scale, 96 * scale)
        unit = value(13, 17, 20)
        weight = value(0.3, 0.3, 0.23)
        line = value(0, 56 * scale, largeLine * scale)
        lineGap = value(0, 6 * scale, 12 * scale)
        drop = min(max(emphasis, 0), 1)
        captionShare = max(0, 1 - abs(emphasis - 1))
    }

    /// The height of the line of the direction that is being measured.
    static let largeLine: CGFloat = 124
    /// The height that the hairline keeps at the large size when the trial
    /// switch hides the line while a test runs.
    static let largeHairline: CGFloat = 12
    /// The space between the label and the number below it.
    static let labelGap: CGFloat = 0
    /// The space between the line and the caption below it.
    static let captionGap: CGFloat = 6
    /// The height of a line of the number's font, as a share of its size.
    static let numberLineHeight: CGFloat = 1.2

    /// The height of a readout at an emphasis, as its layout gives it, for
    /// fitting the instrument to its space.
    static func height(_ emphasis: Emphasis, scale: CGFloat, label: CGFloat, caption: CGFloat, largeLine: CGFloat) -> CGFloat {
        let sizes = ReadoutSizes(emphasis: emphasis.rawValue, scale: scale, largeLine: largeLine)
        let number = sizes.number * numberLineHeight
        if emphasis == .row {
            return label
        }
        return label + labelGap + number + sizes.lineGap + sizes.line + (captionGap + caption) * sizes.captionShare
    }
}

/// A readout of the instrument (issue 61): a direction's label, its speed,
/// the line of its speed over time and, after a test, its other main number.
/// It is the same view in every state of the screen: a state changes its
/// emphasis and its content.
struct Readout: View, Animatable {
    let direction: TestDirection
    /// The size the readout has, or is moving to.
    let emphasis: Emphasis
    /// Where the readout is between a row (0), the middle size (1) and the
    /// large size (2). It is animated, so the body is given every value on
    /// the way.
    private var position: Double
    let scale: CGFloat
    let largeLine: CGFloat
    /// The speed, or nil for a dash.
    let speed: Double?
    /// What the line draws, or nil for the hairline alone.
    let record: SpeedRecord?
    /// The moment the running test started, while the direction is measured
    /// and its line moves. Nil while the line is at rest.
    let clock: Date?
    /// The moment the test started, while the server is reached and a glint
    /// travels along the hairline. Nil when none does.
    let glints: Date?
    /// The direction's other main number, after a test.
    let caption: Measured?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        direction: TestDirection,
        emphasis: Emphasis,
        scale: CGFloat,
        largeLine: CGFloat,
        speed: Double?,
        record: SpeedRecord?,
        clock: Date?,
        glints: Date?,
        caption: Measured?
    ) {
        self.direction = direction
        self.emphasis = emphasis
        position = emphasis.rawValue
        self.scale = scale
        self.largeLine = largeLine
        self.speed = speed
        self.record = record
        self.clock = clock
        self.glints = glints
        self.caption = caption
    }

    var animatableData: Double {
        get { position }
        set { position = newValue }
    }

    var body: some View {
        // With Reduce Motion a readout changes size by a fade between its
        // two sizes: its parts are replaced, not moved. The readout itself
        // stays, and VoiceOver's place with it.
        let sizes = ReadoutSizes(emphasis: reduceMotion ? emphasis.rawValue : position, scale: scale, largeLine: largeLine)
        ZStack(alignment: .topLeading) {
            ReadoutLayout(sizes: sizes) {
                ReadoutLabel(direction: direction, hasData: speed != nil || clock != nil)
                SpeedNumber(value: speed, sizes: sizes)
                SpeedLine(record: record, clock: clock, glints: glints, color: direction.color)
                    .opacity(sizes.drop)
                ReadoutCaption(caption: caption)
                    .opacity(sizes.captionShare)
            }
            .id(reduceMotion ? emphasis : .middle)
            .transition(.opacity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(direction.title))
        .accessibilityValue(accessibilityValue)
        .accessibilityAddTraits(clock == nil ? [] : .updatesFrequently)
    }

    /// The speed and the other number, as VoiceOver reads them. A readout
    /// without a speed has no value.
    private var accessibilityValue: Text {
        guard let speed else { return Text(verbatim: "") }
        let spoken = direction.speed.spokenText(speed)
        guard let caption else { return spoken }
        return Text("\(spoken), \(caption.spokenText)", comment: "What VoiceOver reads as the value of a readout on the Test screen after a test: the speed, then the direction's other number with its name, such as 412.3 megabits per second, Responsiveness 1,250 round trips per minute.")
    }
}

/// The label of a readout: the direction's arrow and name. The arrow takes
/// the direction's colour with the data.
private struct ReadoutLabel: View {
    let direction: TestDirection
    let hasData: Bool

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: direction.symbol)
                .fontWeight(.semibold)
                .imageScale(.small)
                .foregroundStyle(hasData ? AnyShapeStyle(direction.color) : AnyShapeStyle(.tertiary))
            Text(direction.title)
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
}

/// The number of a readout with its unit: one string, so that a translation
/// can reorder the two, with the unit set smaller. Its size does not follow
/// the text size setting (issue 59). The digits have one width and roll as
/// the number changes.
private struct SpeedNumber: View {
    let value: Double?
    let sizes: ReadoutSizes

    var body: some View {
        Text("\(number) Mbps", comment: "A speed in megabits per second, such as 412.3 Mbps.")
            .font(.system(size: sizes.unit, weight: .medium))
            .foregroundStyle(value == nil ? .tertiary : .secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentTransition(.numericText(value: value ?? 0))
            .animation(.smooth(duration: 0.4), value: value)
    }

    private var number: Text {
        // The dash is lighter than the digits: a quiet mark, not a number.
        guard let value else {
            return Text(verbatim: "–")
                .font(Self.font(size: sizes.number, weight: Self.dashWeight))
                .foregroundStyle(.tertiary)
        }
        return Text(value, format: Metric.speedFormat(value))
            .font(Self.font(size: sizes.number, weight: sizes.weight).monospacedDigit())
            .foregroundStyle(.primary)
    }

    private static let dashWeight: CGFloat = -0.6

    /// The system font at a weight between the named ones, which SwiftUI's
    /// own weights do not offer: the number's weight changes with its size
    /// without a step.
    private static func font(size: CGFloat, weight: CGFloat) -> Font {
        #if canImport(UIKit)
        Font(UIFont.systemFont(ofSize: size, weight: UIFont.Weight(weight)))
        #else
        Font(NSFont.systemFont(ofSize: size, weight: NSFont.Weight(weight)))
        #endif
    }
}

/// The place below a readout's line for the direction's other main number. It
/// keeps the height of a line of its text while it is empty, so that nothing
/// moves when the number fades in, once the readouts have moved. A number
/// that is no longer there fades in its place, with the readout's movement.
private struct ReadoutCaption: View {
    let caption: Measured?

    @State private var last: Measured?

    var body: some View {
        ((caption ?? last)?.text ?? Text(verbatim: " "))
            .font(.footnote)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .opacity(caption == nil ? 0 : 1)
            .animation(caption == nil ? .easeOut(duration: 0.2) : .easeOut(duration: 0.35).delay(0.3), value: caption == nil)
            .onChange(of: caption, initial: true) {
                if let caption {
                    last = caption
                }
            }
    }
}

/// How the other numbers of a result and the message of a failure come and
/// go: they fade in once the readouts have moved, and fade out with the next
/// movement.
struct Arriving: Transition {
    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .opacity(phase.isIdentity ? 1 : 0)
            .animation(phase.isIdentity ? .easeOut(duration: 0.35).delay(0.3) : .easeOut(duration: 0.15), value: phase)
    }
}

extension Transition where Self == Arriving {
    static var arriving: Arriving { Arriving() }
}

/// Places a readout's four parts: the label, the number, the line and the
/// caption. In a row the number trails on the label's baseline. From the
/// middle size on it leads on its own line, with the line and the caption
/// below it.
private struct ReadoutLayout: Layout {
    let sizes: ReadoutSizes

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        return CGSize(width: width, height: Frames(sizes, subviews, width: width).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = Frames(sizes, subviews, width: bounds.width)
        for (subview, frame) in zip(subviews, [frames.label, frames.number, frames.line, frames.caption]) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    /// The frames of the four parts in a readout of a width, from its top
    /// leading corner.
    private struct Frames {
        let label: CGRect
        let number: CGRect
        let line: CGRect
        let caption: CGRect
        let height: CGFloat

        init(_ sizes: ReadoutSizes, _ subviews: Subviews, width: CGFloat) {
            let drop = sizes.drop
            let labelView = subviews[0], numberView = subviews[1], captionView = subviews[3]
            let labelSize = labelView.dimensions(in: ProposedViewSize(width: width, height: nil))
            // In a row the number has the width that the label leaves.
            let rowWidth = max(0, width - labelSize.width - 12)
            let numberProposal = ProposedViewSize(width: rowWidth + (width - rowWidth) * drop, height: nil)
            let numberSize = numberView.dimensions(in: numberProposal)
            let captionSize = captionView.dimensions(in: ProposedViewSize(width: width, height: nil))

            // In a row: both on one baseline. The label keeps its place in
            // every state, so the number, which is taller, rises a little
            // above the readout's top.
            let rowNumberY = labelSize[.firstTextBaseline] - numberSize[.firstTextBaseline]
            let rowHeight = max(labelSize.height, rowNumberY + numberSize.height)
            // Below: the label, then the number, the line and the caption.
            let belowNumberY = labelSize.height + ReadoutSizes.labelGap
            let lineY = belowNumberY + numberSize.height + sizes.lineGap
            let captionY = lineY + sizes.line + ReadoutSizes.captionGap * sizes.captionShare
            let belowHeight = captionY + captionSize.height * sizes.captionShare

            label = CGRect(origin: .zero, size: CGSize(width: labelSize.width, height: labelSize.height))
            // The number's path between the two is an arc, so that it never
            // crosses the label: from its own line it first goes across,
            // then up to the row.
            let across = 1 - drop * drop
            let down = 1 - pow(1 - drop, 2.5)
            number = CGRect(
                x: (width - numberSize.width) * across,
                y: rowNumberY + (belowNumberY - rowNumberY) * down,
                width: numberSize.width,
                height: numberSize.height
            )
            line = CGRect(x: 0, y: number.maxY + sizes.lineGap, width: width, height: sizes.line)
            caption = CGRect(x: 0, y: line.maxY + ReadoutSizes.captionGap * sizes.captionShare, width: width, height: captionSize.height)
            height = rowHeight + (belowHeight - rowHeight) * drop
        }
    }
}
