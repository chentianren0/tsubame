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

    /// A number after its name. History's rows say each speed after its
    /// direction this way to VoiceOver.
    static func named(_ name: Text, _ number: Text) -> Text {
        Text("\(name) \(number)", comment: "A number of a result after its name, such as Responsiveness 1,250 RPM or Idle Delay 14.0 ms: below a readout on the Test screen. Also a speed after its direction, as VoiceOver reads a result in History, such as Download 412.3 megabits per second. The first placeholder is the name, the second the number with its unit.")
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
    /// The size of the number in a row, where it stands beside the label.
    let rowNumber: CGFloat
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
    /// The factor by which the instrument is larger than its first size, in
    /// a large window: 1 or more. The labels, the captions and the units,
    /// which keep their size where the instrument shrinks, grow by it.
    let growth: CGFloat
    /// The space between the line and the caption below it.
    var captionGap: CGFloat { 6 * growth }

    init(emphasis: Double, scale: CGFloat) {
        // A movement that is taken over at speed may pass its end a little.
        let emphasis = min(max(emphasis, 0), 2)
        func value(_ row: CGFloat, _ middle: CGFloat, _ large: CGFloat) -> CGFloat {
            emphasis < 1 ? row + (middle - row) * emphasis : middle + (large - middle) * (emphasis - 1)
        }
        // The row's number is read beside its label, so it keeps its size
        // where the instrument is scaled down, and so does every unit. In a
        // large window they grow with the rest.
        growth = max(1, scale)
        rowNumber = 20 * growth
        number = value(rowNumber, 56 * scale, 96 * scale)
        unit = value(13, 17, 20) * growth
        weight = value(0.3, 0.3, 0.23)
        line = value(0, 56 * scale, 124 * scale)
        lineGap = value(0, 6 * scale, 12 * scale)
        drop = min(max(emphasis, 0), 1)
        captionShare = max(0, 1 - abs(emphasis - 1))
    }

    /// The space between the label and the number below it.
    static let labelGap: CGFloat = 0
    /// The space between the instrument's two readouts, and between them and
    /// what follows, at its first size: on a result's page too.
    static let gap: CGFloat = 32
    /// The height of a line of the number's font, as a share of its size.
    static let numberLineHeight: CGFloat = 1.2

    /// The height of a readout at an emphasis, as its layout gives it, for
    /// fitting the instrument to its space. The heights of the label and of
    /// the caption are those at the text size, before any growth.
    static func height(_ emphasis: Emphasis, scale: CGFloat, label: CGFloat, caption: CGFloat) -> CGFloat {
        let sizes = ReadoutSizes(emphasis: emphasis.rawValue, scale: scale)
        let label = label * sizes.growth
        let number = sizes.number * numberLineHeight
        if emphasis == .row {
            // The label and the number on one baseline: the taller of the
            // two gives the row its height.
            return max(label, number)
        }
        return label + labelGap + number + sizes.lineGap + sizes.line + (sizes.captionGap + caption * sizes.growth) * sizes.captionShare
    }
}

/// A readout of the instrument (issue 61): a direction's label, its speed,
/// the line of its speed over time and, after a test, its other main number.
/// It is the same view in every state of the screen: a state changes its
/// emphasis and its content. After a test the same two readouts lead the
/// result's page (issue 89), where each opens its speed's evidence.
struct Readout: View, Animatable {
    let direction: TestDirection
    /// The size the readout has, or is moving to.
    let emphasis: Emphasis
    /// Where the readout is between a row (0), the middle size (1) and the
    /// large size (2). It is animated, so the body is given every value on
    /// the way.
    private var position: Double
    let scale: CGFloat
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
    /// What a tap on the readout opens, or nil while it opens nothing.
    let opening: ReadoutOpening?
    /// Whether the evidence of the readout's speed is open beside its page.
    let isChosen: Bool
    /// Whether the caption shows: not while the result's page, which shows
    /// the caption's number in its own place, is open.
    let showsCaption: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        direction: TestDirection,
        emphasis: Emphasis,
        scale: CGFloat,
        speed: Double?,
        record: SpeedRecord?,
        clock: Date?,
        glints: Date?,
        caption: Measured?,
        opening: ReadoutOpening? = nil,
        isChosen: Bool = false,
        showsCaption: Bool = true
    ) {
        self.direction = direction
        self.emphasis = emphasis
        position = emphasis.rawValue
        self.scale = scale
        self.speed = speed
        self.record = record
        self.clock = clock
        self.glints = glints
        self.caption = caption
        self.opening = opening
        self.isChosen = isChosen
        self.showsCaption = showsCaption
    }

    /// A readout at rest after a test, with the direction's speed and its
    /// line from the result.
    init(result: TestResult, direction: TestDirection, scale: CGFloat, caption: Measured?, opening: ReadoutOpening?, isChosen: Bool = false) {
        self.init(
            direction: direction,
            emphasis: .middle,
            scale: scale,
            speed: result.metrics[direction.speed]?.value,
            record: SpeedRecord(result.metrics[direction.speed], ended: result.duration),
            clock: nil,
            glints: nil,
            caption: caption,
            opening: opening,
            isChosen: isChosen
        )
    }

    var animatableData: Double {
        get { position }
        set { position = newValue }
    }

    var body: some View {
        // With Reduce Motion a readout changes size by a fade between its
        // two sizes: its parts are replaced, not moved. The readout itself
        // stays, and VoiceOver's place with it.
        let sizes = ReadoutSizes(emphasis: reduceMotion ? emphasis.rawValue : position, scale: scale)
        Button {
            opening?.action()
        } label: {
            ZStack(alignment: .topLeading) {
                ReadoutLayout(sizes: sizes) {
                    ReadoutLabel(direction: direction, hasData: speed != nil || clock != nil, opens: opening?.isMarked ?? false, growth: sizes.growth)
                    SpeedNumber(value: speed, sizes: sizes)
                    SpeedLine(record: record, clock: clock, glints: glints, color: direction.color, growth: sizes.growth)
                        .opacity(sizes.drop)
                    ReadoutCaption(caption: caption, growth: sizes.growth)
                        .opacity(sizes.captionShare)
                        .glancePart(shown: showsCaption)
                }
                .id(reduceMotion ? emphasis : .middle)
                .transition(.opacity)
            }
            .contentShape(.rect)
        }
        .buttonStyle(ReadoutButtonStyle(isChosen: isChosen))
        .disabled(opening == nil)
        // To VoiceOver the readout is one element: a button while it opens
        // something, which a press opens, as a tap does; otherwise its label
        // and its value. Only what VoiceOver reads changes with it, not the
        // readout, which keeps its movement.
        .accessibilityRepresentation {
            if let opening {
                Button(action: opening.action) {
                    Text(direction.title)
                }
                .accessibilityValue(accessibilityValue)
                .accessibilityHint(opening.hint)
            } else {
                Text(direction.title)
                    .accessibilityValue(accessibilityValue)
                    .accessibilityAddTraits(clock == nil ? [] : .updatesFrequently)
            }
        }
    }

    /// What VoiceOver says of what opens a result's page: a readout after a
    /// test, and the Details button.
    static var opensHint: Text {
        Text("Shows the full result.", comment: "What VoiceOver says of the Details button and of the readouts on the Test screen after a test: they open the full result.")
    }

    /// The speed and the other number, as VoiceOver reads them. A readout
    /// without a speed has no value.
    private var accessibilityValue: Text {
        guard let speed else { return Text(verbatim: "") }
        let spoken = direction.speed.spokenText(speed)
        guard let caption, showsCaption else { return spoken }
        return Text("\(spoken), \(caption.spokenText)", comment: "What VoiceOver reads as the value of a readout on the Test screen after a test: the speed, then the direction's other number with its name, such as 412.3 megabits per second, Responsiveness 1,250 round trips per minute.")
    }
}

/// What a tap on a readout opens: the result's page, from the instrument
/// after a test, or the evidence of its speed, on the page.
struct ReadoutOpening {
    let action: () -> Void
    /// What VoiceOver says the readout opens.
    let hint: Text
    /// Whether the label ends with a chevron, as each number on a result's
    /// page does.
    var isMarked = false
}

/// The label of a readout: the direction's arrow and name, or the name of a
/// number that belongs to no direction. The arrow takes the direction's
/// colour with the data. A readout that opens something shows it with a
/// small chevron at the label's end.
struct ReadoutLabel: View {
    let title: LocalizedStringResource
    /// The direction, whose arrow stands before the title, or nil for none.
    var direction: TestDirection?
    var hasData = true
    var opens = false
    var growth: CGFloat = 1

    init(direction: TestDirection, hasData: Bool = true, opens: Bool = false, growth: CGFloat = 1) {
        title = direction.title
        self.direction = direction
        self.hasData = hasData
        self.opens = opens
        self.growth = growth
    }

    init(_ title: LocalizedStringResource, opens: Bool = false) {
        self.title = title
        self.opens = opens
    }

    var body: some View {
        HStack(spacing: 5 * growth) {
            if let direction {
                Image(systemName: direction.symbol)
                    .fontWeight(.semibold)
                    .imageScale(.small)
                    .foregroundStyle(hasData ? AnyShapeStyle(direction.color) : AnyShapeStyle(.tertiary))
            }
            Text(title)
            // Always there, so that a readout of the instrument shows it and
            // hides it in place, with the rest of the result's page, also
            // while the page moves.
            Image(systemName: "chevron.forward")
                .fontWeight(.semibold)
                .imageScale(.small)
                .foregroundStyle(.tertiary)
                .animation(CardPace.page(arriving: opens)) { chevron in
                    chevron.opacity(opens ? 1 : 0)
                }
                .accessibilityHidden(true)
        }
        .font(.subheadline.weight(.medium).scaled(by: growth))
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
}

/// The number of a readout with its unit: one string, so that a translation
/// can reorder the two, with the unit set smaller. Its size does not follow
/// the text size setting (issue 59). The digits have one width.
///
/// Before there is a number, a dash stands in its place, at the unit's size:
/// one quiet line of text on the number's baseline. A number that arrives
/// rolls in, in the dash's place, and a number that changes rolls. A number
/// that leaves fades as one piece with its unit, moving with its readout, and
/// the dash comes after it.
private struct SpeedNumber: View {
    let value: Double?
    let sizes: ReadoutSizes

    /// The last number there was, which is still shown while it fades.
    @State private var last: Double?
    /// Whether there is a number now: what the end of a fade goes by.
    @State private var hasValue = false
    /// Whether the dash has taken the place of the number that left.
    @State private var showsDash = true
    /// Whether a number that leaves has faded.
    @State private var isFaded = false

    var body: some View {
        let shown = value ?? (showsDash ? nil : last)
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            // A line of the number's font without width, so that the readout
            // keeps its height and its baseline while it shows the dash.
            Text(verbatim: "0")
                .font(numberFont)
                .frame(width: 0)
                .hidden()
            number(shown)
                .font(.readoutUnit(size: sizes.unit))
                .foregroundStyle(shown == nil ? .tertiary : .secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText(value: shown ?? 0))
                .animation(.smooth(duration: 0.4), value: value)
                // The dash takes the number's place while neither is seen.
                .transaction(value: showsDash) { transaction in
                    transaction.animation = nil
                }
        }
        .opacity(isFaded ? 0 : 1)
        .onChange(of: value, initial: true) { old, new in
            hasValue = new != nil
            if let new {
                last = new
                showsDash = false
                isFaded = false
            } else if old != nil {
                withAnimation(.easeOut(duration: 0.15)) {
                    isFaded = true
                } completion: {
                    // A new number may have arrived meanwhile.
                    guard !hasValue else { return }
                    showsDash = true
                    withAnimation(.easeOut(duration: 0.2)) {
                        isFaded = false
                    }
                }
            }
        }
    }

    private func number(_ value: Double?) -> Text {
        guard let value else {
            return Text("\(Text(verbatim: "—")) Mbps", comment: "A speed in megabits per second, such as 412.3 Mbps.")
        }
        return Metric.downloadSpeed.text(value, numberFont: numberFont)
    }

    private var numberFont: Font {
        .readoutNumber(size: sizes.number, weight: sizes.weight)
    }
}

extension Font {
    /// The font of a readout's number: the system font at a weight between
    /// the named ones, which SwiftUI's own weights do not offer, so that the
    /// number's weight changes with its size without a step. The digits have
    /// one width.
    static func readoutNumber(size: CGFloat, weight: CGFloat) -> Font {
        #if canImport(UIKit)
        let font = Font(UIFont.systemFont(ofSize: size, weight: UIFont.Weight(weight)))
        #else
        let font = Font(NSFont.systemFont(ofSize: size, weight: NSFont.Weight(weight)))
        #endif
        return font.monospacedDigit()
    }

    /// The font of the unit beside a readout's number, and of the words in
    /// its line, such as the time of one round trip.
    static func readoutUnit(size: CGFloat) -> Font {
        .system(size: size, weight: .medium)
    }
}

/// The place below a readout's line for the direction's other main number. It
/// keeps the height of a line of its text while it is empty, so that nothing
/// moves when the number fades in, once the readouts have moved. A number
/// that is no longer there fades in its place, with the readout's movement.
private struct ReadoutCaption: View {
    let caption: Measured?
    let growth: CGFloat

    @State private var last: Measured?

    var body: some View {
        ((caption ?? last)?.text ?? Text(verbatim: " "))
            .font(.footnote.scaled(by: growth))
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
/// below it. Every part lies within the readout, so that a container that
/// draws only what lies within it, as the card of a result's page does at
/// rest, shows the readout whole.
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
            // The number's path between the row and its own line is an arc,
            // so that it never crosses the label: from its own line it first
            // goes across, then up to the row.
            let across = 1 - drop * drop
            let down = 1 - pow(1 - drop, 2.5)
            let labelView = subviews[0], numberView = subviews[1], captionView = subviews[3]
            let labelSize = labelView.dimensions(in: ProposedViewSize(width: width, height: nil))
            // In a row the number has the width that the label leaves.
            let rowWidth = max(0, width - labelSize.width - 12 * sizes.growth)
            let numberProposal = ProposedViewSize(width: rowWidth + (width - rowWidth) * drop, height: nil)
            let numberSize = numberView.dimensions(in: numberProposal)
            let captionSize = captionView.dimensions(in: ProposedViewSize(width: width, height: nil))

            // In a row: both on one baseline. The number is taller, and its
            // top is the readout's: the label sits lower by as much as the
            // number rises above it. The label moves up with the number as
            // the number goes down to its own line. The rise is that of the
            // row's number, which the number's baseline gives at any size,
            // since the baseline grows with the size.
            let labelBaseline = labelSize[.firstTextBaseline]
            let numberBaseline = numberSize[.firstTextBaseline]
            let rise = max(0, numberBaseline * sizes.rowNumber / sizes.number - labelBaseline)
            let labelY = rise * (1 - down)
            let rowNumberY = labelY + labelBaseline - numberBaseline
            let rowHeight = max(labelY + labelSize.height, rowNumberY + numberSize.height)
            // Below: the label, then the number, the line and the caption.
            let belowNumberY = labelY + labelSize.height + ReadoutSizes.labelGap
            let lineY = belowNumberY + numberSize.height + sizes.lineGap
            let captionY = lineY + sizes.line + sizes.captionGap * sizes.captionShare
            let belowHeight = captionY + captionSize.height * sizes.captionShare

            label = CGRect(x: 0, y: labelY, width: labelSize.width, height: labelSize.height)
            number = CGRect(
                x: (width - numberSize.width) * across,
                y: rowNumberY + (belowNumberY - rowNumberY) * down,
                width: numberSize.width,
                height: numberSize.height
            )
            line = CGRect(x: 0, y: number.maxY + sizes.lineGap, width: width, height: sizes.line)
            caption = CGRect(x: 0, y: line.maxY + sizes.captionGap * sizes.captionShare, width: width, height: captionSize.height)
            height = rowHeight + (belowHeight - rowHeight) * drop
        }
    }
}
