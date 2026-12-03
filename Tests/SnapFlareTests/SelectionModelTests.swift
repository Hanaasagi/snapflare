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
}
