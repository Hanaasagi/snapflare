import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("SelectionGeometry")
struct SelectionGeometryTests {
    /// The built-in display of the development machine: 1470 × 956 points at 2×.
    private let main = CGRect(x: 0, y: 0, width: 1470, height: 956)

    // MARK: - Region

    @Test(
        "the region is the rectangle between the two points, whichever way the drag goes",
        arguments: [
            (CGPoint(x: 100, y: 100), CGPoint(x: 300, y: 250)),
            (CGPoint(x: 300, y: 250), CGPoint(x: 100, y: 100)),
            (CGPoint(x: 100, y: 250), CGPoint(x: 300, y: 100)),
            (CGPoint(x: 300, y: 100), CGPoint(x: 100, y: 250)),
        ])
    func regionInEveryDirection(start: CGPoint, current: CGPoint) {
        let rect = SelectionGeometry.region(from: start, to: current, in: main, scale: 2)
        #expect(rect == CGRect(x: 100, y: 100, width: 200, height: 150))
    }

    @Test(
        "the region is held inside the display the drag started on",
        arguments: [
            // Beyond the left, right, bottom and top edge, and beyond two edges at once.
            (CGPoint(x: -50, y: 450), CGRect(x: 0, y: 400, width: 500, height: 50)),
            (CGPoint(x: 2000, y: 450), CGRect(x: 500, y: 400, width: 970, height: 50)),
            (CGPoint(x: 600, y: -80), CGRect(x: 500, y: 0, width: 100, height: 400)),
            (CGPoint(x: 600, y: 2000), CGRect(x: 500, y: 400, width: 100, height: 556)),
            (CGPoint(x: -50, y: 2000), CGRect(x: 0, y: 400, width: 500, height: 556)),
            (CGPoint(x: 2000, y: -80), CGRect(x: 500, y: 0, width: 970, height: 400)),
        ])
    func regionIsClamped(current: CGPoint, expected: CGRect) {
        let rect = SelectionGeometry.region(
            from: CGPoint(x: 500, y: 400), to: current, in: main, scale: 2)
        #expect(rect == expected)
    }

    @Test("every edge is rounded to the nearest device pixel of the display, 2×")
    func regionRoundsToHalfPoints() {
        let rect = SelectionGeometry.region(
            from: CGPoint(x: 100.3, y: 100.6), to: CGPoint(x: 300.74, y: 250.2), in: main,
            scale: 2)
        #expect(rect == CGRect(x: 100.5, y: 100.5, width: 200, height: 149.5))
    }

    @Test("every edge is rounded to the nearest device pixel of the display, 1×")
    func regionRoundsToWholePoints() {
        let rect = SelectionGeometry.region(
            from: CGPoint(x: 100.3, y: 100.6), to: CGPoint(x: 300.74, y: 250.2), in: main,
            scale: 1)
        #expect(rect == CGRect(x: 100, y: 101, width: 201, height: 149))
    }

    @Test("a half pixel is rounded up")
    func regionRoundsHalfUp() {
        let rect = SelectionGeometry.region(
            from: CGPoint(x: 100.25, y: 10), to: CGPoint(x: 200.75, y: 60), in: main, scale: 2)
        #expect(rect.minX == 100.5)
        #expect(rect.maxX == 201)
    }

    @Test("pixels are counted from the origin of the display, so negative coordinates round alike")
    func regionOnADisplayLeftOfTheMainOne() {
        let left = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        let rect = SelectionGeometry.region(
            from: CGPoint(x: -1500.4, y: 300.6), to: CGPoint(x: -1000.5, y: 100.2), in: left,
            scale: 1)
        // Counted from the left edge of the display the edges are 419.6 and 919.5: 420 and 920.
        #expect(rect == CGRect(x: -1500, y: 100, width: 500, height: 201))
    }

    @Test("a display above the main one, with a negative y, rounds from its own origin")
    func regionOnADisplayAboveTheMainOne() {
        let above = CGRect(x: 0, y: -1080, width: 1920, height: 1080)
        let rect = SelectionGeometry.region(
            from: CGPoint(x: 10, y: -300.5), to: CGPoint(x: 110, y: -700.4), in: above, scale: 1)
        #expect(rect == CGRect(x: 10, y: -700, width: 100, height: 400))
    }

    @Test("a selection narrower than two points after rounding is a mistouch")
    func mistouch() {
        #expect(SelectionGeometry.isMistouch(CGRect(x: 10, y: 10, width: 0, height: 0)))
        #expect(SelectionGeometry.isMistouch(CGRect(x: 10, y: 10, width: 1.5, height: 100)))
        #expect(SelectionGeometry.isMistouch(CGRect(x: 10, y: 10, width: 100, height: 1.5)))
        #expect(SelectionGeometry.isMistouch(CGRect(x: 10, y: 10, width: 1, height: 1)))
    }

    @Test("a selection of exactly two points is not a mistouch")
    func twoPointsIsEnough() {
        #expect(!SelectionGeometry.isMistouch(CGRect(x: 10, y: 10, width: 2, height: 2)))
        #expect(!SelectionGeometry.isMistouch(CGRect(x: 10, y: 10, width: 2, height: 500)))
        #expect(!SelectionGeometry.isMistouch(CGRect(x: 10, y: 10, width: 500, height: 2)))
        #expect(!SelectionGeometry.isMistouch(CGRect(x: 10, y: 10, width: 640, height: 480)))
    }

    // MARK: - Click

    @Test("a press that has not moved is a click, and so is one that moved four points or less")
    func clickRadius() {
        let start = CGPoint(x: 100, y: 100)
        #expect(SelectionGeometry.isClick(from: start, to: start))
        #expect(SelectionGeometry.isClick(from: start, to: CGPoint(x: 104, y: 100)))
        #expect(SelectionGeometry.isClick(from: start, to: CGPoint(x: 100, y: 96)))
        #expect(SelectionGeometry.isClick(from: start, to: CGPoint(x: 98, y: 98)))
    }

    @Test("a press that moved more than four points is a drag, in any direction")
    func dragBeyondTheRadius() {
        let start = CGPoint(x: 100, y: 100)
        #expect(!SelectionGeometry.isClick(from: start, to: CGPoint(x: 105, y: 100)))
        #expect(!SelectionGeometry.isClick(from: start, to: CGPoint(x: 95, y: 100)))
        #expect(!SelectionGeometry.isClick(from: start, to: CGPoint(x: 100, y: 105)))
        #expect(!SelectionGeometry.isClick(from: start, to: CGPoint(x: 100, y: 94.5)))
    }

    @Test("the distance counts as the crow flies, not along each axis")
    func clickRadiusIsRound() {
        let start = CGPoint(x: 100, y: 100)
        // Three along each axis is four points and a quarter away.
        #expect(!SelectionGeometry.isClick(from: start, to: CGPoint(x: 103, y: 103)))
        // Two and a half along each is three and a half away.
        #expect(SelectionGeometry.isClick(from: start, to: CGPoint(x: 102.5, y: 102.5)))
    }

    // MARK: - Rest

    @Test("a mouse that has not moved is at rest, and so is one that is four points off or less")
    func restRadius() {
        let place = CGPoint(x: 100, y: 100)
        #expect(SelectionGeometry.isAtRest(from: place, to: place))
        #expect(SelectionGeometry.isAtRest(from: place, to: CGPoint(x: 104, y: 100)))
        #expect(SelectionGeometry.isAtRest(from: place, to: CGPoint(x: 100, y: 96)))
        #expect(SelectionGeometry.isAtRest(from: place, to: CGPoint(x: 98, y: 98)))
    }

    @Test("a mouse that is more than four points from its place is on the move, in any direction")
    func movingBeyondTheRestRadius() {
        let place = CGPoint(x: 100, y: 100)
        #expect(!SelectionGeometry.isAtRest(from: place, to: CGPoint(x: 105, y: 100)))
        #expect(!SelectionGeometry.isAtRest(from: place, to: CGPoint(x: 95, y: 100)))
        #expect(!SelectionGeometry.isAtRest(from: place, to: CGPoint(x: 100, y: 105)))
        #expect(!SelectionGeometry.isAtRest(from: place, to: CGPoint(x: 100, y: 94.5)))
    }

    @Test("the distance to the place counts as the crow flies, not along each axis")
    func restRadiusIsRound() {
        let place = CGPoint(x: 100, y: 100)
        // Three along each axis is four points and a quarter away.
        #expect(!SelectionGeometry.isAtRest(from: place, to: CGPoint(x: 103, y: 103)))
        // Two and a half along each is three and a half away.
        #expect(SelectionGeometry.isAtRest(from: place, to: CGPoint(x: 102.5, y: 102.5)))
    }

    // MARK: - Crop

    @Test("the crop is the selection in pixels of the frozen image, counted from its top left, 2×")
    func cropAtTwice() {
        let crop = SelectionGeometry.cropRect(
            of: CGRect(x: 100.5, y: 100.5, width: 200, height: 149.5), in: main, scale: 2)
        // The image starts at the top: 956 - (100.5 + 149.5) = 706 points, 1412 pixels.
        #expect(crop == CGRect(x: 201, y: 1412, width: 400, height: 299))
    }

    @Test("the crop on a display that does not start at the origin, 1×")
    func cropOnASecondDisplay() {
        let second = CGRect(x: 1470, y: 0, width: 1920, height: 1080)
        let crop = SelectionGeometry.cropRect(
            of: CGRect(x: 1500, y: 100, width: 300, height: 200), in: second, scale: 1)
        #expect(crop == CGRect(x: 30, y: 780, width: 300, height: 200))
    }

    @Test("the crop of a selection at the top of a display with a negative origin")
    func cropAtTheTop() {
        let above = CGRect(x: 0, y: -1080, width: 1920, height: 1080)
        let crop = SelectionGeometry.cropRect(
            of: CGRect(x: 0, y: -100, width: 100, height: 100), in: above, scale: 1)
        #expect(crop == CGRect(x: 0, y: 0, width: 100, height: 100))
    }

    @Test("the pixel size of the crop is the selection times the scale")
    func cropSize() {
        let selection = CGRect(x: 10.5, y: 20, width: 300.5, height: 200)
        let crop = SelectionGeometry.cropRect(of: selection, in: main, scale: 2)
        #expect(crop.width == 601)
        #expect(crop.height == 400)
    }

    @Test("a crop never reaches beyond the image")
    func cropStaysInside() {
        let crop = SelectionGeometry.cropRect(
            of: CGRect(x: 1400, y: 900, width: 200, height: 200), in: main, scale: 1)
        #expect(crop == CGRect(x: 1400, y: 0, width: 70, height: 56))
    }

    // MARK: - Dimming

    @Test("without a hole the whole display is dimmed")
    func dimWithoutHole() {
        #expect(SelectionGeometry.dimRects(in: main, excluding: nil) == [main])
    }

    @Test("the dimmed strips cover the display except the hole, with no gap and no overlap")
    func dimCoversEverythingButTheHole() {
        let holes = [
            CGRect(x: 400, y: 300, width: 200, height: 100),
            CGRect(x: 0, y: 300, width: 200, height: 100),
            CGRect(x: 1270, y: 856, width: 200, height: 100),
            CGRect(x: 0, y: 0, width: 1470, height: 100),
            CGRect(x: 0, y: 0, width: 1470, height: 956),
            CGRect(x: 600, y: 0, width: 2, height: 956),
        ]
        for hole in holes {
            let strips = SelectionGeometry.dimRects(in: main, excluding: hole)
            // A grid of points that sit between pixel edges, so no point lies on a border.
            for x in stride(from: 3.25, to: main.width, by: 29.5) {
                for y in stride(from: 3.25, to: main.height, by: 23.5) {
                    let point = CGPoint(x: x, y: y)
                    let covering = strips.filter { $0.contains(point) }.count
                    #expect(covering == (hole.contains(point) ? 0 : 1), "\(point) for \(hole)")
                }
            }
        }
    }

    @Test("the dimmed strips add up to the area of the display minus the hole")
    func dimArea() {
        let hole = CGRect(x: 400.5, y: 300, width: 200.5, height: 99.5)
        let strips = SelectionGeometry.dimRects(in: main, excluding: hole)
        let area = strips.reduce(0) { $0 + $1.width * $1.height }
        #expect(area == main.width * main.height - hole.width * hole.height)
    }

    @Test("a hole that reaches beyond the display only takes out the part inside")
    func dimClipsTheHole() {
        let strips = SelectionGeometry.dimRects(
            in: main, excluding: CGRect(x: 1400, y: 900, width: 200, height: 200))
        let area = strips.reduce(0) { $0 + $1.width * $1.height }
        #expect(area == main.width * main.height - 70 * 56)
    }

    // MARK: - Label of a region

    private let labelSize = CGSize(width: 80, height: 20)

    @Test("the label sits above the selection, its left edge on the left edge of the selection")
    func labelAbove() {
        let frame = SelectionGeometry.labelFrame(
            for: CGRect(x: 100, y: 100, width: 200, height: 100), labelSize: labelSize, in: main)
        #expect(frame == CGRect(x: 100, y: 200 + SelectionGeometry.labelGap, width: 80, height: 20))
    }

    @Test("the label goes below the selection when there is no room above")
    func labelBelow() {
        let frame = SelectionGeometry.labelFrame(
            for: CGRect(x: 100, y: 800, width: 200, height: 140), labelSize: labelSize, in: main)
        #expect(
            frame == CGRect(x: 100, y: 800 - SelectionGeometry.labelGap - 20, width: 80, height: 20)
        )
    }

    @Test("the label goes inside, at the top left, when there is no room above or below")
    func labelInside() {
        let inset = SelectionGeometry.labelGap
        let frame = SelectionGeometry.labelFrame(
            for: CGRect(x: 100, y: 10, width: 200, height: 930), labelSize: labelSize, in: main)
        #expect(frame == CGRect(x: 100 + inset, y: 940 - inset - 20, width: 80, height: 20))
    }

    @Test("the label stays inside the display on the right")
    func labelClampedOnTheRight() {
        let frame = SelectionGeometry.labelFrame(
            for: CGRect(x: 1450, y: 100, width: 20, height: 100), labelSize: labelSize, in: main)
        #expect(frame.maxX == main.maxX)
        #expect(frame.width == 80)
    }

    @Test("a selection narrower than the label does not limit the label")
    func labelWiderThanTheSelection() {
        let frame = SelectionGeometry.labelFrame(
            for: CGRect(x: 100, y: 100, width: 4, height: 100), labelSize: labelSize, in: main)
        #expect(frame.width == 80)
        #expect(frame.minX == 100)
    }

    @Test("the label rules hold on a display that does not start at the origin")
    func labelOnASecondDisplay() {
        let second = CGRect(x: 1470, y: -200, width: 1920, height: 1080)
        let above = SelectionGeometry.labelFrame(
            for: CGRect(x: 1600, y: 0, width: 200, height: 100), labelSize: labelSize, in: second)
        #expect(
            above == CGRect(x: 1600, y: 100 + SelectionGeometry.labelGap, width: 80, height: 20))
        let below = SelectionGeometry.labelFrame(
            for: CGRect(x: 1600, y: 700, width: 200, height: 180), labelSize: labelSize, in: second)
        #expect(below.maxY <= 700)
        let clamped = SelectionGeometry.labelFrame(
            for: CGRect(x: 3380, y: 0, width: 10, height: 100), labelSize: labelSize, in: second)
        #expect(clamped.maxX == second.maxX)
    }

    // MARK: - Label of a window

    @Test("the label of a window is centred on the visible part of the window")
    func windowLabelCentered() {
        let visible = CGRect(x: 200, y: 300, width: 400, height: 200)
        let frame = SelectionGeometry.centeredLabelFrame(
            in: visible, labelSize: labelSize, display: main)
        #expect(frame == CGRect(x: 360, y: 390, width: 80, height: 20))
    }

    @Test("the label of a small window is wider than the window and still inside the display")
    func windowLabelWiderThanTheWindow() {
        let visible = CGRect(x: 0, y: 0, width: 30, height: 30)
        let frame = SelectionGeometry.centeredLabelFrame(
            in: visible, labelSize: labelSize, display: main)
        #expect(frame.width > visible.width)
        #expect(frame.minX == 0)
        #expect(frame.minY == 5)
        let far = CGRect(x: 1440, y: 926, width: 30, height: 30)
        let farFrame = SelectionGeometry.centeredLabelFrame(
            in: far, labelSize: labelSize, display: main)
        #expect(farFrame.maxX == main.maxX)
        #expect(farFrame.maxY <= main.maxY)
    }

    // MARK: - Top edge

    @Test("the pointer at the very top of a display, corners included, is at its top edge")
    func topEdgeAtTheTop() {
        #expect(SelectionGeometry.isAtTopEdge(CGPoint(x: 700, y: main.maxY), of: [main]))
        #expect(SelectionGeometry.isAtTopEdge(CGPoint(x: main.minX, y: main.maxY), of: [main]))
        #expect(SelectionGeometry.isAtTopEdge(CGPoint(x: main.maxX, y: main.maxY), of: [main]))
    }

    @Test("the pointer is at the top edge down to the depth of the band, and not below it")
    func topEdgeBand() {
        let band = SelectionGeometry.topEdgeBand
        #expect(SelectionGeometry.isAtTopEdge(CGPoint(x: 700, y: main.maxY - band), of: [main]))
        #expect(
            !SelectionGeometry.isAtTopEdge(CGPoint(x: 700, y: main.maxY - band - 1), of: [main]))
        #expect(!SelectionGeometry.isAtTopEdge(CGPoint(x: 700, y: main.midY), of: [main]))
    }

    @Test("the band is deeper than the menu bar of the development machine, 33 points")
    func bandIsDeeperThanTheMenuBar() {
        #expect(SelectionGeometry.topEdgeBand > 33)
    }

    @Test("a pointer beside the display is not at its top edge")
    func topEdgeBesideTheDisplay() {
        #expect(!SelectionGeometry.isAtTopEdge(CGPoint(x: -1, y: main.maxY), of: [main]))
        #expect(!SelectionGeometry.isAtTopEdge(CGPoint(x: main.maxX + 1, y: main.maxY), of: [main]))
    }

    @Test("with two displays the top edge of each counts, on its own coordinates")
    func topEdgeOfEveryDisplay() {
        let second = CGRect(x: 1470, y: -200, width: 1920, height: 1080)
        let displays = [main, second]
        #expect(SelectionGeometry.isAtTopEdge(CGPoint(x: 700, y: main.maxY - 10), of: displays))
        #expect(SelectionGeometry.isAtTopEdge(CGPoint(x: 2000, y: second.maxY - 10), of: displays))
        // The height of the second display's top edge, but over the main display, which is taller.
        #expect(!SelectionGeometry.isAtTopEdge(CGPoint(x: 700, y: second.maxY - 10), of: displays))
        #expect(!SelectionGeometry.isAtTopEdge(CGPoint(x: 2000, y: second.midY), of: displays))
    }

    @Test("no displays, no top edge")
    func topEdgeWithoutDisplays() {
        #expect(!SelectionGeometry.isAtTopEdge(CGPoint(x: 0, y: 0), of: []))
    }

    // MARK: - The hint of a scrolling capture

    @Test("the hint is in the middle of the display, a little below its top edge")
    func hintFrame() {
        let frame = SelectionGeometry.hintFrame(
            size: CGSize(width: 300, height: 56), in: CGRect(x: 0, y: 0, width: 1512, height: 982))

        #expect(
            frame
                == CGRect(
                    x: 606, y: 982 - SelectionGeometry.hintTopInset - 56, width: 300, height: 56))
    }

    @Test("a display that does not have its origin at zero has the hint in its own middle")
    func hintFrameOnAnotherDisplay() {
        let display = CGRect(x: 1470, y: -200, width: 1920, height: 1080)

        let frame = SelectionGeometry.hintFrame(size: CGSize(width: 300, height: 56), in: display)

        let middle: CGFloat = 1470 + (1920 - 300) / 2
        #expect(frame.minX == middle)
        #expect(frame.maxY == display.maxY - SelectionGeometry.hintTopInset)
    }

    @Test("the inset is 64 points, deeper than the menu bar of the development machine, 33 points")
    func hintIsBelowTheMenuBar() {
        #expect(SelectionGeometry.hintTopInset == 64)
        #expect(SelectionGeometry.hintTopInset > 33)
    }

    @Test("the hint lands on whole points, and a hint wider than the display keeps to the left")
    func hintFrameEdges() {
        let display = CGRect(x: 0, y: 0, width: 1512, height: 982)

        #expect(
            SelectionGeometry.hintFrame(size: CGSize(width: 301, height: 56), in: display).minX
                == 606)
        #expect(
            SelectionGeometry.hintFrame(size: CGSize(width: 2_000, height: 56), in: display).minX
                == 0)
    }

    @Test("a display too low for the hint under the inset has it at its bottom edge")
    func hintFrameInALowDisplay() {
        let frame = SelectionGeometry.hintFrame(
            size: CGSize(width: 300, height: 56), in: CGRect(x: 0, y: 0, width: 600, height: 100))

        #expect(frame.minY == 0)
    }

    // MARK: - In the points of the display (F-014)

    @Test("a selection is a rectangle of the display, counted from its top left, y pointing down")
    func imageRect() {
        // 100 from the left of the display, 300 up from its foot: 956 − 300 − 200 = 456 down.
        let selection = CGRect(x: 100, y: 300, width: 400, height: 200)

        #expect(
            SelectionGeometry.imageRect(of: selection, in: main)
                == CGRect(x: 100, y: 456, width: 400, height: 200))
    }

    @Test("on a display that is not at the origin it is counted from the display's corner")
    func imageRectOfAnotherDisplay() {
        // The second display sits left of the main one and a little higher: negative x.
        let second = CGRect(x: -1920, y: 120, width: 1920, height: 1080)
        let selection = CGRect(x: -1820, y: 1000, width: 300, height: 100)

        // 1920 − 100 from its left; the display's top is at 1200, the selection's top at 1100.
        #expect(
            SelectionGeometry.imageRect(of: selection, in: second)
                == CGRect(x: 100, y: 100, width: 300, height: 100))
    }

    @Test("the whole display is the rectangle of the display from its corner")
    func imageRectOfTheWholeDisplay() {
        #expect(
            SelectionGeometry.imageRect(of: main, in: main)
                == CGRect(x: 0, y: 0, width: 1470, height: 956))
    }

    @Test("the two ways between the global coordinates and the display's go back and forth")
    func imageRectRoundTrip() {
        let second = CGRect(x: -1920, y: 120, width: 1920, height: 1080)
        let selections = [
            CGRect(x: -1820, y: 1000, width: 300, height: 100),
            CGRect(x: -1920, y: 120, width: 1920, height: 1080),
            CGRect(x: -500.5, y: 600.25, width: 33.5, height: 7),
        ]
        for selection in selections {
            let local = SelectionGeometry.imageRect(of: selection, in: second)
            #expect(SelectionGeometry.globalRect(of: local, in: second) == selection)
            #expect(local.size == selection.size)
        }
    }

    @Test("the rectangle in points of the display is the one whose pixels the cut takes")
    func imageRectAgreesWithTheCut() {
        let selection = CGRect(x: 100.5, y: 300, width: 400, height: 200.5)

        let local = SelectionGeometry.imageRect(of: selection, in: main)
        let pixels = CropGeometry.pixels(of: local, scale: 2)

        #expect(pixels == SelectionGeometry.cropRect(of: selection, in: main, scale: 2))
    }

    // MARK: - Editing a window (M10.6, F-014)

    @Test("two selections are the same one unless an edge is somewhere else")
    func sameSelection() {
        let selection = CGRect(x: 100.5, y: 200.5, width: 400, height: 300)

        #expect(SelectionGeometry.isSameSelection(selection, selection))
        // What the arithmetic of the pixels adds.
        #expect(
            SelectionGeometry.isSameSelection(selection, selection.offsetBy(dx: 0.001, dy: -0.002))
        )
        // One pixel of a display at 2×, on any one edge: each of the four alone.
        #expect(!SelectionGeometry.isSameSelection(selection, selection.offsetBy(dx: 0.5, dy: 0)))
        #expect(
            !SelectionGeometry.isSameSelection(
                selection, CGRect(x: 101, y: 200.5, width: 399.5, height: 300)))
        #expect(
            !SelectionGeometry.isSameSelection(
                selection, CGRect(x: 100.5, y: 201, width: 400, height: 299.5)))
        #expect(
            !SelectionGeometry.isSameSelection(
                selection, CGRect(x: 100.5, y: 200.5, width: 400.5, height: 300)))
        #expect(
            !SelectionGeometry.isSameSelection(
                selection, CGRect(x: 100.5, y: 200.5, width: 400, height: 299.5)))
    }

    // MARK: - Ratio geometry (F-021)

    @Test(".free ratio gives the same result as the unconstrained region")
    func ratioFreeMatchesUnconstrained() {
        let start = CGPoint(x: 100, y: 100)
        let end = CGPoint(x: 200, y: 150)
        let free = SelectionGeometry.region(from: start, to: end, ratio: .free, in: main, scale: 1)
        let plain = SelectionGeometry.region(from: start, to: end, in: main, scale: 1)
        #expect(free == plain)
    }

    @Test(".square constrains width and height to be equal")
    func ratioSquareIsSquare() {
        // Asymmetric drag: 100 pt wide, 50 pt tall.
        let rect = SelectionGeometry.region(
            from: CGPoint(x: 100, y: 100), to: CGPoint(x: 200, y: 150),
            ratio: .square, in: main, scale: 1)
        #expect(rect.width == rect.height)
        // Both should equal the larger axis (100 pt at k=100 steps of 1 pt each).
        #expect(rect.width == 100)
    }

    @Test(".square uses the dominant axis as the side length")
    func ratioSquareUsesLargerAxis() {
        // Drag 50 pt wide, 100 pt tall → dominant is y → both sides = 100.
        let rect = SelectionGeometry.region(
            from: CGPoint(x: 100, y: 100), to: CGPoint(x: 150, y: 200),
            ratio: .square, in: main, scale: 1)
        #expect(rect.width == rect.height)
        #expect(rect.height == 100)
    }

    @Test(".r4x3 produces a selection whose width/height equals 4/3")
    func ratio4x3Shape() {
        // dxPx=100, dyPx=60; raw=max(25,20)=25; k=25; w=100, h=75.
        let rect = SelectionGeometry.region(
            from: CGPoint(x: 100, y: 100), to: CGPoint(x: 200, y: 160),
            ratio: .r4x3, in: main, scale: 1)
        #expect(rect == CGRect(x: 100, y: 100, width: 100, height: 75))
    }

    @Test(".r9x16 produces a selection whose width/height equals 9/16")
    func ratio9x16Shape() {
        // dxPx=45, dyPx=80; raw=max(5,5)=5; k=5; w=45, h=80.
        let rect = SelectionGeometry.region(
            from: CGPoint(x: 100, y: 100), to: CGPoint(x: 145, y: 180),
            ratio: .r9x16, in: main, scale: 1)
        #expect(rect == CGRect(x: 100, y: 100, width: 45, height: 80))
    }

    @Test(".r16x9 produces a selection whose width/height equals 16/9")
    func ratio16x9Shape() {
        // dxPx=160, dyPx=90; raw=max(10,10)=10; k=10; w=160, h=90.
        let rect = SelectionGeometry.region(
            from: CGPoint(x: 100, y: 100), to: CGPoint(x: 260, y: 190),
            ratio: .r16x9, in: main, scale: 1)
        #expect(rect == CGRect(x: 100, y: 100, width: 160, height: 90))
    }

    @Test("ratio drag towards bottom-left produces a selection that grows down and to the left")
    func ratioBackwardDrag() {
        // start=(200,200), end=(100,100): dx=-100, dy=-100 → square, k=100.
        let rect = SelectionGeometry.region(
            from: CGPoint(x: 200, y: 200), to: CGPoint(x: 100, y: 100),
            ratio: .square, in: main, scale: 1)
        #expect(rect.maxX <= 200)
        #expect(rect.maxY <= 200)
        #expect(rect.width == rect.height)
    }

    @Test("constrained k is clamped when the selection would exceed the display edge")
    func ratioClampedAtEdge() {
        // Start near the right edge. dxPx=20, raw k=10, but only room for 5 steps of 4 pixels.
        let rect = SelectionGeometry.region(
            from: CGPoint(x: 1450, y: 100), to: CGPoint(x: 1470, y: 130),
            ratio: .r4x3, in: main, scale: 1)
        #expect(rect.maxX <= main.maxX + 0.5, "rect \(rect) exceeded display right edge")
        #expect(rect.maxY <= main.maxY + 0.5, "rect \(rect) exceeded display top edge")
        // Width should be a multiple of 4, height a multiple of 3.
        let w = Int(rect.width.rounded())
        let h = Int(rect.height.rounded())
        #expect(w % 4 == 0)
        #expect(h % 3 == 0)
        #expect(w / 4 == h / 3)  // same k
    }

    @Test("constrained region at 2× scale produces integer-pixel dimensions")
    func ratioAt2xScale() {
        // With scale=2, pixel step = 1 device px = 0.5 pt. k is in device pixels.
        // dxPx = 200*2=400, dyPx = 150*2=300; r4x3: raw=max(100,100)=100; k=100; w=400/2=200, h=300/2=150.
        let display = CGRect(x: 0, y: 0, width: 1470, height: 956)
        let rect = SelectionGeometry.region(
            from: CGPoint(x: 100, y: 100), to: CGPoint(x: 300, y: 250),
            ratio: .r4x3, in: display, scale: 2)
        #expect(rect == CGRect(x: 100, y: 100, width: 200, height: 150))
    }

    @Test(
        "a constrained click with no movement selects nothing", arguments: SelectionRatio.allCases)
    func ratioClickSelectsNothing(ratio: SelectionRatio) {
        let rect = SelectionGeometry.region(
            from: CGPoint(x: 100, y: 100), to: CGPoint(x: 100, y: 100),
            ratio: ratio, in: main, scale: 1)
        #expect(rect.width == 0)
        #expect(rect.height == 0)
    }

    @Test("less than half a step is still no selection")
    func ratioLessThanHalfStep() {
        let rect = SelectionGeometry.region(
            from: CGPoint(x: 100, y: 100), to: CGPoint(x: 100.4, y: 100.4),
            ratio: .square, in: main, scale: 1)
        #expect(rect.width == 0)
        #expect(rect.height == 0)
    }

    @Test("no room for a whole step at the right edge selects nothing")
    func ratioNoRoomAtRightEdge() {
        let rect = SelectionGeometry.region(
            from: CGPoint(x: 1470, y: 100), to: CGPoint(x: 1470, y: 130),
            ratio: .r16x9, in: main, scale: 1)
        #expect(rect.width == 0)
        #expect(rect.height == 0)
    }

    @Test("less than one ratio tile of room near the right edge selects nothing")
    func ratioInsufficientRoomNearRightEdge() {
        let rect = SelectionGeometry.region(
            from: CGPoint(x: 1469, y: 100), to: CGPoint(x: 1470, y: 101),
            ratio: .r16x9, in: main, scale: 1)
        #expect(rect.width == 0)
        #expect(rect.height == 0)
    }

    @Test("no room for a whole step at the top edge selects nothing")
    func ratioNoRoomAtTopEdge() {
        let rect = SelectionGeometry.region(
            from: CGPoint(x: 100, y: 956), to: CGPoint(x: 130, y: 956),
            ratio: .square, in: main, scale: 1)
        #expect(rect.width == 0)
        #expect(rect.height == 0)
    }

    // MARK: - Window label at top-left (F-021)

    @Test("window label sits at the top-left corner of the window, inset by labelGap")
    func windowLabelTopLeft() {
        let gap = SelectionGeometry.labelGap
        let frame = SelectionGeometry.topLeftWindowLabelFrame(
            in: CGRect(x: 200, y: 300, width: 400, height: 200),
            labelSize: CGSize(width: 80, height: 20), display: main)
        // x = windowRect.minX + gap = 208
        #expect(frame.minX == 200 + gap)
        // y = windowRect.maxY − gap − labelHeight = 500 − 8 − 20 = 472
        #expect(frame.minY == 300 + 200 - gap - 20)
        #expect(frame.width == 80)
        #expect(frame.height == 20)
    }

    @Test("window label is clamped inside the display on the right")
    func windowLabelClampedRight() {
        let frame = SelectionGeometry.topLeftWindowLabelFrame(
            in: CGRect(x: 1420, y: 400, width: 100, height: 200),
            labelSize: CGSize(width: 80, height: 20), display: main)
        #expect(frame.maxX <= main.maxX)
    }

    @Test("window label is clamped inside the display on the top")
    func windowLabelClampedTop() {
        // Window touching the top edge of the display.
        let frame = SelectionGeometry.topLeftWindowLabelFrame(
            in: CGRect(x: 200, y: 900, width: 400, height: 60),
            labelSize: CGSize(width: 80, height: 20), display: main)
        #expect(frame.maxY <= main.maxY)
        #expect(frame.minY >= main.minY)
    }
}
