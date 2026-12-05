import SwiftUI
import TsubameEngine

/// The line of a readout (issue 61): a direction's speed over the time of the
/// direction. Before there is data it is a flat hairline, along which a glint
/// travels while the server is reached. The line is the record of the number
/// above it: thin, with no axes, labels or grid.
///
/// A result's page draws the line of a ping, over the time of its readings,
/// with the same line.
struct SpeedLine: View {
    /// What the line draws, or nil for the hairline alone.
    let record: SpeedRecord?
    /// The moment the running test started, while the direction is measured
    /// and the line moves. Nil while the line is at rest.
    let clock: Date?
    /// The moment the test started, while a glint travels along the hairline.
    let glints: Date?
    let color: Color
    /// The factor by which the instrument is larger than its first size.
    let growth: CGFloat
    /// Whether the line rises from zero where its time begins, as a speed
    /// does. The line of other readings begins at the first of them.
    var risesFromZero = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The line that was drawn last. A line that is no longer there fades in
    /// its place, with the readout's movement: a view that is removed would
    /// stay behind where it was.
    @State private var last: Drawn?

    var body: some View {
        let drawn = record.map { Drawn(record: $0, clock: clock) }
        ZStack(alignment: .bottom) {
            Rectangle()
                .fill(.quaternary)
                .frame(height: 1)
            // With Reduce Motion the glint is left out.
            Glint(since: reduceMotion ? nil : glints)
            if let shown = drawn ?? last {
                SpeedTrace(
                    record: shown.record,
                    clock: shown.clock,
                    isShown: drawn != nil,
                    rest: shown.record.ended == nil ? 0 : 1,
                    color: color,
                    growth: growth,
                    risesFromZero: risesFromZero
                )
                // A line settles into its rest. A line that begins where a
                // resting one was does not move out of that rest: it begins
                // as it is.
                .transaction(value: shown.record.ended == nil) { transaction in
                    if shown.record.ended == nil {
                        transaction.animation = nil
                    }
                }
                .opacity(drawn == nil ? 0 : 1)
                // A line that goes is gone before the movement ends.
                .animation(drawn == nil ? .easeOut(duration: 0.25) : .smooth(duration: 0.4), value: drawn == nil)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .onChange(of: drawn, initial: true) {
            if let drawn {
                last = drawn
            }
        }
    }

    private struct Drawn: Equatable {
        let record: SpeedRecord
        let clock: Date?
    }
}

/// A soft light that travels along the hairline, again and again, while the
/// server is reached. It is neutral: colour arrives with the data.
private struct Glint: View {
    /// The moment the light first set out from the leading edge, or nil
    /// when there is no light.
    let since: Date?

    /// The moment it last set out, by which a light that goes stands where
    /// it was.
    @State private var origin = Date.distantPast

    /// The time of one passage, in seconds, and the length of the light, as
    /// a share of the hairline.
    private static let period = 1.5
    private static let length = 0.3

    var body: some View {
        let isOn = since != nil
        TimelineView(.animation(paused: !isOn)) { timeline in
            let time = max(0, timeline.date.timeIntervalSince(since ?? origin))
            let passage = time.truncatingRemainder(dividingBy: Self.period) / Self.period
            Canvas { context, size in
                let length = size.width * Self.length
                let start = -length + (size.width + length) * passage
                let light = Gradient(stops: [
                    .init(color: .primary.opacity(0), location: 0),
                    .init(color: .primary.opacity(0.55), location: 0.7),
                    .init(color: .primary.opacity(0), location: 1),
                ])
                context.fill(
                    Path(CGRect(x: start, y: 0, width: length, height: size.height)),
                    with: .linearGradient(light, startPoint: CGPoint(x: start, y: 0), endPoint: CGPoint(x: start + length, y: 0))
                )
            }
        }
        .frame(height: 1.5)
        .opacity(isOn ? 1 : 0)
        // The light stands still once it is off, so it goes quickly.
        .animation(.easeOut(duration: 0.15), value: isOn)
        .onChange(of: since, initial: true) {
            if let since {
                origin = since
            }
        }
    }
}

/// The drawn line: the readings joined by a smooth curve, a faint fill below
/// it, and a dot for its head.
///
/// While the direction is measured, the head keeps moving with the time, at
/// the height of the newest reading, and each reading comes in by rising
/// from the one before. Nothing is drawn between the readings that they do
/// not say. At rest the line spans its width and ends at its last reading.
private struct SpeedTrace: View, Animatable {
    let record: SpeedRecord
    /// The moment the test started, while the direction is measured.
    let clock: Date?
    /// Whether the line is to be seen. One that fades stands still.
    let isShown: Bool
    /// 0 while the direction is measured, 1 once it has ended. It is
    /// animated, so that the line settles into its rest.
    var rest: Double
    let color: Color
    let growth: CGFloat
    let risesFromZero: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var animatableData: Double {
        get { rest }
        set { rest = newValue }
    }

    var body: some View {
        // With Reduce Motion the line stands still between the readings, and
        // is drawn reading by reading.
        let moves = clock != nil && record.ended == nil && !reduceMotion
        TimelineView(.animation(paused: !moves || !isShown)) { timeline in
            // The present among the readings' times. A direction that has
            // ended stands at its end, from which its line settles.
            let now = record.ended ?? (moves ? clock.map { timeline.date.timeIntervalSince($0) } : nil)
            Canvas { context, size in
                // The canvas is larger than the line, so that the head and
                // its ring are not cut off at the line's edges.
                context.translateBy(x: Self.margin, y: Self.margin)
                let size = CGSize(width: size.width - 2 * Self.margin, height: size.height - 2 * Self.margin)
                guard size.width > 0, size.height > 0 else { return }
                let shape = TraceShape(record: record, now: now, rest: rest, arrivesAtOnce: reduceMotion, size: size, growth: growth, risesFromZero: risesFromZero)
                shape.draw(in: &context, color: color)
            }
            .padding(-Self.margin)
        }
    }

    private static let margin: CGFloat = 24
}

/// The geometry of the line at one moment, in a space of a size whose bottom
/// edge is a speed of zero.
struct TraceShape {
    /// The time the line grows over before it spans the width, in seconds.
    /// From then on it is pressed together as time goes on.
    static let growth: TimeInterval = 8
    /// How far the ceiling is above the highest reading.
    static let headroom = 1.12
    /// How a reading comes in: the spring that carries the line's end from
    /// the reading before to the new one.
    static let arrival = Spring.smooth(duration: 0.5)
    /// The time the ring takes to leave the head when a reading lands.
    static let ringTime: TimeInterval = 0.7
    /// The length over which the fill fades towards the head.
    static let fillFade: CGFloat = 36

    /// The readings, from the line's beginning at zero, in the space.
    let points: [CGPoint]
    /// The head: the line's end.
    let head: CGPoint
    /// The ring that leaves the head, from 0 as a reading lands to 1 as the
    /// ring is gone, or nil when there is none. It fades as the line settles.
    let ring: Double?
    let ringStrength: Double
    let size: CGSize
    /// The width of the line and the radius of its head.
    let lineWidth: CGFloat
    let headRadius: CGFloat

    /// - Parameters:
    ///   - now: The present, in seconds from the start of the test: the
    ///     moving present while the direction is measured, the moment it
    ///     ended from then on. Nil where the line stands at its last reading.
    ///   - rest: 0 while the direction is measured, 1 at rest, and between
    ///     them while the line settles.
    ///   - arrivesAtOnce: Whether a reading is drawn at its height at once,
    ///     as it is with Reduce Motion.
    ///   - risesFromZero: Whether the line begins at zero where its time
    ///     begins, or at its first reading.
    init(record: SpeedRecord, now: TimeInterval?, rest: Double, arrivesAtOnce: Bool, size: CGSize, growth: CGFloat, risesFromZero: Bool = true) {
        self.size = size
        lineWidth = 2.5 * growth
        headRadius = 4 * growth
        let headRadius = headRadius
        let readings = record.readings
        let last = readings.last?.time ?? record.began
        let present = max(now ?? last, last)

        // How far the newest reading has come in.
        let arrived: Double = if let now, !arrivesAtOnce {
            max(rest, min(1, Self.arrival.value(target: 1, time: max(0, now - last))))
        } else {
            1
        }

        // Across: the time since the direction began. The line grows from
        // the leading edge, then spans the width; at rest it ends with its
        // last reading.
        let liveEnd = max(record.began + Self.growth, present)
        let end = liveEnd + (last - liveEnd) * rest
        let span = max(end - record.began, .leastNonzeroMagnitude)
        // The head's dot ends at the trailing edge.
        let x = { (time: TimeInterval) in (size.width - headRadius) * (time - record.began) / span }

        // Up: the speed, from zero to a ceiling a little above the highest
        // reading. The ceiling moves with the reading that raises it.
        let values = readings.map(\.value)
        let highest = values.max() ?? 0
        let highestBefore = values.dropLast().max() ?? highest
        let ceiling = Self.headroom * (highestBefore + (highest - highestBefore) * arrived)
        let y = { (value: Double) in ceiling > 0 ? size.height * (1 - value / ceiling) : size.height }

        let before = values.dropLast().last ?? 0
        let newest = values.last.map { before + ($0 - before) * arrived }
        var points = risesFromZero ? [CGPoint(x: 0, y: size.height)] : []
        for (index, reading) in readings.enumerated() {
            let value = index == readings.count - 1 ? newest ?? reading.value : reading.value
            points.append(CGPoint(x: x(reading.time), y: y(value)))
        }
        self.points = points

        let headTime = present + (last - present) * rest
        head = CGPoint(x: x(headTime), y: points.last?.y ?? size.height)

        if let now, !arrivesAtOnce, !readings.isEmpty, rest < 1 {
            let age = (now - last) / Self.ringTime
            ring = age < 1 ? max(0, age) : nil
        } else {
            ring = nil
        }
        ringStrength = 1 - rest
    }

    /// - Parameter drawn: How much of the line is drawn, along its length from
    ///   its beginning: all of it, except while the welcome draws its line.
    func draw(in context: inout GraphicsContext, color: Color, drawn: CGFloat = 1) {
        var line = Path.monotone(through: points)
        if head.x > (points.last?.x ?? 0) {
            line.addLine(to: head)
        }
        // A line drawn in part ends where the drawing has come, with its head
        // there.
        var head = head
        if drawn < 1 {
            line = line.trimmedPath(from: 0, to: max(drawn, 0))
            head = line.currentPoint ?? points.first ?? head
        }

        // A faint fill below the line, which fades to nothing downwards and,
        // while the line is short of the trailing edge, towards its head.
        var area = line
        area.addLine(to: CGPoint(x: head.x, y: size.height))
        area.addLine(to: CGPoint(x: points.first?.x ?? 0, y: size.height))
        area.closeSubpath()
        let fade = min(Self.fillFade, size.width - headRadius - head.x)
        context.drawLayer { layer in
            layer.fill(
                area,
                with: .linearGradient(
                    Gradient(colors: [color.opacity(0.2), color.opacity(0)]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )
            if fade > 0 {
                layer.blendMode = .destinationOut
                layer.fill(
                    Path(CGRect(x: head.x - fade, y: 0, width: fade + 1, height: size.height)),
                    with: .linearGradient(
                        Gradient(colors: [.black.opacity(0), .black]),
                        startPoint: CGPoint(x: head.x - fade, y: 0),
                        endPoint: CGPoint(x: head.x, y: 0)
                    )
                )
            }
        }

        context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))

        if let ring {
            let radius = headRadius * (1 + 3 * ring)
            let circle = Path(ellipseIn: CGRect(x: head.x - radius, y: head.y - radius, width: 2 * radius, height: 2 * radius))
            context.stroke(circle, with: .color(color.opacity(0.5 * (1 - ring) * ringStrength)), lineWidth: 1.5)
        }
        let dot = CGRect(x: head.x - headRadius, y: head.y - headRadius, width: 2 * headRadius, height: 2 * headRadius)
        context.fill(Path(ellipseIn: dot), with: .color(color))
    }
}

extension Path {
    /// A smooth curve through points whose x rises, which stays within the
    /// heights of each pair of neighbours (a monotone cubic, after Fritsch and
    /// Carlson): a curve that overshoots would show a speed that no reading
    /// gave. It arrives level at its last point, where the line's head goes
    /// on level.
    static func monotone(through points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        guard points.count > 1 else { return path }

        // The slope of each segment, then of the curve at each point.
        let slopes = zip(points, points.dropFirst()).map { a, b in
            b.x > a.x ? (b.y - a.y) / (b.x - a.x) : 0
        }
        var tangents = [CGFloat](repeating: 0, count: points.count)
        tangents[0] = slopes[0]
        for index in 1..<points.count - 1 where slopes[index - 1] * slopes[index] > 0 {
            tangents[index] = (slopes[index - 1] + slopes[index]) / 2
        }
        for (index, slope) in slopes.enumerated() {
            guard slope != 0 else {
                tangents[index] = 0
                tangents[index + 1] = 0
                continue
            }
            let a = tangents[index] / slope, b = tangents[index + 1] / slope
            let length = (a * a + b * b).squareRoot()
            if length > 3 {
                tangents[index] = 3 / length * a * slope
                tangents[index + 1] = 3 / length * b * slope
            }
        }

        for index in 1..<points.count {
            let a = points[index - 1], b = points[index]
            let third = (b.x - a.x) / 3
            path.addCurve(
                to: b,
                control1: CGPoint(x: a.x + third, y: a.y + tangents[index - 1] * third),
                control2: CGPoint(x: b.x - third, y: b.y - tangents[index] * third)
            )
        }
        return path
    }
}
