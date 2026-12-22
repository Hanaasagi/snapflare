import AppKit
import Testing

@testable import SnapFlare

/// What the mouse, the wheel and a pinch do to a pin, with synthesized events and a pin that is a
/// rectangle in a made-up world: no window is created, because a window would make the test
/// process a foreground app. What these tests cannot reach, a real drag session, the cursor on
/// the screen, tooltips and which events the system sends to a panel of another app, is for the
/// L4 steps of F-105.
@MainActor
@Suite("PinContentView")
struct PinContentViewTests {
    /// The world the pin is in, and what the pin told it.
    private final class World {
        /// The pin on the screen. The screenshot is 400 x 260 points, so this is 50%.
        var frame = NSRect(x: 400, y: 300, width: 200, height: 130)
        var mouse = NSPoint.zero
        var displays = [
            PinGeometry.Display(
                frame: NSRect(x: 0, y: 0, width: 1512, height: 982),
                visibleFrame: NSRect(x: 0, y: 0, width: 1512, height: 950))
        ]
        var presses = 0
        var unpins = 0
        var unpinAlls = 0
        var copies = 0
        var dragsBegan = 0
        var dragsEnded: [Bool] = []
        var dragStarts: [NSEvent] = []
        var pinCount = 3
    }

    private struct Harness {
        let view: PinContentView
        let world: World
        let picture: PinPicture
        let promise: ScreenshotFilePromise
    }

    /// A pin on a 1512 x 950 display, 200 x 130 points large, of a screenshot 400 x 260 large.
    private func harness(frame: NSRect = NSRect(x: 400, y: 300, width: 200, height: 130))
        -> Harness
    {
        let world = World()
        world.frame = frame
        let shot = Shot(image: TestImages.redBlue(width: 400, height: 260), scale: 1)
        let picture = PinPicture(
            shot: shot, png: EncodedPNG { nil }, capturedAt: Date(), displaySize: frame.size,
            backingScale: 1,
            decode: { _, size in TestImages.redBlue(width: size, height: size * 260 / 400) })
        let promise = ScreenshotFilePromise(
            png: EncodedPNG { Data("png".utf8) }, capturedAt: Date(),
            template: "Screenshot %1$@ at %2$@", folder: .unused(), onFailure: { _ in })
        let view = PinContentView(picture: picture, makePromise: { promise })
        view.setFrameSize(frame.size)
        view.locale = Locale(identifier: "en")
        view.frameOnScreen = { world.frame }
        view.setFrameOnScreen = { [unowned view] new in
            world.frame = new
            view.setFrameSize(new.size)
        }
        view.screenMouseLocation = { world.mouse }
        view.displays = { world.displays }
        view.backingScale = { 1 }
        view.unpinAllCount = { world.pinCount }
        view.onPress = { world.presses += 1 }
        view.onUnpin = { world.unpins += 1 }
        view.onUnpinAll = { world.unpinAlls += 1 }
        view.onCopy = { world.copies += 1 }
        view.onDragBegan = { world.dragsBegan += 1 }
        view.onDragEnded = { world.dragsEnded.append($0) }
        view.startDrag = { world.dragStarts.append($0) }
        return Harness(view: view, world: world, picture: picture, promise: promise)
    }

    // MARK: Events

    private func mouse(
        _ type: NSEvent.EventType, at point: NSPoint, flags: NSEvent.ModifierFlags = []
    ) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: flags, timestamp: 0, windowNumber: 0,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    private func crossing(_ type: NSEvent.EventType, at point: NSPoint = NSPoint(x: 100, y: 65))
        -> NSEvent
    {
        NSEvent.enterExitEvent(
            with: type, location: point, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!
    }

    /// A press at `local`, a point of the pin, where the pointer is on the screen too.
    private func press(
        _ h: Harness, at local: NSPoint, flags: NSEvent.ModifierFlags = []
    ) {
        h.world.mouse = NSPoint(
            x: h.world.frame.minX + local.x, y: h.world.frame.minY + local.y)
        h.view.mouseDown(with: mouse(.leftMouseDown, at: local, flags: flags))
    }

    /// The pointer goes to `screen`, wherever the pin is by then.
    private func drag(
        _ h: Harness, to screen: NSPoint, flags: NSEvent.ModifierFlags = []
    ) {
        h.world.mouse = screen
        let local = NSPoint(x: screen.x - h.world.frame.minX, y: screen.y - h.world.frame.minY)
        h.view.mouseDragged(with: mouse(.leftMouseDragged, at: local, flags: flags))
    }

    private func release(_ h: Harness) {
        let local = NSPoint(
            x: h.world.mouse.x - h.world.frame.minX, y: h.world.mouse.y - h.world.frame.minY)
        h.view.mouseUp(with: mouse(.leftMouseUp, at: local))
    }

    /// A turn of a mouse wheel by `lines`, with some modifier keys held. `momentumPhase` is the
    /// raw value of what is left of a flick after the fingers have lifted: 0 for none, 1 to 3
    /// for its begin, its continuation and its end.
    private func scroll(lines: Int32, flags: CGEventFlags, momentumPhase: Int64 = 0) -> NSEvent {
        let event = CGEvent(
            scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: lines, wheel2: 0,
            wheel3: 0)!
        event.flags = flags
        event.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentumPhase)
        return NSEvent(cgEvent: event)!
    }

    /// A step of a trackpad scroll, which is in pixels and has no notches.
    private func scroll(pixels: Int32, flags: CGEventFlags) -> NSEvent {
        let event = CGEvent(
            scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: pixels, wheel2: 0,
            wheel3: 0)!
        event.flags = flags
        return NSEvent(cgEvent: event)!
    }

    // Where things are on a 200 x 130 pin.
    private let body = NSPoint(x: 100, y: 65)
    private let unpinButton = NSPoint(x: 180, y: 110)
    private let handle = NSPoint(x: 100, y: 20)
    private let bottomRightCorner = NSPoint(x: 195, y: 5)
    private let leftEdge = NSPoint(x: 3, y: 65)
    private let rightEdge = NSPoint(x: 197, y: 65)
    private let topEdge = NSPoint(x: 100, y: 127)
    private let bottomEdge = NSPoint(x: 100, y: 3)
    private let initial = NSRect(x: 400, y: 300, width: 200, height: 130)

    private func close(_ a: CGFloat, _ b: CGFloat, within tolerance: CGFloat = 0.001) -> Bool {
        abs(a - b) <= tolerance
    }

    // MARK: Hover

    @Test("the pointer entering and leaving shows and hides the controls")
    func hover() {
        let h = harness()
        #expect(!h.view.look.showsControls)

        h.view.mouseEntered(with: crossing(.mouseEntered))
        #expect(h.view.look.showsControls)
        h.view.mouseExited(with: crossing(.mouseExited))
        #expect(!h.view.look.showsControls)
    }

    @Test("a pointer that is on the pin without an enter event shows the controls, and its exit")
    func refreshHover() throws {
        let h = harness()
        h.view.updateTrackingAreas()
        #expect(!(try #require(h.view.trackingAreas.first).options.contains(.assumeInside)))

        h.world.mouse = NSPoint(x: 500, y: 365)
        h.view.refreshHover()
        #expect(h.view.look.showsControls)
        // The new tracking area assumes the pointer is inside, so that it sends the exit.
        #expect(try #require(h.view.trackingAreas.first).options.contains(.assumeInside))
        #expect(h.view.trackingAreas.count == 1)

        h.world.mouse = NSPoint(x: 5000, y: 5000)
        h.view.refreshHover()
        #expect(!h.view.look.showsControls)
    }

    @Test("the view is the mouse's whole pin: the hosted picture gets no events")
    func hitTesting() {
        let h = harness()
        #expect(h.view.hitTest(NSPoint(x: 100, y: 65)) === h.view)
        #expect(h.view.hitTest(NSPoint(x: 250, y: 65)) == nil)
    }

    @Test("the tracking area follows the mouse inside the pin, also while the app is not active")
    func trackingArea() throws {
        let h = harness()
        h.view.updateTrackingAreas()
        let area = try #require(h.view.trackingAreas.first)
        #expect(area.options.contains(.activeAlways))
        #expect(area.options.contains(.mouseEnteredAndExited))
        #expect(area.options.contains(.mouseMoved))
        #expect(area.options.contains(.inVisibleRect))
    }

    // MARK: Moving

    @Test("a press on the picture moves the pin with the pointer, from the first point")
    func moving() {
        let h = harness()

        press(h, at: body)
        #expect(h.world.presses == 1)
        #expect(h.view.look.isMoving)
        drag(h, to: NSPoint(x: 520, y: 345))
        #expect(h.world.frame == NSRect(x: 420, y: 280, width: 200, height: 130))
        // The offset is from where the press began, not from the last event.
        drag(h, to: NSPoint(x: 480, y: 400))
        #expect(h.world.frame == NSRect(x: 380, y: 335, width: 200, height: 130))

        release(h)
        #expect(!h.view.look.isMoving)
        #expect(h.world.unpins == 0)
        #expect(h.world.dragStarts.isEmpty)
    }

    @Test("the controls come back after a move if the pointer is on the pin, and not if it is not")
    func movingThenHovering() {
        let h = harness()
        press(h, at: body)
        drag(h, to: NSPoint(x: 520, y: 345))
        release(h)
        #expect(h.view.look.isHovering)

        // The pin could not follow the pointer all the way: it is somewhere else.
        press(h, at: NSPoint(x: 100, y: 65))
        h.world.mouse = NSPoint(x: 5000, y: 5000)
        release(h)
        #expect(!h.view.look.isHovering)
    }

    @Test("the pointer leaving the pin during a move does not end the hover: the release does")
    func exitDuringMove() {
        let h = harness()
        h.view.mouseEntered(with: crossing(.mouseEntered))
        press(h, at: body)
        h.view.mouseExited(with: crossing(.mouseExited))
        #expect(h.view.look.isHovering)
        release(h)
        #expect(h.view.look.isHovering)
    }

    @Test("the pointer entering during a press changes nothing: the press decides, as for a move")
    func enterDuringAPress() {
        let h = harness()
        press(h, at: unpinButton)
        #expect(h.view.cursor == .arrow)

        // The enter event is in the middle of the picture, where the cursor would be a hand.
        h.view.mouseEntered(with: crossing(.mouseEntered))
        #expect(h.view.cursor == .arrow)
        #expect(h.view.look.isHovering)
    }

    @Test("a press and release without moving does not move the pin, and brings it to the front")
    func clickDoesNothing() {
        let h = harness()
        press(h, at: body)
        release(h)
        #expect(h.world.frame == initial)
        #expect(h.world.presses == 1)
        #expect(h.world.unpins == 0)
        #expect(h.world.copies == 0)
    }

    @Test("the pin stays under the menu bar and keeps 48 points on the display")
    func movingIsConstrained() {
        let h = harness()
        press(h, at: body)

        drag(h, to: NSPoint(x: 500, y: 965))
        #expect(h.world.frame == NSRect(x: 400, y: 820, width: 200, height: 130))

        drag(h, to: NSPoint(x: -1500, y: 365))
        #expect(h.world.frame.minX == -152)
        drag(h, to: NSPoint(x: 3500, y: 365))
        #expect(h.world.frame.minX == 1464)
        drag(h, to: NSPoint(x: 500, y: -1600))
        #expect(h.world.frame.minY == -82)
        // The pin, once it has been pulled back, follows the pointer again.
        drag(h, to: NSPoint(x: 520, y: 345))
        #expect(h.world.frame == NSRect(x: 420, y: 280, width: 200, height: 130))
    }

    @Test("the display the pointer is on decides, so a pin can be taken to another display")
    func movingToAnotherDisplay() {
        let h = harness()
        h.world.displays.append(
            PinGeometry.Display(
                frame: NSRect(x: 1512, y: 0, width: 1920, height: 1080),
                visibleFrame: NSRect(x: 1512, y: 0, width: 1920, height: 1055)))
        press(h, at: body)

        // In the menu bar of the second display, which is not as high as the first.
        drag(h, to: NSPoint(x: 2000, y: 1060))
        #expect(h.world.frame == NSRect(x: 1900, y: 925, width: 200, height: 130))
        drag(h, to: NSPoint(x: 500, y: 960))
        #expect(h.world.frame.maxY == 950)
    }

    @Test("a pin on a display that was just unplugged is not held to a display that is not there")
    func movingWithoutDisplays() {
        let h = harness()
        h.world.displays = []
        press(h, at: body)
        drag(h, to: NSPoint(x: 520, y: 345))
        #expect(h.world.frame.origin == NSPoint(x: 420, y: 280))
    }

    // MARK: The unpin button

    @Test("a press and release on the unpin button unpins")
    func unpin() {
        let h = harness()
        press(h, at: unpinButton)
        #expect(h.world.unpins == 0)
        release(h)
        #expect(h.world.unpins == 1)
        #expect(h.world.frame == initial)
    }

    @Test("a press on the unpin button that is dragged away and released does not unpin or move")
    func unpinNeedsTheReleaseOnIt() {
        let h = harness()
        press(h, at: unpinButton)
        drag(h, to: NSPoint(x: 900, y: 100))
        release(h)
        #expect(h.world.unpins == 0)
        #expect(h.world.frame == initial)
        #expect(h.world.dragStarts.isEmpty)
    }

    @Test("a press elsewhere that is released on the button does not unpin")
    func unpinNeedsThePressOnIt() {
        let h = harness()
        press(h, at: body)
        h.world.mouse = NSPoint(x: 400 + 180, y: 300 + 110)
        release(h)
        #expect(h.world.unpins == 0)
    }

    // MARK: Resizing with a corner

    @Test("dragging a corner resizes the pin with the corner across held, and shows the percentage")
    func cornerResize() {
        let h = harness()
        press(h, at: bottomRightCorner)
        #expect(!h.view.look.isMoving)

        drag(h, to: NSPoint(x: 700, y: 330))
        #expect(h.world.frame == NSRect(x: 400, y: 235, width: 300, height: 195))
        #expect(h.view.look.percent == 75)

        release(h)
        #expect(h.world.frame == NSRect(x: 400, y: 235, width: 300, height: 195))
    }

    @Test("a resize snaps to the actual size near it, and stops at the largest that fits")
    func cornerResizeLimits() {
        let h = harness()
        press(h, at: bottomRightCorner)
        drag(h, to: NSPoint(x: 795, y: 330))
        #expect(h.world.frame.size == CGSize(width: 400, height: 260))
        #expect(h.view.look.percent == 100)

        drag(h, to: NSPoint(x: 3000, y: -500))
        #expect(close(h.world.frame.width, 1461.538, within: 0.01))
        #expect(close(h.world.frame.height, 950))

        // And the smallest that is still legible: 64 points on the long side.
        drag(h, to: NSPoint(x: 401, y: 429))
        #expect(close(h.world.frame.width, 64))
        #expect(close(h.world.frame.height, 41.6))
    }

    @Test("a resize tells the picture, which makes a larger one when the pin outgrows it")
    func cornerResizeFitsThePicture() {
        let h = harness()
        #expect(h.picture.image.width == 200)
        press(h, at: bottomRightCorner)
        drag(h, to: NSPoint(x: 700, y: 330))
        #expect(h.picture.refinement != nil)
    }

    @Test("the corner at the top left resizes toward it, with the one across held")
    func topLeftCorner() {
        let h = harness()
        press(h, at: NSPoint(x: 5, y: 125))
        // The bottom-right corner, (600, 300), stays. The pointer goes to 300 points from it
        // across, and to 185 up: the larger of the two, as a width, wins.
        drag(h, to: NSPoint(x: 300, y: 485))
        #expect(h.world.frame == NSRect(x: 300, y: 300, width: 300, height: 195))
        #expect(h.view.look.percent == 75)
    }

    @Test("a corner at the top stops where the pin reaches the menu bar, the corner across held")
    func topCornersStopUnderTheMenuBar() {
        // The corner across is at y = 300, and the usable area ends at 950: 650 points up. At the
        // shape of the screenshot, 400 × 260, that is 1000 across, however far the pointer goes.
        let cases: [(corner: NSPoint, to: NSPoint, expected: NSRect)] = [
            // The corner across is (400, 300).
            (
                NSPoint(x: 197, y: 127), NSPoint(x: 1500, y: 970),
                NSRect(x: 400, y: 300, width: 1000, height: 650)
            ),
            // The corner across is (600, 300). The left edge goes to -400: a pin may be partly off
            // the display, as long as 48 points of it are on.
            (
                NSPoint(x: 5, y: 125), NSPoint(x: 0, y: 970),
                NSRect(x: -400, y: 300, width: 1000, height: 650)
            ),
        ]
        for example in cases {
            let h = harness()
            press(h, at: example.corner)
            drag(h, to: example.to)
            #expect(h.world.frame == example.expected, "\(example.corner)")
            #expect(h.view.look.percent == 250)
        }
    }

    // MARK: Stretching with an edge

    /// A pin that an edge was dragged on: 300 × 130, where its screenshot of 400 × 260 would be
    /// 200 × 130 at its width.
    private func stretched() -> Harness {
        let h = harness()
        press(h, at: rightEdge)
        drag(h, to: NSPoint(x: 700, y: 365))
        release(h)
        return h
    }

    @Test("dragging an edge changes the pin in one direction only, and shows both percentages")
    func edgeStretch() {
        let h = harness()
        press(h, at: rightEdge)
        #expect(!h.view.look.isMoving)

        // The left edge, at 400, stays: 300 wide, as high as before.
        drag(h, to: NSPoint(x: 700, y: 200))
        #expect(h.world.frame == NSRect(x: 400, y: 300, width: 300, height: 130))
        #expect(h.view.look.percent == 75)
        #expect(h.view.look.heightPercent == 50)

        release(h)
        #expect(h.world.frame == NSRect(x: 400, y: 300, width: 300, height: 130))
    }

    @Test("each edge moves itself and holds the edge across, wherever the pointer is along it")
    func eachEdge() {
        let cases: [(press: NSPoint, to: NSPoint, expected: NSRect)] = [
            (leftEdge, NSPoint(x: 350, y: 0), NSRect(x: 350, y: 300, width: 250, height: 130)),
            (rightEdge, NSPoint(x: 700, y: 900), NSRect(x: 400, y: 300, width: 300, height: 130)),
            (topEdge, NSPoint(x: 0, y: 450), NSRect(x: 400, y: 300, width: 200, height: 150)),
            (bottomEdge, NSPoint(x: 900, y: 250), NSRect(x: 400, y: 250, width: 200, height: 180)),
        ]
        for example in cases {
            let h = harness()
            press(h, at: example.press)
            drag(h, to: example.to)
            #expect(h.world.frame == example.expected, "\(example.press)")
        }
    }

    @Test("an edge that is dragged stays lit wherever the pointer goes, and goes out at the end")
    func zoneWhileStretching() {
        let h = harness()
        press(h, at: topEdge)
        #expect(h.view.look.zone == .edge(.top))
        #expect(h.view.cursor == .resizeEdge(.top))
        drag(h, to: NSPoint(x: 1400, y: 120))
        #expect(h.view.look.zone == .edge(.top))
        #expect(h.view.cursor == .resizeEdge(.top))
        release(h)
        // The pointer is outside the pin, which could not follow all the way.
        #expect(h.view.look.zone == nil)
        #expect(!h.view.look.showsZone)
    }

    @Test("an edge dragged back to near the shape of the screenshot gives the pin that shape")
    func edgeRestoresTheShape() {
        let h = harness()
        press(h, at: rightEdge)
        drag(h, to: NSPoint(x: 700, y: 365))
        #expect(h.view.look.heightPercent == 50)

        // 203 across and 130 up is 1.5% off the shape of the screenshot: exactly that shape.
        drag(h, to: NSPoint(x: 603, y: 365))
        #expect(close(h.world.frame.width, 200))
        #expect(close(h.world.frame.height, 130))
        #expect(h.view.look.percent == 50)
        #expect(h.view.look.heightPercent == nil)
    }

    @Test("an edge stops at 28 points, and the pin is not made larger than the display")
    func edgeLimits() {
        let h = harness()
        press(h, at: rightEdge)
        drag(h, to: NSPoint(x: 0, y: 365))
        #expect(close(h.world.frame.width, 28))
        #expect(close(h.world.frame.height, 130))
        drag(h, to: NSPoint(x: 5000, y: 365))
        #expect(close(h.world.frame.width, 1512))

        // From the bottom of the usable area, so that only the size of the display limits it.
        let tall = harness(frame: NSRect(x: 400, y: 0, width: 200, height: 130))
        press(tall, at: topEdge)
        drag(tall, to: NSPoint(x: 500, y: 5000))
        #expect(close(tall.world.frame.height, 950))
        #expect(close(tall.world.frame.minY, 0))
        #expect(close(tall.world.frame.width, 200))
    }

    @Test("a top edge dragged into the menu bar stops under it, and the edge across stays")
    func topEdgeStopsUnderTheMenuBar() {
        let h = harness()
        press(h, at: topEdge)
        // The display is 982 high and its usable area ends at 950: 970 is in the menu bar.
        drag(h, to: NSPoint(x: 500, y: 970))
        #expect(h.world.frame == NSRect(x: 400, y: 300, width: 200, height: 650))
        #expect(h.view.look.heightPercent == 250)

        release(h)
        #expect(h.world.frame == NSRect(x: 400, y: 300, width: 200, height: 650))
    }

    @Test("an edge tells the picture, which makes one that is sharp in the direction stretched")
    func edgeStretchFitsThePicture() {
        let h = harness()
        #expect(h.picture.image.width == 200)
        press(h, at: topEdge)
        // 520 points up and down at the shape of the screenshot would be 800 across, where the
        // pin is 200 across: the picture is made for the larger.
        drag(h, to: NSPoint(x: 500, y: 820))
        #expect(close(h.world.frame.height, 520))
        #expect(h.picture.refinement != nil)
    }

    @Test("the wheel and a corner keep the shape of a pin that is stretched, and its percentages")
    func stretchedPinKeepsItsShape() {
        let h = stretched()
        #expect(h.view.look.heightPercent == 50)
        h.view.hidePercent()
        #expect(h.view.look.percent == nil)
        #expect(h.view.look.heightPercent == nil)

        // The wheel, about the top-left corner of the pin, which stays.
        h.world.mouse = NSPoint(x: 400, y: 430)
        h.view.scrollWheel(with: scroll(lines: 3, flags: .maskCommand))
        // Three notches of 5% each: 1.05^3 = 1.157625 of the width and of the height.
        #expect(close(h.world.frame.width, 300 * 1.157625))
        #expect(close(h.world.frame.height, 130 * 1.157625))
        #expect(close(h.world.frame.minX, 400))
        #expect(close(h.world.frame.maxY, 430))
        #expect(h.view.look.percent == 87)
        #expect(h.view.look.heightPercent == 58)

        // The corner at the bottom right, with the top-left one across held.
        let corner = stretched()
        press(corner, at: NSPoint(x: 295, y: 5))
        drag(corner, to: NSPoint(x: 1000, y: 100))
        // 330 down is more than 600 across, once turned into a width by the shape of the pin.
        #expect(close(corner.world.frame.height, 330, within: 0.01))
        #expect(close(corner.world.frame.width / corner.world.frame.height, 300.0 / 130))
        #expect(close(corner.world.frame.minX, 400))
        #expect(close(corner.world.frame.maxY, 430))
        #expect(corner.view.look.percent == 190)
        #expect(corner.view.look.heightPercent == 127)
    }

    @Test("a corner of a pin that is stretched does not snap to the actual size, which it lacks")
    func stretchedCornerDoesNotSnap() {
        let h = stretched()
        // A corner dragged to 398 across, which is 99.5% of the width of the screenshot, would
        // snap to 100% on a pin that has the shape of its screenshot.
        press(h, at: NSPoint(x: 295, y: 5))
        drag(h, to: NSPoint(x: 400 + 398, y: 400))
        #expect(close(h.world.frame.width, 398, within: 0.01))
        #expect(h.view.look.heightPercent != nil)
    }

    @Test("the wheel on a pin that is stretched does not snap to the actual size either")
    func stretchedWheelDoesNotSnap() {
        // From 390 across, a notch lands within 3% of the scale of 1, which a pin that has the
        // shape of its screenshot would snap to.
        let wheel = harness(frame: NSRect(x: 400, y: 300, width: 390, height: 130))
        wheel.world.mouse = NSPoint(x: 400, y: 430)
        wheel.view.scrollWheel(with: scroll(lines: 1, flags: .maskCommand))
        #expect(close(wheel.world.frame.width, 409.5))
        #expect(close(wheel.world.frame.height, 136.5))
    }

    @Test("Actual Size gives a pin that is stretched the shape of its screenshot, at 100%")
    func actualSizeOfAStretchedPin() {
        let h = stretched()
        h.view.makeMenu().performActionForItem(at: 1)
        // About the center, (550, 365).
        #expect(h.world.frame == NSRect(x: 350, y: 235, width: 400, height: 260))
        #expect(h.view.look.percent == 100)
        #expect(h.view.look.heightPercent == nil)
    }

    // MARK: Zooming

    @Test("command and the wheel zoom about the point under the pointer")
    func commandScroll() {
        let h = harness()
        // On the top-left corner of the pin: that point stays where it is.
        h.world.mouse = NSPoint(x: 400, y: 430)
        h.view.scrollWheel(with: scroll(lines: 3, flags: .maskCommand))

        // Three notches of 5% each: 0.5 x 1.05^3 = 0.5788125 of a screenshot of 400 x 260.
        #expect(close(h.world.frame.width, 231.525))
        #expect(close(h.world.frame.height, 150.49125))
        #expect(close(h.world.frame.minX, 400))
        #expect(close(h.world.frame.maxY, 430))
        #expect(h.view.look.percent == 58)
    }

    @Test("the wheel zooms out the other way")
    func commandScrollOut() {
        let h = harness()
        h.world.mouse = NSPoint(x: 500, y: 365)
        h.view.scrollWheel(with: scroll(lines: -2, flags: .maskCommand))
        #expect(h.world.frame.width < 200)
        // About the center, which is under the pointer.
        #expect(close(h.world.frame.midX, 500))
        #expect(close(h.world.frame.midY, 365))
    }

    @Test("the wheel alone does not zoom: it is for what is under the pin")
    func plainScroll() {
        let h = harness()
        h.world.mouse = NSPoint(x: 500, y: 365)
        h.view.scrollWheel(with: scroll(lines: 3, flags: []))
        h.view.scrollWheel(with: scroll(lines: 3, flags: .maskShift))
        h.view.scrollWheel(with: scroll(lines: 3, flags: .maskAlternate))
        #expect(h.world.frame == initial)
        #expect(h.view.look.percent == nil)
    }

    @Test("what is left of a flick after the fingers have lifted does not zoom")
    func momentumScroll() {
        let h = harness()
        h.world.mouse = NSPoint(x: 500, y: 365)
        for phase: Int64 in 1...3 {
            let event = scroll(lines: 3, flags: .maskCommand, momentumPhase: phase)
            #expect(!event.momentumPhase.isEmpty, "the synthetic event has a momentum phase")
            h.view.scrollWheel(with: event)
        }
        #expect(h.world.frame == initial)
        #expect(h.view.look.percent == nil)
    }

    @Test("a scroll that starts at the actual size gets away from it, in many small steps")
    func scrollLeavesTheSnap() {
        let h = harness(frame: NSRect(x: 400, y: 300, width: 400, height: 260))
        h.world.mouse = NSPoint(x: 600, y: 430)

        var widths: [CGFloat] = []
        for _ in 0..<5 {
            let event = scroll(pixels: -2, flags: .maskCommand)
            #expect(event.hasPreciseScrollingDeltas, "the synthetic event is a trackpad scroll")
            h.view.scrollWheel(with: event)
            widths.append(h.world.frame.width)
        }

        // Each step is a 0.5% change per point, less than the 3% where the pin shows 100%.
        let step = PinResizing.scrollFactor(deltaY: -2, precise: true)
        #expect(step < 1 && step > 0.97)
        #expect(widths[0] == 400)
        #expect(widths[1] == 400)
        #expect(widths[2] == 400)
        // Then the pin leaves: the steps were not lost to the snap.
        #expect(close(widths[3], 400 * pow(step, 4)))
        #expect(close(widths[4], 400 * pow(step, 5)))
    }

    @Test("a pinch zooms about the pointer, by what it adds")
    func pinch() {
        let h = harness()
        h.world.mouse = NSPoint(x: 400, y: 430)
        h.view.magnified(by: 0.2, phase: .changed)
        // 0.5 x 1.2 = 0.6.
        #expect(close(h.world.frame.width, 240))
        #expect(close(h.world.frame.height, 156))
        #expect(close(h.world.frame.minX, 400))
        #expect(close(h.world.frame.maxY, 430))
    }

    @Test("a pinch that starts at the actual size gets away from it, in many small steps")
    func pinchLeavesTheSnap() {
        let h = harness(frame: NSRect(x: 400, y: 300, width: 400, height: 260))
        h.world.mouse = NSPoint(x: 600, y: 430)

        h.view.magnified(by: 0, phase: .began)
        var widths: [CGFloat] = []
        for _ in 0..<5 {
            h.view.magnified(by: -0.01, phase: .changed)
            widths.append(h.world.frame.width)
        }
        h.view.magnified(by: 0, phase: .ended)

        // The first three steps are inside the 3% where the pin shows 100%.
        #expect(widths[0] == 400)
        #expect(widths[1] == 400)
        #expect(widths[2] == 400)
        // Then the pin leaves: the steps were not lost to the snap.
        #expect(close(widths[3], 400 * pow(0.99, 4)))
        #expect(close(widths[4], 400 * pow(0.99, 5)))
    }

    @Test("the next pinch starts from the scale the pin has, not from where the last one was")
    func nextPinch() {
        let h = harness()
        h.world.mouse = NSPoint(x: 500, y: 365)
        h.view.magnified(by: 0, phase: .began)
        h.view.magnified(by: 0.2, phase: .changed)
        h.view.magnified(by: 0, phase: .ended)
        #expect(close(h.world.frame.width, 240))

        // Someone moves the pin and sets its size by hand in between.
        h.world.frame = NSRect(x: 400, y: 300, width: 100, height: 65)
        h.view.setFrameSize(h.world.frame.size)
        h.view.magnified(by: 0, phase: .began)
        h.view.magnified(by: 0.1, phase: .changed)
        // 0.25 x 1.1 = 0.275.
        #expect(close(h.world.frame.width, 110))
    }

    @Test("a pinch that begins when the last one never ended starts from the scale the pin has")
    func pinchWithoutAnEnd() {
        let h = harness()
        h.world.mouse = NSPoint(x: 500, y: 365)
        h.view.magnified(by: 0, phase: .began)
        h.view.magnified(by: 0.2, phase: .changed)
        #expect(close(h.world.frame.width, 240))

        // The end of that pinch is lost, and the pin is set by hand.
        h.world.frame = NSRect(x: 400, y: 300, width: 100, height: 65)
        h.view.setFrameSize(h.world.frame.size)
        h.view.magnified(by: 0, phase: .began)
        h.view.magnified(by: 0.1, phase: .changed)
        #expect(close(h.world.frame.width, 110))
    }

    @Test("a zoom stays within the largest and the smallest a pin can be, and on the display")
    func zoomLimits() {
        let h = harness()
        h.world.mouse = NSPoint(x: 400, y: 430)
        h.view.magnified(by: 100, phase: .changed)
        #expect(close(h.world.frame.width, 1461.538, within: 0.01))
        #expect(close(h.world.frame.height, 950))

        let small = harness()
        small.world.mouse = NSPoint(x: 500, y: 365)
        small.view.magnified(by: -0.99, phase: .changed)
        #expect(close(small.world.frame.width, 64))
        // A pinch event never takes more than 90%: that is for the arithmetic to hold.
        small.view.magnified(by: -50, phase: .changed)
        #expect(close(small.world.frame.width, 64))
    }

    // MARK: The menu

    @Test("the menu has Copy, Actual Size, Unpin and Unpin All with how many there are")
    func menuTitles() {
        let h = harness()
        let menu = h.view.makeMenu()
        #expect(
            menu.items.map(\.title) == ["Copy", "Actual Size", "", "Unpin", "Unpin All (3)"])
        #expect(menu.items[2].isSeparatorItem)
        h.world.pinCount = 12
        #expect(h.view.makeMenu().items.last?.title == "Unpin All (12)")
    }

    @Test("the menu speaks the language of the app")
    func menuInChinese() {
        let h = harness()
        h.view.locale = Locale(identifier: "zh-Hans")
        #expect(
            h.view.makeMenu().items.map(\.title)
                == ["复制", "实际大小", "", "取消固定", "取消全部固定（3）"])
    }

    @Test("the items of the menu do what they say")
    func menuActions() {
        let h = harness()
        let menu = h.view.makeMenu()

        menu.performActionForItem(at: 0)
        #expect(h.world.copies == 1)
        menu.performActionForItem(at: 3)
        #expect(h.world.unpins == 1)
        menu.performActionForItem(at: 4)
        #expect(h.world.unpinAlls == 1)
    }

    @Test("Actual Size makes the pin 100% about its center, and says so")
    func actualSize() {
        let h = harness()
        h.view.makeMenu().performActionForItem(at: 1)
        #expect(h.world.frame == NSRect(x: 300, y: 235, width: 400, height: 260))
        #expect(h.view.look.percent == 100)
    }

    @Test("the menu of a right click is the menu of the pin, and the click brings it forward")
    func rightClick() {
        let h = harness()
        let event = mouse(.rightMouseDown, at: body)
        #expect(h.view.menu(for: event)?.items.count == 5)
        h.view.rightMouseDown(with: event)
        #expect(h.world.presses == 1)
    }

    @Test("control and a click is a right click: it brings the pin forward and starts no gesture")
    func controlClick() {
        let h = harness()
        press(h, at: body, flags: .control)
        #expect(h.world.presses == 1)
        #expect(!h.view.look.isMoving)
        #expect(!h.view.look.isHovering)

        drag(h, to: NSPoint(x: 520, y: 345), flags: .control)
        #expect(h.world.frame == initial)
        release(h)
        #expect(h.world.unpins == 0)
    }

    // MARK: Tooltips and cursor

    @Test("the tooltip says what the button and the handle are, and the picture has none")
    func tooltips() {
        let h = harness()
        #expect(h.view.toolTip(at: unpinButton) == "Unpin")
        #expect(h.view.toolTip(at: handle) == "Drag into another app. The pin stays here.")
        #expect(h.view.toolTip(at: body) == "")
        for edge in [leftEdge, rightEdge, topEdge, bottomEdge] {
            #expect(h.view.toolTip(at: edge) == "", "\(edge)")
        }
        h.view.locale = Locale(identifier: "zh-Hans")
        #expect(h.view.toolTip(at: unpinButton) == "取消固定")
    }

    @Test("the cursor is chosen from what is under the pointer, and is a closed hand while moving")
    func cursor() {
        let h = harness()
        h.view.mouseMoved(with: mouse(.mouseMoved, at: unpinButton))
        #expect(h.view.cursor == .arrow)
        h.view.mouseMoved(with: mouse(.mouseMoved, at: body))
        #expect(h.view.cursor == .openHand)
        h.view.mouseMoved(with: mouse(.mouseMoved, at: handle))
        #expect(h.view.cursor == .openHand)
        h.view.mouseMoved(with: mouse(.mouseMoved, at: bottomRightCorner))
        #expect(h.view.cursor == .resize(.bottomRight))
        h.view.mouseMoved(with: mouse(.mouseMoved, at: leftEdge))
        #expect(h.view.cursor == .resizeEdge(.left))
        h.view.mouseMoved(with: mouse(.mouseMoved, at: topEdge))
        #expect(h.view.cursor == .resizeEdge(.top))

        press(h, at: body)
        #expect(h.view.cursor == .closedHand)
        release(h)
        #expect(h.view.cursor == .openHand)
    }

    @Test("the corner or the edge under the pointer lights up, and nothing else does")
    func zone() {
        let h = harness()
        h.view.mouseEntered(with: crossing(.mouseEntered))
        #expect(h.view.look.zone == nil)
        h.view.mouseMoved(with: mouse(.mouseMoved, at: bottomRightCorner))
        #expect(h.view.look.zone == .corner(.bottomRight))
        #expect(h.view.look.showsZone)
        h.view.mouseMoved(with: mouse(.mouseMoved, at: NSPoint(x: 5, y: 125)))
        #expect(h.view.look.zone == .corner(.topLeft))
        h.view.mouseMoved(with: mouse(.mouseMoved, at: rightEdge))
        #expect(h.view.look.zone == .edge(.right))
        #expect(h.view.look.showsZone)
        h.view.mouseMoved(with: mouse(.mouseMoved, at: bottomEdge))
        #expect(h.view.look.zone == .edge(.bottom))
        for point in [body, handle, unpinButton] {
            h.view.mouseMoved(with: mouse(.mouseMoved, at: point))
            #expect(h.view.look.zone == nil, "\(point)")
        }
        h.view.mouseMoved(with: mouse(.mouseMoved, at: bottomRightCorner))
        h.view.mouseExited(with: crossing(.mouseExited))
        #expect(h.view.look.zone == nil)
        #expect(!h.view.look.showsZone)
        // A pointer that enters at a corner lights it up at once.
        h.view.mouseEntered(with: crossing(.mouseEntered, at: bottomRightCorner))
        #expect(h.view.look.zone == .corner(.bottomRight))
    }

    @Test("a corner that is dragged stays lit wherever the pointer goes, and goes out at the end")
    func zoneWhileResizing() {
        let h = harness()
        press(h, at: bottomRightCorner)
        #expect(h.view.look.zone == .corner(.bottomRight))
        drag(h, to: NSPoint(x: 1000, y: 300))
        #expect(h.view.look.zone == .corner(.bottomRight))
        release(h)
        // The pointer is outside the pin, which could not follow all the way.
        #expect(h.view.look.zone == nil)
        #expect(!h.view.look.showsZone)

        // A press on the picture, or on a button, lights nothing.
        let other = harness()
        press(other, at: body)
        #expect(other.view.look.zone == nil)
        release(other)
        press(other, at: unpinButton)
        #expect(other.view.look.zone == nil)
    }

    // MARK: Dragging out

    @Test("a press on the handle that is dragged more than 4 points drags the picture out")
    func handleDragsOut() {
        let h = harness()
        press(h, at: handle)

        drag(h, to: NSPoint(x: h.world.mouse.x + 3, y: h.world.mouse.y))
        #expect(h.world.dragStarts.isEmpty)
        drag(h, to: NSPoint(x: h.world.mouse.x + 2, y: h.world.mouse.y))
        #expect(h.world.dragStarts.count == 1)
        // The pin stays where it is.
        #expect(h.world.frame == initial)
        #expect(!h.view.look.isMoving)

        // One drag out per press.
        drag(h, to: NSPoint(x: h.world.mouse.x + 50, y: h.world.mouse.y))
        #expect(h.world.dragStarts.count == 1)
    }

    @Test("a press on the handle that is released without a drag does nothing")
    func handleClick() {
        let h = harness()
        press(h, at: handle)
        release(h)
        #expect(h.world.dragStarts.isEmpty)
        #expect(h.world.frame == initial)
        #expect(h.world.unpins == 0)
    }

    @Test("option and a drag on the picture drags it out instead of moving the pin")
    func optionDragsOut() {
        let h = harness()
        press(h, at: body, flags: .option)
        #expect(!h.view.look.isMoving)
        drag(h, to: NSPoint(x: h.world.mouse.x + 10, y: h.world.mouse.y), flags: .option)
        #expect(h.world.dragStarts.count == 1)
        #expect(h.world.frame == initial)
    }

    @Test(
        "the option key counts at the press: letting go of it or pressing it later changes nothing")
    func optionIsJudgedAtThePress() {
        let held = harness()
        press(held, at: body, flags: .option)
        drag(held, to: NSPoint(x: held.world.mouse.x + 10, y: held.world.mouse.y), flags: [])
        #expect(held.world.dragStarts.count == 1)

        let late = harness()
        press(late, at: body)
        drag(late, to: NSPoint(x: late.world.mouse.x + 10, y: late.world.mouse.y), flags: .option)
        #expect(late.world.dragStarts.isEmpty)
        #expect(late.world.frame.minX == 410)
    }

    @Test("the picture that follows the pointer is the pin's, 90% opaque, and held where it was")
    func dragItem() {
        let h = harness()
        // From the handle, its middle is under the pointer.
        let item = h.view.makeDragItem(
            promise: h.promise, pointer: NSPoint(x: 100, y: 20), grip: PinControls.handleGrip)
        #expect(item.draggingFrame == NSRect(x: 0, y: -45, width: 200, height: 130))

        // From the picture with the option key, held at the point where the press was: a quarter
        // of the way across and a quarter of the way up.
        let held = h.view.makeDragItem(
            promise: h.promise, pointer: NSPoint(x: 50, y: 32.5), grip: CGPoint(x: 0.25, y: 0.25))
        #expect(held.draggingFrame == NSRect(x: 0, y: 0, width: 200, height: 130))
    }

    @Test("a pin larger than 240 points drags out a smaller picture, which hides less")
    func dragItemOfALargePin() {
        let h = harness(frame: NSRect(x: 100, y: 100, width: 1000, height: 650))
        let item = h.view.makeDragItem(
            promise: h.promise, pointer: NSPoint(x: 500, y: 20), grip: PinControls.handleGrip)
        #expect(item.draggingFrame.size == CGSize(width: 240, height: 156))
        #expect(item.draggingFrame.midX == 500)
        #expect(item.draggingFrame.midY == 20)
    }

    @Test("the picture is drawn at 90% opacity at the size it is dragged at")
    func dragImage() throws {
        let h = harness()
        let image = h.view.dragImage(size: CGSize(width: 100, height: 65))
        #expect(image.size == CGSize(width: 100, height: 65))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let bitmap = NSBitmapImageRep(cgImage: cgImage)
        let color = try #require(bitmap.colorAt(x: bitmap.pixelsWide / 4, y: bitmap.pixelsHigh / 2))
        #expect(abs(color.alphaComponent - 0.9) < 0.02)
    }

    @Test("a drag out only copies, wherever it is dropped")
    func copiesOnly() {
        #expect(PinContentView.sourceOperationMask(for: .outsideApplication) == .copy)
        #expect(PinContentView.sourceOperationMask(for: .withinApplication) == .copy)
    }

    @Test("the end of a drag says whether the drop was taken, and where the pointer is")
    func dragEnded() {
        let h = harness()
        h.view.mouseEntered(with: crossing(.mouseEntered))
        h.view.dragBegan()
        #expect(h.world.dragsBegan == 1)

        h.view.setDragSource(true)
        #expect(!h.view.look.showsControls)

        h.view.dragEnded(operation: .copy, cursorInside: true)
        #expect(h.world.dragsEnded == [true])
        #expect(h.view.look.isHovering)

        h.view.dragEnded(operation: [], cursorInside: false)
        #expect(h.world.dragsEnded == [true, false])
        #expect(!h.view.look.isHovering)
    }

    // MARK: Look

    @Test("the pin is faded as the source of a drag, and as it was after it")
    func dragSource() {
        let h = harness()
        h.view.setDragSource(true)
        #expect(h.view.look.isDragSource)
        h.view.setDragSource(false)
        #expect(!h.view.look.isDragSource)
    }

    @Test("the badge of a drop that was taken shows, and can be taken away")
    func dropBadge() {
        let h = harness()
        h.view.showDropBadge()
        #expect(h.view.look.showsDropBadge)
        h.view.hideDropBadge()
        #expect(!h.view.look.showsDropBadge)
    }

    @Test("the percentage can be taken away")
    func percent() {
        let h = harness()
        h.view.makeMenu().performActionForItem(at: 1)
        #expect(h.view.look.percent == 100)
        h.view.hidePercent()
        #expect(h.view.look.percent == nil)
    }

    // MARK: Arrival

    @Test("a pin that appears where the selection was starts to breathe, from the moment it did")
    func beginsToBreathe() {
        let h = harness()
        #expect(h.view.look.arrival == nil)

        let moment = Date(timeIntervalSinceReferenceDate: 5_000)
        h.view.beginArrival(at: moment, reducesMotion: false)
        #expect(h.view.look.arrival == PinArrival(startedAt: moment))

        // Reduce Motion is carried along, so that the view does not ask the system again.
        h.view.beginArrival(at: moment, reducesMotion: true)
        #expect(h.view.look.arrival == PinArrival(startedAt: moment, reducesMotion: true))
    }

    @Test("the pointer coming and going does not end the breathing, and does not start it")
    func pointerDoesNotTouchIt() {
        let h = harness()
        h.world.mouse = NSPoint(x: 500, y: 365)
        let moment = Date(timeIntervalSinceReferenceDate: 5_000)
        h.view.beginArrival(at: moment, reducesMotion: false)

        h.view.mouseEntered(with: crossing(.mouseEntered))
        #expect(h.view.look.isHovering)
        #expect(h.view.look.arrival?.startedAt == moment)
        h.view.mouseExited(with: crossing(.mouseExited))
        #expect(h.view.look.arrival?.startedAt == moment)

        let other = harness()
        other.view.mouseEntered(with: crossing(.mouseEntered))
        #expect(other.view.look.arrival == nil)
    }
}
