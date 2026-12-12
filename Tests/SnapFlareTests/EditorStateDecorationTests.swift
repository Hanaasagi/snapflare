import Combine
import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// What the decoration is to the state of the editor (F-005, M10.3): a switch, a panel, a style, a
/// wallpaper. It changes what is shown and what is exported, never the annotations, the crop or
/// the history.
@MainActor
@Suite("EditorStateDecoration")
struct EditorStateDecorationTests {
    private let whole = CGRect(x: 0, y: 0, width: 400, height: 300)

    /// The time, which a test moves by hand.
    @MainActor
    private final class Clock {
        private(set) var now = Date(timeIntervalSinceReferenceDate: 1_000)

        func advance(by seconds: TimeInterval) { now.addTimeInterval(seconds) }
    }

    private func makeState(
        size: CGSize = CGSize(width: 400, height: 300),
        viewport: CGSize = CGSize(width: 800, height: 600), pixelScale: CGFloat = 1,
        wallpaper: WallpaperState = .notAsked, source: WallpaperSource? = nil,
        clock: Clock = Clock()
    ) -> EditorState {
        EditorState(
            imageSize: size, viewport: viewport, pixelScale: pixelScale, wallpaper: wallpaper,
            wallpaperSource: source, now: { clock.now })
    }

    private func image(_ red: CGFloat = 1) -> CGImage {
        TestImages.flat(width: 8, height: 8, red: red, green: 0, blue: 0)
    }

    private func drag(_ state: EditorState, from start: CGPoint, to end: CGPoint) {
        state.pointerDown(at: start)
        state.pointerDragged(to: end, constrained: false)
        state.pointerUp(at: end, constrained: false)
    }

    // MARK: At first

    @Test("a window starts with the decoration off, its panel closed and the standard style")
    func atFirst() {
        let state = makeState()
        #expect(!state.isDecorated)
        #expect(!state.isDecorationPanelOpen)
        #expect(state.decorationStyle == .standard)
        #expect(state.shownDecoration == nil)
        #expect(state.exportDecoration == nil)
        #expect(state.frame == whole)
        #expect(state.outputPixelSize == CGSize(width: 400, height: 300))
        #expect(state.wallpaper == .notAsked)
    }

    // MARK: The switch and the panel

    @Test("the switch turns the decoration on and off, and the panel stays as it was")
    func theSwitch() {
        let state = makeState()
        state.setDecorationPanel(open: true)
        state.setDecorated(true)
        #expect(state.isDecorated && state.isDecorationPanelOpen)
        #expect(state.shownDecoration?.style == .standard)
        #expect(state.exportDecoration?.style == .standard)

        state.setDecorated(false)
        #expect(!state.isDecorated && state.isDecorationPanelOpen)
        #expect(state.shownDecoration == nil)
        #expect(state.exportDecoration == nil)
        #expect(state.frame == whole)

        state.setDecorationPanel(open: false)
        state.setDecorated(true)
        #expect(state.isDecorated && !state.isDecorationPanelOpen)
        #expect(state.exportDecoration != nil)
    }

    @Test("the panel coming out turns nothing on, and going away turns nothing off")
    func panelAndDecorationAreIndependent() {
        let state = makeState()

        state.setDecorationPanel(open: true)
        #expect(state.isDecorationPanelOpen && !state.isDecorated)
        #expect(state.shownDecoration == nil)
        state.setDecorationPanel(open: false)
        #expect(!state.isDecorationPanelOpen && !state.isDecorated)

        state.setDecorated(true)
        state.setDecorationPanel(open: true)
        state.setDecorationPanel(open: false)
        #expect(state.isDecorated && !state.isDecorationPanelOpen)
        #expect(state.shownDecoration != nil)
    }

    @Test("the style is the same after the decoration is turned off and on")
    func styleSurvivesTheSwitch() {
        let state = makeState()
        state.setDecorated(true)
        state.setDecorationBackground(.solid(.blue))
        state.setDecorationMargin(90)
        state.setDecorated(false)
        state.setDecorated(true)
        #expect(state.decorationStyle.background == .solid(.blue))
        #expect(state.decorationStyle.margin == 90)
    }

    @Test("nothing about the decoration changes while Copy or Save is on, but the panel can go")
    func busy() {
        let state = makeState()
        state.setDecorated(true)
        state.setDecorationPanel(open: true)
        state.beginExport()
        state.setDecorated(false)
        state.setDecorationBackground(.transparent)
        state.setDecorationMargin(10)
        state.setDecorationCornerRadius(0)
        state.setDecorationShadow(0)
        state.resetDecoration()
        #expect(state.isDecorated && state.isDecorationPanelOpen)
        #expect(state.decorationStyle == .standard)

        // Putting the panel away always works, and a panel that is away does not come out.
        state.setDecorationPanel(open: false)
        #expect(!state.isDecorationPanelOpen)
        state.setDecorationPanel(open: true)
        #expect(!state.isDecorationPanelOpen)
        #expect(!state.canShowDecorationPanel)

        state.endExport()
        #expect(state.canShowDecorationPanel)
        state.setDecorationMargin(10)
        #expect(state.decorationStyle.margin == 10)
        state.setDecorationPanel(open: true)
        #expect(state.isDecorationPanelOpen)
    }

    @Test("nothing about the decoration changes in the middle of a drag, and the panel stays away")
    func midDrag() {
        let state = makeState()
        state.selectTool(.rectangle)
        state.pointerDown(at: CGPoint(x: 10, y: 10))
        state.pointerDragged(to: CGPoint(x: 50, y: 50), constrained: false)
        state.setDecorated(true)
        state.setDecorationPanel(open: true)
        #expect(!state.isDecorated && !state.isDecorationPanelOpen)
        #expect(!state.canShowDecorationPanel)
        state.pointerUp(at: CGPoint(x: 50, y: 50), constrained: false)
        state.setDecorated(true)
        state.setDecorationPanel(open: true)
        #expect(state.isDecorated && state.isDecorationPanelOpen)
    }

    @Test("a text that is being typed ends when the switch is turned")
    func switchEndsTheTyping() {
        let state = makeState()
        state.selectTool(.text)
        state.pointerDown(at: CGPoint(x: 20, y: 20))
        state.textChanged(to: "hello")
        #expect(state.isEditingText)

        state.setDecorationPanel(open: true)
        #expect(state.isEditingText, "the panel coming out does not end it")
        state.setDecorated(true)

        #expect(!state.isEditingText)
        #expect(state.annotations.count == 1)
    }

    // MARK: The style

    @Test("the style is set a field at a time, and the numbers are brought into their ranges")
    func settingTheStyle() {
        let state = makeState()
        state.setDecorationBackground(.gradient(.lime))
        state.setDecorationMargin(120)
        state.setDecorationCornerRadius(20)
        state.setDecorationShadow(75)
        #expect(
            state.decorationStyle
                == DecorationStyle(
                    background: .gradient(.lime), margin: 120, cornerRadius: 20, shadow: 75))

        state.setDecorationMargin(1_000)
        state.setDecorationCornerRadius(99)
        state.setDecorationShadow(500)
        #expect(state.decorationStyle.margin == 160)
        #expect(state.decorationStyle.cornerRadius == 32)
        #expect(state.decorationStyle.shadow == 100)

        state.setDecorationMargin(-7)
        state.setDecorationCornerRadius(-1)
        state.setDecorationShadow(-100)
        #expect(state.decorationStyle.margin == 0)
        #expect(state.decorationStyle.cornerRadius == 0)
        #expect(state.decorationStyle.shadow == 0)
    }

    @Test("the button of the panel brings the style back, and not the switch")
    func reset() {
        let state = makeState()
        state.setDecorated(true)
        state.setDecorationPanel(open: true)
        state.setDecorationBackground(.solid(.green))
        state.setDecorationMargin(10)
        state.setDecorationCornerRadius(2)
        state.setDecorationShadow(99)
        state.resetDecoration()
        #expect(state.decorationStyle == .standard)
        #expect(state.isDecorated)
        #expect(state.isDecorationPanelOpen)
        #expect(state.frame == whole.insetBy(dx: -48, dy: -48))
    }

    // PARKED (custom color entry): the test of the press on the swatch when it was the one of a
    // color of the user's own. It goes with `EditorState.pressCustomColorBackground`, which is
    // commented out; bring it back with it.
    //
    // @Test("a press on the custom swatch asks for a color when there is none, and when it is chosen")
    // func customPressAsks() {
    //     let state = makeState()
    //     // No color of the user's own yet: the press is for the color panel to answer.
    //     #expect(state.pressCustomBackground())
    //     #expect(state.decorationStyle == .standard)
    //
    //     // The color panel answered: the color is the background, and the swatch keeps it.
    //     let teal = DecorationColor(20, 184, 166)
    //     state.setDecorationBackground(.custom(teal))
    //     #expect(state.decorationStyle.background == .custom(teal))
    //     #expect(state.decorationStyle.customColor == teal)
    //     // A press on the swatch that is the background is for changing its color: it asks again.
    //     #expect(state.pressCustomBackground())
    //     #expect(state.decorationStyle.background == .custom(teal))
    // }

    // PARKED (custom color entry): the test of the press on the swatch when it was the one of a
    // color of the user's own. It goes with `EditorState.pressCustomColorBackground`, which is
    // commented out; bring it back with it.
    //
    // @Test("a press on the custom swatch brings the color back when another background was chosen")
    // func customPressBringsTheColorBack() {
    //     let state = makeState()
    //     let plum = DecorationColor(120, 40, 140)
    //     state.setDecorationBackground(.custom(plum))
    //     state.setDecorationBackground(.solid(.green))
    //     state.setDecorationBackground(.wallpaper)
    //     #expect(state.decorationStyle.customColor == plum)
    //
    //     // It asks for nothing: the color is there, and it is the background again.
    //     #expect(!state.pressCustomBackground())
    //     #expect(state.decorationStyle.background == .custom(plum))
    //
    //     // A color chosen after that replaces it, and is the one that comes back after.
    //     let amber = DecorationColor(250, 190, 20)
    //     state.setDecorationBackground(.custom(amber))
    //     state.setDecorationBackground(.transparent)
    //     #expect(!state.pressCustomBackground())
    //     #expect(state.decorationStyle.background == .custom(amber))
    // }

    @Test("a custom color is drawn in the frame, is not a step of the history, and is not an edit")
    func customColorIsOnlyAStyle() {
        let state = makeState()
        state.setDecorated(true)
        let frame = state.frame
        state.setDecorationBackground(.custom(DecorationColor(1, 2, 3)))
        #expect(state.frame == frame)
        #expect(state.shownDecoration?.background == .custom(DecorationColor(1, 2, 3)))
        #expect(state.exportDecoration?.background == .custom(DecorationColor(1, 2, 3)))
        #expect(!state.canUndo)
        #expect(!state.hasEdits)
    }

    @Test("the button of the panel brings the style back, but not the color of the user's own")
    func resetKeepsTheColor() {
        let state = makeState()
        let plum = DecorationColor(120, 40, 140)
        state.setDecorated(true)
        state.setDecorationBackground(.custom(plum))
        state.setDecorationMargin(10)
        state.setDecorationShadow(99)
        state.resetDecoration()
        // The four settings are what they are at first, and the swatch still has its color.
        #expect(state.decorationStyle.background == DecorationStyle.standard.background)
        #expect(state.decorationStyle.margin == DecorationStyle.standardMargin)
        #expect(state.decorationStyle.shadow == DecorationStyle.standardShadow)
        #expect(state.decorationStyle.customColor == plum)
        #expect(state.isDecorated)
        // And choosing it as the background brings it back as it was. PARKED (custom color
        // entry): a press on the swatch did that, without the color panel, and
        // `pressCustomColorBackground()` is commented out.
        state.setDecorationBackground(.custom(plum))
        #expect(state.decorationStyle.background == .custom(plum))
    }

    @Test("a reset with no color of the user's own is the standard style whole")
    func resetWithoutAColor() {
        let state = makeState()
        state.setDecorationBackground(.solid(.green))
        state.resetDecoration()
        #expect(state.decorationStyle == .standard)
        #expect(state.decorationStyle.customColor == nil)
    }

    // PARKED (custom color entry): the test of the press on the swatch when it was the one of a
    // color of the user's own. It goes with `EditorState.pressCustomColorBackground`, which is
    // commented out; bring it back with it.
    //
    // @Test("nothing about the custom swatch changes while Copy or Save is on")
    // func customBusy() {
    //     let state = makeState()
    //     let plum = DecorationColor(120, 40, 140)
    //     state.setDecorationBackground(.custom(plum))
    //     state.setDecorationBackground(.solid(.green))
    //     state.beginExport()
    //     #expect(!state.pressCustomBackground())
    //     #expect(state.decorationStyle.background == .solid(.green))
    //     state.setDecorationBackground(.custom(DecorationColor(1, 2, 3)))
    //     #expect(state.decorationStyle.background == .solid(.green))
    //     #expect(state.decorationStyle.customColor == plum)
    //     state.endExport()
    //     #expect(!state.pressCustomBackground())
    //     #expect(state.decorationStyle.background == .custom(plum))
    // }

    @Test("the decoration is not a step of the history, and not an edit")
    func notInTheHistory() {
        let state = makeState()
        state.setDecorated(true)
        state.setDecorationBackground(.solid(.blue))
        state.setDecorationMargin(10)
        state.setDecorationCornerRadius(2)
        state.setDecorationShadow(5)
        state.resetDecoration()
        state.setDecorated(false)
        #expect(!state.canUndo)
        #expect(!state.canRedo)
        #expect(!state.hasEdits)
        state.undo()
        #expect(state.decorationStyle == .standard)
    }

    @Test("an undo of an annotation leaves the decoration as it is")
    func undoLeavesTheDecoration() {
        let state = makeState()
        state.selectTool(.rectangle)
        drag(state, from: CGPoint(x: 10, y: 10), to: CGPoint(x: 60, y: 60))
        state.setDecorated(true)
        state.setDecorationMargin(30)
        state.undo()
        #expect(state.annotations.isEmpty)
        #expect(state.isDecorated)
        #expect(state.decorationStyle.margin == 30)
        state.redo()
        #expect(state.annotations.count == 1)
        #expect(state.decorationStyle.margin == 30)
    }

    // MARK: The frame

    @Test("the frame is the picture with the margin on every side, only while the decoration is on")
    func frame() {
        let state = makeState()
        state.setDecorated(true)
        #expect(state.frame == CGRect(x: -48, y: -48, width: 496, height: 396))
        state.setDecorationMargin(10)
        #expect(state.frame == CGRect(x: -10, y: -10, width: 420, height: 320))
        state.setDecorationMargin(0)
        #expect(state.frame == whole)
        state.setDecorationMargin(160)
        state.setDecorated(false)
        #expect(state.frame == whole)
    }

    @Test("the frame goes round the crop, and the picture is the crop all the same")
    func frameAroundTheCrop() {
        let state = makeState()
        state.crop(to: CGRect(x: 100, y: 50, width: 200, height: 150))
        state.setDecorated(true)
        #expect(state.picture == CGRect(x: 100, y: 50, width: 200, height: 150))
        #expect(state.frame == CGRect(x: 52, y: 2, width: 296, height: 246))
        state.undo()
        #expect(state.frame == whole.insetBy(dx: -48, dy: -48))
    }

    @Test("the margin on a Retina screenshot is in points, whole pixels, and so is the frame")
    func frameOnRetina() {
        let state = makeState(
            size: CGSize(width: 200, height: 100), pixelScale: 2)
        state.setDecorated(true)
        #expect(state.frame == CGRect(x: -48, y: -48, width: 296, height: 196))
        #expect(state.outputPixelSize == CGSize(width: 592, height: 392))
        state.setDecorationMargin(11)
        #expect(state.frame == CGRect(x: -11, y: -11, width: 222, height: 122))
    }

    @Test(
        "the size of what is made is the size of the picture, or of the frame with the decoration"
    )
    func outputSize() {
        let state = makeState(pixelScale: 2)
        #expect(state.outputPixelSize == CGSize(width: 800, height: 600))
        state.crop(to: CGRect(x: 100, y: 50, width: 200, height: 150))
        #expect(state.outputPixelSize == CGSize(width: 400, height: 300))
        state.setDecorated(true)
        #expect(state.outputPixelSize == CGSize(width: 400 + 192, height: 300 + 192))
        state.setDecorated(false)
        #expect(state.outputPixelSize == CGSize(width: 400, height: 300))
    }

    @Test("a picture too large for a margin gets a smaller one, and the panel can say so")
    func marginReduced() {
        let state = makeState(size: CGSize(width: 5_200, height: 3_800), pixelScale: 2)
        state.setDecorated(true)
        let layout = state.decorationLayout
        #expect(layout.isMarginReduced)
        #expect(layout.reducedMargin < 48)
        let size = state.outputPixelSize
        #expect(Int(size.width) * Int(size.height) <= DecorationGeometry.maximumPixels)
        #expect(state.frame == state.picture.insetBy(dx: -layout.margin, dy: -layout.margin))
        state.setDecorationMargin(0)
        #expect(!state.decorationLayout.isMarginReduced)
    }

    // MARK: The zoom and the picture changing

    @Test("the zoom that fits goes on fitting what is shown: the frame")
    func zoomFitsTheFrame() {
        let state = makeState(viewport: CGSize(width: 500, height: 400))
        let alone = EditorGeometry.fitScale(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 500, height: 400))
        #expect(state.zoom.mode == .fit && state.zoom.scale == alone)

        state.setDecorated(true)
        let framed = EditorGeometry.fitScale(
            imageSize: CGSize(width: 496, height: 396), viewport: CGSize(width: 500, height: 400))
        #expect(framed < alone)
        #expect(state.zoom.mode == .fit && state.zoom.scale == framed)

        state.setDecorationMargin(0)
        #expect(state.zoom.scale == alone)
        state.setDecorationMargin(160)
        state.setDecorated(false)
        #expect(state.zoom.scale == alone)
    }

    @Test("a zoom that the user chose stays where it is when the decoration comes and goes")
    func fixedZoomStays() {
        let state = makeState()
        state.zoomIn()
        let chosen = state.zoom
        #expect(chosen.mode == .fixed)
        state.setDecorated(true)
        state.setDecorationMargin(100)
        state.setDecorated(false)
        #expect(state.zoom == chosen)
    }

    @Test(
        "what the picture says it changed is the frame, once for each change, and none for a look"
    )
    func pictureChanges() {
        let state = makeState()
        var changes: [EditorState.PictureChange] = []
        let subscription = state.pictureChanges.sink { changes.append($0) }
        defer { subscription.cancel() }
        let framed = whole.insetBy(dx: -48, dy: -48)

        state.setDecorated(true)
        state.setDecorationMargin(48)
        state.setDecorationBackground(.solid(.white))
        state.setDecorationCornerRadius(2)
        state.setDecorationShadow(2)
        state.setDecorationPanel(open: false)
        #expect(changes == [.init(before: whole, after: framed)])

        state.setDecorationMargin(10)
        state.resetDecoration()
        state.resetDecoration()
        state.setDecorated(false)
        state.setDecorated(false)
        #expect(
            changes == [
                .init(before: whole, after: framed),
                .init(before: framed, after: whole.insetBy(dx: -10, dy: -10)),
                .init(before: whole.insetBy(dx: -10, dy: -10), after: framed),
                .init(before: framed, after: whole),
            ])
    }

    @Test("a crop that changes the picture changes the frame, in the same message")
    func cropChangesTheFrame() {
        let state = makeState()
        state.setDecorated(true)
        var changes: [EditorState.PictureChange] = []
        let subscription = state.pictureChanges.sink { changes.append($0) }
        defer { subscription.cancel() }
        state.crop(to: CGRect(x: 100, y: 50, width: 200, height: 150))
        #expect(
            changes == [
                .init(
                    before: whole.insetBy(dx: -48, dy: -48),
                    after: CGRect(x: 52, y: 2, width: 296, height: 246))
            ])
    }

    // MARK: The crop tool

    @Test(
        "the crop tool shows the picture and not its decoration, and the decoration comes back after it"
    )
    func cropToolHidesTheDecoration() {
        let state = makeState()
        state.setDecorated(true)
        state.setDecorationPanel(open: true)
        var changes: [EditorState.PictureChange] = []
        let subscription = state.pictureChanges.sink { changes.append($0) }
        defer { subscription.cancel() }
        let framed = whole.insetBy(dx: -48, dy: -48)

        state.selectTool(.crop)
        #expect(state.shownDecoration == nil)
        #expect(state.frame == whole)
        #expect(state.isDecorated)
        #expect(!state.isDecorationPanelOpen)

        state.selectTool(.arrow)
        #expect(state.shownDecoration != nil)
        #expect(state.frame == framed)
        // The panel stays away: the pointer brings it out again when the user wants it.
        #expect(!state.isDecorationPanelOpen)
        #expect(
            changes == [.init(before: framed, after: whole), .init(before: whole, after: framed)])
    }

    @Test("Copy and Save follow the switch, with the crop tool on as with any other")
    func exportWithTheCropTool() {
        let state = makeState()
        state.setDecorated(true)
        state.selectTool(.crop)
        #expect(state.exportDecoration?.style == .standard)
        #expect(state.outputPixelSize == CGSize(width: 496, height: 396))
        state.setDecorated(false)
        #expect(state.exportDecoration == nil)
    }

    @Test("the crop tool puts the panel away, and nothing brings it out while the tool is on")
    func cropToolClosesThePanel() {
        let state = makeState()
        state.setDecorated(true)
        state.setDecorationPanel(open: true)
        state.selectTool(.crop)
        #expect(!state.isDecorationPanelOpen)
        #expect(!state.canShowDecorationPanel)

        // The tool is as it was, with what it had chosen: the panel does not end it.
        drag(state, from: CGPoint(x: 50, y: 50), to: CGPoint(x: 150, y: 120))
        let chosen = state.cropSelection
        #expect(chosen != nil)
        state.setDecorationPanel(open: true)
        #expect(!state.isDecorationPanelOpen)
        #expect(state.tool == .crop)
        #expect(state.cropSelection == chosen)

        // The switch is for the decoration, and does not bring the panel out either.
        state.setDecorated(false)
        state.setDecorated(true)
        #expect(!state.isDecorationPanelOpen)
        #expect(state.shownDecoration == nil)

        state.selectTool(.arrow)
        #expect(state.canShowDecorationPanel)
        state.setDecorationPanel(open: true)
        #expect(state.isDecorationPanelOpen)
    }

    @Test("the other tools leave the panel as it is")
    func otherToolsKeepThePanel() {
        let state = makeState()
        state.setDecorated(true)
        state.setDecorationPanel(open: true)
        for tool in EditorTool.allCases where tool != .crop {
            state.selectTool(tool)
            #expect(state.isDecorationPanelOpen, "\(tool)")
        }
    }

    // MARK: The annotations

    @Test("an annotation is drawn in the picture, with the mouse in the margin or not")
    func drawingFromTheMargin() throws {
        let state = makeState()
        state.setDecorated(true)
        state.selectTool(.rectangle)
        drag(state, from: CGPoint(x: -30, y: -30), to: CGPoint(x: 50, y: 50))
        let box = try #require(state.annotations.last).box
        #expect(box == CGRect(x: 0, y: 0, width: 50, height: 50))
    }

    @Test("a press in the margin selects nothing, and clears the selection")
    func pressInTheMargin() {
        let state = makeState()
        state.selectTool(.rectangle)
        drag(state, from: CGPoint(x: 10, y: 10), to: CGPoint(x: 60, y: 60))
        state.setDecorated(true)
        state.selectTool(.select)
        state.pointerDown(at: CGPoint(x: 30, y: 10))
        state.pointerUp(at: CGPoint(x: 30, y: 10), constrained: false)
        #expect(state.selection != nil)
        state.pointerDown(at: CGPoint(x: -20, y: -20))
        state.pointerUp(at: CGPoint(x: -20, y: -20), constrained: false)
        #expect(state.selection == nil)
    }

    // MARK: The wallpaper

    /// A source that answers when the test says: each request waits for `answer`.
    @MainActor
    private final class Door {
        private var waiting: [CheckedContinuation<CGImage?, Never>] = []
        private(set) var asked = 0

        var source: WallpaperSource {
            { [self] in
                asked += 1
                return await withCheckedContinuation { waiting.append($0) }
            }
        }

        /// Lets request number `index`, counted from 0, have `image`.
        func answer(_ index: Int, with image: CGImage?) {
            waiting[index].resume(returning: image)
        }
    }

    /// Lets what is waiting on the main actor run.
    private func settle() async {
        for _ in 0..<10 { await Task.yield() }
    }

    @Test("the panel coming out asks for the wallpaper once, and the answer is the wallpaper")
    func wallpaperIsAsked() async {
        let door = Door()
        let state = makeState(source: door.source)
        let picture = image()
        state.setDecorationPanel(open: true)
        #expect(state.wallpaper == .fetching(previous: nil))
        await settle()
        #expect(door.asked == 1)
        door.answer(0, with: picture)
        await settle()
        #expect(state.wallpaper == .ready(picture))
        #expect(state.wallpaper.image === picture)
    }

    @Test("nothing else asks again: not the margin, not the background, not the switch")
    func wallpaperIsAskedOnlyByThePanel() async {
        let door = Door()
        let clock = Clock()
        let state = makeState(source: door.source, clock: clock)
        state.setDecorated(true)
        state.setDecorationPanel(open: true)
        await settle()
        door.answer(0, with: image())
        await settle()
        clock.advance(by: 3_600)
        state.setDecorationMargin(10)
        state.setDecorationBackground(.wallpaper)
        state.setDecorated(false)
        state.setDecorated(true)
        state.selectTool(.crop)
        state.selectTool(.arrow)
        await settle()
        #expect(door.asked == 1)
    }

    @Test("a wallpaper that could not be got is no wallpaper, and the panel says so")
    func wallpaperUnavailable() async {
        let door = Door()
        let state = makeState(source: door.source)
        state.setDecorationPanel(open: true)
        await settle()
        door.answer(0, with: nil)
        await settle()
        #expect(state.wallpaper == .unavailable)
        #expect(state.wallpaper.image == nil)
    }

    @Test(
        "the panel coming out again asks again, and the wallpaper of before is still there meanwhile"
    )
    func wallpaperIsAskedAgain() async {
        let door = Door()
        let clock = Clock()
        let state = makeState(source: door.source, clock: clock)
        let first = image(1)
        let second = image(0.5)
        state.setDecorationPanel(open: true)
        await settle()
        door.answer(0, with: first)
        await settle()

        state.setDecorationPanel(open: false)
        clock.advance(by: EditorState.wallpaperRefreshInterval)
        state.setDecorationPanel(open: true)
        #expect(state.wallpaper == .fetching(previous: first))
        #expect(state.wallpaper.image === first)
        await settle()
        #expect(door.asked == 2)
        door.answer(1, with: second)
        await settle()
        #expect(state.wallpaper == .ready(second))
    }

    @Test("a panel that comes out again within a few seconds does not ask again")
    func wallpaperIsNotAskedAtOnce() async {
        let door = Door()
        let clock = Clock()
        let state = makeState(source: door.source, clock: clock)
        let first = image(1)
        state.setDecorationPanel(open: true)
        await settle()
        door.answer(0, with: first)
        await settle()

        // The pointer goes in and out of the edge, over and over.
        for _ in 0..<5 {
            state.setDecorationPanel(open: false)
            clock.advance(by: 0.9)
            state.setDecorationPanel(open: true)
        }
        await settle()
        #expect(door.asked == 1)
        #expect(state.wallpaper == .ready(first))

        // Five seconds after the first time, it is asked again.
        state.setDecorationPanel(open: false)
        clock.advance(by: 0.6)
        state.setDecorationPanel(open: true)
        await settle()
        #expect(door.asked == 2)
    }

    @Test("a panel that is out already is not asked for again by being told to come out")
    func openPanelIsNotOpenedAgain() async {
        let door = Door()
        let clock = Clock()
        let state = makeState(source: door.source, clock: clock)
        state.setDecorationPanel(open: true)
        clock.advance(by: 3_600)
        state.setDecorationPanel(open: true)
        await settle()
        #expect(door.asked == 1)
    }

    @Test("when the wallpaper is not got the second time, the one of the first time stays")
    func wallpaperStaysWhenItFails() async {
        let door = Door()
        let clock = Clock()
        let state = makeState(source: door.source, clock: clock)
        let first = image()
        state.setDecorationPanel(open: true)
        await settle()
        door.answer(0, with: first)
        await settle()
        state.setDecorationPanel(open: false)
        clock.advance(by: 60)
        state.setDecorationPanel(open: true)
        await settle()
        door.answer(1, with: nil)
        await settle()
        #expect(state.wallpaper == .ready(first))
    }

    @Test("an answer to an earlier request that comes in late is of no use")
    func lateAnswer() async {
        let door = Door()
        let clock = Clock()
        let state = makeState(source: door.source, clock: clock)
        let old = image(1)
        let new = image(0.5)
        state.setDecorationPanel(open: true)
        await settle()
        state.setDecorationPanel(open: false)
        clock.advance(by: 60)
        state.setDecorationPanel(open: true)
        await settle()
        #expect(door.asked == 2)
        door.answer(1, with: new)
        await settle()
        #expect(state.wallpaper == .ready(new))
        door.answer(0, with: old)
        await settle()
        #expect(state.wallpaper == .ready(new))
    }

    @Test("an answer that comes after the wallpaper was asked for again does not undo it")
    func lateFailure() async {
        let door = Door()
        let clock = Clock()
        let state = makeState(source: door.source, clock: clock)
        let new = image(0.5)
        state.setDecorationPanel(open: true)
        await settle()
        state.setDecorationPanel(open: false)
        clock.advance(by: 60)
        state.setDecorationPanel(open: true)
        await settle()
        door.answer(1, with: new)
        await settle()
        door.answer(0, with: nil)
        await settle()
        #expect(state.wallpaper == .ready(new))
    }

    @Test("with no source there is no wallpaper: the panel comes out, and says it is none")
    func noSource() {
        let state = makeState()
        state.setDecorationPanel(open: true)
        #expect(state.wallpaper == .unavailable)
        #expect(state.isDecorationPanelOpen)
    }

    @Test("a wallpaper the window began with is not taken away when there is no source")
    func noSourceKeepsWhatItHas() {
        let picture = image()
        let state = makeState(wallpaper: .ready(picture))
        state.setDecorationPanel(open: true)
        #expect(state.wallpaper == .ready(picture))
    }

    @Test("the wallpaper is drawn when the background is it and the wallpaper is there")
    func wallpaperDecoration() {
        let picture = image()
        let state = makeState(wallpaper: .ready(picture))
        state.setDecorated(true)
        state.setDecorationBackground(.wallpaper)
        #expect(state.shownDecoration?.wallpaper === picture)
        #expect(state.shownDecoration?.background == .wallpaper)
        #expect(state.exportDecoration?.wallpaper === picture)
    }

    @Test("with the wallpaper chosen and none to draw, the decoration is the standard gradient")
    func wallpaperChosenAndGone() {
        let state = makeState(wallpaper: .unavailable)
        state.setDecorated(true)
        state.setDecorationBackground(.wallpaper)
        #expect(state.decorationStyle.background == .wallpaper)
        #expect(state.shownDecoration?.background == .standard)
        #expect(state.exportDecoration?.background == .standard)
    }

    @Test(
        "the wallpaper that is on its way is drawn once it is there, and the one of before until then"
    )
    func wallpaperWhileFetching() {
        let before = image()
        let state = makeState(wallpaper: .fetching(previous: before))
        state.setDecorated(true)
        state.setDecorationBackground(.wallpaper)
        #expect(state.shownDecoration?.wallpaper === before)
        let none = makeState(wallpaper: .fetching(previous: nil))
        none.setDecorated(true)
        none.setDecorationBackground(.wallpaper)
        #expect(none.shownDecoration?.background == .standard)
    }
}
