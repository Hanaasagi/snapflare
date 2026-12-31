import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The block slider of the attribute card (F-005, M10.8, ADR-046): the AppKit view that follows
/// the mouse from the press to the release, the face that is as wide as its number, and how
/// SwiftUI puts them together. The arithmetic is `BlockSliderGeometryTests`'s. How the block feels
/// under a real mouse, in the panel of the card that is never the key window, is for L4.
@MainActor
@Suite("BlockSlider")
struct BlockSliderTests {
    /// What the mouse view reported, in order.
    private final class Log {
        var events: [String] = []
    }

    private func mouse(_ type: NSEvent.EventType, x: CGFloat, y: CGFloat = 14) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: NSPoint(x: x, y: y), modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    private func crossing(_ type: NSEvent.EventType) -> NSEvent {
        NSEvent.enterExitEvent(
            with: type, location: NSPoint(x: 5, y: 5), modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!
    }

    /// A keeper that sets nothing and has no timer going, for what is not about the cursor: the
    /// real one would set the cursor of the test process and tick on after the test.
    private func quietKeeper() -> CursorKeeper {
        CursorKeeper(apply: { _ in }, repeater: FakeRepeater().repeater)
    }

    /// A mouse view the size of the block of the mosaic, with everything it reports in `log`.
    private func makeView(range: ClosedRange<Int> = 25...100, width: CGFloat = 112) -> (
        view: BlockSliderMouseView, log: Log
    ) {
        let log = Log()
        let view = BlockSliderMouseView(
            frame: NSRect(x: 0, y: 0, width: width, height: 20), cursorKeeper: quietKeeper())
        view.scale = .percent(range: range)
        view.onBegin = { log.events.append("begin") }
        view.onChange = { log.events.append("change \($0)") }
        view.onEnd = { log.events.append("end") }
        view.onHover = { log.events.append("hover \($0)") }
        view.onDrag = { log.events.append("drag \($0)") }
        return (view, log)
    }

    // MARK: The mouse

    @Test("a press takes the value from the point, a drag follows the mouse, the release ends it")
    func pressDragRelease() {
        let (view, log) = makeView()

        view.mouseDown(with: mouse(.leftMouseDown, x: 56))
        view.mouseDragged(with: mouse(.leftMouseDragged, x: 84))
        view.mouseDragged(with: mouse(.leftMouseDragged, x: 28))
        view.mouseUp(with: mouse(.leftMouseUp, x: 28))

        // The release is inside the block, so the mouse is still over it.
        #expect(
            log.events == [
                "drag true", "begin", "change 50", "change 75", "change 25", "change 25",
                "drag false", "end", "hover true",
            ], "\(log.events)")
        #expect(!view.isDragging)
    }

    @Test("a drag that leaves the block stays at the end of the range, and the release lets go")
    func dragBeyondTheEnds() {
        let (view, log) = makeView(range: 10...90, width: 132)

        view.mouseDown(with: mouse(.leftMouseDown, x: 66))
        view.mouseDragged(with: mouse(.leftMouseDragged, x: -80, y: 400))
        view.mouseDragged(with: mouse(.leftMouseDragged, x: 900, y: -40))
        view.mouseUp(with: mouse(.leftMouseUp, x: 900, y: -40))

        let changes = log.events.filter { $0.hasPrefix("change") }
        #expect(changes == ["change 50", "change 10", "change 90", "change 90"], "\(changes)")
        // Let go far from the block: the mouse is not over it any more.
        #expect(log.events.last == "hover false", "\(log.events)")
    }

    @Test("a drag or a release that no press began does nothing")
    func noPressNoDrag() {
        let (view, log) = makeView()

        view.mouseDragged(with: mouse(.leftMouseDragged, x: 50))
        view.mouseUp(with: mouse(.leftMouseUp, x: 50))

        #expect(log.events.isEmpty, "\(log.events)")
    }

    @Test("a disabled block takes the press and does nothing with it")
    func disabled() {
        let (view, log) = makeView()
        view.isEnabled = false
        log.events.removeAll()

        view.mouseDown(with: mouse(.leftMouseDown, x: 56))
        view.mouseDragged(with: mouse(.leftMouseDragged, x: 84))
        view.mouseUp(with: mouse(.leftMouseUp, x: 84))
        view.mouseEntered(with: crossing(.mouseEntered))

        #expect(log.events.isEmpty, "\(log.events)")
    }

    @Test("a block that is switched off in a drag ends it, once, and is deaf to the rest of it")
    func switchedOffInTheDrag() {
        let (view, log) = makeView()

        view.mouseDown(with: mouse(.leftMouseDown, x: 56))
        view.isEnabled = false

        #expect(log.events.filter { $0 == "end" }.count == 1, "\(log.events)")
        #expect(log.events.contains("drag false"), "\(log.events)")
        #expect(!view.isDragging)
        let seen = log.events.count

        // The mouse is still down: what it does until the release is nothing.
        view.mouseDragged(with: mouse(.leftMouseDragged, x: 84))
        view.mouseUp(with: mouse(.leftMouseUp, x: 84))
        #expect(log.events.count == seen, "\(log.events)")
    }

    @Test("a block that is hidden in a drag ends it, once")
    func hidingTheBlockEndsTheDrag() {
        let (view, log) = makeView()

        view.mouseDown(with: mouse(.leftMouseDown, x: 56))
        view.viewDidHide()

        #expect(log.events.filter { $0 == "end" }.count == 1, "\(log.events)")
        #expect(log.events.contains("drag false"), "\(log.events)")
        #expect(!view.isDragging)

        // Hidden when no drag is on is not an end of anything.
        view.viewDidHide()
        #expect(log.events.filter { $0 == "end" }.count == 1, "\(log.events)")
    }

    @Test("a block that goes out of its window in a drag ends it, once")
    func leavingTheWindowEndsTheDrag() {
        let (view, log) = makeView()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 60), styleMask: [.titled],
            backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let content = NSView(frame: window.contentRect(forFrameRect: window.frame))
        window.contentView = content
        content.addSubview(view)

        view.mouseDown(with: mouse(.leftMouseDown, x: 56))
        view.removeFromSuperview()

        #expect(log.events.filter { $0 == "end" }.count == 1, "\(log.events)")
        #expect(log.events.contains("drag false"), "\(log.events)")
        #expect(!view.isDragging)

        // The release that comes to nobody is nothing.
        view.mouseUp(with: mouse(.leftMouseUp, x: 56))
        #expect(log.events.filter { $0 == "end" }.count == 1, "\(log.events)")
    }

    @Test("a press while a release is missing ends the drag before it begins the next")
    func aSecondPressEndsTheFirst() {
        let (view, log) = makeView()

        view.mouseDown(with: mouse(.leftMouseDown, x: 56))
        view.mouseDown(with: mouse(.leftMouseDown, x: 84))

        let kinds = log.events.filter { ["begin", "end"].contains($0) }
        #expect(kinds == ["begin", "end", "begin"], "\(log.events)")
    }

    @Test("the mouse over the block is the hover, and going out of it is not")
    func hover() {
        let (view, log) = makeView()

        view.mouseEntered(with: crossing(.mouseEntered))
        view.mouseExited(with: crossing(.mouseExited))

        #expect(log.events == ["hover true", "hover false"], "\(log.events)")
    }

    @Test("it takes the first press of a window that is not in front, and does not move the window")
    func firstMouseAndWindowMoving() {
        let (view, _) = makeView()

        #expect(view.acceptsFirstMouse(for: nil))
        #expect(!view.mouseDownCanMoveWindow)
    }

    /// The areas the view has made: the ones that have it for their owner.
    private func ownAreas(of view: NSView) -> [NSTrackingArea] {
        view.trackingAreas.filter { $0.owner === view }
    }

    @Test("the mouse is heard whatever the app is doing, because the card is never the key window")
    func movesAreAlwaysActive() throws {
        let (view, _) = makeView()

        view.updateTrackingAreas()

        let moves = try #require(ownAreas(of: view).first { $0.options.contains(.mouseMoved) })
        for option: NSTrackingArea.Options in [
            .mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect,
        ] {
            #expect(moves.options.contains(option), "\(option)")
        }
    }

    @Test("the cursor update is asked for in the active app, in an area of its own")
    func updatesAreInTheActiveApp() throws {
        let (view, _) = makeView()

        view.updateTrackingAreas()

        let updates = try #require(
            ownAreas(of: view).first { $0.options.contains(.cursorUpdate) })
        for option: NSTrackingArea.Options in [.cursorUpdate, .activeInActiveApp, .inVisibleRect] {
            #expect(updates.options.contains(option), "\(option)")
        }
        #expect(!updates.options.contains(.activeAlways))
    }

    @Test("no area asks for a cursor update and is active always: the SDK does not support that")
    func noAreaMixesTheTwo() {
        let (view, _) = makeView()

        view.updateTrackingAreas()

        #expect(!ownAreas(of: view).isEmpty)
        for area in ownAreas(of: view) {
            let both = area.options.contains(.cursorUpdate) && area.options.contains(.activeAlways)
            #expect(!both, "\(area.options)")
        }
    }

    @Test("updating the areas again leaves the same two, and the ones of others alone")
    func areasAreKept() {
        let (view, _) = makeView()
        let other = NSObject()
        let foreign = NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: other,
            userInfo: nil)
        view.addTrackingArea(foreign)

        view.updateTrackingAreas()
        let first = ownAreas(of: view)
        view.updateTrackingAreas()
        let second = ownAreas(of: view)

        #expect(first.count == 2)
        #expect(second.count == 2)
        // The same areas, not new ones that AppKit would have to take into account again, with
        // the pointer already in the block, each time SwiftUI updates the view.
        #expect(zip(first, second).allSatisfy { $0 === $1 })
        #expect(view.trackingAreas.contains { $0 === foreign })
    }

    // MARK: The cursor

    /// A mouse view whose cursor is held by a keeper of its own: what the keeper sets goes to
    /// `applied`, and its timer ticks when `timer` says, so that a test sees the cursor without a
    /// screen.
    private func makeCursorView() -> (
        view: BlockSliderMouseView, applied: AppliedCursors, timer: FakeRepeater
    ) {
        let applied = AppliedCursors()
        let timer = FakeRepeater()
        let view = BlockSliderMouseView(
            frame: NSRect(x: 0, y: 0, width: 112, height: 20),
            cursorKeeper: CursorKeeper(apply: applied.apply, repeater: timer.repeater))
        return (view, applied, timer)
    }

    /// Whether every cursor that was set is the left and right arrow, and there was one.
    private func allResize(_ applied: AppliedCursors) -> Bool {
        !applied.all.isEmpty && applied.all.allSatisfy { $0 === NSCursor.resizeLeftRight }
    }

    @Test("a cursor update puts the left and right arrow on, and holds it for a moment")
    func cursorUpdateTakesTheCursor() {
        let (view, applied, timer) = makeCursorView()

        view.cursorUpdate(with: crossing(.cursorUpdate))

        #expect(applied.all.count == 1)
        #expect(allResize(applied))
        timer.fire(CursorKeeper.repeats)
        #expect(applied.all.count == 1 + CursorKeeper.repeats)
        #expect(allResize(applied))
        #expect(!timer.isRunning)
    }

    @Test("the pointer coming in takes the cursor at once, with the hover")
    func enteringTakesTheCursor() {
        let (view, applied, _) = makeCursorView()
        var hovering: [Bool] = []
        view.onHover = { hovering.append($0) }

        view.mouseEntered(with: crossing(.mouseEntered))

        #expect(applied.all.count == 1)
        #expect(allResize(applied))
        #expect(hovering == [true])
    }

    @Test("a pointer that moves in the block takes the cursor again, once the hold is over")
    func movingTakesTheCursorAgain() {
        let (view, applied, timer) = makeCursorView()
        view.cursorUpdate(with: crossing(.cursorUpdate))
        timer.fire(CursorKeeper.repeats)
        let before = applied.all.count
        #expect(!timer.isRunning)

        view.mouseMoved(with: mouse(.mouseMoved, x: 40))

        #expect(applied.all.count == before + 1)
        #expect(allResize(applied))
        #expect(timer.isRunning)
    }

    @Test("a block that is switched off takes no cursor, and lets go of the one it holds")
    func disabledTakesNoCursor() {
        let (view, applied, timer) = makeCursorView()
        view.isEnabled = false

        view.cursorUpdate(with: crossing(.cursorUpdate))
        view.mouseEntered(with: crossing(.mouseEntered))
        view.mouseMoved(with: mouse(.mouseMoved, x: 40))

        #expect(applied.all.isEmpty)
        #expect(!timer.isRunning)

        view.isEnabled = true
        view.cursorUpdate(with: crossing(.cursorUpdate))
        #expect(timer.isRunning)
        let held = applied.all.count

        view.isEnabled = false
        timer.fire(3)

        #expect(applied.all.count == held)
        #expect(!timer.isRunning)
    }

    @Test("going out of the block lets go of the cursor")
    func exitingLetsGo() {
        let (view, applied, timer) = makeCursorView()
        view.mouseEntered(with: crossing(.mouseEntered))
        #expect(timer.isRunning)
        let held = applied.all.count

        view.mouseExited(with: crossing(.mouseExited))
        timer.fire(3)

        #expect(applied.all.count == held)
        #expect(!timer.isRunning)
    }

    @Test("a press and a drag keep the cursor, also where the pointer is out of the block")
    func dragKeepsTheCursor() {
        let (view, applied, timer) = makeCursorView()

        view.mouseDown(with: mouse(.leftMouseDown, x: 56))
        #expect(applied.all.count == 1)
        view.mouseDragged(with: mouse(.leftMouseDragged, x: 900, y: -40))
        view.mouseDragged(with: mouse(.leftMouseDragged, x: -80, y: 400))

        #expect(applied.all.count == 3)
        #expect(allResize(applied))
        #expect(timer.isRunning)
    }

    @Test("a release in the block goes on holding the cursor, and one outside lets it go")
    func releaseHoldsOrLetsGo() {
        let inside = makeCursorView()
        inside.view.mouseDown(with: mouse(.leftMouseDown, x: 56))
        inside.view.mouseUp(with: mouse(.leftMouseUp, x: 60))
        #expect(inside.timer.isRunning)

        let outside = makeCursorView()
        outside.view.mouseDown(with: mouse(.leftMouseDown, x: 56))
        outside.view.mouseDragged(with: mouse(.leftMouseDragged, x: 900, y: -40))
        let held = outside.applied.all.count
        outside.view.mouseUp(with: mouse(.leftMouseUp, x: 900, y: -40))
        outside.timer.fire(3)

        #expect(outside.applied.all.count == held)
        #expect(!outside.timer.isRunning)
    }

    @Test("a block that goes out of its window, or is hidden, lets go of the cursor")
    func leavingLetsGo() {
        let (view, applied, timer) = makeCursorView()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 60), styleMask: [.titled],
            backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let content = NSView(frame: window.contentRect(forFrameRect: window.frame))
        window.contentView = content
        content.addSubview(view)
        view.cursorUpdate(with: crossing(.cursorUpdate))
        #expect(timer.isRunning)

        view.removeFromSuperview()
        timer.fire(3)

        #expect(applied.all.count == 1)
        #expect(!timer.isRunning)

        view.cursorUpdate(with: crossing(.cursorUpdate))
        #expect(timer.isRunning)
        view.viewDidHide()
        #expect(!timer.isRunning)
    }

    // MARK: The cursor, when a view above decides it

    /// A view above the block that decides the cursor of the whole panel, as the layer of the
    /// quick edit does (ADR-048), and writes down what the block told it.
    private final class ArbiterView: NSView, CursorArbiter {
        struct Call {
            let claimant: NSView
            let event: NSEvent?
            /// What the claimant said about its drag at the time of the call.
            let claimsEverywhere: Bool
            let claimedCursor: EditorCursor?
        }

        var calls: [Call] = []

        func cursorMayHaveChanged(for claimant: any CursorClaimant, event: NSEvent?) {
            calls.append(
                Call(
                    claimant: claimant, event: event,
                    claimsEverywhere: claimant.claimsCursorEverywhere,
                    claimedCursor: claimant.claimedCursor))
        }
    }

    /// A block with a keeper of its own, put in a view that decides the cursor.
    private func makeArbitrated(depth: Int = 1) -> (
        view: BlockSliderMouseView, arbiter: ArbiterView, applied: AppliedCursors,
        timer: FakeRepeater
    ) {
        let (view, applied, timer) = makeCursorView()
        let arbiter = ArbiterView(frame: NSRect(x: 0, y: 0, width: 300, height: 100))
        var parent: NSView = arbiter
        for _ in 1..<depth {
            let between = NSView(frame: arbiter.bounds)
            parent.addSubview(between)
            parent = between
        }
        parent.addSubview(view)
        return (view, arbiter, applied, timer)
    }

    @Test("under a view that decides the cursor, every event that bears on it is told to that view")
    func arbiterIsToldEverything() {
        let (view, arbiter, _, _) = makeArbitrated()
        let events = [
            crossing(.cursorUpdate), crossing(.mouseEntered), mouse(.mouseMoved, x: 40),
            mouse(.leftMouseDown, x: 56), mouse(.leftMouseDragged, x: 900, y: -40),
            mouse(.leftMouseUp, x: 60), crossing(.mouseExited),
        ]

        view.cursorUpdate(with: events[0])
        view.mouseEntered(with: events[1])
        view.mouseMoved(with: events[2])
        view.mouseDown(with: events[3])
        view.mouseDragged(with: events[4])
        view.mouseUp(with: events[5])
        view.mouseExited(with: events[6])

        #expect(arbiter.calls.count == events.count)
        #expect(zip(arbiter.calls, events).allSatisfy { $0.event === $1 })
        #expect(arbiter.calls.allSatisfy { $0.claimant === view })
    }

    @Test("under a view that decides the cursor, the block sets none and starts no timer")
    func arbitratedBlockHoldsNothing() {
        let (view, _, applied, timer) = makeArbitrated()

        view.cursorUpdate(with: crossing(.cursorUpdate))
        view.mouseEntered(with: crossing(.mouseEntered))
        view.mouseMoved(with: mouse(.mouseMoved, x: 40))
        view.mouseDown(with: mouse(.leftMouseDown, x: 56))
        view.mouseDragged(with: mouse(.leftMouseDragged, x: 900, y: -40))
        view.mouseUp(with: mouse(.leftMouseUp, x: 900, y: -40))
        view.mouseExited(with: crossing(.mouseExited))
        view.isEnabled = false
        view.viewDidHide()

        #expect(applied.all.isEmpty)
        #expect(!timer.isRunning)
        #expect(timer.started == 0)
    }

    @Test("the view that decides the cursor may be higher up than the parent")
    func arbiterIsFoundAbove() {
        let (view, arbiter, applied, _) = makeArbitrated(depth: 3)

        view.mouseMoved(with: mouse(.mouseMoved, x: 40))

        #expect(arbiter.calls.count == 1)
        #expect(applied.all.isEmpty)
    }

    @Test(
        "what the block asks for is the left and right arrow while it is on, and nothing when off")
    func claimedCursor() {
        let (view, _, _) = makeCursorView()

        #expect(view.claimedCursor == .resizeHorizontal)
        view.isEnabled = false
        #expect(view.claimedCursor == nil)
        view.isEnabled = true
        #expect(view.claimedCursor == .resizeHorizontal)
    }

    @Test("the cursor is the block's wherever the pointer is from the press to the release")
    func claimsEverywhereForTheDrag() {
        let (view, arbiter, _, _) = makeArbitrated()
        #expect(!view.claimsCursorEverywhere)

        view.mouseDown(with: mouse(.leftMouseDown, x: 56))
        view.mouseDragged(with: mouse(.leftMouseDragged, x: 900, y: -40))
        #expect(view.claimsCursorEverywhere)
        view.mouseUp(with: mouse(.leftMouseUp, x: 900, y: -40))
        #expect(!view.claimsCursorEverywhere)

        // The press and the drag are told while it is on, and the release after it is over: the
        // view that decides then works out the cursor of the place where the mouse was let go.
        #expect(arbiter.calls.map(\.claimsEverywhere) == [true, true, false])
    }

    @Test("a block that is switched off is still heard for the cursor, and says it has none")
    func disabledIsHeardForTheCursor() {
        let (view, arbiter, applied, timer) = makeArbitrated()
        view.isEnabled = false
        arbiter.calls.removeAll()

        view.cursorUpdate(with: crossing(.cursorUpdate))
        view.mouseMoved(with: mouse(.mouseMoved, x: 40))
        view.mouseExited(with: crossing(.mouseExited))

        #expect(arbiter.calls.count == 3)
        #expect(arbiter.calls.allSatisfy { $0.claimedCursor == nil })
        #expect(applied.all.isEmpty)
        #expect(!timer.isRunning)
    }

    @Test("switching the block off, or on, tells the view that decides, without an event")
    func switchingTellsTheArbiter() {
        let (view, arbiter, _, _) = makeArbitrated()

        view.isEnabled = false
        #expect(arbiter.calls.count == 1)
        #expect(arbiter.calls.first?.event == nil)
        #expect(arbiter.calls.first?.claimedCursor == nil)

        view.isEnabled = true
        #expect(arbiter.calls.count == 2)
        #expect(arbiter.calls.last?.claimedCursor == .resizeHorizontal)

        // Nothing changed: nothing to tell.
        view.isEnabled = true
        #expect(arbiter.calls.count == 2)
    }

    @Test("a block that is switched off in a drag has ended the drag when the arbiter is told")
    func switchedOffInADrag() {
        let (view, arbiter, _, _) = makeArbitrated()
        view.mouseDown(with: mouse(.leftMouseDown, x: 56))
        arbiter.calls.removeAll()

        view.isEnabled = false

        // The view that decides asks the block, and a drag that is over claims nothing.
        #expect(arbiter.calls.count == 1)
        #expect(arbiter.calls.first?.claimsEverywhere == false)
        #expect(arbiter.calls.first?.claimedCursor == nil)
    }

    @Test("the hover is the same under a view that decides the cursor")
    func hoverIsTheSameUnderAnArbiter() {
        let (view, _, _, _) = makeArbitrated()
        var hovering: [Bool] = []
        view.onHover = { hovering.append($0) }

        view.mouseEntered(with: crossing(.mouseEntered))
        view.mouseExited(with: crossing(.mouseExited))
        view.isEnabled = false
        view.mouseEntered(with: crossing(.mouseEntered))

        // The block that is off ends its hover when it goes off, and takes none after that.
        #expect(hovering == [true, false, false])
    }

    // MARK: In SwiftUI

    /// The mouse views that a hosting view has made, once SwiftUI has laid it out.
    private func mouseViews(in view: NSView) -> [BlockSliderMouseView] {
        var found: [BlockSliderMouseView] = []
        if let mouse = view as? BlockSliderMouseView { found.append(mouse) }
        for subview in view.subviews { found += mouseViews(in: subview) }
        return found
    }

    /// Hosts `content` in a window that is never shown, and waits for its mouse view.
    private func hosted<Content: View>(_ content: Content) throws -> (
        host: NSHostingView<Content>, window: NSWindow, mouse: BlockSliderMouseView
    ) {
        _ = NSApplication.shared
        let host = NSHostingView(rootView: content)
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(
            contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = host
        let deadline = Date().addingTimeInterval(3)
        while mouseViews(in: host).isEmpty, Date() < deadline {
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
        return (host, window, try #require(mouseViews(in: host).first))
    }

    @Test("a points slider tells its mouse the points scale and maps the block to its range")
    func pointsSlider() throws {
        let log = Log()
        let slider = BlockSlider(
            value: 28, scale: .points(range: 16...96), name: "editor.attr.stepSize",
            onBegin: { log.events.append("begin") },
            onChange: { log.events.append("change \($0)") },
            onEnd: { log.events.append("end") })
        let (host, window, view) = try hosted(slider)
        _ = (host, window)
        // The scale reaches the mouse: the block spans the range, not 0…100.
        #expect(view.scale == .points(range: 16...96))
        view.mouseDown(with: mouse(.leftMouseDown, x: 112))
        view.mouseUp(with: mouse(.leftMouseUp, x: 112))
        #expect(log.events.contains("change 96"), "\(log.events)")
        view.mouseDown(with: mouse(.leftMouseDown, x: 0))
        view.mouseUp(with: mouse(.leftMouseUp, x: 0))
        #expect(log.events.contains("change 16"), "\(log.events)")
    }

    @Test("the block is 112 points wide, and 132 with the picture of the dim, and 20 high")
    func sizes() {
        func fitting(_ view: some View) -> CGSize {
            NSHostingView(rootView: view).fittingSize
        }
        let strength = BlockSlider(
            value: 50, scale: .percent(range: 25...100), name: "editor.attr.strength", onBegin: {},
            onChange: { _ in }, onEnd: {})
        let dim = BlockSlider(
            value: 55, scale: .percent(range: 10...90), name: "editor.attr.dim",
            width: BlockSlider.dimWidth,
            icon: .dim, onBegin: {}, onChange: { _ in }, onEnd: {})

        #expect(fitting(strength) == CGSize(width: 112, height: 20))
        #expect(fitting(dim) == CGSize(width: 132, height: 20))
        // Whatever the value, the size is the same: the number never moves the block.
        for value in [10, 25, 55, 100] {
            let other = BlockSlider(
                value: value, scale: .percent(range: 10...100), name: "editor.attr.strength",
                onBegin: {},
                onChange: { _ in }, onEnd: {})
            #expect(fitting(other) == CGSize(width: 112, height: 20), "value \(value)")
        }
    }

    @Test("what a press on the block of SwiftUI does comes out of its closures, begin to end")
    func hostedPress() throws {
        let log = Log()
        let slider = BlockSlider(
            value: 50, scale: .percent(range: 25...100), name: "editor.attr.strength",
            onBegin: { log.events.append("begin") },
            onChange: { log.events.append("change \($0)") },
            onEnd: { log.events.append("end") })
        let (host, window, view) = try hosted(slider)
        _ = (host, window)

        #expect(view.frame.size == CGSize(width: 112, height: 20))
        view.mouseDown(with: mouse(.leftMouseDown, x: 90))
        view.mouseUp(with: mouse(.leftMouseUp, x: 90))

        #expect(log.events == ["begin", "change 80", "change 80", "end"], "\(log.events)")
    }

    // MARK: VoiceOver

    /// What `BlockSlider.adjust` calls, in order, for one step of VoiceOver.
    private func adjusted(
        _ direction: AccessibilityAdjustmentDirection, from value: Int,
        in range: ClosedRange<Int> = 25...100, isEnabled: Bool = true
    ) -> [String] {
        let log = Log()
        BlockSlider.adjust(
            direction, value: value, scale: .percent(range: range), isEnabled: isEnabled,
            onBegin: { log.events.append("begin") },
            onChange: { log.events.append("change \($0)") },
            onEnd: { log.events.append("end") })
        return log.events
    }

    @Test("a step of VoiceOver is a drag of its own: it begins, goes five up or down, and ends")
    func voiceOverStep() {
        #expect(adjusted(.increment, from: 50) == ["begin", "change 55", "end"])
        #expect(adjusted(.decrement, from: 50) == ["begin", "change 45", "end"])
        #expect(adjusted(.increment, from: 10, in: 10...90) == ["begin", "change 15", "end"])
    }

    @Test("VoiceOver stops at the ends of the range, and has no step to make when it is at one")
    func voiceOverAtTheEnds() {
        #expect(adjusted(.increment, from: 100) == [])
        #expect(adjusted(.decrement, from: 25) == [])
        #expect(adjusted(.increment, from: 90, in: 10...90) == [])
        // Three from the end is a step of three, not of five and not none.
        #expect(adjusted(.increment, from: 97) == ["begin", "change 100", "end"])
        #expect(adjusted(.decrement, from: 28) == ["begin", "change 25", "end"])
        // What it is asked for the other way is not at an end.
        #expect(adjusted(.decrement, from: 100) == ["begin", "change 95", "end"])
        #expect(adjusted(.increment, from: 25) == ["begin", "change 30", "end"])
    }

    @Test("a block that is switched off does nothing for VoiceOver, in either direction")
    func voiceOverInABlockThatIsOff() {
        #expect(adjusted(.increment, from: 50, isEnabled: false) == [])
        #expect(adjusted(.decrement, from: 50, isEnabled: false) == [])
    }

    // MARK: The tooltip and the switch

    @Test("the tooltip is the name in the language of the window, and nothing is in the way")
    func tooltipInTheLanguageOfTheWindow() throws {
        func slider(_ name: String) -> some View {
            BlockSlider(
                value: 50, scale: .percent(range: 25...100), name: name, onBegin: {},
                onChange: { _ in }, onEnd: {})
        }
        for (locale, strength, dim) in [("en", "Strength", "Dim"), ("zh-Hans", "强度", "暗度")] {
            let first = try hosted(
                slider("editor.attr.strength").environment(\.locale, Locale(identifier: locale)))
            #expect(first.mouse.toolTip == strength, "\(locale)")
            let second = try hosted(
                slider("editor.attr.dim").environment(\.locale, Locale(identifier: locale)))
            #expect(second.mouse.toolTip == dim, "\(locale)")
        }
    }

    @Test("a block that is switched off is off in its mouse view too, and back on again")
    func switchedOff() throws {
        struct Switch: View {
            let off: Bool
            var body: some View {
                BlockSlider(
                    value: 50, scale: .percent(range: 25...100), name: "editor.attr.strength",
                    onBegin: {},
                    onChange: { _ in }, onEnd: {}
                )
                .disabled(off)
            }
        }
        let (host, window, view) = try hosted(Switch(off: true))
        _ = window
        #expect(!view.isEnabled)

        host.rootView = Switch(off: false)
        let deadline = Date().addingTimeInterval(3)
        while !view.isEnabled, Date() < deadline {
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
        #expect(view.isEnabled)
    }

    // MARK: The face

    /// The columns of `row` of `image` that are filled, which is the part of the block that the
    /// accent color covers: a blend that is more opaque than the track alone. The rows to ask are
    /// the ones above and below the number, where there is no text: the number is in the rows 6 to
    /// 14 of the 20, and the rows 3 and 16 are clear of it. The rounding of the corners takes no
    /// more than a column off each end of them.
    private func filledColumns(_ image: RenderedImage, row: Int) -> Range<Int>? {
        // The track alone is 7 % of the primary color, the filled part 22 % of the accent color
        // over it: alphas of 18 and 70 out of 255.
        image.runs(inRow: row) { $0.alpha > 43 }.first
    }

    @Test("the filled part is as wide as the number says, from the left edge, with a flat end")
    func filledPartIsAsWideAsTheNumber() throws {
        for (value, expected) in [(50, 56), (10, 11), (80, 90), (100, 112), (25, 28)] {
            let image = try #require(
                RenderedImage(BlockSliderFace(value: value, scale: .percent(range: 0...100))))
            #expect(image.width == 112 && image.height == 20)
            let top = try #require(filledColumns(image, row: 3), "value \(value)")
            #expect(top.lowerBound <= 1, "value \(value) begins at \(top.lowerBound)")
            #expect(abs(top.upperBound - expected) <= 1, "value \(value): \(top) not \(expected)")
            // The end of the filled part is straight: the same column near the bottom.
            let bottom = try #require(filledColumns(image, row: 16), "value \(value)")
            #expect(abs(bottom.upperBound - top.upperBound) <= 1, "value \(value)")
        }
    }

    @Test("the dim is wider by its picture, which is at the left end and not in the number's way")
    func theDimHasItsPicture() throws {
        let plain = try #require(
            RenderedImage(
                BlockSliderFace(
                    value: 55, scale: .percent(range: 0...100), width: BlockSlider.dimWidth)))
        let drawn = try #require(
            RenderedImage(
                BlockSliderFace(
                    value: 55, scale: .percent(range: 0...100), width: BlockSlider.dimWidth,
                    icon: .dim)))

        #expect(plain.width == 132 && drawn.width == 132 && drawn.height == 20)
        // The picture is in the columns from 8 to 18; the middle of the block is the same.
        let left = CGRect(x: 5, y: 3, width: 16, height: 14)
        let middle = CGRect(x: 50, y: 3, width: 32, height: 14)
        #expect(drawn.differences(from: plain, in: left) > 20)
        #expect(drawn.differences(from: plain, in: middle) == 0)

        // It is gray: it says what the block is for, and the number is what is read. The most
        // opaque pixel of it is the color of the text at half its strength over the block; the
        // text itself would be all of it, 255 of 255.
        let strongest = (5..<21).flatMap { column in
            (3..<17).map { drawn.pixel(column: column, row: $0).alpha }
        }.max()
        #expect((120..<200).contains(Int(strongest ?? 0)), "\(strongest ?? 0)")
    }

    @Test("hover and drag make the filled part stronger, and off makes the block faint")
    func states() throws {
        func alpha(_ view: some View) throws -> Int {
            Int(try #require(RenderedImage(view)).pixel(column: 10, row: 7).alpha)
        }
        let rest = try alpha(BlockSliderFace(value: 50, scale: .percent(range: 0...100)))
        let hover = try alpha(
            BlockSliderFace(value: 50, scale: .percent(range: 0...100), isHovering: true))
        let drag = try alpha(
            BlockSliderFace(
                value: 50, scale: .percent(range: 0...100), isHovering: true, isDragging: true))
        let off = try alpha(
            BlockSliderFace(value: 50, scale: .percent(range: 0...100)).disabled(true))

        #expect(rest < hover && hover < drag, "\(rest) \(hover) \(drag)")
        #expect(off < rest * 6 / 10, "off \(off) rest \(rest)")
    }

    /// The columns of `image`, from `start` on, that have text in them: dark and opaque ink
    /// between the rows 3 and 17, which the track and the filled part are not.
    private func textColumns(_ image: RenderedImage, from start: Int = 0) -> ClosedRange<Int>? {
        let columns = (start..<image.width).filter { column in
            (3..<17).contains { image.pixel(column: column, row: $0).isDark }
        }
        guard let first = columns.first, let last = columns.last else { return nil }
        return first...last
    }

    @Test("the number is in the middle of the whole block, whatever its value and its picture")
    func theNumberIsInTheMiddle() throws {
        for value in [11, 25, 50, 88, 100] {
            let image = try #require(
                RenderedImage(BlockSliderFace(value: value, scale: .percent(range: 0...100))))
            let ink = try #require(textColumns(image), "value \(value)")
            #expect(ink.count > 12, "value \(value): \(ink)")
            #expect(abs(Double(ink.lowerBound + ink.upperBound) / 2 - 56) <= 4, "\(value): \(ink)")
        }
        // With the picture at the left end the number is still in the middle of the block of 132
        // points, and not of what is left of it.
        let dim = try #require(
            RenderedImage(
                BlockSliderFace(
                    value: 55, scale: .percent(range: 0...100), width: BlockSlider.dimWidth,
                    icon: .dim)))
        let ink = try #require(textColumns(dim, from: 26))
        #expect(abs(Double(ink.lowerBound + ink.upperBound) / 2 - 66) <= 4, "\(ink)")
    }
}
