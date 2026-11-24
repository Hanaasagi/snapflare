import AppKit
import Testing

@testable import SnapFlare

/// The mouse handling of a tile, with synthesized events. No window is created: a window would
/// make the test process a foreground app. What these tests cannot reach, a real drag session and
/// the hover tracking of a real window, is for the L4 steps of F-010.
@MainActor
@Suite("RecentTileEventView")
struct RecentTileEventViewTests {
    /// What the view told its owner, in order.
    private final class Reports {
        var hover: [Bool] = []
        var clicks = 0
        var copies = 0
        var deletes = 0
        var dragStarts: [NSEvent] = []
        var dragImages: [(size: CGSize, scale: CGFloat)] = []
    }

    private struct Harness {
        let view: RecentTileEventView
        let reports: Reports
        let promise: ScreenshotFilePromise
    }

    private static let texts = RecentTileEventView.Texts(
        label: "2 minutes ago, 3024 by 1964 pixels", tooltip: "2 minutes ago · 3024 × 1964",
        edit: "Edit", copy: "Copy", delete: "Delete",
        deleteTooltip: "Delete and move the file to the Trash")

    /// The hero of a popover: 340 x 196 points.
    private let heroBounds = NSRect(x: 0, y: 0, width: 340, height: 196)
    private let cellBounds = NSRect(x: 0, y: 0, width: 82, height: 84)

    private func harness(
        style: RecentTileGeometry.Style = .hero, damaged: Bool = false, hovering: Bool = false
    ) -> Harness {
        let promise = ScreenshotFilePromise(
            png: EncodedPNG { Data("png".utf8) }, capturedAt: Date(),
            template: "Screenshot %1$@ at %2$@", folder: .unused(), onFailure: { _ in })
        let reports = Reports()
        var handlers = RecentTileEventView.Handlers()
        handlers.hoverChanged = { reports.hover.append($0) }
        handlers.click = { reports.clicks += 1 }
        handlers.copy = { reports.copies += 1 }
        handlers.delete = { reports.deletes += 1 }
        handlers.makePromise = { promise }
        handlers.makeDragImage = { size, scale in
            reports.dragImages.append((size, scale))
            return NSImage(size: size)
        }
        let view = RecentTileEventView(
            style: style, isDamaged: damaged, texts: Self.texts, handlers: handlers)
        view.frame = style == .hero ? heroBounds : cellBounds
        view.startDrag = { reports.dragStarts.append($0) }
        if hovering { view.setHovering(true) }
        reports.hover = []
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

    private func click(_ h: Harness, at point: NSPoint) {
        h.view.mouseDown(with: mouse(.leftMouseDown, at: point))
        h.view.mouseUp(with: mouse(.leftMouseUp, at: point))
    }

    private let body = NSPoint(x: 150, y: 100)

    private func center(_ frame: CGRect) -> NSPoint {
        NSPoint(x: frame.midX, y: frame.midY)
    }

    /// Where a third button, Edit, was until 2026-11-24, on the left of Copy. A click on the
    /// picture edits now, so there is no button there.
    private var leftOfCopyPoint: NSPoint {
        let step =
            RecentTileGeometry.buttonDiameter(for: .hero)
            + RecentTileGeometry.buttonSpacing(for: .hero)
        return NSPoint(x: copyPoint.x - step, y: copyPoint.y)
    }
    private var copyPoint: NSPoint {
        center(RecentTileGeometry.copyButtonFrame(for: .hero, in: heroBounds))
    }
    private var deletePoint: NSPoint {
        center(RecentTileGeometry.deleteButtonFrame(for: .hero, in: heroBounds))
    }

    // MARK: Hover

    @Test("the cursor entering and leaving is reported, and shows and hides the buttons")
    func hover() {
        let h = harness()

        #expect(h.view.shownButtons.isEmpty)
        h.view.mouseEntered(with: crossing(.mouseEntered))
        #expect(h.view.isHovering)
        #expect(h.view.shownButtons == [.copy, .delete])
        h.view.mouseExited(with: crossing(.mouseExited))
        #expect(!h.view.isHovering)
        #expect(h.view.shownButtons.isEmpty)

        #expect(h.reports.hover == [true, false])
    }

    @Test("a hover that changes nothing is not reported again")
    func hoverIsReportedOnce() {
        let h = harness()

        h.view.setHovering(true)
        h.view.setHovering(true)

        #expect(h.reports.hover == [true])
    }

    @Test("the first press on an inactive window counts, so a click needs no focusing click")
    func acceptsFirstMouse() {
        #expect(harness().view.acceptsFirstMouse(for: nil))
    }

    @Test("a press on the tile never moves the window, it can only start a drag out")
    func pressDoesNotMoveTheWindow() {
        #expect(!harness().view.mouseDownCanMoveWindow)
    }

    @Test("the tracking area works in any window and keeps itself current as the view changes")
    func trackingArea() throws {
        let rest = harness().view
        rest.updateTrackingAreas()
        rest.updateTrackingAreas()
        #expect(rest.trackingAreas.count == 1)
        let area = try #require(rest.trackingAreas.first)
        #expect(area.owner === rest)
        #expect(area.options.contains(.activeAlways))
        #expect(area.options.contains(.mouseEnteredAndExited))
        #expect(area.options.contains(.inVisibleRect))
        #expect(!area.options.contains(.assumeInside))

        // An area made under a cursor that is already there would not send the exit.
        let hovered = harness(hovering: true).view
        hovered.updateTrackingAreas()
        #expect(hovered.trackingAreas.first?.options.contains(.assumeInside) == true)
    }

    // MARK: Click and buttons

    @Test("pressing and releasing on the picture is a click on the tile, which opens the editor")
    func click() {
        let h = harness()

        click(h, at: body)

        #expect(h.reports.clicks == 1)
        #expect(h.reports.copies == 0)
        #expect(h.reports.deletes == 0)
        #expect(h.reports.dragStarts.isEmpty)
    }

    @Test("a press that moves less than the threshold is still a click")
    func smallMovementIsAClick() {
        let h = harness()

        h.view.mouseDown(with: mouse(.leftMouseDown, at: body))
        h.view.mouseDragged(with: mouse(.leftMouseDragged, at: NSPoint(x: 153, y: 100)))
        h.view.mouseUp(with: mouse(.leftMouseUp, at: NSPoint(x: 153, y: 100)))

        #expect(h.reports.dragStarts.isEmpty)
        #expect(h.reports.clicks == 1)
    }

    @Test("there is no Edit button: where it was is the picture, and a click there edits")
    func noEditButton() {
        let h = harness(hovering: true)

        click(h, at: leftOfCopyPoint)

        #expect(h.reports.clicks == 1)
        #expect(h.reports.copies == 0)
        #expect(h.reports.deletes == 0)
    }

    @Test("on a hovered tile, a press on Copy copies and is not a click")
    func copyButton() {
        let h = harness(hovering: true)

        click(h, at: copyPoint)

        #expect(h.reports.copies == 1)
        #expect(h.reports.deletes == 0)
        #expect(h.reports.clicks == 0)
    }

    @Test("on a hovered tile, a press on Delete deletes and is not a click")
    func deleteButton() {
        let h = harness(hovering: true)

        click(h, at: deletePoint)

        #expect(h.reports.deletes == 1)
        #expect(h.reports.copies == 0)
        #expect(h.reports.clicks == 0)
    }

    @Test("the buttons work in a cell as well")
    func buttonsInACell() {
        let h = harness(style: .cell, hovering: true)

        click(h, at: center(RecentTileGeometry.copyButtonFrame(for: .cell, in: cellBounds)))
        click(h, at: center(RecentTileGeometry.deleteButtonFrame(for: .cell, in: cellBounds)))

        #expect(h.reports.copies == 1)
        #expect(h.reports.deletes == 1)
    }

    @Test("a tile at rest has no buttons: a press where one would be is a click on the tile")
    func hiddenButtonsAreNotThere() {
        let h = harness()

        click(h, at: copyPoint)
        click(h, at: deletePoint)

        #expect(h.reports.copies == 0)
        #expect(h.reports.deletes == 0)
        #expect(h.reports.clicks == 2)
    }

    @Test("letting go away from the button that was pressed cancels the press")
    func releasingElsewhereCancels() {
        let h = harness(hovering: true)

        h.view.mouseDown(with: mouse(.leftMouseDown, at: deletePoint))
        h.view.mouseUp(with: mouse(.leftMouseUp, at: body))

        #expect(h.reports.deletes == 0)
        #expect(h.reports.clicks == 0)
    }

    @Test("a press on a button never turns into a drag")
    func buttonPressIsNotADrag() {
        let h = harness(hovering: true)

        h.view.mouseDown(with: mouse(.leftMouseDown, at: copyPoint))
        h.view.mouseDragged(with: mouse(.leftMouseDragged, at: NSPoint(x: 100, y: 100)))
        h.view.mouseUp(with: mouse(.leftMouseUp, at: NSPoint(x: 100, y: 100)))

        #expect(h.reports.dragStarts.isEmpty)
        #expect(h.reports.copies == 0)
    }

    // MARK: Drag

    @Test("a press that moves beyond the threshold starts one drag and is not a click")
    func dragStartsOnce() {
        let h = harness(hovering: true)
        let beyond = mouse(.leftMouseDragged, at: NSPoint(x: 160, y: 100))

        h.view.mouseDown(with: mouse(.leftMouseDown, at: body))
        h.view.mouseDragged(with: beyond)
        h.view.mouseDragged(with: mouse(.leftMouseDragged, at: NSPoint(x: 200, y: 100)))
        h.view.mouseUp(with: mouse(.leftMouseUp, at: NSPoint(x: 200, y: 100)))

        #expect(h.reports.dragStarts.count == 1)
        #expect(h.reports.dragStarts.first === beyond)
        #expect(h.reports.clicks == 0)
    }

    @Test("while it is dragged the tile looks as it does at rest, and the owner is told")
    func looksRestingWhileDragged() {
        let h = harness(hovering: true)

        h.view.mouseDown(with: mouse(.leftMouseDown, at: body))
        h.view.mouseDragged(with: mouse(.leftMouseDragged, at: NSPoint(x: 170, y: 100)))

        #expect(!h.view.isHovering)
        #expect(h.reports.hover == [false])
        // When the drag is over, it looks hovered again if the cursor is there.
        h.view.dragEnded(cursorInside: true)
        #expect(h.view.isHovering)
        #expect(h.reports.hover == [false, true])
    }

    @Test("a drag that ends away from the tile leaves it at rest")
    func dragEndsElsewhere() {
        let h = harness(hovering: true)

        h.view.mouseDown(with: mouse(.leftMouseDown, at: body))
        h.view.mouseDragged(with: mouse(.leftMouseDragged, at: NSPoint(x: 170, y: 100)))
        h.view.dragEnded(cursorInside: false)

        #expect(!h.view.isHovering)
        #expect(h.reports.hover == [false])
    }

    @Test("a drag out only ever copies, wherever it is dropped")
    func dragOnlyCopies() {
        #expect(RecentTileEventView.sourceOperationMask(for: .outsideApplication) == .copy)
        #expect(RecentTileEventView.sourceOperationMask(for: .withinApplication) == .copy)
    }

    @Test("what follows the cursor is the picture of the tile, where the picture is")
    func dragItem() {
        let h = harness(style: .cell)
        let picture = RecentTileGeometry.pictureFrame(for: .cell, in: cellBounds)

        let item = h.view.makeDragItem(promise: h.promise)

        #expect(item.draggingFrame == picture)
        #expect(h.reports.dragImages.count == 1)
        #expect(h.reports.dragImages.first?.size == picture.size)
        #expect((h.reports.dragImages.first?.scale ?? 0) > 0)
        #expect(item.item as AnyObject === h.promise)
    }

    // MARK: Damaged

    @Test("a damaged tile shows only Delete, always, and Delete works without hovering")
    func damagedDelete() {
        let h = harness(damaged: true)

        #expect(h.view.shownButtons == [.delete])
        click(h, at: deletePoint)

        #expect(h.reports.deletes == 1)
        #expect(h.reports.clicks == 0)
    }

    @Test("a damaged tile has no Copy: where it would be is the body, which does nothing")
    func damagedHasNoCopy() {
        let h = harness(damaged: true, hovering: true)

        click(h, at: copyPoint)
        click(h, at: body)

        #expect(h.reports.copies == 0)
        #expect(h.reports.clicks == 0)
    }

    @Test("a damaged tile cannot be dragged")
    func damagedIsNotDraggable() {
        let h = harness(damaged: true)

        h.view.mouseDown(with: mouse(.leftMouseDown, at: body))
        h.view.mouseDragged(with: mouse(.leftMouseDragged, at: NSPoint(x: 200, y: 100)))

        #expect(h.reports.dragStarts.isEmpty)
    }

    // MARK: Tooltips and VoiceOver

    @Test("the tooltip is that of the button under the cursor, or else the whole text of the tile")
    func tooltips() {
        let h = harness(hovering: true)

        #expect(h.view.toolTip(at: copyPoint) == "Copy")
        #expect(h.view.toolTip(at: deletePoint) == "Delete and move the file to the Trash")
        #expect(h.view.toolTip(at: body) == "2 minutes ago · 3024 × 1964")
        // Where Edit was is the picture, and says what the picture says.
        #expect(h.view.toolTip(at: leftOfCopyPoint) == "2 minutes ago · 3024 × 1964")
    }

    @Test("a tile at rest has the tooltip of the tile over where the buttons will be")
    func tooltipAtRest() {
        let h = harness()

        #expect(h.view.toolTip(at: deletePoint) == "2 minutes ago · 3024 × 1964")
    }

    @Test(
        "VoiceOver reads the tile with its time and size, and finds Edit, Copy and Delete in it"
    )
    func accessibility() throws {
        let h = harness()

        #expect(h.view.isAccessibilityElement())
        // A group, because it holds three buttons: an image could not. Edit is not a button on
        // screen, but VoiceOver cannot click the picture, so for VoiceOver the picture is one.
        #expect(h.view.accessibilityRole() == .group)
        #expect(h.view.accessibilityLabel() == "2 minutes ago, 3024 by 1964 pixels")
        let buttons = try #require(h.view.accessibilityChildren() as? [NSAccessibilityElement])
        #expect(buttons.map { $0.accessibilityLabel() } == ["Edit", "Copy", "Delete"])
        #expect(buttons.map { $0.accessibilityRole() } == [.button, .button, .button])
        #expect(
            buttons.map { $0.accessibilityFrameInParentSpace() } == [
                RecentTileGeometry.pictureFrame(for: .hero, in: heroBounds),
                RecentTileGeometry.copyButtonFrame(for: .hero, in: heroBounds),
                RecentTileGeometry.deleteButtonFrame(for: .hero, in: heroBounds),
            ])
    }

    @Test("pressing a button for VoiceOver does what clicking it does")
    func accessibilityPress() throws {
        let h = harness()
        let buttons = try #require(h.view.accessibilityChildren() as? [NSAccessibilityElement])

        #expect(buttons[0].accessibilityPerformPress())
        #expect(buttons[1].accessibilityPerformPress())
        #expect(buttons[2].accessibilityPerformPress())

        // Edit is a press on the picture: the same click.
        #expect(h.reports.clicks == 1)
        #expect(h.reports.copies == 1)
        #expect(h.reports.deletes == 1)
    }

    @Test("a damaged tile offers VoiceOver only Delete")
    func damagedAccessibility() throws {
        let h = harness(damaged: true)

        let buttons = try #require(h.view.accessibilityChildren() as? [NSAccessibilityElement])

        #expect(buttons.map { $0.accessibilityLabel() } == ["Delete"])
    }
}
