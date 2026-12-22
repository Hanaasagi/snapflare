import AppKit
import Testing

@testable import SnapFlare

/// The mouse handling of the thumbnail, with synthesized events. No window is created: a window
/// would make the test process a foreground app. What these tests cannot reach, a real drag
/// session and the hover tracking of a real window, is for the L4 steps of F-004.
@MainActor
@Suite("ThumbnailContentView")
struct ThumbnailContentViewTests {
    /// What the view reported, in order.
    private final class Reports {
        var hover: [Bool] = []
        var clicks = 0
        var closes = 0
        var pins = 0
        var dragsBegan = 0
        var dragsEnded: [(accepted: Bool, cursorInside: Bool)] = []
        var dragStarts: [NSEvent] = []
    }

    private struct Harness {
        let view: ThumbnailContentView
        let reports: Reports
        let promise: ScreenshotFilePromise
    }

    /// A thumbnail of a whole display: 200 x 130 points.
    private func harness(hovering: Bool = false) -> Harness {
        let shot = Shot(image: TestImages.redBlue(width: 1470, height: 956), scale: 1)
        let promise = ScreenshotFilePromise(
            png: EncodedPNG { Data("png".utf8) }, capturedAt: Date(),
            template: "Screenshot %1$@ at %2$@", folder: .unused(), onFailure: { _ in })
        let reports = Reports()
        let view = ThumbnailContentView(shot: shot, makePromise: { promise })
        view.onHoverChanged = { reports.hover.append($0) }
        view.onClick = { reports.clicks += 1 }
        view.onClose = { reports.closes += 1 }
        view.onPin = { reports.pins += 1 }
        view.locale = Locale(identifier: "en")
        view.onDragBegan = { reports.dragsBegan += 1 }
        view.onDragEnded = { reports.dragsEnded.append(($0, $1)) }
        view.startDrag = { reports.dragStarts.append($0) }
        if hovering { view.setHovering(true) }
        return Harness(view: view, reports: reports, promise: promise)
    }

    private func mouse(_ type: NSEvent.EventType, at point: NSPoint) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    private func crossing(_ type: NSEvent.EventType) -> NSEvent {
        NSEvent.enterExitEvent(
            with: type, location: NSPoint(x: 100, y: 65), modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!
    }

    private let center = NSPoint(x: 100, y: 65)
    /// The close button of a 200 x 130 thumbnail is at (174, 104), 20 points wide.
    private let closeButtonCenter = NSPoint(x: 184, y: 114)
    /// The pin button is 4 points to the left of it, at (150, 104).
    private let pinButtonCenter = NSPoint(x: 160, y: 114)

    /// A press and a release at `point`.
    private func click(_ h: Harness, at point: NSPoint) {
        h.view.mouseDown(with: mouse(.leftMouseDown, at: point))
        h.view.mouseUp(with: mouse(.leftMouseUp, at: point))
    }

    @Test("the view is as large as the box of its screenshot")
    func size() {
        #expect(harness().view.frame.size == CGSize(width: 200, height: 130))
    }

    @Test("the cursor entering and leaving is reported and changes how the thumbnail looks")
    func hover() {
        let h = harness()

        h.view.mouseEntered(with: crossing(.mouseEntered))
        #expect(h.view.isHovering)
        h.view.mouseExited(with: crossing(.mouseExited))
        #expect(!h.view.isHovering)

        #expect(h.reports.hover == [true, false])
    }

    @Test("setting the hover state by hand does not report it, so the owner is not told twice")
    func settingHoverIsSilent() {
        let h = harness()

        h.view.setHovering(true)

        #expect(h.view.isHovering)
        #expect(h.reports.hover.isEmpty)
    }

    @Test("pressing and releasing on the thumbnail is a click")
    func click() {
        let h = harness()

        h.view.mouseDown(with: mouse(.leftMouseDown, at: center))
        h.view.mouseUp(with: mouse(.leftMouseUp, at: center))

        #expect(h.reports.clicks == 1)
        #expect(h.reports.closes == 0)
        #expect(h.reports.dragStarts.isEmpty)
    }

    @Test("a press that moves less than the threshold is still a click")
    func smallMovementIsAClick() {
        let h = harness()

        h.view.mouseDown(with: mouse(.leftMouseDown, at: center))
        h.view.mouseDragged(with: mouse(.leftMouseDragged, at: NSPoint(x: 103, y: 65)))
        h.view.mouseUp(with: mouse(.leftMouseUp, at: NSPoint(x: 103, y: 65)))

        #expect(h.reports.dragStarts.isEmpty)
        #expect(h.reports.clicks == 1)
    }

    @Test("a press that moves beyond the threshold starts one drag and is not a click")
    func dragStartsOnce() {
        let h = harness()
        let beyond = mouse(.leftMouseDragged, at: NSPoint(x: 110, y: 65))

        h.view.mouseDown(with: mouse(.leftMouseDown, at: center))
        h.view.mouseDragged(with: beyond)
        h.view.mouseDragged(with: mouse(.leftMouseDragged, at: NSPoint(x: 140, y: 65)))
        h.view.mouseUp(with: mouse(.leftMouseUp, at: NSPoint(x: 140, y: 65)))

        #expect(h.reports.dragStarts.count == 1)
        #expect(h.reports.dragStarts.first === beyond)
        #expect(h.reports.clicks == 0)
    }

    @Test("while it is dragged the thumbnail looks as it does at rest, without telling the owner")
    func looksRestingWhileDragged() {
        let h = harness(hovering: true)

        h.view.mouseDown(with: mouse(.leftMouseDown, at: center))
        h.view.mouseDragged(with: mouse(.leftMouseDragged, at: NSPoint(x: 120, y: 65)))

        #expect(!h.view.isHovering)
        #expect(h.reports.hover.isEmpty)
        // When the drag is over, it looks hovered again if the cursor is there.
        h.view.dragEnded(operation: [], cursorInside: true)
        #expect(h.view.isHovering)
    }

    @Test("a press after a drag starts afresh")
    func pressAfterADrag() {
        let h = harness()
        h.view.mouseDown(with: mouse(.leftMouseDown, at: center))
        h.view.mouseDragged(with: mouse(.leftMouseDragged, at: NSPoint(x: 120, y: 65)))

        h.view.mouseDown(with: mouse(.leftMouseDown, at: center))
        h.view.mouseUp(with: mouse(.leftMouseUp, at: center))

        #expect(h.reports.clicks == 1)
        #expect(h.reports.dragStarts.count == 1)
    }

    @Test("clicking the close button closes the thumbnail and is not a click on the thumbnail")
    func closeButton() {
        let h = harness(hovering: true)

        h.view.mouseDown(with: mouse(.leftMouseDown, at: closeButtonCenter))
        h.view.mouseUp(with: mouse(.leftMouseUp, at: closeButtonCenter))

        #expect(h.reports.closes == 1)
        #expect(h.reports.clicks == 0)
    }

    @Test("clicking the pin button hands the thumbnail to a pin and is not a click on it")
    func pinButton() {
        let h = harness(hovering: true)

        click(h, at: pinButtonCenter)

        #expect(h.reports.pins == 1)
        #expect(h.reports.closes == 0)
        #expect(h.reports.clicks == 0)
    }

    @Test("the area around the pin button counts as the button, and ends half way to the close one")
    func pinButtonHitArea() {
        // The pin button is drawn at 150...170, and its area is 4 points wider on the left. Its
        // area and the close button's meet in the middle of the 4-point gap, at 172.
        for x in [146.0, 171.9] {
            let h = harness(hovering: true)
            click(h, at: NSPoint(x: x, y: 114))
            #expect(h.reports.pins == 1, "\(x)")
            #expect(h.reports.closes == 0, "\(x)")
        }
        for x in [172.0, 197.9] {
            let h = harness(hovering: true)
            click(h, at: NSPoint(x: x, y: 114))
            #expect(h.reports.pins == 0, "\(x)")
            #expect(h.reports.closes == 1, "\(x)")
        }
        // Outside both: a click on the thumbnail.
        let h = harness(hovering: true)
        click(h, at: NSPoint(x: 145.9, y: 114))
        #expect(h.reports.pins == 0)
        #expect(h.reports.clicks == 1)
    }

    @Test("without the cursor on the thumbnail there is no pin button to click")
    func pinButtonNeedsHover() {
        let h = harness(hovering: false)

        click(h, at: pinButtonCenter)

        #expect(h.reports.pins == 0)
        #expect(h.reports.clicks == 1)
    }

    @Test("a press on the pin button that is released elsewhere does nothing")
    func pinButtonReleasedElsewhere() {
        let h = harness(hovering: true)

        h.view.mouseDown(with: mouse(.leftMouseDown, at: pinButtonCenter))
        h.view.mouseUp(with: mouse(.leftMouseUp, at: center))

        #expect(h.reports.pins == 0)
        #expect(h.reports.clicks == 0)
    }

    @Test("a press on the pin button cannot start a drag")
    func pinButtonDoesNotDrag() {
        let h = harness(hovering: true)

        h.view.mouseDown(with: mouse(.leftMouseDown, at: pinButtonCenter))
        h.view.mouseDragged(with: mouse(.leftMouseDragged, at: NSPoint(x: 100, y: 20)))
        h.view.mouseUp(with: mouse(.leftMouseUp, at: NSPoint(x: 100, y: 20)))

        #expect(h.reports.dragStarts.isEmpty)
        #expect(h.reports.pins == 0)
        #expect(h.reports.clicks == 0)
    }

    @Test("the tooltip names the pin button, in the language of the app; nothing else has one")
    func tooltip() {
        let h = harness(hovering: true)
        #expect(h.view.toolTip(at: pinButtonCenter) == "Pin to Screen")
        #expect(h.view.toolTip(at: closeButtonCenter) == "")
        #expect(h.view.toolTip(at: center) == "")
        h.view.locale = Locale(identifier: "zh-Hans")
        #expect(h.view.toolTip(at: pinButtonCenter) == "固定到屏幕")
    }

    @Test("the area around the close button counts as the button")
    func closeButtonHitArea() {
        let h = harness(hovering: true)
        // The button is drawn at 174...194 by 104...124; the click area is 4 points wider, but on
        // the side of the pin button only 2: it ends half way across the gap between them.
        let nearEdge = NSPoint(x: 173, y: 101)

        h.view.mouseDown(with: mouse(.leftMouseDown, at: nearEdge))
        h.view.mouseUp(with: mouse(.leftMouseUp, at: nearEdge))

        #expect(h.reports.closes == 1)
    }

    @Test("without the cursor on the thumbnail there is no close button to click")
    func closeButtonNeedsHover() {
        let h = harness(hovering: false)

        h.view.mouseDown(with: mouse(.leftMouseDown, at: closeButtonCenter))
        h.view.mouseUp(with: mouse(.leftMouseUp, at: closeButtonCenter))

        #expect(h.reports.closes == 0)
        #expect(h.reports.clicks == 1)
    }

    @Test("a press on the close button that is released elsewhere does nothing")
    func closeButtonReleasedElsewhere() {
        let h = harness(hovering: true)

        h.view.mouseDown(with: mouse(.leftMouseDown, at: closeButtonCenter))
        h.view.mouseUp(with: mouse(.leftMouseUp, at: center))

        #expect(h.reports.closes == 0)
        #expect(h.reports.clicks == 0)
    }

    @Test("a press on the close button cannot start a drag")
    func closeButtonDoesNotDrag() {
        let h = harness(hovering: true)

        h.view.mouseDown(with: mouse(.leftMouseDown, at: closeButtonCenter))
        h.view.mouseDragged(with: mouse(.leftMouseDragged, at: NSPoint(x: 100, y: 20)))

        #expect(h.reports.dragStarts.isEmpty)
    }

    @Test(
        "the end of a drag says whether anybody accepted it and whether the cursor is on the thumbnail"
    )
    func dragEnded() {
        let h = harness(hovering: true)

        h.view.dragEnded(operation: .copy, cursorInside: false)
        h.view.dragEnded(operation: [], cursorInside: true)

        #expect(h.reports.dragsEnded.count == 2)
        #expect(h.reports.dragsEnded[0].accepted)
        #expect(!h.reports.dragsEnded[0].cursorInside)
        #expect(!h.reports.dragsEnded[1].accepted)
        #expect(h.reports.dragsEnded[1].cursorInside)
    }

    @Test("after a drag the thumbnail looks hovered only if the cursor is on it")
    func hoverAfterADrag() {
        let h = harness(hovering: true)

        h.view.dragEnded(operation: [], cursorInside: false)
        #expect(!h.view.isHovering)
        h.view.dragEnded(operation: [], cursorInside: true)
        #expect(h.view.isHovering)
    }

    @Test("a drag is a copy, in the app and outside it")
    func copyOnly() {
        #expect(ThumbnailContentView.sourceOperationMask(for: .outsideApplication) == .copy)
        #expect(ThumbnailContentView.sourceOperationMask(for: .withinApplication) == .copy)
    }

    @Test("the drag carries the file promise and shows the thumbnail's picture where it is")
    func dragItem() throws {
        let h = harness()

        let item = h.view.makeDragItem(promise: h.promise)

        #expect(item.item as AnyObject === h.promise)
        #expect(item.draggingFrame == h.view.bounds)
        // The picture follows the cursor at the size of the thumbnail.
        let component = try #require(item.imageComponents?.first)
        let picture = try #require(component.contents as? NSImage)
        #expect(picture.size == h.view.bounds.size)
    }

    @Test("every event inside the thumbnail goes to the view, none to the picture it hosts")
    func hitTest() {
        let h = harness()

        #expect(h.view.hitTest(center) === h.view)
        #expect(h.view.hitTest(NSPoint(x: 500, y: 500)) == nil)
    }

    @Test("a first click on the thumbnail is not wasted on activating anything")
    func firstMouse() {
        let h = harness()

        #expect(h.view.acceptsFirstMouse(for: nil))
        #expect(!h.view.mouseDownCanMoveWindow)
    }

    @Test("a press on the thumbnail that is released outside it is not a click")
    func releasedOutside() {
        let h = harness()

        h.view.mouseDown(with: mouse(.leftMouseDown, at: center))
        h.view.mouseUp(with: mouse(.leftMouseUp, at: NSPoint(x: 500, y: 500)))

        #expect(h.reports.clicks == 0)
    }

    @Test("the cursor is tracked while another app is active, and one that is there already counts")
    func trackingArea() throws {
        let h = harness()
        let always: NSTrackingArea.Options = [
            .activeAlways, .mouseEnteredAndExited, .inVisibleRect,
        ]

        h.view.updateTrackingAreas()
        let idle = try #require(h.view.trackingAreas.first)
        #expect(idle.options.isSuperset(of: always))
        #expect(!idle.options.contains(.assumeInside))

        // The area is made again, and replaces the old one instead of joining it.
        h.view.setHovering(true)
        h.view.updateTrackingAreas()
        #expect(h.view.trackingAreas.count == 1)
        let hovered = try #require(h.view.trackingAreas.first)
        #expect(hovered.options.isSuperset(of: always.union(.assumeInside)))
    }

    /// The thumbnail as it draws itself: the color at a point, counted in points from the top left.
    private func color(of view: ThumbnailContentView, atX x: Double, y: Double) throws -> NSColor {
        view.layoutSubtreeIfNeeded()
        let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        let scale = Double(rep.pixelsWide) / view.bounds.width
        return try #require(rep.colorAt(x: Int(x * scale), y: Int(y * scale)))
    }

    @Test("what the view draws follows the hover state: the image dims and the close button shows")
    func hoverIsDrawn() throws {
        let h = harness()
        // In the blue half of the picture, and on the close button but away from its cross.
        let picture = (x: 150.0, y: 100.0)
        let button = (x: 176.0, y: 16.0)

        let plainPicture = try color(of: h.view, atX: picture.x, y: picture.y)
        let plainButton = try color(of: h.view, atX: button.x, y: button.y)
        h.view.setHovering(true)
        let dimmedPicture = try color(of: h.view, atX: picture.x, y: picture.y)
        let hoveredButton = try color(of: h.view, atX: button.x, y: button.y)

        #expect(plainPicture.blueComponent > 0.95)
        #expect(plainButton.blueComponent > 0.95)
        #expect(dimmedPicture.blueComponent < plainPicture.blueComponent - 0.15)
        #expect(hoveredButton.blueComponent < dimmedPicture.blueComponent - 0.2)

        h.view.setHovering(false)
        #expect(try color(of: h.view, atX: picture.x, y: picture.y).blueComponent > 0.95)
    }
}
