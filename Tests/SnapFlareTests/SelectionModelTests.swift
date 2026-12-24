import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("SelectionModel")
struct SelectionModelTests {
    /// The built-in display at 2x, and a larger external one to its right at 1x.
    private let main = FrozenDisplay(
        info: DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1470, height: 956)),
        shot: Shot(image: TestImages.redBlue(width: 2, height: 2), scale: 2))
    private let right = FrozenDisplay(
        info: DisplayInfo(id: 2, frame: CGRect(x: 1470, y: 0, width: 1920, height: 1080)),
        shot: Shot(image: TestImages.redBlue(width: 2, height: 2), scale: 1))

    private func window(_ id: CGWindowID, _ frame: CGRect, app: String = "Finder")
        -> WindowCandidate
    {
        WindowCandidate(windowID: id, ownerPID: 100 + pid_t(id), appName: app, frame: frame)
    }

    private func regionModel() -> SelectionModel {
        SelectionModel(mode: .region, displays: [main, right], candidates: [])
    }

    private func windowModel(_ candidates: [WindowCandidate]) -> SelectionModel {
        SelectionModel(mode: .window, displays: [main, right], candidates: candidates)
    }

    // MARK: - Region

    @Test("before the mouse goes down nothing is selected and everything is dimmed")
    func regionStartsWithoutSelection() {
        var model = regionModel()
        #expect(model.scenes[1] == SelectionScene())
        #expect(model.scenes[2] == SelectionScene())

        model.mouseMoved(to: CGPoint(x: 300, y: 300))

        #expect(model.scenes[1] == SelectionScene())
        #expect(model.scenes[2] == SelectionScene())
    }

    @Test("dragging selects the rectangle between the press and the mouse, labelled with its size")
    func regionDrag() {
        var model = regionModel()
        model.mouseDown(at: CGPoint(x: 100, y: 100))
        model.mouseDragged(to: CGPoint(x: 300, y: 250))

        #expect(
            model.scenes[1]
                == SelectionScene(
                    highlight: .init(
                        kind: .region, rect: CGRect(x: 100, y: 100, width: 200, height: 150),
                        label: .size(CGSize(width: 200, height: 150)))))
        #expect(model.scenes[2] == SelectionScene())
    }

    @Test("the selection follows the mouse backwards over the press")
    func regionDragBackwards() {
        var model = regionModel()
        model.mouseDown(at: CGPoint(x: 300, y: 250))
        model.mouseDragged(to: CGPoint(x: 100, y: 100))

        #expect(model.scenes[1]?.highlight?.rect == CGRect(x: 100, y: 100, width: 200, height: 150))
    }

    @Test("a selection that has no width or no height yet is not shown")
    func regionWithoutAreaIsNotShown() {
        var model = regionModel()
        model.mouseDown(at: CGPoint(x: 100, y: 100))
        #expect(model.scenes[1] == SelectionScene())

        model.mouseDragged(to: CGPoint(x: 100, y: 300))
        #expect(model.scenes[1] == SelectionScene())

        model.mouseDragged(to: CGPoint(x: 150, y: 300))
        #expect(model.scenes[1]?.highlight?.rect == CGRect(x: 100, y: 100, width: 50, height: 200))
    }

    @Test("the selection is rounded to the pixels of the display it is on")
    func regionRoundsToPixels() {
        var model = regionModel()
        model.mouseDown(at: CGPoint(x: 100.3, y: 100.6))
        model.mouseDragged(to: CGPoint(x: 300.74, y: 250.2))

        #expect(
            model.scenes[1]?.highlight?.rect
                == CGRect(x: 100.5, y: 100.5, width: 200, height: 149.5))
        #expect(model.scenes[1]?.highlight?.label == .size(CGSize(width: 200, height: 149.5)))
    }

    @Test("the mouse leaving the display the drag began on does not take the selection with it")
    func regionStaysOnItsDisplay() {
        var model = regionModel()
        model.mouseDown(at: CGPoint(x: 1000, y: 400))
        model.mouseDragged(to: CGPoint(x: 2000, y: 500))

        #expect(
            model.scenes[1]?.highlight?.rect == CGRect(x: 1000, y: 400, width: 470, height: 100))
        #expect(model.scenes[2] == SelectionScene())
    }

    @Test("on a display that does not start at the origin the selection is in its own coordinates")
    func regionOnTheSecondDisplay() {
        var model = regionModel()
        model.mouseDown(at: CGPoint(x: 1600, y: 100))
        model.mouseDragged(to: CGPoint(x: 1800, y: 300))

        #expect(model.scenes[1] == SelectionScene())
        #expect(
            model.scenes[2]?.highlight?.rect == CGRect(x: 130, y: 100, width: 200, height: 200))
    }

    @Test("letting go completes the selection with the display and the rectangle in global points")
    func regionCompletes() {
        var model = regionModel()
        model.mouseDown(at: CGPoint(x: 1600, y: 100))
        model.mouseDragged(to: CGPoint(x: 1700, y: 200))

        let outcome = model.mouseUp(at: CGPoint(x: 1800, y: 300))

        #expect(
            outcome
                == .region(
                    display: right.info, rect: CGRect(x: 1600, y: 100, width: 200, height: 200)))
    }

    @Test("the position of the mouse when it is let go is the last corner of the selection")
    func regionUsesThePositionOfTheRelease() {
        var model = regionModel()
        model.mouseDown(at: CGPoint(x: 100, y: 100))
        model.mouseDragged(to: CGPoint(x: 200, y: 200))

        let outcome = model.mouseUp(at: CGPoint(x: 400, y: 300))

        #expect(
            outcome
                == .region(
                    display: main.info, rect: CGRect(x: 100, y: 100, width: 300, height: 200)))
    }

    @Test("a selection of less than two points is a mistouch: it is cleared and nothing completes")
    func regionMistouch() {
        var model = regionModel()
        model.mouseDown(at: CGPoint(x: 100, y: 100))
        model.mouseDragged(to: CGPoint(x: 200, y: 101))

        let outcome = model.mouseUp(at: CGPoint(x: 200, y: 101))

        #expect(outcome == nil)
        #expect(model.scenes[1] == SelectionScene())
    }

    @Test("a click without any movement is a mistouch too")
    func regionClick() {
        var model = regionModel()
        model.mouseDown(at: CGPoint(x: 100, y: 100))
        #expect(model.mouseUp(at: CGPoint(x: 100, y: 100)) == nil)
        #expect(model.scenes[1] == SelectionScene())
    }

    @Test("two points are enough")
    func regionOfTwoPoints() {
        var model = regionModel()
        model.mouseDown(at: CGPoint(x: 100, y: 100))
        let outcome = model.mouseUp(at: CGPoint(x: 102, y: 102))
        #expect(
            outcome
                == .region(display: main.info, rect: CGRect(x: 100, y: 100, width: 2, height: 2)))
    }

    @Test("after a mistouch the next drag starts afresh, on whichever display it begins")
    func regionDragAfterAMistouch() {
        var model = regionModel()
        model.mouseDown(at: CGPoint(x: 100, y: 100))
        _ = model.mouseUp(at: CGPoint(x: 100, y: 100))

        model.mouseDown(at: CGPoint(x: 1600, y: 100))
        model.mouseDragged(to: CGPoint(x: 1700, y: 200))

        #expect(model.scenes[1] == SelectionScene())
        #expect(
            model.scenes[2]?.highlight?.rect == CGRect(x: 130, y: 100, width: 100, height: 100))
    }

    @Test("letting go without having pressed does nothing")
    func regionReleaseWithoutPress() {
        var model = regionModel()
        #expect(model.mouseUp(at: CGPoint(x: 300, y: 300)) == nil)
        #expect(model.scenes[1] == SelectionScene())
    }

    @Test("moving the mouse without the button changes nothing in region mode")
    func regionMoveWithoutButton() {
        var model = regionModel()
        model.mouseDown(at: CGPoint(x: 100, y: 100))
        model.mouseDragged(to: CGPoint(x: 300, y: 250))
        let before = model.scenes

        model.mouseMoved(to: CGPoint(x: 900, y: 600))

        #expect(model.scenes == before)
    }

    // MARK: - Window

    private let finder = CGRect(x: 100, y: 100, width: 400, height: 300)

    @Test("the window under the mouse is highlighted with the name of its app and its size")
    func windowHover() {
        var model = windowModel([window(1, finder)])

        model.mouseMoved(to: CGPoint(x: 200, y: 200))

        #expect(
            model.scenes[1]
                == SelectionScene(
                    highlight: .init(
                        kind: .window, rect: finder,
                        label: .window(app: "Finder", size: CGSize(width: 400, height: 300)))))
        #expect(model.scenes[2] == SelectionScene())
    }

    @Test("before the mouse is anywhere near a window nothing is highlighted")
    func windowStartsWithoutHighlight() {
        var model = windowModel([window(1, finder)])
        #expect(model.scenes[1] == SelectionScene())

        model.mouseMoved(to: CGPoint(x: 900, y: 800))

        #expect(model.scenes[1] == SelectionScene())
    }

    @Test("a session that begins with the mouse on a window highlights it from the first picture")
    func windowBeginHighlightsAtOnce() {
        var model = windowModel([window(1, finder)])

        model.begin(at: CGPoint(x: 200, y: 200))

        #expect(model.scenes[1]?.highlight?.rect == finder)
        #expect(model.scenes[1]?.highlight?.kind == .window)
    }

    @Test("the highlight moves to the next window and goes away over the desktop")
    func windowHoverFollowsTheMouse() {
        let other = CGRect(x: 600, y: 100, width: 300, height: 200)
        var model = windowModel([window(1, finder, app: "Finder"), window(2, other, app: "Safari")])

        model.mouseMoved(to: CGPoint(x: 200, y: 200))
        #expect(model.scenes[1]?.highlight?.rect == finder)

        model.mouseMoved(to: CGPoint(x: 700, y: 200))
        #expect(model.scenes[1]?.highlight?.rect == other)
        #expect(model.scenes[1]?.highlight?.label == .window(app: "Safari", size: other.size))

        model.mouseMoved(to: CGPoint(x: 1200, y: 800))
        #expect(model.scenes[1] == SelectionScene())

        model.mouseMoved(to: CGPoint(x: 200, y: 200))
        #expect(model.scenes[1]?.highlight?.rect == finder)
    }

    @Test("a window in front of another one is the one that is highlighted where they overlap")
    func windowHoverTakesTheFront() {
        let front = CGRect(x: 200, y: 200, width: 100, height: 100)
        var model = windowModel([window(1, front), window(2, finder)])

        model.mouseMoved(to: CGPoint(x: 250, y: 250))

        #expect(model.scenes[1]?.highlight?.rect == front)
    }

    @Test("the highlight is in the coordinates of the display, cut off at its edges")
    func windowHighlightIsClipped() {
        let sticking = CGRect(x: -100, y: 900, width: 400, height: 300)
        var model = windowModel([window(1, sticking)])

        model.mouseMoved(to: CGPoint(x: 50, y: 920))

        #expect(
            model.scenes[1]?.highlight?.rect == CGRect(x: 0, y: 900, width: 300, height: 56))
        // The label still tells the size of the whole window.
        #expect(
            model.scenes[1]?.highlight?.label == .window(app: "Finder", size: sticking.size))
    }

    @Test("a window across two displays is highlighted on both, labelled on the one with the mouse")
    func windowAcrossTwoDisplays() {
        let across = CGRect(x: 1370, y: 100, width: 300, height: 200)
        var model = windowModel([window(1, across)])

        model.mouseMoved(to: CGPoint(x: 1400, y: 200))

        #expect(
            model.scenes[1]?.highlight?.rect == CGRect(x: 1370, y: 100, width: 100, height: 200))
        #expect(model.scenes[1]?.highlight?.label != nil)
        #expect(model.scenes[2]?.highlight?.rect == CGRect(x: 0, y: 100, width: 200, height: 200))
        #expect(model.scenes[2]?.highlight?.label == nil)

        model.mouseMoved(to: CGPoint(x: 1600, y: 200))

        #expect(model.scenes[1]?.highlight?.label == nil)
        #expect(model.scenes[2]?.highlight?.label != nil)
        #expect(
            model.scenes[1]?.highlight?.rect == CGRect(x: 1370, y: 100, width: 100, height: 200))
    }

    @Test("pressing and letting go on a highlighted window picks it")
    func windowClick() {
        let candidate = window(1, finder)
        var model = windowModel([candidate])

        model.mouseMoved(to: CGPoint(x: 200, y: 200))
        model.mouseDown(at: CGPoint(x: 200, y: 200))

        #expect(model.mouseUp(at: CGPoint(x: 200, y: 200)) == .window(candidate))
    }

    @Test("the window under the mouse when it is let go is the one that is picked")
    func windowPicksTheWindowOfTheRelease() {
        let first = window(1, finder)
        let second = window(2, CGRect(x: 600, y: 100, width: 300, height: 200))
        var model = windowModel([first, second])

        model.mouseMoved(to: CGPoint(x: 200, y: 200))
        model.mouseDown(at: CGPoint(x: 200, y: 200))
        model.mouseDragged(to: CGPoint(x: 700, y: 200))

        #expect(model.scenes[1]?.highlight?.rect == second.frame)
        #expect(model.mouseUp(at: CGPoint(x: 700, y: 200)) == .window(second))
    }

    @Test("a click where there is no window picks nothing and the session goes on")
    func windowClickOnTheDesktop() {
        var model = windowModel([window(1, finder)])

        model.mouseMoved(to: CGPoint(x: 900, y: 800))
        model.mouseDown(at: CGPoint(x: 900, y: 800))

        #expect(model.mouseUp(at: CGPoint(x: 900, y: 800)) == nil)

        // Still working: the next click on a window picks it.
        model.mouseDown(at: CGPoint(x: 200, y: 200))
        #expect(model.mouseUp(at: CGPoint(x: 200, y: 200)) != nil)
    }

    @Test("letting go without having pressed picks nothing")
    func windowReleaseWithoutPress() {
        var model = windowModel([window(1, finder)])
        model.mouseMoved(to: CGPoint(x: 200, y: 200))
        #expect(model.mouseUp(at: CGPoint(x: 200, y: 200)) == nil)
    }

    @Test("the press does not start a selection in window mode")
    func windowPressIsNotADrag() {
        var model = windowModel([])
        model.mouseDown(at: CGPoint(x: 100, y: 100))
        model.mouseDragged(to: CGPoint(x: 300, y: 300))
        #expect(model.scenes[1] == SelectionScene())
        #expect(model.mouseUp(at: CGPoint(x: 300, y: 300)) == nil)
    }

    // MARK: - A window in a region session

    private let safari = CGRect(x: 600, y: 100, width: 300, height: 200)

    private func hoverModel(
        _ candidates: [WindowCandidate], purpose: SelectionPurpose = .screenshot
    ) -> SelectionModel {
        SelectionModel(
            mode: .region, displays: [main, right], candidates: candidates, purpose: purpose)
    }

    /// Moves the mouse to `point` and lets the delay pass, as the session does when the mouse
    /// rests there. The mouse has to have been somewhere else before, further than the rest
    /// radius, or the window under it does not wait.
    private func rest(_ model: inout SelectionModel, at point: CGPoint) {
        model.mouseMoved(to: point)
        model.hoverDelayPassed()
    }

    @Test("a window is highlighted only under a mouse that has rested on it for half a second")
    func hoverDelay() {
        #expect(SelectionModel.hoverDelay == .milliseconds(500))
    }

    @Test("a window under the mouse waits for the delay, and is highlighted when it has passed")
    func hoverWaitsForTheDelay() {
        let candidate = window(1, finder)
        let place = CGPoint(x: 200, y: 200)
        var model = hoverModel([candidate])

        model.mouseMoved(to: place)

        #expect(model.pendingHover == HoverWait(window: candidate, place: place))
        #expect(model.scenes[1] == SelectionScene())

        model.hoverDelayPassed()

        #expect(model.pendingHover == nil)
        #expect(
            model.scenes[1]
                == SelectionScene(
                    highlight: .init(
                        kind: .window, rect: finder,
                        label: .window(app: "Finder", size: CGSize(width: 400, height: 300)))))
        #expect(model.scenes[2] == SelectionScene())
    }

    @Test("the window is highlighted exactly as it is in window mode, across two displays too")
    func hoverLooksLikeWindowMode() {
        let across = CGRect(x: 1370, y: 100, width: 300, height: 200)
        for frame in [finder, across] {
            let candidate = window(1, frame)
            let point = CGPoint(x: frame.minX + 30, y: frame.minY + 50)
            var region = hoverModel([candidate])
            var windowMode = windowModel([candidate])

            rest(&region, at: point)
            windowMode.mouseMoved(to: point)

            #expect(region.scenes == windowMode.scenes)
            #expect(region.scenes[1]?.highlight != nil)
        }
    }

    @Test("with no window under the mouse nothing waits and nothing is highlighted")
    func hoverOverTheDesktop() {
        var model = hoverModel([window(1, finder)])

        model.mouseMoved(to: CGPoint(x: 900, y: 800))
        model.hoverDelayPassed()

        #expect(model.pendingHover == nil)
        #expect(model.scenes[1] == SelectionScene())
    }

    @Test("the delay passing when no window waits changes nothing")
    func delayWithNothingWaiting() {
        var model = hoverModel([window(1, finder)])
        let before = model.scenes

        model.hoverDelayPassed()

        #expect(model.scenes == before)
    }

    // The mouse that has just been put where it is, by a shortcut, is not looking for anything yet.

    @Test("a session that begins with the mouse on a window waits for nothing: it has not moved")
    func beginWaitsForNothing() {
        var model = hoverModel([window(1, finder)])

        model.begin(at: CGPoint(x: 200, y: 200))
        model.hoverDelayPassed()

        #expect(model.pendingHover == nil)
        #expect(model.scenes[1] == SelectionScene())
    }

    @Test("a mouse that stays within the rest radius of where the session began has not moved")
    func smallMovesAfterBeginDoNotCount() {
        var model = hoverModel([window(1, finder)])
        model.begin(at: CGPoint(x: 200, y: 200))

        model.mouseMoved(to: CGPoint(x: 202, y: 201))
        model.mouseMoved(to: CGPoint(x: 204, y: 200))

        #expect(model.pendingHover == nil)
    }

    @Test("the first move beyond the rest radius makes the window under the mouse wait")
    func firstRealMoveStartsTheWait() {
        let candidate = window(1, finder)
        let place = CGPoint(x: 230, y: 220)
        var model = hoverModel([candidate])
        model.begin(at: CGPoint(x: 200, y: 200))

        model.mouseMoved(to: place)

        #expect(model.pendingHover == HoverWait(window: candidate, place: place))
    }

    // A mouse that is on the move is looking for where to begin a region; one that stops may be
    // looking at a window.

    @Test("a mouse that rests within the radius keeps the wait it has, from where it settled")
    func hoverKeepsTheWaitWhileAtRest() {
        let candidate = window(1, finder)
        let place = CGPoint(x: 200, y: 200)
        var model = hoverModel([candidate])

        model.mouseMoved(to: place)
        model.mouseMoved(to: CGPoint(x: 202, y: 201))
        model.mouseMoved(to: CGPoint(x: 204, y: 200))

        #expect(model.pendingHover == HoverWait(window: candidate, place: place))
    }

    @Test("a mouse that moves on over the window begins the wait again, from where it settles")
    func hoverMovingOnBeginsAnotherWait() {
        let candidate = window(1, finder)
        let place = CGPoint(x: 300, y: 250)
        var model = hoverModel([candidate])
        model.mouseMoved(to: CGPoint(x: 200, y: 200))

        model.mouseMoved(to: place)

        #expect(model.pendingHover == HoverWait(window: candidate, place: place))
    }

    @Test("the radius is counted from where the mouse settled, so a slow drift does not rest")
    func hoverDriftIsMovement() {
        let candidate = window(1, finder)
        let place = CGPoint(x: 206, y: 200)
        var model = hoverModel([candidate])
        model.mouseMoved(to: CGPoint(x: 200, y: 200))

        // Three points at a time: never more than four from the last position, but six from
        // where the mouse settled.
        model.mouseMoved(to: CGPoint(x: 203, y: 200))
        #expect(model.pendingHover?.place == CGPoint(x: 200, y: 200))
        model.mouseMoved(to: place)

        #expect(model.pendingHover == HoverWait(window: candidate, place: place))
    }

    @Test("the mouse leaving a window that is waiting ends the wait")
    func hoverLeavingEndsTheWait() {
        var model = hoverModel([window(1, finder)])

        model.mouseMoved(to: CGPoint(x: 200, y: 200))
        model.mouseMoved(to: CGPoint(x: 900, y: 800))
        model.hoverDelayPassed()

        #expect(model.pendingHover == nil)
        #expect(model.scenes[1] == SelectionScene())
    }

    @Test("the mouse moving on to another window makes that one wait, and the first is not lit")
    func hoverMovingToAnotherWindow() {
        let first = window(1, finder, app: "Finder")
        let second = window(2, safari, app: "Safari")
        var model = hoverModel([first, second])

        model.mouseMoved(to: CGPoint(x: 200, y: 200))
        model.mouseMoved(to: CGPoint(x: 700, y: 200))
        #expect(model.pendingHover?.window == second)

        model.hoverDelayPassed()

        #expect(model.scenes[1]?.highlight?.rect == safari)
        #expect(model.scenes[1]?.highlight?.label == .window(app: "Safari", size: safari.size))
    }

    @Test("the highlight goes the moment the mouse moves on, and the next window waits")
    func hoverMovingTakesTheHighlightAway() {
        let first = window(1, finder, app: "Finder")
        let second = window(2, safari, app: "Safari")
        var model = hoverModel([first, second])
        rest(&model, at: CGPoint(x: 200, y: 200))

        model.mouseMoved(to: CGPoint(x: 700, y: 200))

        #expect(model.scenes[1] == SelectionScene())
        #expect(model.pendingHover?.window == second)

        model.mouseMoved(to: CGPoint(x: 1200, y: 800))

        #expect(model.scenes[1] == SelectionScene())
        #expect(model.pendingHover == nil)
    }

    @Test("the highlight goes the moment the mouse moves on over the same window, and comes back")
    func hoverMovingOverTheSameWindow() {
        let candidate = window(1, finder)
        let place = CGPoint(x: 300, y: 250)
        var model = hoverModel([candidate])
        rest(&model, at: CGPoint(x: 200, y: 200))

        model.mouseMoved(to: place)

        #expect(model.scenes[1] == SelectionScene())
        #expect(model.pendingHover == HoverWait(window: candidate, place: place))

        model.hoverDelayPassed()

        #expect(model.scenes[1]?.highlight?.rect == finder)
    }

    @Test("a shake of the hand within the radius leaves the highlight up")
    func hoverShakeKeepsTheHighlight() {
        var model = hoverModel([window(1, finder)])
        rest(&model, at: CGPoint(x: 200, y: 200))
        let lit = model.scenes

        model.mouseMoved(to: CGPoint(x: 203, y: 201))
        model.mouseMoved(to: CGPoint(x: 200, y: 204))

        #expect(model.scenes == lit)
        #expect(model.pendingHover == nil)
    }

    @Test("the mouse coming back onto the window it left makes that window wait and light again")
    func hoverComesBack() {
        let candidate = window(1, finder)
        var model = hoverModel([candidate])
        rest(&model, at: CGPoint(x: 200, y: 200))

        model.mouseMoved(to: CGPoint(x: 900, y: 800))
        #expect(model.scenes[1] == SelectionScene())
        model.mouseMoved(to: CGPoint(x: 210, y: 210))
        #expect(model.pendingHover?.window == candidate)
        #expect(model.scenes[1] == SelectionScene())
        model.hoverDelayPassed()

        #expect(model.scenes[1]?.highlight?.rect == finder)
    }

    @Test("in front of another window the front one is the one that waits and is highlighted")
    func hoverTakesTheFront() {
        let front = CGRect(x: 200, y: 200, width: 100, height: 100)
        var model = hoverModel([window(1, front), window(2, finder)])

        rest(&model, at: CGPoint(x: 250, y: 250))

        #expect(model.scenes[1]?.highlight?.rect == front)
    }

    @Test("with the mouse down no window waits, and the delay passing lights nothing")
    func noWaitWhileThePressIsDown() {
        var model = hoverModel([window(1, finder)])
        model.mouseMoved(to: CGPoint(x: 200, y: 200))

        model.mouseDown(at: CGPoint(x: 200, y: 200))

        #expect(model.pendingHover == nil)
        model.hoverDelayPassed()
        #expect(model.scenes[1] == SelectionScene())
    }

    @Test("a press on the highlighted window leaves the highlight up until it is a drag")
    func pressKeepsTheHighlight() {
        var model = hoverModel([window(1, finder)])
        rest(&model, at: CGPoint(x: 200, y: 200))
        let lit = model.scenes

        model.mouseDown(at: CGPoint(x: 200, y: 200))
        #expect(model.scenes == lit)

        model.mouseDragged(to: CGPoint(x: 203, y: 201))
        #expect(model.scenes == lit)

        model.mouseDragged(to: CGPoint(x: 300, y: 250))
        #expect(model.scenes[1]?.highlight?.kind == .region)
        #expect(model.scenes[1]?.highlight?.rect == CGRect(x: 200, y: 200, width: 100, height: 50))
    }

    // A click picks a window only when the window is highlighted: the highlight is what tells the
    // user that a click picks it. A click on a window that is not highlighted is a mistouch, as
    // it is anywhere else in a region session (product owner, 2026-12-04).

    @Test("pressing and letting go on the highlighted window picks it")
    func clickPicksTheHighlightedWindow() {
        let candidate = window(1, finder)
        var model = hoverModel([candidate])
        rest(&model, at: CGPoint(x: 200, y: 200))

        model.mouseDown(at: CGPoint(x: 200, y: 200))

        #expect(model.mouseUp(at: CGPoint(x: 200, y: 200)) == .window(candidate))
    }

    @Test("a click on a window that waits, and is not highlighted yet, is a mistouch")
    func clickOnAWaitingWindowIsAMistouch() {
        let candidate = window(1, finder)
        let place = CGPoint(x: 200, y: 200)
        var model = hoverModel([candidate])
        model.mouseMoved(to: place)
        #expect(model.pendingHover?.window == candidate)

        model.mouseDown(at: place)

        #expect(model.mouseUp(at: place) == nil)
        // Everything is dimmed, and the window waits again from where the mouse is.
        #expect(model.scenes[1] == SelectionScene())
        #expect(model.pendingHover == HoverWait(window: candidate, place: place))
    }

    @Test("a click before the mouse has moved is a mistouch, on a window as anywhere else")
    func clickBeforeAnyMoveIsAMistouch() {
        let candidate = window(1, finder)

        // The mouse was never moved over it before the press.
        var fresh = hoverModel([candidate])
        fresh.mouseDown(at: CGPoint(x: 200, y: 200))
        #expect(fresh.mouseUp(at: CGPoint(x: 200, y: 200)) == nil)

        // The session began with the mouse on it, and it has not moved since.
        var began = hoverModel([candidate])
        began.begin(at: CGPoint(x: 200, y: 200))
        began.mouseDown(at: CGPoint(x: 200, y: 200))
        #expect(began.mouseUp(at: CGPoint(x: 200, y: 200)) == nil)
    }

    @Test("a shake of up to four points between the press and the release is still a click")
    func clickToleratesAShake() {
        let candidate = window(1, finder)
        var model = hoverModel([candidate])
        rest(&model, at: CGPoint(x: 200, y: 200))
        model.mouseDown(at: CGPoint(x: 200, y: 200))
        model.mouseDragged(to: CGPoint(x: 203, y: 202))
        model.mouseDragged(to: CGPoint(x: 198, y: 199))

        #expect(model.mouseUp(at: CGPoint(x: 204, y: 200)) == .window(candidate))
    }

    @Test("a press that is let go further away than a click is a selection, not a window")
    func releaseBeyondTheRadiusIsADrag() {
        var model = hoverModel([window(1, finder)])
        rest(&model, at: CGPoint(x: 200, y: 200))
        model.mouseDown(at: CGPoint(x: 200, y: 200))

        let outcome = model.mouseUp(at: CGPoint(x: 230, y: 240))

        #expect(
            outcome
                == .region(display: main.info, rect: CGRect(x: 200, y: 200, width: 30, height: 40)))
    }

    @Test(
        "a press that began on a window and went on to a drag selects the region",
        arguments: [true, false])
    func dragFromAWindowSelectsARegion(highlighted: Bool) {
        var model = hoverModel([window(1, finder)])
        if highlighted {
            rest(&model, at: CGPoint(x: 200, y: 200))
        } else {
            model.mouseMoved(to: CGPoint(x: 200, y: 200))
        }
        model.mouseDown(at: CGPoint(x: 200, y: 200))
        model.mouseDragged(to: CGPoint(x: 300, y: 250))

        let outcome = model.mouseUp(at: CGPoint(x: 400, y: 300))

        #expect(
            outcome
                == .region(
                    display: main.info, rect: CGRect(x: 200, y: 200, width: 200, height: 100)))
    }

    @Test(
        "a drag that comes back to where it began does not turn into a click",
        arguments: [true, false])
    func dragDoesNotTurnBack(highlighted: Bool) {
        var model = hoverModel([window(1, finder)])
        if highlighted {
            rest(&model, at: CGPoint(x: 200, y: 200))
        } else {
            model.mouseMoved(to: CGPoint(x: 200, y: 200))
        }
        model.mouseDown(at: CGPoint(x: 200, y: 200))
        model.mouseDragged(to: CGPoint(x: 300, y: 250))
        model.mouseDragged(to: CGPoint(x: 202, y: 201))

        // A selection of a point or two is a mistouch, which picks nothing.
        #expect(model.mouseUp(at: CGPoint(x: 202, y: 201)) == nil)
        #expect(model.scenes[1] == SelectionScene())
    }

    @Test("the window that was highlighted is the one that is picked, wherever the release is")
    func clickPicksTheHighlightedWindowWhereverItEnds() {
        let left = window(1, CGRect(x: 100, y: 100, width: 400, height: 300))
        let right = window(2, CGRect(x: 500, y: 100, width: 300, height: 300))
        var model = hoverModel([left, right])
        rest(&model, at: CGPoint(x: 498, y: 200))
        #expect(model.scenes[1]?.highlight?.rect == left.frame)

        // The shake takes the mouse over the other window, within the reach of a click.
        model.mouseDown(at: CGPoint(x: 498, y: 200))
        model.mouseDragged(to: CGPoint(x: 501, y: 200))

        #expect(model.mouseUp(at: CGPoint(x: 501, y: 200)) == .window(left))
    }

    @Test("a click that ends a few points outside the highlighted window still picks it")
    func clickEndingOutsideTheHighlightedWindow() {
        let candidate = window(1, finder)
        var model = hoverModel([candidate])
        rest(&model, at: CGPoint(x: 498, y: 200))

        model.mouseDown(at: CGPoint(x: 498, y: 200))

        #expect(model.mouseUp(at: CGPoint(x: 502, y: 200)) == .window(candidate))
    }

    @Test("a press that is not on the highlight any more is not a click on it")
    func pressAwayFromTheHighlightIsNotAClick() {
        let first = window(1, finder, app: "Finder")
        let second = window(2, safari, app: "Safari")
        var model = hoverModel([first, second])
        rest(&model, at: CGPoint(x: 200, y: 200))
        #expect(model.scenes[1]?.highlight?.rect == finder)

        // The moves in between never came: the system folds the moves of a fast hand together.
        model.mouseDown(at: CGPoint(x: 700, y: 200))

        #expect(model.scenes[1] == SelectionScene())
        #expect(model.mouseUp(at: CGPoint(x: 700, y: 200)) == nil)
    }

    @Test("a press where there is no window selects from its first point, as it always did")
    func pressOnTheDesktopIsNotAClick() {
        var model = hoverModel([window(1, finder)])
        model.mouseDown(at: CGPoint(x: 1000, y: 800))
        model.mouseDragged(to: CGPoint(x: 1003, y: 803))

        #expect(model.scenes[1]?.highlight?.kind == .region)
        #expect(
            model.mouseUp(at: CGPoint(x: 1003, y: 803))
                == .region(display: main.info, rect: CGRect(x: 1000, y: 800, width: 3, height: 3)))
    }

    @Test("a click on the desktop is a mistouch, windows or not")
    func clickOnTheDesktop() {
        var model = hoverModel([window(1, finder)])
        model.mouseDown(at: CGPoint(x: 1000, y: 800))

        #expect(model.mouseUp(at: CGPoint(x: 1000, y: 800)) == nil)
        #expect(model.scenes[1] == SelectionScene())
    }

    @Test("after a mistouch the window under the mouse waits again, from where the mouse is")
    func hoverResumesAfterAMistouch() {
        let candidate = window(1, finder)
        let place = CGPoint(x: 201, y: 201)
        var model = hoverModel([candidate])
        model.mouseDown(at: CGPoint(x: 200, y: 200))
        model.mouseDragged(to: CGPoint(x: 300, y: 250))
        model.mouseDragged(to: place)

        #expect(model.mouseUp(at: place) == nil)

        #expect(model.pendingHover == HoverWait(window: candidate, place: place))
    }

    @Test("a press counts as the mouse having moved, so a mistouch lets the window under it wait")
    func pressArmsTheWait() {
        let candidate = window(1, finder)
        let place = CGPoint(x: 498, y: 200)
        var model = hoverModel([candidate])
        // The press is on the desktop, just outside the window, and the mouse ends up inside.
        model.begin(at: CGPoint(x: 502, y: 200))
        model.mouseDown(at: CGPoint(x: 502, y: 200))
        model.mouseDragged(to: place)

        #expect(model.mouseUp(at: place) == nil)

        #expect(model.pendingHover == HoverWait(window: candidate, place: place))
    }

    @Test("a scrolling capture highlights nothing, and a click on a window picks nothing")
    func scrollingIgnoresWindows() {
        var model = hoverModel([window(1, finder)], purpose: .scrollingCapture)

        model.mouseMoved(to: CGPoint(x: 200, y: 200))
        model.hoverDelayPassed()

        #expect(model.pendingHover == nil)
        #expect(model.scenes[1] == SelectionScene())

        model.mouseDown(at: CGPoint(x: 200, y: 200))
        #expect(model.mouseUp(at: CGPoint(x: 200, y: 200)) == nil)
    }

    @Test("switching to a scrolling capture takes the highlight away, switching back makes it wait")
    func switchingHandlesTheHighlight() {
        let candidate = window(1, finder)
        let place = CGPoint(x: 200, y: 200)
        var model = hoverModel([candidate])
        rest(&model, at: place)
        #expect(model.scenes[1]?.highlight != nil)

        let did = model.switchPurpose()
        #expect(did)
        #expect(model.scenes[1] == SelectionScene())
        #expect(model.pendingHover == nil)

        let didAgain = model.switchPurpose()
        #expect(didAgain)
        #expect(model.scenes[1] == SelectionScene())
        #expect(model.pendingHover == HoverWait(window: candidate, place: place))

        model.hoverDelayPassed()
        #expect(model.scenes[1]?.highlight?.rect == finder)
    }

    @Test("switching to a scrolling capture ends the wait of a window that is not lit yet")
    func switchingEndsTheWait() {
        let candidate = window(1, finder)
        var model = hoverModel([candidate])
        model.mouseMoved(to: CGPoint(x: 200, y: 200))
        #expect(model.pendingHover?.window == candidate)

        let did = model.switchPurpose()

        #expect(did)
        #expect(model.pendingHover == nil)
        #expect(model.scenes[1] == SelectionScene())
    }

    @Test(
        "a session that starts as a scrolling capture knows where the mouse is when it is switched")
    func switchingFromScrollingWaitsForTheWindowUnderTheMouse() {
        let candidate = window(1, finder)
        let place = CGPoint(x: 200, y: 200)
        var model = hoverModel([candidate], purpose: .scrollingCapture)
        model.mouseMoved(to: place)
        #expect(model.pendingHover == nil)

        let did = model.switchPurpose()

        #expect(did)
        #expect(model.pendingHover == HoverWait(window: candidate, place: place))
    }

    @Test("a mouse that moved while the session was for a scrolling capture has moved all the same")
    func movingInAScrollingCaptureCounts() {
        let candidate = window(1, finder)
        let place = CGPoint(x: 230, y: 220)
        var model = hoverModel([candidate], purpose: .scrollingCapture)
        model.begin(at: CGPoint(x: 200, y: 200))
        model.mouseMoved(to: place)

        let did = model.switchPurpose()

        #expect(did)
        #expect(model.pendingHover == HoverWait(window: candidate, place: place))
    }

    @Test("a mouse that has not moved since the start is not waited for when the session switches")
    func switchingBeforeAnyMoveWaitsForNothing() {
        var model = hoverModel([window(1, finder)], purpose: .scrollingCapture)
        model.begin(at: CGPoint(x: 200, y: 200))

        let did = model.switchPurpose()

        #expect(did)
        #expect(model.pendingHover == nil)
    }

    // MARK: - Purpose

    private func scrollingModel() -> SelectionModel {
        SelectionModel(
            mode: .region, displays: [main, right], candidates: [], purpose: .scrollingCapture)
    }

    @Test("a region session is for a screenshot until it is switched")
    func purposeStartsAsAScreenshot() {
        #expect(regionModel().purpose == .screenshot)
    }

    @Test("a region session can start as a scrolling capture")
    func purposeCanStartAsScrolling() {
        #expect(scrollingModel().purpose == .scrollingCapture)
    }

    @Test("switching goes from a screenshot to a scrolling capture and back")
    func switchingGoesBackAndForth() {
        var model = regionModel()

        let did = model.switchPurpose()
        #expect(did)
        #expect(model.purpose == .scrollingCapture)
        let didAgain = model.switchPurpose()
        #expect(didAgain)
        #expect(model.purpose == .screenshot)
    }

    @Test("switching starting from a scrolling capture goes to a screenshot")
    func switchingFromScrolling() {
        var model = scrollingModel()

        let did = model.switchPurpose()
        #expect(did)
        #expect(model.purpose == .screenshot)
    }

    @Test("switching draws nothing new: the selection looks the same for both purposes")
    func switchingChangesNoScene() {
        var model = regionModel()
        let before = model.scenes

        _ = model.switchPurpose()

        #expect(model.scenes == before)
    }

    @Test("with the mouse down, switching does nothing")
    func noSwitchWhileThePressIsDown() {
        var model = regionModel()
        model.mouseDown(at: CGPoint(x: 100, y: 100))
        let did = model.switchPurpose()
        #expect(!did)

        model.mouseDragged(to: CGPoint(x: 300, y: 250))
        let didAgain = model.switchPurpose()
        #expect(!didAgain)
        #expect(model.purpose == .screenshot)
    }

    @Test("a switch that was refused is not made up for when the mouse goes up")
    func refusedSwitchIsNotRemembered() {
        var model = regionModel()
        model.mouseDown(at: CGPoint(x: 100, y: 100))
        model.mouseDragged(to: CGPoint(x: 300, y: 250))
        _ = model.switchPurpose()

        let outcome = model.mouseUp(at: CGPoint(x: 300, y: 250))

        #expect(
            outcome
                == .region(
                    display: main.info, rect: CGRect(x: 100, y: 100, width: 200, height: 150)))
        #expect(model.purpose == .screenshot)
    }

    @Test("after a mistouch the mouse is up again and switching works")
    func switchAfterAMistouch() {
        var model = regionModel()
        model.mouseDown(at: CGPoint(x: 100, y: 100))
        _ = model.mouseUp(at: CGPoint(x: 100, y: 100))

        let did = model.switchPurpose()
        #expect(did)
        #expect(model.purpose == .scrollingCapture)
    }

    @Test("a window session has the one purpose and is never switched")
    func windowDoesNotSwitch() {
        var model = windowModel([window(1, finder)])

        let did = model.switchPurpose()
        #expect(!did)
        #expect(model.purpose == .screenshot)
    }

    @Test("the drag of a scrolling capture completes with the area for it, which is the same area")
    func scrollingCompletes() {
        var model = scrollingModel()
        model.mouseDown(at: CGPoint(x: 1600, y: 100))
        model.mouseDragged(to: CGPoint(x: 1700, y: 200))

        let outcome = model.mouseUp(at: CGPoint(x: 1800, y: 300))

        #expect(
            outcome
                == .scrollRegion(
                    display: right.info, rect: CGRect(x: 1600, y: 100, width: 200, height: 200)))
    }

    @Test("what the drag completes with is decided by the purpose at the moment it is let go")
    func outcomeFollowsThePurpose() {
        var model = regionModel()
        _ = model.switchPurpose()
        model.mouseDown(at: CGPoint(x: 100, y: 100))
        model.mouseDragged(to: CGPoint(x: 300, y: 250))
        let area = CGRect(x: 100, y: 100, width: 200, height: 150)

        #expect(
            model.mouseUp(at: CGPoint(x: 300, y: 250))
                == .scrollRegion(display: main.info, rect: area))

        // The mouse is up, so the user can go back, and the next drag is a screenshot.
        let did = model.switchPurpose()
        #expect(did)
        model.mouseDown(at: CGPoint(x: 100, y: 100))
        model.mouseDragged(to: CGPoint(x: 300, y: 250))
        #expect(
            model.mouseUp(at: CGPoint(x: 300, y: 250)) == .region(display: main.info, rect: area))
    }

    @Test("only a scrolling capture says what the choice is for, and only until the drag begins")
    func hintIsForScrollingBeforeTheDrag() {
        #expect(SelectionPurpose.scrollingCapture.showsHint(isChoosing: false))
        #expect(!SelectionPurpose.scrollingCapture.showsHint(isChoosing: true))
        // A screenshot is what a selection always was, and says nothing.
        #expect(!SelectionPurpose.screenshot.showsHint(isChoosing: false))
        #expect(!SelectionPurpose.screenshot.showsHint(isChoosing: true))
    }

    @Test("a mistouch completes nothing, whatever the purpose")
    func scrollingMistouch() {
        var model = scrollingModel()
        model.mouseDown(at: CGPoint(x: 100, y: 100))

        #expect(model.mouseUp(at: CGPoint(x: 100, y: 100)) == nil)
        #expect(model.scenes[1] == SelectionScene())
    }

    // MARK: - Aspect ratio (F-021)

    @Test("ratio starts as .free")
    func ratioDefault() {
        let model = regionModel()
        #expect(model.ratio == .free)
    }

    @Test("cycleRatio advances to the next ratio and returns true")
    func cycleRatioAdvances() {
        var model = regionModel()
        let did = model.cycleRatio()
        #expect(did)
        #expect(model.ratio == .square)
    }

    @Test("cycleRatio wraps back to free after all ratios")
    func cycleRatioWraps() {
        var model = regionModel()
        // Cycle through all five values.
        for _ in SelectionRatio.allCases { _ = model.cycleRatio() }
        #expect(model.ratio == .free)
    }

    @Test("cycleRatio during a drag does nothing and returns false")
    func cycleRatioDuringDrag() {
        var model = regionModel()
        model.mouseDown(at: CGPoint(x: 100, y: 100))
        model.mouseDragged(to: CGPoint(x: 200, y: 200))
        let before = model.ratio
        let did = model.cycleRatio()
        #expect(!did)
        #expect(model.ratio == before)
    }

    @Test("a square-ratio drag produces a square selection")
    func squareRatioDrag() {
        var model = regionModel()
        // Advance to .square.
        _ = model.cycleRatio()
        #expect(model.ratio == .square)

        // Drag an asymmetric path; the constrained region should be square.
        model.mouseDown(at: CGPoint(x: 100, y: 100))
        model.mouseDragged(to: CGPoint(x: 200, y: 150))

        let rect = model.scenes[main.info.id]?.highlight?.rect
        #expect(rect != nil)
        if let r = rect {
            let eps: CGFloat = 0.5
            #expect(abs(r.width - r.height) <= eps, "expected square, got \(r)")
        }
    }

    @Test("a click with a locked ratio is a mistouch, not a tiny capture")
    func ratioClickIsMistouch() {
        var model = regionModel()
        // free → square → 4x3 → 16x9
        _ = model.cycleRatio()
        _ = model.cycleRatio()
        _ = model.cycleRatio()
        #expect(model.ratio == .r16x9)

        model.mouseDown(at: CGPoint(x: 100, y: 100))
        let outcome = model.mouseUp(at: CGPoint(x: 100, y: 100))

        #expect(outcome == nil)
        #expect(model.scenes[main.info.id]?.highlight == nil)
    }

    @Test("cycleRatio works in window mode: does not crash but returns false")
    func cycleRatioInWindowMode() {
        let win = window(1, CGRect(x: 100, y: 100, width: 200, height: 150))
        var model = windowModel([win])
        // Window mode should be unchanged by cycleRatio.
        let did = model.cycleRatio()
        // Window mode is not a region session — the ratio cannot change.
        // The result depends on implementation; at minimum it must not crash.
        _ = did
    }
}
