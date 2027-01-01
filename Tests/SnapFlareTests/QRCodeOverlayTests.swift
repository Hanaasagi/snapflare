import AppKit
import Combine
import Testing

@testable import SnapFlare

/// The badges, the line and the card that are put over a picture that has QR codes in it
/// (F-019, M11.3), in a view that is in no window: where they are, what takes the mouse, when a
/// card comes and goes, and what Copy and Open do. How they look is for the previews and the
/// renders of the review; that the pointer really brings a card up is for the L4 steps.
@MainActor
@Suite("QRCodeOverlay", MainActorWorkload())
struct QRCodeOverlayTests {
    private let area = CGRect(x: 0, y: 0, width: 800, height: 600)

    private let link = QRCode(
        payload: QRPayload(decoded: "https://example.com"),
        rect: CGRect(x: 100, y: 100, width: 120, height: 120))
    private let note = QRCode(
        payload: QRPayload(decoded: "Hello, SnapFlare!"),
        rect: CGRect(x: 400, y: 120, width: 100, height: 100))
    private let blank = QRCode(
        payload: .unreadable, rect: CGRect(x: 300, y: 400, width: 90, height: 90))

    /// What Copy and Open were asked to do.
    @MainActor
    private final class Log {
        var copied: [String] = []
        var opened: [URL] = []
    }

    @MainActor
    private struct Rig {
        let overlay: QRCodeOverlayView
        let scan: QRCodeScan
        let clock: ManualScheduler
        let log: Log

        var hover: QRCodeHover { overlay.hover }
        var shown: [QRBadgeView] { overlay.badges.filter { !$0.isHidden } }

        /// The pointer comes onto the badge of the code `index`, and stays until the card is up.
        func hoverUntilTheCardIsUp(_ index: Int) {
            overlay.badges[index].onHover?(true)
            clock.advance(by: QRCodeHover.showDelay + 0.01)
        }
    }

    private func make(_ codes: [QRCode], isOn: Bool = true) -> Rig {
        let clock = ManualScheduler()
        let scan = QRCodeScan(found: codes, isOn: isOn)
        let log = Log()
        let overlay = QRCodeOverlayView(
            scan: scan,
            actions: .init(
                copy: { log.copied.append($0) }, open: { log.opened.append($0) }),
            locale: Locale(identifier: "en"), scheduler: clock)
        overlay.frame = area
        overlay.badgeArea = { [area] in area }
        overlay.cardArea = { [area] in area }
        overlay.refresh()
        return Rig(overlay: overlay, scan: scan, clock: clock, log: log)
    }

    /// The overlay as the content of a window that is far from any screen, which has had the turns
    /// of the run loop that SwiftUI wants; in such a window `needsLayout` is what it says.
    private func inAWindow(_ rig: Rig) -> NSWindow {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: CGRect(x: -30_000, y: -30_000, width: 800, height: 600),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = rig.overlay
        window.orderFrontRegardless()
        for _ in 0..<4 {
            rig.overlay.layoutSubtreeIfNeeded()
            RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.02))
        }
        return window
    }

    // MARK: Badges

    @Test("each code has a badge in the middle of it, as large as a button of the bars")
    func badgeInTheMiddle() {
        let rig = make([link, note])

        #expect(rig.shown.count == 2)
        // The middle of (100, 100, 120, 120) is (160, 160); of (400, 120, 100, 100), (450, 170).
        #expect(rig.overlay.badges[0].frame == CGRect(x: 146, y: 146, width: 28, height: 28))
        #expect(rig.overlay.badges[1].frame == CGRect(x: 436, y: 156, width: 28, height: 28))
    }

    @Test("a small code has a smaller badge, which does not cover it")
    func smallCode() {
        let small = QRCode(
            payload: QRPayload(decoded: "x"), rect: CGRect(x: 50, y: 50, width: 40, height: 40))
        let rig = make([small])

        #expect(rig.overlay.badges[0].frame.width == 20)
        #expect(rig.overlay.badges[0].frame.midX == 70)
    }

    @Test("there are no badges while the button is off, and the button brings them and takes them")
    func buttonShowsAndHides() {
        let rig = make([link, note], isOn: false)
        #expect(rig.shown.isEmpty)

        rig.scan.toggle()
        #expect(rig.shown.count == 2)

        rig.scan.toggle()
        #expect(rig.shown.isEmpty)
    }

    @Test("a code that the kept part cuts has no badge, and has one again when it is whole")
    func regionTakesBadges() {
        let rig = make([link, note])

        // Only the first code is in the first 300 points.
        rig.scan.setRegion(CGRect(x: 0, y: 0, width: 300, height: 300))
        #expect(rig.shown.count == 1)
        #expect(rig.shown[0].frame.midX == 160)

        rig.scan.setRegion(nil)
        #expect(rig.shown.count == 2)
    }

    @Test("the badges are where the codes are put, which is told when they are asked for")
    func placement() {
        let rig = make([link])

        rig.overlay.place = { $0.offsetBy(dx: 40, dy: 10) }
        rig.overlay.refresh()

        #expect(rig.overlay.badges[0].frame == CGRect(x: 186, y: 156, width: 28, height: 28))
        // The overlay has the geometry of the picture: the origin is at the top left, as the
        // places of the codes are.
        #expect(rig.overlay.isFlipped)
    }

    @Test("a badge is kept inside what can be seen, and a code that cannot be seen has none")
    func badgeAreaKeepsBadges() {
        let rig = make([link, note])

        // Only a corner of the first code is in view, and none of the second.
        rig.overlay.badgeArea = { CGRect(x: 0, y: 0, width: 150, height: 150) }
        rig.overlay.refresh()

        #expect(rig.shown.count == 1)
        #expect(CGRect(x: 0, y: 0, width: 150, height: 150).contains(rig.shown[0].frame))
        #expect(rig.overlay.badges[1].isHidden)
    }

    @Test("a badge is not put under a control that is over the picture")
    func obstacles() {
        let rig = make([link, note])

        rig.overlay.obstacles = { [CGRect(x: 140, y: 140, width: 40, height: 40)] }
        rig.overlay.refresh()

        #expect(rig.overlay.badges[0].isHidden)
        #expect(!rig.overlay.badges[1].isHidden)
        rig.overlay.obstacles = { [] }
        rig.overlay.refresh()
        #expect(!rig.overlay.badges[0].isHidden)
    }

    @Test("many codes are many badges, and the ones that were made are kept")
    func manyCodes() {
        let many = (0..<VisionQRDetector.limit).map { index in
            QRCode(
                payload: QRPayload(decoded: "code \(index)"),
                rect: CGRect(
                    x: 20 + CGFloat(index % 8) * 90, y: 20 + CGFloat(index / 8) * 90, width: 60,
                    height: 60))
        }
        let rig = make(many)

        #expect(rig.shown.count == many.count)
        let first = rig.overlay.badges.first
        rig.scan.setRegion(CGRect(x: 0, y: 0, width: 200, height: 200))
        #expect(rig.shown.count < many.count)
        rig.scan.setRegion(nil)
        #expect(rig.overlay.badges.first === first)
    }

    @Test("every badge is a button that VoiceOver can name and press")
    func accessibility() {
        let rig = make([link, note])

        let names = rig.overlay.badges.map { $0.accessibilityLabel() }
        #expect(
            names == [
                QRCodeText.badgeLabel(index: 1, of: 2, locale: Locale(identifier: "en")),
                QRCodeText.badgeLabel(index: 2, of: 2, locale: Locale(identifier: "en")),
            ])
        #expect(rig.overlay.badges.allSatisfy { $0.accessibilityRole() == .button })

        #expect(rig.overlay.badges[1].accessibilityPerformPress())
        #expect(rig.hover.shown == 1)
        #expect(rig.hover.isPinned)
    }

    // MARK: The line and the card

    @Test("the pointer on a badge puts no line and no tint on its code: only badges and the card")
    func noOutline() {
        let rig = make([link, note])
        // PARKED (outline round the code under the pointer): the owner found a mask and a border
        // on the code in the way of looking at it, so the overlay holds the badges and the card,
        // and nothing else, in every state of the pointer.
        func others() -> [NSView] {
            rig.overlay.subviews.filter { view in
                view !== rig.overlay.card && !rig.overlay.badges.contains { $0 === view }
            }
        }
        #expect(others().isEmpty, "at rest")

        rig.overlay.badges[1].onHover?(true)
        #expect(others().isEmpty, "the pointer on a badge")
        #expect(rig.overlay.badges[1].isHovered)
        #expect(!rig.overlay.badges[0].isHovered)

        rig.clock.advance(by: QRCodeHover.showDelay + 0.01)
        #expect(rig.overlay.card != nil)
        #expect(others().isEmpty, "with the card up")
        #expect(!rig.overlay.subviews.contains { $0 is QRCodeOutlineView })

        rig.overlay.badges[1].onHover?(false)
        rig.clock.advance(by: QRCodeHover.hideDelay + 0.01)
        #expect(others().isEmpty, "after it")
        #expect(!rig.overlay.badges[1].isHovered)
    }

    @Test("the card of a badge comes up under it after a moment, and is of its code")
    func cardComesUp() throws {
        let rig = make([link, note])
        #expect(rig.overlay.card == nil)

        rig.overlay.badges[1].onHover?(true)
        rig.clock.advance(by: QRCodeHover.showDelay - 0.01)
        #expect(rig.overlay.card == nil)
        rig.clock.advance(by: 0.02)

        let card = try #require(rig.overlay.card)
        #expect(rig.overlay.cardIndex == 1)
        let badge = rig.overlay.badges[1].frame
        #expect(
            card.frame
                == QRCodeGeometry.cardPlacement(
                    badge: badge, within: area, size: { _ in card.fittingSize }
                ).frame)
        // There is room under the badge, so the card is under it.
        #expect(card.frame.minY == badge.maxY + QRCodeGeometry.cardGap)
        #expect(card.superview === rig.overlay)
    }

    @Test("a card is kept inside what it can be shown in")
    func cardKeptInside() throws {
        let rig = make([link])
        let room = CGRect(x: 100, y: 100, width: 300, height: 300)
        rig.overlay.cardArea = { room }

        rig.hoverUntilTheCardIsUp(0)

        let card = try #require(rig.overlay.card)
        #expect(room.contains(card.frame))
    }

    // MARK: Which side of its badge the card is on

    /// A text that is long, so that its card has a chevron and can be shown all.
    private var longText: String {
        (1...60).map { "Line \($0) of a long text that a QR code can hold." }.joined(
            separator: "\n")
    }

    /// A code with a long text, and the badge of it at `y`, in the middle of it across: (386, y).
    private func tall(badgeAt y: CGFloat) -> QRCode {
        QRCode(
            payload: QRPayload(decoded: longText),
            rect: CGRect(x: 350, y: y - 36, width: 100, height: 100))
    }

    @Test("a card that is shown all grows down, as far as there is room, and is not put over")
    func growingCardStaysUnder() throws {
        // The badge is at 356 to 384: under it there are 200 points, and over it 340.
        let rig = make([tall(badgeAt: 356)])
        rig.hoverUntilTheCardIsUp(0)
        let card = try #require(rig.overlay.card)
        let badge = rig.overlay.badges[0].frame
        let top = badge.maxY + QRCodeGeometry.cardGap
        #expect(badge == CGRect(x: 386, y: 356, width: 28, height: 28))
        #expect(card.frame.minY == top)
        #expect(card.frame.height == QRCodeCardView.foldedHeight(lines: 2))

        try #require(rig.overlay.cardModel).isExpanded = true
        rig.overlay.refresh()

        #expect(card.frame.minY == top, "it grew down, from where it was")
        #expect(card.frame.maxY == 592, "as far as the room goes: the margin of the area")
        #expect(rig.overlay.cardModel?.availableHeight == 200)
    }

    @Test("a card that is over its badge stays over it when it is shown all")
    func growingCardStaysOver() throws {
        // The badge is at 504 to 532: under it there are 52 points, which are less than a card
        // that is folded is high (54), and over it 488.
        let rig = make([tall(badgeAt: 504)])
        rig.hoverUntilTheCardIsUp(0)
        let card = try #require(rig.overlay.card)
        let badge = rig.overlay.badges[0].frame
        #expect(card.frame.maxY == badge.minY - QRCodeGeometry.cardGap, "over, to begin with")

        try #require(rig.overlay.cardModel).isExpanded = true
        rig.overlay.refresh()

        #expect(card.frame.maxY == badge.minY - QRCodeGeometry.cardGap, "and it grew upward")
        #expect(card.frame.height == QRCodeCardView.chrome + QRCodeCardView.maxContentHeight)
    }

    @Test("a card stays on the side it was put on, though the other side gets more room later")
    func cardKeepsItsSideWhenTheOtherSideGetsRoom() throws {
        // The badge is at 504 to 532: under it there are 52 points, which are less than a card
        // that is folded is high (54), so the card is over it.
        let rig = make([tall(badgeAt: 504)])
        rig.hoverUntilTheCardIsUp(0)
        let card = try #require(rig.overlay.card)
        let badge = rig.overlay.badges[0].frame
        #expect(card.frame.maxY == badge.minY - QRCodeGeometry.cardGap, "over, to begin with")

        // The area is higher now: under the badge there is room for the card, which was the
        // first place it tried. The pointer is on the card where it is, and it does not move.
        rig.overlay.cardArea = { CGRect(x: 0, y: 0, width: 800, height: 900) }
        rig.overlay.refresh()

        #expect(card.frame.maxY == badge.minY - QRCodeGeometry.cardGap, "it stays over the badge")
        #expect(
            rig.overlay.cardModel?.availableHeight
                == QRCodeGeometry.cardRoom(
                    on: .over, badge: badge, within: CGRect(x: 0, y: 0, width: 800, height: 900)),
            "and has the room of that side")
    }

    @Test("a card that is folded again goes back to the size it was, on the side it was on")
    func foldingKeepsTheSide() throws {
        let rig = make([tall(badgeAt: 356)])
        rig.hoverUntilTheCardIsUp(0)
        let card = try #require(rig.overlay.card)
        let folded = card.frame
        let model = try #require(rig.overlay.cardModel)

        model.isExpanded = true
        rig.overlay.refresh()
        model.isExpanded = false
        rig.overlay.refresh()

        #expect(card.frame == folded)
    }

    @Test("a card that is shown all or folded has the overlay place it again, as it must")
    func cardAsksToBePlacedAgain() throws {
        // SwiftUI says that the card has another size through its hosting view, but not always
        // (in a window that is shown it does, in one that no screen shows it does not), and a
        // card that is not placed again is left at the size it had: so the card has itself
        // placed again, whatever SwiftUI says.
        let rig = make([tall(badgeAt: 356)])
        let window = inAWindow(rig)
        defer { window.orderOut(nil) }
        rig.hoverUntilTheCardIsUp(0)
        let model = try #require(rig.overlay.cardModel)
        try #require(rig.overlay.card).onSizeChange = nil
        rig.overlay.layoutSubtreeIfNeeded()
        rig.overlay.needsLayout = false

        model.isExpanded = true
        #expect(rig.overlay.needsLayout, "shown all")

        rig.overlay.layoutSubtreeIfNeeded()
        rig.overlay.needsLayout = false
        model.isExpanded = false
        #expect(rig.overlay.needsLayout, "folded")
    }

    @Test("a card that has gone does not have the overlay place anything")
    func goneCardAsksForNothing() throws {
        let rig = make([tall(badgeAt: 356)])
        let window = inAWindow(rig)
        defer { window.orderOut(nil) }
        rig.hoverUntilTheCardIsUp(0)
        let model = try #require(rig.overlay.cardModel)
        let host = try #require(rig.overlay.card)
        rig.hover.dismiss()
        #expect(rig.overlay.card == nil)
        rig.overlay.layoutSubtreeIfNeeded()
        rig.overlay.needsLayout = false

        model.isExpanded = true
        host.invalidateIntrinsicContentSize()

        #expect(!rig.overlay.needsLayout)
        // Nor does it tell where the pointer is: a view that SwiftUI still holds is not heard.
        #expect(host.onSizeChange == nil)
        #expect(host.onHover == nil)
    }

    @Test("the card is told how much room it has on its side, which is what it grows into")
    func cardIsToldItsRoom() throws {
        let rig = make([tall(badgeAt: 356), tall(badgeAt: 504)])
        let near = rig.overlay.badges[0].frame
        let low = rig.overlay.badges[1].frame

        rig.hoverUntilTheCardIsUp(0)
        #expect(
            rig.overlay.cardModel?.availableHeight
                == QRCodeGeometry.cardRoom(on: .under, badge: near, within: area))
        rig.hover.dismiss()

        rig.hoverUntilTheCardIsUp(1)
        #expect(
            rig.overlay.cardModel?.availableHeight
                == QRCodeGeometry.cardRoom(on: .over, badge: low, within: area))
    }

    @Test("the side of a card is decided again for the card of another code")
    func sideIsDecidedAgain() throws {
        let rig = make([tall(badgeAt: 100), tall(badgeAt: 504)])
        rig.hoverUntilTheCardIsUp(1)
        let first = try #require(rig.overlay.card)
        let low = rig.overlay.badges[1].frame
        #expect(first.frame.maxY == low.minY - QRCodeGeometry.cardGap, "over, where it is low")
        rig.overlay.badges[1].onHover?(false)
        rig.clock.advance(by: QRCodeHover.hideDelay + 0.01)
        #expect(rig.overlay.card == nil)

        rig.hoverUntilTheCardIsUp(0)

        let second = try #require(rig.overlay.card)
        let high = rig.overlay.badges[0].frame
        #expect(second.frame.minY == high.maxY + QRCodeGeometry.cardGap, "under, where it is high")
    }

    @Test("a card whose badge moves to where there is no room under it goes over the badge")
    func cardMovesWithItsBadge() throws {
        let rig = make([tall(badgeAt: 356)])
        rig.hoverUntilTheCardIsUp(0)
        let card = try #require(rig.overlay.card)
        #expect(card.frame.minY > rig.overlay.badges[0].frame.maxY)

        // 150 points down: 50 are left under the badge, and the card is 60 high.
        rig.overlay.place = { $0.offsetBy(dx: 0, dy: 150) }
        rig.overlay.refresh()

        let badge = rig.overlay.badges[0].frame
        #expect(badge.minY == 506)
        #expect(card.frame.maxY == badge.minY - QRCodeGeometry.cardGap)
    }

    @Test("a card in a room that gets smaller holds less of its content, and keeps its side")
    func smallerRoomShrinksTheCard() throws {
        let rig = make([tall(badgeAt: 356)])
        rig.hoverUntilTheCardIsUp(0)
        let card = try #require(rig.overlay.card)
        try #require(rig.overlay.cardModel).isExpanded = true
        rig.overlay.refresh()
        #expect(card.frame.height == 200)
        let top = card.frame.minY

        // The area ends at 500: under the badge there are 100 points between 392 and 492.
        rig.overlay.cardArea = { CGRect(x: 0, y: 0, width: 800, height: 500) }
        rig.overlay.refresh()

        #expect(card.frame.minY == top)
        #expect(card.frame.height == 100)
        #expect(rig.overlay.cardModel?.availableHeight == 100)
    }

    @Test("the card goes a moment after the pointer has left the badge, and not before")
    func cardGoes() {
        let rig = make([link])
        rig.hoverUntilTheCardIsUp(0)
        #expect(rig.overlay.card != nil)

        rig.overlay.badges[0].onHover?(false)
        rig.clock.advance(by: QRCodeHover.hideDelay - 0.01)
        #expect(rig.overlay.card != nil)
        rig.clock.advance(by: 0.02)

        #expect(rig.overlay.card == nil)
        #expect(rig.overlay.cardIndex == nil)
    }

    @Test("the pointer on the card keeps it up")
    func pointerOnTheCard() throws {
        let rig = make([link])
        rig.hoverUntilTheCardIsUp(0)
        rig.overlay.badges[0].onHover?(false)

        try #require(rig.overlay.card).onHover?(true)
        rig.clock.advance(by: 5)
        #expect(rig.overlay.card != nil)

        try #require(rig.overlay.card).onHover?(false)
        rig.clock.advance(by: QRCodeHover.hideDelay + 0.01)
        #expect(rig.overlay.card == nil)
    }

    @Test("another badge brings its own card, with a new one that starts folded")
    func anotherCard() throws {
        let rig = make([link, note])
        rig.hoverUntilTheCardIsUp(0)
        let first = try #require(rig.overlay.card)

        rig.overlay.badges[0].onHover?(false)
        rig.overlay.badges[1].onHover?(true)

        let second = try #require(rig.overlay.card)
        #expect(second !== first)
        #expect(first.superview == nil)
        #expect(rig.overlay.cardIndex == 1)
    }

    @Test("a card that is kept stays whatever the pointer does, and Esc takes it down")
    func keptCard() {
        let rig = make([link, note])

        rig.overlay.badges[0].onPress?()
        #expect(rig.overlay.card != nil)
        #expect(rig.hover.isPinned)

        rig.overlay.badges[0].onHover?(false)
        rig.clock.advance(by: 10)
        #expect(rig.overlay.card != nil)
        // The pointer on another badge does not move the card.
        rig.overlay.badges[1].onHover?(true)
        #expect(rig.overlay.cardIndex == 0)

        #expect(rig.overlay.dismissKeptCard())
        #expect(rig.overlay.card == nil)
        #expect(!rig.overlay.dismissKeptCard())
    }

    @Test("a card that was only hovered is not Esc's")
    func hoveredCardIsNotEscs() {
        let rig = make([link])
        rig.hoverUntilTheCardIsUp(0)

        #expect(!rig.overlay.dismissKeptCard())
        #expect(rig.overlay.card != nil)
    }

    @Test("a code that goes takes its card with it")
    func codeGoesWithItsCard() {
        let rig = make([link, note])
        rig.hoverUntilTheCardIsUp(1)
        #expect(rig.overlay.card != nil)

        rig.scan.setRegion(CGRect(x: 0, y: 0, width: 300, height: 300))

        #expect(rig.overlay.card == nil)
        #expect(rig.hover.shown == nil)
    }

    @Test("turning the badges off takes the card too")
    func switchingOffTakesTheCard() {
        let rig = make([link])
        rig.hoverUntilTheCardIsUp(0)

        rig.scan.toggle()

        #expect(rig.overlay.card == nil)
        #expect(rig.shown.isEmpty)
    }

    @Test("a card is of one code: when that code goes and another is at its number, the card goes")
    func cardDoesNotPassToAnotherCode() {
        for kept in [false, true] {
            let rig = make([link, note])
            if kept {
                rig.overlay.badges[0].onPress?()
            } else {
                rig.hoverUntilTheCardIsUp(0)
            }
            #expect(rig.overlay.cardIndex == 0)

            // Only the second code is in the kept part now. It is the first of the codes that are
            // shown, which is where the first code was: the card must not say what it says.
            rig.scan.setRegion(CGRect(x: 350, y: 0, width: 450, height: 600))

            #expect(rig.scan.visibleCodes == [note])
            #expect(rig.overlay.card == nil, "kept: \(kept)")
            #expect(rig.overlay.cardIndex == nil)
            #expect(rig.hover.shown == nil)
            #expect(!rig.hover.isPinned)
            #expect(!rig.overlay.dismissKeptCard(), "Esc is not spent on a card that is not up")
        }
    }

    @Test("a card whose code is still where it was stays, whatever else the kept part cuts")
    func cardStaysWithItsCode() {
        let rig = make([link, note])
        rig.overlay.badges[0].onPress?()

        // The second code goes: the first is the same, at the same number.
        rig.scan.setRegion(CGRect(x: 0, y: 0, width: 300, height: 300))

        #expect(rig.scan.visibleCodes == [link])
        #expect(rig.overlay.cardIndex == 0)
        #expect(rig.hover.isPinned)
    }

    @Test("the card of the second code stays when the view is put in order again")
    func cardOfTheSecondCodeStays() {
        let rig = make([link, note])
        rig.overlay.badges[1].onPress?()
        #expect(rig.overlay.cardIndex == 1)

        rig.overlay.refresh()
        rig.overlay.refresh()

        #expect(rig.overlay.cardIndex == 1)
        #expect(rig.hover.shown == 1)
        #expect(rig.hover.isPinned)
    }

    @Test("a card goes when its badge is not shown, and is not there when the badge is again")
    func cardGoesWithItsBadge() {
        let rig = make([link, note])
        let window = offscreenWindow()
        window.contentView = rig.overlay
        defer { window.contentView = nil }
        rig.overlay.badges[0].onPress?()
        #expect(rig.overlay.card != nil)
        #expect(rig.overlay.isWatching)

        // A control comes over the badge.
        rig.overlay.obstacles = { [CGRect(x: 140, y: 140, width: 40, height: 40)] }
        rig.overlay.refresh()

        #expect(rig.overlay.badges[0].isHidden)
        #expect(rig.overlay.card == nil)
        #expect(rig.hover.shown == nil)
        #expect(!rig.hover.isPinned)
        #expect(!rig.overlay.isWatching, "nothing is kept, so nothing is watched")
        #expect(!rig.overlay.dismissKeptCard(), "Esc is not spent on a card that nobody sees")

        // The control goes: the badge is back, and the card is not.
        rig.overlay.obstacles = { [] }
        rig.overlay.refresh()
        #expect(!rig.overlay.badges[0].isHidden)
        #expect(rig.overlay.card == nil)
    }

    @Test("a card goes when what can be seen of the picture moves off its code")
    func cardGoesWhenItsCodeIsOutOfView() {
        let rig = make([link, note])
        rig.hoverUntilTheCardIsUp(0)
        #expect(rig.overlay.card != nil)

        // Only the second code is in view now.
        rig.overlay.badgeArea = { CGRect(x: 300, y: 0, width: 500, height: 600) }
        rig.overlay.refresh()

        #expect(rig.overlay.badges[0].isHidden)
        #expect(rig.overlay.card == nil)
        #expect(rig.hover.shown == nil)
    }

    // MARK: Copy and Open

    @Test("the card of a code says which of the codes it is, and its buttons do what they say")
    func cardViewWiring() throws {
        let rig = make([link, note])
        let model = QRCardModel()

        let second = rig.overlay.cardView(for: note, index: 1, of: 2, model: model)
        #expect(second.position == .init(index: 2, count: 2))
        second.onCopy()
        #expect(rig.log.copied == ["Hello, SnapFlare!"])
        second.onOpen()
        #expect(rig.log.opened.isEmpty, "a text is not opened")

        let alone = rig.overlay.cardView(for: link, index: 0, of: 1, model: model)
        #expect(alone.position == nil)
        alone.onOpen()
        #expect(rig.log.opened == [try #require(URL(string: "https://example.com"))])
    }

    @Test("Copy hands all that a code says to what copies, a link as well as a text")
    func copy() {
        let rig = make([link, note, blank])

        rig.overlay.copy(link)
        rig.overlay.copy(note)

        #expect(rig.log.copied == ["https://example.com", "Hello, SnapFlare!"])
    }

    @Test("Copy takes the card down, whether it was held up by the pointer or kept: it is done")
    func copyClosesTheCard() {
        let rig = make([link, note])

        // A card that came up under the pointer.
        rig.hoverUntilTheCardIsUp(0)
        #expect(rig.overlay.card != nil)
        rig.overlay.copy(link)
        #expect(rig.log.copied == ["https://example.com"])
        #expect(rig.overlay.card == nil)
        #expect(rig.hover.shown == nil)

        // A card that a press on its badge keeps up, as the button of the card is pressed.
        rig.overlay.badges[1].onPress?()
        #expect(rig.overlay.card != nil)
        #expect(rig.hover.isPinned)
        let view = rig.overlay.cardView(for: note, index: 1, of: 2, model: QRCardModel())
        view.onCopy()

        #expect(rig.log.copied == ["https://example.com", "Hello, SnapFlare!"])
        #expect(rig.overlay.card == nil)
        #expect(rig.hover.shown == nil)
        #expect(!rig.hover.isPinned, "nothing is kept up")
        #expect(!rig.overlay.isWatching, "and nothing is watched")
    }

    @Test("a code that says nothing that can be read has nothing to copy")
    func nothingToCopy() {
        let rig = make([blank])

        rig.overlay.copy(blank)

        #expect(rig.log.copied.isEmpty)
    }

    @Test("Open opens a link, and the card goes")
    func open() throws {
        let rig = make([link])
        rig.overlay.badges[0].onPress?()
        #expect(rig.overlay.card != nil)

        rig.overlay.open(link)

        #expect(rig.log.opened == [try #require(URL(string: "https://example.com"))])
        #expect(rig.overlay.card == nil)
    }

    @Test("a text is not opened, whatever it says, and neither is a code that is not read")
    func textIsNotOpened() {
        let address = QRCode(
            payload: QRPayload(decoded: "mailto:someone@example.com"),
            rect: CGRect(x: 600, y: 300, width: 80, height: 80))
        let rig = make([note, blank, address])

        rig.overlay.open(note)
        rig.overlay.open(blank)
        rig.overlay.open(address)

        #expect(rig.log.opened.isEmpty)
    }

    // MARK: The mouse

    @Test("only the badges and the card take the mouse; the rest of the view is the picture's")
    func hitTest() throws {
        let rig = make([link, note])

        #expect(rig.overlay.hitTest(CGPoint(x: 160, y: 160)) === rig.overlay.badges[0])
        #expect(rig.overlay.hitTest(CGPoint(x: 450, y: 170)) === rig.overlay.badges[1])
        // On the code, but off its badge; and nowhere.
        #expect(rig.overlay.hitTest(CGPoint(x: 110, y: 110)) == nil)
        #expect(rig.overlay.hitTest(CGPoint(x: 700, y: 500)) == nil)

        rig.hoverUntilTheCardIsUp(0)
        let card = try #require(rig.overlay.card)
        let hit = try #require(rig.overlay.hitTest(CGPoint(x: card.frame.midX, y: card.frame.midY)))
        #expect(hit === card || hit.isDescendant(of: card))
    }

    @Test("a hidden badge takes no mouse, and the pointer is not the arrow over it, where it was")
    func hiddenBadgeTakesNothing() {
        let rig = make([link])
        // A control is over the place of the badge: the badge is hidden, and keeps its place.
        rig.overlay.obstacles = { [CGRect(x: 140, y: 140, width: 40, height: 40)] }
        rig.overlay.refresh()
        #expect(rig.overlay.badges[0].isHidden)

        #expect(rig.overlay.hitTest(CGPoint(x: 160, y: 160)) == nil)
        #expect(!rig.overlay.covers(CGPoint(x: 160, y: 160)))
    }

    @Test("badges that are turned off are gone, and take no mouse")
    func badgesThatAreOffTakeNothing() {
        let rig = make([link])
        rig.scan.toggle()

        #expect(rig.overlay.hitTest(CGPoint(x: 160, y: 160)) == nil)
    }

    @Test("the line round a code takes no mouse")
    func outlineTakesNothing() {
        let outline = QRCodeOutlineView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))

        #expect(outline.hitTest(CGPoint(x: 25, y: 25)) == nil)
    }

    @Test("the pointer is the arrow over a badge and over the card, and nowhere else")
    func covers() throws {
        let rig = make([link])

        #expect(rig.overlay.covers(CGPoint(x: 160, y: 160)))
        #expect(!rig.overlay.covers(CGPoint(x: 110, y: 110)))
        let window = rig.overlay.convert(CGPoint(x: 160, y: 160), to: nil)
        #expect(rig.overlay.covers(windowPoint: window))

        rig.hoverUntilTheCardIsUp(0)
        let card = try #require(rig.overlay.card)
        #expect(rig.overlay.covers(CGPoint(x: card.frame.midX, y: card.frame.midY)))
    }

    @Test("a press on a badge, let go of on it, keeps the card up; let go of elsewhere it does not")
    func pressOnTheBadge() throws {
        let rig = make([link])
        let badge = rig.overlay.badges[0]

        let down = mouse(.leftMouseDown, at: CGPoint(x: 160, y: 160), in: rig.overlay)
        badge.mouseDown(with: down)
        #expect(!rig.hover.isPinned)
        badge.mouseUp(with: mouse(.leftMouseUp, at: CGPoint(x: 160, y: 160), in: rig.overlay))
        #expect(rig.hover.isPinned)

        rig.hover.dismiss()
        badge.mouseDown(with: down)
        badge.mouseUp(with: mouse(.leftMouseUp, at: CGPoint(x: 400, y: 400), in: rig.overlay))
        #expect(!rig.hover.isPinned)
    }

    /// A view that notes the mouse events that come up to it.
    private final class MouseSpy: NSView {
        var received: [NSEvent.EventType] = []

        override func mouseDown(with event: NSEvent) { received.append(event.type) }
        override func mouseDragged(with event: NSEvent) { received.append(event.type) }
        override func mouseUp(with event: NSEvent) { received.append(event.type) }
        override func rightMouseDown(with event: NSEvent) { received.append(event.type) }
        override func rightMouseDragged(with event: NSEvent) { received.append(event.type) }
        override func rightMouseUp(with event: NSEvent) { received.append(event.type) }
        override func otherMouseDown(with event: NSEvent) { received.append(event.type) }
        override func otherMouseDragged(with event: NSEvent) { received.append(event.type) }
        override func otherMouseUp(with event: NSEvent) { received.append(event.type) }
    }

    @Test("a press that nothing on the card took is not passed on to what the overlay lies on")
    func overlayTakesWhatNobodyDid() {
        let rig = make([link])
        let below = MouseSpy(frame: area)
        below.addSubview(rig.overlay)
        let spot = CGPoint(x: 400, y: 300)

        rig.overlay.mouseDown(with: mouse(.leftMouseDown, at: spot, in: rig.overlay))
        rig.overlay.mouseDragged(with: mouse(.leftMouseDragged, at: spot, in: rig.overlay))
        rig.overlay.mouseUp(with: mouse(.leftMouseUp, at: spot, in: rig.overlay))
        rig.overlay.rightMouseDown(with: mouse(.rightMouseDown, at: spot, in: rig.overlay))
        rig.overlay.rightMouseDragged(with: mouse(.rightMouseDragged, at: spot, in: rig.overlay))
        rig.overlay.rightMouseUp(with: mouse(.rightMouseUp, at: spot, in: rig.overlay))
        rig.overlay.otherMouseDown(with: mouse(.otherMouseDown, at: spot, in: rig.overlay))
        rig.overlay.otherMouseDragged(with: mouse(.otherMouseDragged, at: spot, in: rig.overlay))
        rig.overlay.otherMouseUp(with: mouse(.otherMouseUp, at: spot, in: rig.overlay))

        #expect(below.received.isEmpty, "\(below.received)")
    }

    @Test("the wheel over a badge goes on to the scroll view")
    func wheel() throws {
        let rig = make([link])
        let target = WheelSpy()
        rig.overlay.scrollTarget = target

        let wheel = try #require(
            CGEvent(
                scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 10, wheel2: 0,
                wheel3: 0))
        let event = try #require(NSEvent(cgEvent: wheel))
        rig.overlay.scrollWheel(with: event)

        #expect(target.count == 1)
    }

    private final class WheelSpy: NSView {
        var count = 0

        override func scrollWheel(with event: NSEvent) {
            count += 1
        }
    }

    // MARK: A card that is kept: Esc and a click elsewhere

    @Test("while a card is kept, Esc takes it down and is not passed on")
    func escapeOnAKeptCard() throws {
        let rig = make([link])
        rig.overlay.badges[0].onPress?()

        let escape = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                isARepeat: false, keyCode: 53))
        let passed = rig.overlay.watched(escape)

        #expect(passed == nil)
        #expect(rig.overlay.card == nil)
    }

    @Test("a click elsewhere takes a kept card down and goes on to what it was for")
    func clickElsewhere() {
        let rig = make([link])
        rig.overlay.badges[0].onPress?()

        let click = mouse(.leftMouseDown, at: CGPoint(x: 700, y: 500), in: rig.overlay)
        let passed = rig.overlay.watched(click)

        #expect(passed === click)
        #expect(rig.overlay.card == nil)
    }

    @Test("a click on the card or on a badge leaves the kept card as it is")
    func clickOnTheCard() throws {
        let rig = make([link, note])
        rig.overlay.badges[0].onPress?()
        let card = try #require(rig.overlay.card)

        let onCard = mouse(
            .leftMouseDown, at: CGPoint(x: card.frame.midX, y: card.frame.midY), in: rig.overlay)
        #expect(rig.overlay.watched(onCard) === onCard)
        let onBadge = mouse(.leftMouseDown, at: CGPoint(x: 450, y: 170), in: rig.overlay)
        #expect(rig.overlay.watched(onBadge) === onBadge)

        #expect(rig.overlay.card != nil)
    }

    @Test("nothing is watched, and nothing is taken, while no card is kept")
    func nothingWatchedWhenNotKept() throws {
        let rig = make([link])
        rig.hoverUntilTheCardIsUp(0)

        let click = mouse(.leftMouseDown, at: CGPoint(x: 700, y: 500), in: rig.overlay)
        let escape = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                isARepeat: false, keyCode: 53))

        #expect(rig.overlay.watched(click) === click)
        #expect(rig.overlay.watched(escape) === escape)
        #expect(rig.overlay.card != nil)
    }

    /// A window that is not put on the screen, for what needs a view to be in one.
    private func offscreenWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: CGRect(x: -30_000, y: -30_000, width: 800, height: 600),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        return window
    }

    @Test("clicks and keys are watched while a card is up, and only in a window")
    func watchedWhileACardIsUpInAWindow() {
        let rig = make([link])
        rig.overlay.badges[0].onPress?()
        #expect(!rig.overlay.isWatching, "a card is up, but the view is in no window")
        rig.hover.dismiss()

        let window = offscreenWindow()
        window.contentView = rig.overlay
        defer { window.contentView = nil }
        #expect(!rig.overlay.isWatching, "no card is up")

        rig.hoverUntilTheCardIsUp(0)
        #expect(rig.overlay.card != nil)
        #expect(!rig.hover.isPinned)
        #expect(rig.overlay.isWatching, "a card that is only hovered is watched: a press keeps it")

        rig.overlay.badges[0].onPress?()
        #expect(rig.hover.isPinned)
        #expect(rig.overlay.isWatching)

        rig.hover.dismiss()
        #expect(!rig.overlay.isWatching)
    }

    @Test("a press on a card that is up only from hovering keeps it, and goes on to the card")
    func pressOnAHoveredCard() throws {
        let rig = make([link])
        rig.hoverUntilTheCardIsUp(0)
        let card = try #require(rig.overlay.card)
        #expect(!rig.hover.isPinned)

        let onCard = mouse(
            .leftMouseDown, at: CGPoint(x: card.frame.midX, y: card.frame.midY), in: rig.overlay)
        #expect(rig.overlay.watched(onCard) === onCard)

        #expect(rig.hover.isPinned)
        #expect(rig.overlay.card != nil)
        // The pointer going off it, and the time going, take nothing down now.
        rig.hover.cardExited()
        rig.clock.advance(by: 10)
        #expect(rig.overlay.card != nil)
    }

    @Test("a press of the other buttons on the card keeps it as it is, and takes nothing down")
    func rightPressOnTheCard() throws {
        let rig = make([link])
        rig.hoverUntilTheCardIsUp(0)
        let card = try #require(rig.overlay.card)
        let spot = CGPoint(x: card.frame.midX, y: card.frame.midY)

        let right = mouse(.rightMouseDown, at: spot, in: rig.overlay)
        #expect(rig.overlay.watched(right) === right)

        #expect(!rig.hover.isPinned)
        #expect(rig.overlay.card != nil)
    }

    @Test("a press elsewhere takes down a card that a press kept, and not one that is hovered")
    func pressElsewhere() throws {
        let rig = make([link])
        rig.hoverUntilTheCardIsUp(0)
        let elsewhere = mouse(.leftMouseDown, at: CGPoint(x: 700, y: 500), in: rig.overlay)

        #expect(rig.overlay.watched(elsewhere) === elsewhere)
        #expect(rig.overlay.card != nil, "it was only hovered")

        let card = try #require(rig.overlay.card)
        let onCard = mouse(
            .leftMouseDown, at: CGPoint(x: card.frame.midX, y: card.frame.midY), in: rig.overlay)
        _ = rig.overlay.watched(onCard)
        #expect(rig.hover.isPinned)

        #expect(rig.overlay.watched(elsewhere) === elsewhere)
        #expect(rig.overlay.card == nil, "a press on it kept it, and one elsewhere takes it down")
    }

    @Test("Esc is the card's only when the card was kept, and a hovered card leaves it alone")
    func escapeOnAHoveredCard() throws {
        let rig = make([link])
        rig.hoverUntilTheCardIsUp(0)
        let escape = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                isARepeat: false, keyCode: 53))

        #expect(rig.overlay.watched(escape) === escape)
        #expect(rig.overlay.card != nil)
    }

    @Test("a click in another window is a click elsewhere, wherever it is in that window")
    func clickInAnotherWindow() throws {
        let rig = make([link])
        let window = offscreenWindow()
        window.contentView = rig.overlay
        defer { window.contentView = nil }
        let other = offscreenWindow()
        rig.overlay.badges[0].onPress?()
        let card = try #require(rig.overlay.card)
        let spot = rig.overlay.convert(CGPoint(x: card.frame.midX, y: card.frame.midY), to: nil)
        func click(in target: NSWindow) throws -> NSEvent {
            try #require(
                NSEvent.mouseEvent(
                    with: .leftMouseDown, location: spot, modifierFlags: [], timestamp: 0,
                    windowNumber: target.windowNumber, context: nil, eventNumber: 0,
                    clickCount: 1, pressure: 1))
        }

        // On the card, in its own window, the card stays.
        let onTheCard = try click(in: window)
        #expect(onTheCard.window === window)
        #expect(rig.overlay.watched(onTheCard) === onTheCard)
        #expect(rig.overlay.card != nil)

        // The same place in another window is not on the card.
        let elsewhere = try click(in: other)
        #expect(elsewhere.window === other)
        #expect(rig.overlay.watched(elsewhere) === elsewhere)
        #expect(rig.overlay.card == nil)
    }

    private func mouse(_ type: NSEvent.EventType, at point: CGPoint, in view: NSView) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
}
