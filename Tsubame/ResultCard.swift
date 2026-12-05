import SwiftUI
import TsubameEngine

/// A test's page as a card that rises out of the glance of the test (issue
/// 89): the card lifts off the glance, grows until it covers the screen, and
/// the screen behind it recedes and dims. Going back, the card shrinks onto
/// the glance again.
///
/// The card is a scroll view that its host fills and places. Where the glance
/// and the page share their numbers, the same views stay in the card from the
/// glance to the page and back: the Test screen's instrument lives in its
/// card, and its two readouts are the page's two speeds. So nothing is handed
/// over at the end of a movement, and a tap during one acts at once: the
/// movement turns round from where it is. Every part of the card follows from
/// where the glance lies now and how far the card is open, so a window that
/// changes size moves the card and its way back with it.
///
/// The way back is the back button where the system puts its own: in the
/// card's header on iPhone and iPad, in the window's toolbar on the Mac. On
/// iPhone and iPad a swipe from the screen's leading edge goes back too, and
/// on the Mac Escape and Command-[ do. Each page begins with no evidence open,
/// and its evidence closes as it goes. The host presents the evidence
/// (`CardHost`), outside the card, so that the card never waits for it.
///
/// With Reduce Motion the card covers the screen from the start, and its
/// ground and the page fade in and out.
struct ResultCard<Content: View>: View {
    let isOpen: Bool
    /// The card's shape while it is closed: the glance, with room around it,
    /// in the space of the canvas.
    let restShape: CGRect
    /// Where the card's scroll view lies while the card is closed: the
    /// glance's own place, so that what lies around it can still be touched.
    let restFrame: CGRect
    /// The screen behind, which the card covers when it is open: a geometry
    /// reader that ignores the safe area at the top and the bottom.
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
    /// Opens the card again, from a tap on it while it goes back.
    let reopen: () -> Void
    let close: () -> Void
    /// The card's content, given where the card's scroll view lies, where
    /// the page begins and how far the card is open.
    @ViewBuilder let content: (CardSpace) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // One spring carries how far the card is open, and every part of the
        // card follows from that and from where its glance lies now. A change
        // of mind takes the spring over from where it is.
        CardBody(card: self, progress: isOpen ? 1 : 0)
            .animation(reduceMotion ? CardPace.fade : CardPace.movement(opening: isOpen), value: isOpen)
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
    @Environment(\.evidenceIsSheet) private var evidenceIsSheet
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

    var body: some View {
        let isOpen = card.isOpen
        let screen = CGRect(origin: .zero, size: card.canvas.size)
        // A spring that is turned round at speed may pass its end a little.
        let reach = CGFloat(min(max(progress, 0), 1))
        // With Reduce Motion the card does not grow: it covers the screen
        // from the start, without its ground, which then fades in.
        let shape = reduceMotion ? screen : card.restShape.blend(to: screen, by: reach)
        let frame = card.restFrame.blend(to: openFrame, by: reach)
        let radius = reduceMotion ? 0 : CardPace.radius * (1 - reach)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(CardPace.ground)
                .shadow(color: .black.opacity(CardPace.shadow * reach), radius: 24, y: 8)
                .frame(width: shape.width, height: shape.height)
                .offset(x: shape.minX, y: shape.minY)
                // The ground comes at once as the card lifts, and goes only
                // once the card is back on its glance.
                .animation(reduceMotion ? CardPace.fade : isOpen ? CardPace.groundIn : card.coversGlance ? CardPace.groundOffGlance : CardPace.groundOut) { ground in
                    ground.opacity(isOpen ? 1 : 0)
                }
                .allowsHitTesting(false)

            ScrollView {
                card.content(CardSpace(frame: frame, pageTop: pageTop, pageRoom: screen.insetBy(dx: Column.margin, dy: 0), progress: reach))
                    .padding(.bottom, CardPace.pageEnd)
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
            // Not while the card moves, when the scroll view's size changes
            // at each step and the Mac would show its scroll bar.
            .scrollIndicators(isOpen && reach == 1 ? .automatic : .hidden)
            // The card draws only what lies within it, and the instrument's
            // lines and heads may lie a little beyond the scroll view.
            .scrollClipDisabled()
            .clipShape(CardShape(rect: shape.offsetBy(dx: -frame.minX, dy: -frame.minY), radius: radius))
            .modifier(SheetClearance(
                choice: evidenceIsSheet && isOpen ? card.evidence.shownChoice : nil,
                sheetTop: card.evidence.sheetTop,
                pageBottom: card.canvas.frame(in: .global).maxY - card.insets.bottom,
                bottom: card.insets.bottom
            ))
            .frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: frame.minY)
            // A scroll view takes touches across its whole frame, which
            // covers what lies around the glance while the card goes back:
            // until it lies on its glance again, touches go to the screen
            // behind, which turns the card round where the glance is.
            .allowsHitTesting(isOpen || reach == 0)

            // While the card goes back, a tap on it turns it round, rather
            // than reach what it still covers, such as the Start button.
            if !isOpen && reach > 0 {
                Color.clear
                    .contentShape(CardShape(rect: shape, radius: radius))
                    .onTapGesture(perform: card.reopen)
                    .accessibilityHidden(true)
            }

            #if !os(macOS)
            // Only while the card is open or moving, so that nothing of it is
            // there to VoiceOver on the screen behind. It shows once the card
            // has grown most of its way, and leaves as soon as it goes back:
            // its strength follows how far the card is open.
            if isOpen || reach > 0 {
                CardHeader(title: card.title, subtitle: card.subtitle, result: card.result, evidence: card.$evidence, canvas: card.canvas, insets: card.insets, close: card.close)
                    .opacity(Double(min(max((reach - 0.7) / 0.25, 0), 1)))
                    .allowsHitTesting(isOpen)
                    .accessibilityHidden(!isOpen)
            }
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
            if isOpen {
                // A page begins with nothing of an earlier page's evidence.
                card.evidence = PageEvidence()
            } else {
                withAnimation(reduceMotion ? CardPace.fade : CardPace.close) {
                    card.evidence.isShown = false
                }
                returnToTop()
            }
            // The page covers the screen, or the screen behind is back:
            // VoiceOver moves to it, as when a page is pushed.
            AccessibilityNotification.ScreenChanged(nil).post()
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

    private var isReadingsOpen: Bool {
        card.evidence.isShown && card.evidence.readings != nil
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
        // A little quicker than the card, so that the page's top is inside
        // the card before the card's edge comes down past it.
        Task { @MainActor in
            withAnimation(reduceMotion ? nil : CardPace.lift) {
                lift = 0
            }
        }
    }

    /// A swipe from the leading edge: back from a page of readings in the
    /// evidence's sheet, which stands clear of the edge at its half height,
    /// as in a navigation stack; otherwise back from the page.
    private func swipeBack() {
        if evidenceIsSheet && isReadingsOpen {
            withAnimation(Evidence.slide) {
                card.evidence.readings = nil
            }
        } else {
            card.close()
        }
    }
}

/// A screen with a test's page over it as a card (`ResultCard`): the screen,
/// which publishes where its glances lie under a preference key, and over it
/// a canvas the size of the screen, in which the host draws the card from
/// where the glance lies. Behind the open card the screen dims and takes no
/// touch, and the page's evidence stands beside the card or over it.
struct CardHost<Key: PreferenceKey, Screen: View, Card: View>: View {
    let isOpen: Bool
    @Binding var evidence: PageEvidence
    /// The result whose page the card holds, while it is open; nil for a
    /// page without evidence.
    let result: TestResult?
    /// The screen, given the width of its whole place, beside the evidence
    /// too where the evidence stands beside the page.
    @ViewBuilder let screen: (CGFloat) -> Screen
    /// The card, given what the screen published, the canvas and the safe
    /// area of the screen, which the canvas ignores.
    @ViewBuilder let card: (Key.Value, GeometryProxy, EdgeInsets) -> Card

    init(
        _ key: Key.Type,
        isOpen: Bool,
        evidence: Binding<PageEvidence>,
        result: TestResult?,
        @ViewBuilder screen: @escaping (CGFloat) -> Screen,
        @ViewBuilder card: @escaping (Key.Value, GeometryProxy, EdgeInsets) -> Card
    ) {
        self.isOpen = isOpen
        _evidence = evidence
        self.result = result
        self.screen = screen
        self.card = card
    }

    var body: some View {
        GeometryReader { place in
            screen(place.size.width)
                .dims(behindCard: isOpen)
                .overlayPreferenceValue(Key.self) { value in
                    GeometryReader { canvas in
                        card(value, canvas, place.safeAreaInsets)
                    }
                    // Under the bars at the top and the bottom, and beside
                    // the evidence where it stands beside the page.
                    .ignoresSafeArea(edges: .vertical)
                    // The card's glance comes first to VoiceOver, before
                    // what lies around it: on the Test screen the readouts
                    // before the status line and Start.
                    .accessibilitySortPriority(1)
                }
                .accessibilityElement(children: .contain)
                .pageEvidence($evidence, of: isOpen ? result : nil)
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
    /// The room across the canvas between the page's margins: its left and
    /// right edges.
    let pageRoom: CGRect
    /// How far the card is open: 0 on its glance, 1 over the screen.
    let progress: CGFloat

    /// Whether the page has arrived: the card has grown most of its way, and
    /// the page's numbers, which arrive then, open their evidence.
    var hasArrived: Bool {
        progress >= 0.9
    }

    /// A value on the way from where it is while the card is closed to
    /// where it is while the card is open.
    func blend(_ closed: CGFloat, _ open: CGFloat) -> CGFloat {
        closed + (open - closed) * progress
    }

    /// Lays out the card's content in a column of a width whose top leading
    /// corner lies at a point of the canvas.
    func place(_ content: some View, x: CGFloat, y: CGFloat, width: CGFloat) -> some View {
        content
            .frame(width: width, alignment: .leading)
            .padding(.leading, x - frame.minX)
            .padding(.top, y - frame.minY)
            .frame(maxWidth: .infinity, alignment: .leading)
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

/// The pace and the look of a result's card: half a second to open and a
/// little less to close, a smooth spring that does not bounce. What
/// comes and goes around the card is quicker. The page's parts that the
/// glance doesn't show arrive once the card has grown most of its way, and
/// leave at once when it goes back; the glance's own parts leave before the
/// page's arrive, and come back after the page's have left, so that no number
/// is on the screen twice.
nonisolated enum CardPace {
    static let open = Animation.smooth(duration: 0.5)
    static let close = Animation.smooth(duration: 0.42)
    /// How a scrolled page returns to its top as the card goes back.
    static let lift = Animation.smooth(duration: 0.3)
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
    /// How small the screen behind an open card is drawn, and how dark.
    static let recededScale: CGFloat = 0.94
    static let dimming = 0.12
    /// The radius of a card's corners while it lies on its glance, and the
    /// strength of its shadow over the screen.
    static let radius: CGFloat = 28
    static let shadow = 0.18
    /// The space below the end of a card's page.
    static let pageEnd: CGFloat = 32

    /// The card's ground: the page's background where the light shows the
    /// card above the dimmed screen, and a raised surface in the dark, as a
    /// sheet's is, so that its edge shows against the screen behind it
    /// through the whole movement.
    static var ground: Color {
        #if os(macOS)
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .underPageBackgroundColor : .windowBackgroundColor
        })
        #else
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? .secondarySystemBackground : .systemBackground
        })
        #endif
    }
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
        returning ? glanceReturn : departure
    }

    private static let glanceReturn = Animation.easeOut(duration: 0.25).delay(0.15)
}

/// A part of a card that shows only while the card is closed or only while it
/// is open, and the pace at which it comes and goes.
enum CardPart {
    /// A part of the page that the glance doesn't show (`CardPace.page`).
    case page
    /// A part of the glance whose number the page shows in its own place
    /// (`CardPace.glance`).
    case glance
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

    /// Shows a part of a card at its pace (`CardPart`). Only its opacity
    /// follows that pace; where it lies moves with the card. While it is
    /// gone it takes no touch and is hidden from VoiceOver.
    func cardPart(_ part: CardPart, shown isShown: Bool) -> some View {
        animation(part == .page ? CardPace.page(arriving: isShown) : CardPace.glance(returning: isShown)) { view in
            view.opacity(isShown ? 1 : 0)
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
                        dim.opacity(isDimmed ? CardPace.dimming : 0)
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
    /// Where the sheet begins in the window, and where the page's visible
    /// part ends, above the tab bar.
    let sheetTop: CGFloat
    let pageBottom: CGFloat
    /// The safe area below the card's page: the tab bar.
    let bottom: CGFloat

    func body(content: Content) -> some View {
        let covered = choice == nil ? 0 : max(0, pageBottom - sheetTop)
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

extension Text {
    /// The name of the way back from a card's page.
    fileprivate static var back: Text {
        Text("Back", comment: "The button that goes back from a test's page to what it opened from: the Test screen, or History's list.")
    }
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
                Text.back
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
                    Text.back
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
                .fill(CardPace.ground)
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
