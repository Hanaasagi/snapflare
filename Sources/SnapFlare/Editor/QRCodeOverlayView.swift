import AppKit
import Combine
import SwiftUI

/// The line round the code the pointer is on (F-019, M11.3): a blue edge a few points outside the
/// code, and a light tint inside it, so that with several codes in the picture it is clear which
/// one the card is about. It takes no mouse.
///
/// PARKED (outline round the code under the pointer): nothing shows it. The owner found, at the
/// acceptance of M11.3, that a mask and a border on the code get in the way of looking at it. The
/// overlay has the places where it was put, commented out, and `QRCodeGeometry.outlineFrame` and
/// `QRCodeHover.outlined` say where and for which code, for the day it is wanted again.
final class QRCodeOutlineView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 2
        layer?.borderColor = QRCodePalette.line(alpha: 1).cgColor
        layer?.backgroundColor = QRCodePalette.line(alpha: 0.1).cgColor
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// What is put over a picture that has QR codes in it (F-019, M11.3): a badge on each of the codes
/// that are in the part of the picture that is kept, while the button of the tool is on, and the
/// card of the code whose badge the pointer is on. The code itself has nothing over it: no line and
/// no tint (see `QRCodeOutlineView`).
///
/// One view for both places the tool is in: the editor, where it lies over the scroll view, and
/// the editing in place, where it lies over the display. Where a code is, and what can be seen of
/// it, are told by whoever holds it (`place`, `badgeArea`, `cardArea`), and it asks the model of
/// the scan and the hover model what to show. It is as large as what it lies on and lets the mouse
/// through everywhere but on the badges and the card, so the picture keeps every other click.
///
/// A badge is as large at every zoom (`QRCodeGeometry`), and is not cut by the edge of the
/// picture; the card is kept inside `cardArea`, under its badge or over it, and stays on the side
/// it first had while it grows or folds, as far as there is room there. The pointer on a badge
/// brings the card up after a moment, and the pointer on the card keeps it (`QRCodeHover`).
@MainActor
final class QRCodeOverlayView: NSView {
    /// What Copy and Open do. The editor and the editing in place give their own: the second ends
    /// the session before the browser is opened, since its panel covers the display.
    struct Actions {
        var copy: (String) -> Void
        var open: (URL) -> Void

        static var system: Actions {
            Actions(
                copy: { text in
                    let board = NSPasteboard.general
                    board.clearContents()
                    board.setString(text, forType: .string)
                },
                open: { NSWorkspace.shared.open($0) })
        }
    }

    let scan: QRCodeScan
    let hover: QRCodeHover

    /// Where the code at `rect`, which is in the points of the picture, is in the points of this
    /// view, with its origin at the top left.
    var place: (CGRect) -> CGRect = { $0 }
    /// The part of this view in which a badge can be seen: what can be seen of the picture.
    var badgeArea: () -> CGRect = { .zero }
    /// The part of this view in which a card is kept.
    var cardArea: () -> CGRect = { .zero }
    /// What a badge is not put under, in the points of this view: the controls that are over the
    /// picture. A badge that one of them would cover is not shown.
    var obstacles: () -> [CGRect] = { [] }
    /// What the scroll wheel of the mouse is passed to when it turns over a badge.
    weak var scrollTarget: NSView?

    private let actions: Actions
    private let locale: Locale
    private let scheduler: any Scheduler
    // PARKED (outline round the code under the pointer): the line round the code that the pointer
    // is on.
    //
    // let outline = QRCodeOutlineView(frame: .zero)
    /// One badge for each code that is shown, and the ones that are hidden: those whose codes are
    /// not to be seen now. Kept, so that a badge is not made again each time the codes change.
    private(set) var badges: [QRBadgeView] = []
    /// The card that is up, and which code it is of, and which of the codes that is.
    private(set) var card: QRCardHostingView<AnyView>?
    private var cardOf: (index: Int, code: QRCode)?
    var cardIndex: Int? { cardOf?.index }
    /// What the card keeps: whether it is shown all, and how much room it has.
    private(set) var cardModel: QRCardModel?
    /// Which side of its badge the card is on, once it has been put: it stays there while it fits.
    private var cardSide: QRCodeGeometry.CardSide?
    private var subscriptions: Set<AnyCancellable> = []
    /// What the card that is up is listened to by: it goes with the card.
    private var cardSubscriptions: Set<AnyCancellable> = []
    private var followers: Set<AnyCancellable> = []
    private var monitor: Any?
    /// Whether clicks and keys are watched: while a card is kept up, and only in a window.
    var isWatching: Bool { monitor != nil }
    private var isRefreshing = false
    private var needsAnotherRefresh = false

    /// - Parameters:
    ///   - scan: The codes of the picture and whether they are shown.
    ///   - hover: Which card is up.
    ///   - actions: What Copy and Open do.
    ///   - locale: The language of the names and of the card.
    ///   - scheduler: What the card's "Copied" is timed by.
    init(
        scan: QRCodeScan, hover: QRCodeHover? = nil, actions: Actions = .system,
        locale: Locale = .current, scheduler: any Scheduler = MainScheduler()
    ) {
        self.scan = scan
        self.hover = hover ?? QRCodeHover(scheduler: scheduler)
        self.actions = actions
        self.locale = locale
        self.scheduler = scheduler
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        // PARKED (outline round the code under the pointer): addSubview(outline)

        scan.changed
            .sink { [weak self] in
                MainActor.assumeIsolated { self?.refresh() }
            }
            .store(in: &subscriptions)
        self.hover.changed
            .sink { [weak self] in
                MainActor.assumeIsolated { self?.refresh() }
            }
            .store(in: &subscriptions)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The y axis points down, as it does for the rectangles the badges are put by.
    override var isFlipped: Bool { true }

    // MARK: Following

    /// Puts the badges by `scrollView`, which holds the picture they are on: they go with it when
    /// it is scrolled, zoomed or made larger.
    func follow(_ scrollView: NSScrollView) {
        scrollTarget = scrollView
        followers.removeAll()
        let clip = scrollView.contentView
        clip.postsBoundsChangedNotifications = true
        clip.postsFrameChangedNotifications = true
        for name in [NSView.boundsDidChangeNotification, NSView.frameDidChangeNotification] {
            NotificationCenter.default.publisher(for: name, object: clip)
                .sink { [weak self] _ in
                    MainActor.assumeIsolated { self?.refresh() }
                }
                .store(in: &followers)
        }
        refresh()
    }

    override func layout() {
        super.layout()
        refresh()
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        refresh()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateMonitor()
    }

    // MARK: Where everything is

    /// Puts the badges and the card where the codes are now, and takes away what the codes do not
    /// call for.
    func refresh() {
        // What is done here can make the hover model say something (a card whose code has gone),
        // which comes back here; it is done once more when this is over.
        guard !isRefreshing else {
            needsAnotherRefresh = true
            return
        }
        isRefreshing = true
        defer {
            isRefreshing = false
            if needsAnotherRefresh {
                needsAnotherRefresh = false
                refresh()
            }
        }

        let codes = scan.isOn ? scan.visibleCodes : []
        hover.codesChanged(count: codes.count)
        dismissCardOfAnotherCode(among: codes)
        let area = badgeArea()
        let covered = obstacles()
        let placed = codes.map { place($0.rect) }
        let frames = placed.map { code -> CGRect? in
            guard let frame = QRCodeGeometry.badgeFrame(forCode: code, visible: area) else {
                return nil
            }
            return covered.contains { $0.intersects(frame) } ? nil : frame
        }

        while badges.count < codes.count { addBadge() }
        while badges.count > codes.count { badges.removeLast().removeFromSuperview() }
        for (index, badge) in badges.enumerated() {
            let frame = frames[index]
            badge.isHidden = frame == nil
            guard let frame else { continue }
            if badge.frame != frame { badge.frame = frame }
            badge.setHovered(hover.hovered == index)
            badge.setNames(
                label: QRCodeText.badgeLabel(index: index + 1, of: codes.count, locale: locale),
                hint: QRCodeText.badgeHint(locale: locale))
        }
        // PARKED (outline round the code under the pointer): placeOutline(placed: placed,
        // frames: frames)
        placeCard(codes: codes, frames: frames)
        updateMonitor()
    }

    private func addBadge() {
        let badge = QRBadgeView(side: QRCodeGeometry.badgeSide)
        let index = badges.count
        badge.onHover = { [weak self] entered in
            guard let self else { return }
            if entered {
                hover.badgeEntered(index)
            } else {
                hover.badgeExited(index)
            }
        }
        badge.onPress = { [weak self] in self?.hover.badgePressed(index) }
        badges.append(badge)
        addSubview(badge)
    }

    // PARKED (outline round the code under the pointer): the outline was put on the code that
    // `hover.outlined` names, when that code has its badge shown, and hidden otherwise.
    //
    // private func placeOutline(placed: [CGRect], frames: [CGRect?]) {
    //     guard let index = hover.outlined, index < placed.count, frames[index] != nil else {
    //         outline.isHidden = true
    //         return
    //     }
    //     outline.frame = QRCodeGeometry.outlineFrame(forCode: placed[index])
    //     outline.isHidden = false
    // }

    /// A card is of the code that it was made for. When the codes change so that another code is
    /// at its number (a crop that took its code away and left a different one in its place), the
    /// card goes, instead of telling what another code says under the badge of this one.
    private func dismissCardOfAnotherCode(among codes: [QRCode]) {
        guard let index = hover.shown, let cardOf, cardOf.index == index else { return }
        // There is no code at that number when `first` is nil, and then it is not the card's.
        if codes.dropFirst(index).first != cardOf.code { hover.dismiss() }
    }

    private func placeCard(codes: [QRCode], frames: [CGRect?]) {
        guard let index = hover.shown, index < codes.count, let badge = frames[index] else {
            removeCard()
            // A card is up while its badge is shown. When the badge is not (a control is over it,
            // or it is out of view), the card goes for good: it is not kept to come back with the
            // badge, unseen, with Esc spent on it.
            if hover.shown != nil { hover.dismiss() }
            return
        }
        if cardIndex != index || card == nil {
            makeCard(for: codes[index], index: index, of: codes.count)
        }
        guard let card, let model = cardModel else { return }
        // The card is put on the side of its badge that it is on, as long as it fits there: it
        // is told how much room that side has, and says how large it is then. A card that moved
        // to the other side when it grew went away from the pointer that was on it.
        let placement = QRCodeGeometry.cardPlacement(
            badge: badge, within: cardArea(), keeping: cardSide
        ) { room in
            if model.availableHeight != room { model.availableHeight = room }
            card.layoutSubtreeIfNeeded()
            return card.fittingSize
        }
        cardSide = placement.side
        if card.frame != placement.frame { card.frame = placement.frame }
        card.isHidden = false
    }

    private func makeCard(for code: QRCode, index: Int, of count: Int) {
        removeCard()
        let model = QRCardModel(scheduler: scheduler)
        let view = cardView(for: code, index: index, of: count, model: model)
        let host = QRCardHostingView(rootView: AnyView(view.environment(\.locale, locale)))
        host.sizingOptions = [.intrinsicContentSize]
        host.safeAreaRegions = []
        host.wantsLayer = true
        Self.lift(host)
        host.onHover = { [weak self] entered in
            if entered {
                self?.hover.cardEntered()
            } else {
                self?.hover.cardExited()
            }
        }
        host.onSizeChange = { [weak self] in self?.needsLayout = true }
        // SwiftUI tells through the hosting view that the card has another size, but not always
        // (a window that no screen shows does not), and a card that is not placed again keeps
        // the size it had. So the card is placed again when it is shown all or folded: this is
        // the only thing that changes its size, besides the room it is given.
        model.$isExpanded
            .dropFirst()
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.needsLayout = true }
            }
            .store(in: &cardSubscriptions)
        addSubview(host)
        card = host
        cardModel = model
        cardOf = (index, code)
    }

    /// The card of the code at `index`, of `count`, with `model` to hold what it keeps: what it
    /// says of the code, which of the codes it is, and what its two buttons do.
    func cardView(for code: QRCode, index: Int, of count: Int, model: QRCardModel)
        -> QRCodeCardView
    {
        QRCodeCardView(
            payload: code.payload,
            position: QRCodeCardView.position(ofCode: index, in: count), model: model,
            onCopy: { [weak self, weak model] in
                self?.copy(code)
                model?.copied()
            },
            onOpen: { [weak self] in self?.open(code) })
    }

    // MARK: What the card does

    /// Copy: all that the code says is put on the pasteboard, as it says it. A code that says
    /// nothing that can be read has nothing to copy.
    func copy(_ code: QRCode) {
        guard let text = code.payload.copyText else { return }
        actions.copy(text)
    }

    /// Open: the page of a link, in the browser; the card goes, since what it was for is done. A
    /// code that is not a link is not opened, whatever it says.
    func open(_ code: QRCode) {
        guard let url = code.payload.url else { return }
        hover.dismiss()
        actions.open(url)
    }

    private func removeCard() {
        cardSubscriptions.removeAll()
        // A card that has gone tells nothing: it may be kept alive a while by what SwiftUI holds.
        card?.onSizeChange = nil
        card?.onHover = nil
        card?.removeFromSuperview()
        card = nil
        cardModel = nil
        cardOf = nil
        cardSide = nil
    }

    /// A shadow under the card, which follows what the card shows.
    private static func lift(_ view: NSView) {
        guard let layer = view.layer else { return }
        layer.shadowColor = CGColor(gray: 0, alpha: 1)
        layer.shadowOpacity = 0.28
        layer.shadowRadius = 8
        layer.shadowOffset = CGSize(width: 0, height: -2)
    }

    // MARK: The mouse

    /// Only the badges and the card take the mouse. The rest of the overlay lets it through, to
    /// the picture.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = superview.map { convert(point, from: $0) } ?? point
        if let card, !card.isHidden, card.frame.contains(local) {
            return card.hitTest(local) ?? card
        }
        for badge in badges.reversed() where !badge.isHidden && badge.frame.contains(local) {
            return badge
        }
        return nil
    }

    /// Whether a badge or the card is on the picture at `point`, which is a point of the window.
    /// There the pointer is the arrow, as it is over any button: the cursor of the tool in use
    /// over a badge reads as "draw here". The rest of the overlay lets the mouse through, and the
    /// pointer with it, so the tool keeps its own there.
    func covers(windowPoint point: CGPoint) -> Bool {
        covers(convert(point, from: nil))
    }

    /// The same for a point of this view.
    func covers(_ point: CGPoint) -> Bool {
        isOnCard(point) || badges.contains { !$0.isHidden && $0.frame.contains(point) }
    }

    /// Whether the card is up at `point`, which is a point of this view.
    private func isOnCard(_ point: CGPoint) -> Bool {
        guard let card, !card.isHidden else { return false }
        return card.frame.contains(point)
    }

    // MARK: What nobody on the card took

    // What of the mouse comes up to the overlay was not taken by a badge or by a button of the
    // card: a press on the padding of the card or on its text, a drag that began on a badge. It
    // is not for the picture under the overlay either. A press that went on from the card to the
    // tool under it drew with the tool, carried the selection of the editing in place and took
    // its bar away while the button was down, and moved the selection by the shake of the hand.
    // So the overlay ends it here, as a badge ends the press on it, and does not call `super`,
    // which would pass it up the chain of responders.

    override func mouseDown(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {}
    override func rightMouseDown(with event: NSEvent) {}
    override func rightMouseDragged(with event: NSEvent) {}
    override func rightMouseUp(with event: NSEvent) {}
    override func otherMouseDown(with event: NSEvent) {}
    override func otherMouseDragged(with event: NSEvent) {}
    override func otherMouseUp(with event: NSEvent) {}

    /// Takes down a card that a press kept up, and says whether there was one: Esc is spent on it
    /// when there was, and does what it does otherwise when there was not.
    func dismissKeptCard() -> Bool {
        guard hover.isPinned else { return false }
        hover.dismiss()
        return true
    }

    /// The wheel over a badge goes on to the scroll view, as it does over the picture beside it.
    override func scrollWheel(with event: NSEvent) {
        if let scrollTarget {
            scrollTarget.scrollWheel(with: event)
        } else {
            super.scrollWheel(with: event)
        }
    }

    // MARK: Keeping the card

    /// While a card is up in a window, the presses and Escape are watched: a press on the card
    /// keeps it up, which a press on its badge does too; and while it is kept, a click anywhere
    /// else and Escape take it away, as they do for a popover. Nothing is watched while there is
    /// no card, or when the view is in no window.
    private func updateMonitor() {
        let wanted = hover.shown != nil && window != nil
        if wanted, monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .keyDown]
            ) { [weak self] event in
                self?.watched(event) ?? event
            }
        } else if !wanted, let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    /// What the monitor does with an event. A left press on the card keeps it, and goes on to
    /// what it was for (a button of the card). While the card is kept, Escape is the card's and is
    /// not passed on, and a click that is not on a badge or on the card ends it and goes on to
    /// whatever it was for. A card that is only hovered is left to the pointer: it goes when the
    /// pointer has left it, and Escape and the clicks elsewhere are not its.
    func watched(_ event: NSEvent) -> NSEvent? {
        guard hover.shown != nil else { return event }
        switch event.type {
        case .keyDown where event.keyCode == 53 && hover.isPinned:
            hover.dismiss()
            return nil
        case .leftMouseDown, .rightMouseDown:
            // A click in another window of the app is a click elsewhere too.
            guard event.window === window else {
                if hover.isPinned { hover.dismiss() }
                return event
            }
            let spot = convert(event.locationInWindow, from: nil)
            if isOnCard(spot) {
                if event.type == .leftMouseDown { hover.cardPressed() }
            } else if !covers(spot), hover.isPinned {
                hover.dismiss()
            }
            return event
        default:
            return event
        }
    }
}

// MARK: Previews

/// The overlay over a stand-in for a picture, with the badges of `codes` and, when `pinned` says
/// so, the card of one of them: a card that is kept is up with no pointer, which a preview has
/// none of.
private struct OverlayStage: View {
    let codes: [QRCode]
    var pinned: Int?
    var locale = Locale(identifier: "en")
    var size = CGSize(width: 560, height: 320)

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: [Color(red: 0.88, green: 0.91, blue: 0.96), Color(white: 0.8)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            ForEach(codes.indices, id: \.self) { index in
                CodeStandIn(side: codes[index].rect.width)
                    .offset(x: codes[index].rect.minX, y: codes[index].rect.minY)
            }
            OverlayHost(codes: codes, pinned: pinned, locale: locale, size: size)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }
}

private struct OverlayHost: NSViewRepresentable {
    let codes: [QRCode]
    let pinned: Int?
    let locale: Locale
    let size: CGSize

    func makeNSView(context: Context) -> QRCodeOverlayView {
        let overlay = QRCodeOverlayView(
            scan: QRCodeScan(found: codes, isOn: true),
            actions: .init(copy: { _ in }, open: { _ in }),
            locale: locale)
        overlay.frame = CGRect(origin: .zero, size: size)
        let area = CGRect(origin: .zero, size: size)
        overlay.badgeArea = { area }
        overlay.cardArea = { area }
        overlay.refresh()
        if let pinned { overlay.hover.badgePressed(pinned) }
        return overlay
    }

    func updateNSView(_ nsView: QRCodeOverlayView, context: Context) {}
}

private let previewLink = QRCode(
    payload: QRPayload(decoded: "https://example.com"),
    rect: CGRect(x: 60, y: 50, width: 110, height: 110))
private let previewText = QRCode(
    payload: QRPayload(decoded: "Hello, SnapFlare!"),
    rect: CGRect(x: 330, y: 70, width: 90, height: 90))
private let previewLong = QRCode(
    payload: QRPayload(
        decoded:
            "https://example.com/products/category/subcategory/item-with-a-very-long-name"
            + "/reviews?sort=recent&page=2&utm_source=newsletter&utm_medium=email"
            + "&utm_campaign=launch-2026&session=0123456789abcdef0123456789abcdef#details"),
    rect: CGRect(x: 60, y: 50, width: 110, height: 110))
private let previewBlank = QRCode(
    payload: .unreadable, rect: CGRect(x: 330, y: 190, width: 80, height: 80))

#Preview("QR overlay: badges on two codes") {
    OverlayStage(codes: [previewLink, previewText])
}

#Preview("QR overlay: the card of a link") {
    OverlayStage(codes: [previewLink, previewText], pinned: 0)
}

#Preview("QR overlay: the card of a text, the second of two") {
    OverlayStage(codes: [previewLink, previewText], pinned: 1)
}

#Preview("QR overlay: a very long link") {
    OverlayStage(codes: [previewLong], pinned: 0)
}

#Preview("QR overlay: a code that cannot be read") {
    OverlayStage(codes: [previewLink, previewBlank], pinned: 1)
}

#Preview("QR overlay: four codes, the third has the card") {
    OverlayStage(
        codes: [
            previewLink, previewText,
            QRCode(
                payload: QRPayload(decoded: "WIFI:T:WPA;S:Office;P:correct-horse-battery;;"),
                rect: CGRect(x: 60, y: 190, width: 90, height: 90)),
            previewBlank,
        ], pinned: 2)
}

#Preview("QR overlay: the card of a link, dark") {
    OverlayStage(codes: [previewLink, previewText], pinned: 0)
        .preferredColorScheme(.dark)
}

#Preview("QR overlay: the card of a link, Simplified Chinese") {
    OverlayStage(
        codes: [previewLink, previewText], pinned: 0, locale: Locale(identifier: "zh-Hans")
    )
    .environment(\.locale, Locale(identifier: "zh-Hans"))
}
