import SwiftUI
import TsubameEngine

/// A test's page as a card that rises out of the glance of the test (issue
/// 89), as the owner chose it on 4 December 2026: the card lifts off the
/// glance, grows until it covers the screen, and the screen behind it recedes
/// and dims. Going back, the card shrinks onto the glance again.
///
/// The card is a scroll view that its host fills and places. Where the glance
/// and the page share their numbers, the same views stay in the card from the
/// glance to the page and back: the Test screen's instrument lives in its
/// card, and its two readouts are the page's two speeds. So nothing is handed
/// over at the end of a movement, and a tap during one acts at once: the
/// movement turns round from where it is. Every part of the card follows from
/// where the glance lies now and whether the card is open, so a window that
/// changes size moves the card and its way back with it.
///
/// The way back is the back button where the system puts its own: in the
/// card's header on iPhone and iPad, in the window's toolbar on the Mac. On
/// iPhone and iPad a swipe from the screen's leading edge goes back too, and
/// on the Mac Escape and Command-[ do. The host presents the page's evidence
/// (`pageEvidence`), outside the card, so that the card never waits for it.
///
/// With Reduce Motion nothing travels: the card is the whole screen from the
/// start, and its ground and the page come and go with a fade.
struct ResultCard<Content: View>: View {
    let isOpen: Bool
    /// The card while it is closed: the glance, with room around it, in the
    /// space of the geometry reader that covers the screen behind.
    let rest: CGRect
    /// Where the card's scroll view lies while the card is closed: the
    /// glance's own place, so that what lies around it can still be touched.
    let restFrame: CGRect
    /// The screen behind, which the card covers when it is open: a geometry
    /// reader that ignores the safe area.
    let canvas: GeometryProxy
    /// The safe area of the screen behind, which the canvas ignores.
    let insets: EdgeInsets
    let title: Text
    let subtitle: Text
    /// The result whose page the card holds, for its Inspector button, or nil
    /// for a page without evidence.
    let result: TestResult?
    @Binding var evidence: PageEvidence
    /// Whether the card lies over its glance, as over a row of History,
    /// rather than holding it, as the Test screen's card holds the
    /// instrument. Its ground then fades as the card lands, so that the
    /// glance shows through it.
    var coversGlance = false
    let close: () -> Void
    /// The card's content, given where the card's scroll view lies, where
    /// the page begins and how far the card is open.
    @ViewBuilder let content: (CardSpace) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // One spring carries how far the card is open, and every part of it
        // follows from that and from where the glance lies now. A change of
        // mind takes the spring over from where it is. With Reduce Motion
        // the card is open or closed at once, and only fades.
        CardBody(card: self, progress: isOpen ? 1 : 0)
            .animation(reduceMotion ? nil : CardPace.movement(opening: isOpen), value: isOpen)
    }
}

/// A card as it is drawn at each moment of its movement.
private struct CardBody<Content: View>: View, Animatable {
    let card: ResultCard<Content>
    /// How far the card is open: 0 on its glance, 1 over the screen.
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Where the card's scroll view stands, so that the way back can return
    /// to the page's top, where the glance's numbers are.
    @State private var scroll = ScrollPosition(edge: .top)
    /// How far the reader has scrolled the page, kept without drawing the
    /// card again at each step.
    @State private var scrolled = Scrolled()
    /// How far the page is drawn above the scroll view's top while the card
    /// goes back: what the reader had scrolled, which runs out with the
    /// card's spring, so that the page's top lands on the glance with the
    /// card. A scroll of the scroll view would follow a pace of its own.
    @State private var lift: CGFloat = 0
    /// Where the page's visible part ends in the window, above the tab bar.
    @State private var pageBottom: CGFloat = 0

    #if !os(macOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    var body: some View {
        let isOpen = card.isOpen
        let screen = CGRect(origin: .zero, size: card.canvas.size)
        // A spring that is turned round at speed may pass its end a little.
        let reach = CGFloat(min(max(progress, 0), 1))
        // With Reduce Motion the card does not grow: it covers the screen
        // from the start, without its ground, which then fades in.
        let shape = reduceMotion ? screen : card.rest.blend(to: screen, by: reach)
        let frame = card.restFrame.blend(to: openFrame, by: reach)
        let radius = reduceMotion ? 0 : CardPace.radius * (1 - reach)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(.background)
                .shadow(color: .black.opacity(0.18 * reach), radius: 24, y: 8)
                .frame(width: shape.width, height: shape.height)
                .offset(x: shape.minX, y: shape.minY)
                // The ground comes at once as the card lifts, and goes only
                // once the card is back on its glance.
                .animation(reduceMotion ? CardPace.fade : isOpen ? CardPace.groundIn : card.coversGlance ? CardPace.groundOffGlance : CardPace.groundOut) { ground in
                    ground.opacity(isOpen ? 1 : 0)
                }
                .allowsHitTesting(false)

            ScrollView {
                card.content(CardSpace(frame: frame, pageTop: pageTop, pageWidth: screen.insetBy(dx: Column.margin, dy: 0), progress: reduceMotion ? (isOpen ? 1 : 0) : reach))
                    .padding(.bottom, 32)
                    .offset(y: -lift)
            }
            .scrollPosition($scroll)
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top
            } action: { _, amount in
                scrolled.amount = amount
            }
            // Closed, the card's page doesn't scroll, once it is back at its
            // top: a scroll view that can't scroll can't be sent there.
            .scrollDisabled(!isOpen && lift == 0)
            .scrollIndicators(isOpen ? .automatic : .hidden)
            // The card draws only what lies within it, and the instrument's
            // lines and heads may lie a little beyond the scroll view.
            .scrollClipDisabled()
            .clipShape(CardShape(rect: shape.offsetBy(dx: -frame.minX, dy: -frame.minY), radius: radius))
            .modifier(SheetClearance(choice: shownSheetChoice, covered: sheetCovered, bottom: card.insets.bottom))
            .frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: frame.minY)

            #if !os(macOS)
            CardHeader(title: card.title, subtitle: card.subtitle, result: card.result, evidence: card.$evidence, canvas: card.canvas, insets: card.insets, close: card.close)
                .arrives(isOpen)
            #endif
        }
        .frame(width: card.canvas.size.width, height: card.canvas.size.height, alignment: .topLeading)
        #if os(macOS)
        .toolbar {
            if isOpen {
                ToolbarItem(placement: .navigation) {
                    BackButton(isReadingsOpen: isReadingsOpen, close: card.close)
                }
                if let result = card.result {
                    ToolbarItem {
                        InspectorButton(evidence: card.$evidence, result: result)
                    }
                }
            }
        }
        #else
        .swipeBack(isActive: isOpen, back: swipeBack)
        #endif
        .onChange(of: isOpen) { _, isOpen in
            if !isOpen {
                returnToTop()
            }
            // The page covers the screen, or the screen behind is back:
            // VoiceOver moves to it, as when a page is pushed.
            AccessibilityNotification.ScreenChanged(nil).post()
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.frame(in: .global).maxY
        } action: { maxY in
            pageBottom = maxY
        }
        .accessibilityAction(.escape) {
            if isOpen {
                card.close()
            }
        }
    }

    /// The card's scroll view while the card is open: the whole screen
    /// behind, under the bars at its top and bottom, which its header and the
    /// tab bar float over. On the Mac it stays below the window's toolbar, as
    /// a window's content does, and only the card's ground reaches under the
    /// toolbar: a scroll view that reaches under it takes a margin of the
    /// system's for it, which would move the instrument the card holds.
    private var openFrame: CGRect {
        #if os(macOS)
        CGRect(x: 0, y: card.insets.top, width: card.canvas.size.width, height: max(0, card.canvas.size.height - card.insets.top))
        #else
        CGRect(origin: .zero, size: card.canvas.size)
        #endif
    }

    /// Where the page begins in the canvas when the card is open: below the
    /// header on iPhone and iPad, below the window's toolbar on the Mac.
    private var pageTop: CGFloat {
        #if os(macOS)
        card.insets.top + 8
        #else
        card.insets.top + CardHeader.height + 8
        #endif
    }

    private var isSheet: Bool {
        #if os(macOS)
        false
        #else
        sizeClass == .compact
        #endif
    }

    private var isReadingsOpen: Bool {
        card.evidence.isShown && card.evidence.readings != nil
    }

    /// The chosen number while the evidence is a sheet over the card.
    private var shownSheetChoice: Metric? {
        isSheet && card.isOpen ? card.evidence.shownChoice : nil
    }

    /// How much of the page's visible part the evidence's sheet covers.
    private var sheetCovered: CGFloat {
        let visibleBottom = pageBottom - card.insets.bottom
        guard shownSheetChoice != nil, card.evidence.sheetTop < visibleBottom else { return 0 }
        return visibleBottom - card.evidence.sheetTop
    }

    /// Takes a scrolled page back to its top, where the glance's numbers
    /// are, as the card goes back. At once the scroll view stands at the top
    /// and the page is drawn as far above it as it was scrolled, so that
    /// nothing moves; from the next moment that distance runs out with the
    /// card's spring.
    private func returnToTop() {
        let amount = scrolled.amount
        guard abs(amount) > 0.5 else { return }
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            lift = amount
            scroll.scrollTo(edge: .top)
        }
        Task { @MainActor in
            withAnimation(reduceMotion ? nil : CardPace.close) {
                lift = 0
            }
        }
    }

    /// A swipe from the leading edge: back from a page of readings in the
    /// evidence's sheet, which stands clear of the edge at its half height,
    /// as in a navigation stack; otherwise back from the page.
    private func swipeBack() {
        if isSheet && isReadingsOpen {
            withAnimation(Evidence.slide) {
                card.evidence.readings = nil
            }
        } else {
            card.close()
        }
    }
}

/// How far a card's page is scrolled.
private final class Scrolled {
    var amount: CGFloat = 0
}

/// Where a card's content lies at a moment of its movement, for its host to
/// place it.
struct CardSpace {
    /// The card's scroll view, in the canvas.
    let frame: CGRect
    /// Where the page begins in the canvas when the card is open.
    let pageTop: CGFloat
    /// The room the page has across the canvas, between its margins.
    let pageWidth: CGRect
    /// How far the card is open: 0 on its glance, 1 over the screen.
    let progress: CGFloat

    /// A value on the way from where it is while the card is closed to
    /// where it is while the card is open.
    func blend(_ closed: CGFloat, _ open: CGFloat) -> CGFloat {
        closed + (open - closed) * progress
    }
}

extension CGRect {
    /// The rectangle a share of the way to another.
    fileprivate func blend(to other: CGRect, by share: CGFloat) -> CGRect {
        CGRect(
            x: minX + (other.minX - minX) * share,
            y: minY + (other.minY - minY) * share,
            width: width + (other.width - width) * share,
            height: height + (other.height - height) * share
        )
    }
}

/// The pace of a result's card, as the owner chose it: half a second to open
/// and a little less to close, a smooth spring that does not bounce. What
/// comes and goes around the card is quicker. The page's parts that the
/// glance doesn't show arrive once the card has grown most of its way, and
/// leave at once when it goes back; the glance's own parts leave before the
/// page's arrive, and come back after the page's have left, so that no number
/// is on the screen twice.
nonisolated enum CardPace {
    static let open = Animation.smooth(duration: 0.5)
    static let close = Animation.smooth(duration: 0.42)
    static let arrival = Animation.easeOut(duration: 0.25).delay(0.28)
    static let departure = Animation.easeIn(duration: 0.12)
    /// The card's ground: at once as the card lifts, and once the card is
    /// back on its glance.
    static let groundIn = Animation.easeOut(duration: 0.15)
    static let groundOut = Animation.easeOut(duration: 0.15).delay(0.32)
    /// The ground of a card that lies over its glance: it fades while the
    /// card lands, so that the glance shows through it.
    static let groundOffGlance = Animation.easeOut(duration: 0.22).delay(0.2)
    /// With Reduce Motion, how the card and the screen behind it fade.
    static let fade = Animation.easeInOut(duration: 0.3)
    /// How small the screen behind an open card is drawn.
    static let recededScale: CGFloat = 0.94
    /// The radius of a card's corners while it lies on its glance.
    static let radius: CGFloat = 28
    /// The name of the space of the screen behind a card, around whose
    /// middle it recedes.
    static let screen = "screenBehindCard"

    /// The movement of what changes as the card opens or closes.
    static func movement(opening: Bool) -> Animation {
        opening ? open : close
    }

    /// How a part of the page that the glance doesn't show comes or goes.
    static func page(arriving: Bool) -> Animation {
        arriving ? arrival : departure
    }

    /// How a part of the glance whose number the page shows in its own
    /// place goes and comes back: it leaves at once as the card lifts, and
    /// comes back while the card returns, once the page's parts have left,
    /// so that the glance is whole as the card lands.
    static func glance(returning: Bool) -> Animation {
        returning ? .easeOut(duration: 0.25).delay(0.15) : .easeIn(duration: 0.12)
    }
}

extension View {
    /// Draws the screen behind an open card smaller, around its middle, or,
    /// for a part of the screen, around the middle of the space named
    /// `CardPace.screen`. With Reduce Motion it stays as it is.
    func recedes(behindCard isOpen: Bool, isPart: Bool = false) -> some View {
        modifier(Receding(isReceding: isOpen, isPart: isPart))
    }

    /// Dims the screen behind an open card, which takes no touch and is
    /// hidden from VoiceOver meanwhile.
    func dims(behindCard isOpen: Bool) -> some View {
        modifier(Dimming(isDimmed: isOpen))
    }

    /// Shows a part of a card's page that its glance doesn't show while the
    /// card is open: it arrives once the card has grown most of its way, and
    /// leaves at once. Only its opacity follows that pace; where it lies
    /// moves with the card. Meanwhile it takes no touch and is hidden from
    /// VoiceOver.
    func arrives(_ isShown: Bool) -> some View {
        animation(CardPace.page(arriving: isShown)) { part in
            part.opacity(isShown ? 1 : 0)
        }
        .allowsHitTesting(isShown)
        .accessibilityHidden(!isShown)
    }
}

extension View {
    /// Shows a part of a card's glance whose number the open page shows in
    /// its own place, such as a readout's caption: it leaves as the card
    /// lifts and comes back as the card returns, in the card's one movement.
    /// Only its opacity follows that pace; where it lies moves with the
    /// card. While it is gone it takes no touch and is hidden from VoiceOver.
    func glancePart(shown isShown: Bool) -> some View {
        animation(CardPace.glance(returning: isShown)) { part in
            part.opacity(isShown ? 1 : 0)
        }
        .allowsHitTesting(isShown)
        .accessibilityHidden(!isShown)
    }
}

private struct Receding: ViewModifier {
    let isReceding: Bool
    let isPart: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let scale = isReceding && !reduceMotion ? CardPace.recededScale : 1
        if isPart {
            content
                .animation(CardPace.movement(opening: isReceding)) { view in
                    view.visualEffect { content, proxy in
                        let screen = proxy.bounds(of: .named(CardPace.screen)) ?? CGRect(origin: .zero, size: proxy.size)
                        let anchor = UnitPoint(
                            x: proxy.size.width > 0 ? screen.midX / proxy.size.width : 0.5,
                            y: proxy.size.height > 0 ? screen.midY / proxy.size.height : 0.5
                        )
                        return content.scaleEffect(scale, anchor: anchor)
                    }
                }
        } else {
            content
                .animation(CardPace.movement(opening: isReceding)) { view in
                    view.scaleEffect(scale)
                }
        }
    }
}

private struct Dimming: ViewModifier {
    let isDimmed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay {
                Color.black
                    .animation(reduceMotion ? CardPace.fade : CardPace.movement(opening: isDimmed)) { dim in
                        dim.opacity(isDimmed ? 0.12 : 0)
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            .allowsHitTesting(!isDimmed)
            .accessibilityHidden(isDimmed)
    }
}

/// A rectangle with rounded corners at any place in its space, animated as
/// one value, so that it moves with what it clips.
private nonisolated struct CardShape: Shape {
    var rect: CGRect
    var radius: CGFloat

    var animatableData: AnimatablePair<CGRect.AnimatableData, CGFloat> {
        get { AnimatablePair(rect.animatableData, radius) }
        set {
            rect.animatableData = newValue.first
            radius = newValue.second
        }
    }

    func path(in _: CGRect) -> Path {
        Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
    }
}

/// Keeps the chosen number of a card's page in sight above the evidence's
/// sheet, which covers the lower part of the page. What the sheet covers is
/// added to the scroll view's safe area, so that every number can be scrolled
/// above the sheet, and the system scrolls a chosen number that the sheet
/// would hide, or that is under the card's header, as little as it takes to
/// show it whole.
private struct SheetClearance: ViewModifier {
    /// The chosen number, while the evidence is a sheet; nil otherwise.
    let choice: Metric?
    /// How much of the page's visible part the sheet covers.
    let covered: CGFloat
    /// The safe area below the card's page: the tab bar.
    let bottom: CGFloat

    func body(content: Content) -> some View {
        ScrollViewReader { reader in
            content
                // The canvas has no safe area of its own: the card keeps
                // clear of the tab bar, and of the sheet.
                .safeAreaPadding(.bottom, bottom + (covered > 0 ? covered + Self.air : 0))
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

    /// Scrolls the chosen number into sight, if the sheet or the header hides
    /// any of it.
    private func reveal(with reader: ScrollViewProxy) {
        guard let choice else { return }
        withAnimation(.smooth(duration: 0.35)) {
            reader.scrollTo(choice)
        }
    }

    /// The space a chosen number keeps from the sheet.
    private static let air: CGFloat = 16
}

#if os(macOS)
/// The way back from a card's page on the Mac: the toolbar's back button,
/// with Command-[, and Escape. While a page of readings is open in the
/// evidence, Command-[ goes back from it instead, with the evidence's own
/// button.
private struct BackButton: View {
    let isReadingsOpen: Bool
    let close: () -> Void

    var body: some View {
        Button(action: close) {
            Label {
                Text("Back", comment: "The button that goes back from a test's page to what it opened from: the Test screen, or History's list.")
            } icon: {
                Image(systemName: "chevron.backward")
            }
        }
        .keyboardShortcut(isReadingsOpen ? nil : KeyboardShortcut("[", modifiers: .command))
        .background {
            // Escape, a second key for the same button.
            Button(action: close) {
                EmptyView()
            }
            .keyboardShortcut(.cancelAction)
            .opacity(0)
            .accessibilityHidden(true)
        }
    }
}
#else
/// The head of a card's page on iPhone and iPad, where the system puts a
/// navigation bar: the back button at its leading end, the date and the time
/// of the test with the server and the connection below them, and where the
/// window is wide the Inspector button at its trailing end. It stays while
/// the page scrolls under it, on a ground of its own.
private struct CardHeader: View {
    let title: Text
    let subtitle: Text
    let result: TestResult?
    @Binding var evidence: PageEvidence
    let canvas: GeometryProxy
    let insets: EdgeInsets
    let close: () -> Void

    var body: some View {
        let leading = Self.leading(in: canvas, row: insets.top...(insets.top + Self.height))
        HStack(spacing: 8) {
            Button(action: close) {
                Label {
                    Text("Back", comment: "The button that goes back from a test's page to what it opened from: the Test screen, or History's list.")
                } icon: {
                    Image(systemName: "chevron.backward")
                        .fontWeight(.semibold)
                        .frame(width: HeaderButton.icon, height: HeaderButton.icon)
                }
                .labelStyle(.iconOnly)
            }
            .buttonBorderShape(.circle)
            .modifier(HeaderButton())
            Spacer(minLength: 0)
            if let result {
                InspectorButton(evidence: $evidence, result: result)
                    .labelStyle(HeaderButton.IconOnly())
                    .buttonBorderShape(.circle)
                    .modifier(HeaderButton())
            }
        }
        .overlay {
            VStack(spacing: 1) {
                title
                    .font(.headline)
                subtitle
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            // A date and a time are long: at the larger text sizes they
            // narrow a little rather than lose their end.
            .minimumScaleFactor(0.75)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .padding(.horizontal, 56 + max(leading, 16))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
        .padding(.leading, leading)
        .padding(.trailing, 16)
        .frame(height: Self.height)
        .padding(.top, insets.top)
        .frame(maxWidth: .infinity, alignment: .top)
        .background(alignment: .top) {
            // The page scrolls under the header, whose ground covers it and
            // fades into it below the header's edge.
            let solid = insets.top + Self.height
            Rectangle()
                .fill(.background)
                .frame(height: solid + Self.fade)
                .mask {
                    LinearGradient(stops: [.init(color: .black, location: solid / (solid + Self.fade)), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
                }
                .allowsHitTesting(false)
        }
    }

    /// Where the header's buttons begin: clear of what covers the window's
    /// top leading corner in their row, such as the controls of an iPad
    /// window, which the system says from 27.1 on. What lies across the top
    /// or in its middle, such as an iPhone's status bar, leaves the row's
    /// leading end free.
    private static func leading(in canvas: GeometryProxy, row: ClosedRange<CGFloat>) -> CGFloat {
        let margin: CGFloat = 16
        guard #available(iOS 27.1, *) else { return margin }
        let covering = canvas.reservedRegions(kind: .occlusion)
            .map(\.frame)
            .filter { $0.maxY > row.lowerBound && $0.minY < row.upperBound && $0.maxX < canvas.size.width / 2 }
            .map(\.maxX)
            .max()
        return covering.map { max(margin, $0 + 8) } ?? margin
    }

    static let height: CGFloat = 56
    /// How far below its edge the header's ground fades into the page.
    private static let fade: CGFloat = 16
}

/// A glass button in a card's header, a circle the size of those of the
/// system's bars. Like them, it stops growing with the text size before the
/// accessibility sizes, and shows its name in the large content viewer
/// instead.
private struct HeaderButton: ViewModifier {
    func body(content: Content) -> some View {
        content
            .buttonStyle(.glass)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityShowsLargeContentViewer()
    }

    /// The side of the square the symbol stands in, which gives the circle
    /// the system's 44 points.
    static let icon: CGFloat = 30

    /// A label shown as its symbol alone, in that square.
    struct IconOnly: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.icon
                .frame(width: HeaderButton.icon, height: HeaderButton.icon)
        }
    }
}
#endif
