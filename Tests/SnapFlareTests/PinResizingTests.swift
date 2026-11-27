import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("PinResizing")
struct PinResizingTests {
    /// A screenshot of 800 × 400 points, shown at half its size: a scale of 0.5.
    private static let imageSize = CGSize(width: 800, height: 400)
    private static let frame = CGRect(x: 100, y: 100, width: 400, height: 200)
    private static let range: ClosedRange<CGFloat> = 0.1...2

    private func close(_ a: CGRect, _ b: CGRect, tolerance: CGFloat = 1e-9) -> Bool {
        abs(a.minX - b.minX) < tolerance && abs(a.minY - b.minY) < tolerance
            && abs(a.width - b.width) < tolerance && abs(a.height - b.height) < tolerance
    }

    @Test("the scale is the width of the pin over the width of the screenshot in points")
    func scaleOfAFrame() {
        #expect(PinResizing.scale(of: Self.frame, imageSize: Self.imageSize) == 0.5)
        let actual = CGRect(x: 0, y: 0, width: 800, height: 400)
        #expect(PinResizing.scale(of: actual, imageSize: Self.imageSize) == 1)
    }

    // MARK: Shape

    @Test("a pin has the shape of its screenshot within 2%, and is stretched beyond that")
    func stretch() {
        func stretch(_ width: CGFloat, _ height: CGFloat) -> CGFloat {
            PinResizing.stretch(
                of: CGRect(x: 100, y: 100, width: width, height: height), imageSize: Self.imageSize)
        }
        #expect(stretch(400, 200) == 1)
        // 1% off either way is the shape of the screenshot, and is taken as exactly that.
        #expect(stretch(400, 202) == 1)
        #expect(stretch(400, 198) == 1)
        // 3% off is not.
        #expect(abs(stretch(400, 206) - 1.03) < 1e-9)
        #expect(abs(stretch(400, 194) - 0.97) < 1e-9)
        // The vertical share over the horizontal one: 150% of the height, 75% of the width.
        #expect(abs(stretch(600, 300) - 1) < 1e-9)
        #expect(abs(stretch(600, 200) - 2.0 / 3.0) < 1e-9)
        #expect(abs(stretch(200, 200) - 2) < 1e-9)
    }

    @Test("the shape of a pin is the screenshot, taller or flatter by the stretch")
    func shape() {
        #expect(PinResizing.shape(of: Self.frame, imageSize: Self.imageSize) == Self.imageSize)
        let flat = PinResizing.shape(
            of: CGRect(x: 0, y: 0, width: 600, height: 200), imageSize: Self.imageSize)
        #expect(flat.width == 800)
        #expect(abs(flat.height - 400 * 2.0 / 3.0) < 1e-9)
        #expect(
            !PinResizing.isStretched(Self.frame, imageSize: Self.imageSize))
        #expect(
            PinResizing.isStretched(
                CGRect(x: 0, y: 0, width: 600, height: 200), imageSize: Self.imageSize))
    }

    @Test("the percentages are the shares of the width and of the height, two only if stretched")
    func percents() {
        #expect(
            PinResizing.percents(of: Self.frame, imageSize: Self.imageSize)
                == PinResizing.Percents(width: 50, height: nil))
        #expect(
            PinResizing.percents(
                of: CGRect(x: 0, y: 0, width: 600, height: 200), imageSize: Self.imageSize)
                == PinResizing.Percents(width: 75, height: 50))
        // A pin that is 1% off is not told apart: one number.
        #expect(
            PinResizing.percents(
                of: CGRect(x: 0, y: 0, width: 400, height: 202), imageSize: Self.imageSize)
                == PinResizing.Percents(width: 50, height: nil))
    }

    // MARK: Snap

    @Test(
        "a scale within 3% of the actual size is the actual size",
        arguments: [
            (0.971, 1.0), (0.99, 1.0), (1.0, 1.0), (1.01, 1.0), (1.029, 1.0),
            (0.969, 0.969), (1.031, 1.031), (0.5, 0.5), (1.5, 1.5),
        ])
    func snapped(scale: Double, expected: Double) {
        #expect(PinResizing.snapped(CGFloat(scale), in: 0.1...2) == CGFloat(expected))
    }

    @Test(
        "a scale is held inside the range, and the actual size is only snapped to if it is inside")
    func snappedRange() {
        #expect(PinResizing.snapped(3, in: 0.1...2) == 2)
        #expect(PinResizing.snapped(0.01, in: 0.1...2) == 0.1)
        // The range starts above 100%: a pin cannot be that small, so there is nothing to snap to.
        #expect(PinResizing.snapped(1.02, in: 1.1...3) == 1.1)
        // The range ends below 100%.
        #expect(PinResizing.snapped(0.99, in: 0.1...0.5) == 0.5)
        // A range that has the snap zone only partly: 1 is inside.
        #expect(PinResizing.snapped(0.985, in: 0.98...2) == 1)
    }

    // MARK: Zoom about a point

    @Test("zooming keeps the point under the pointer where it is")
    func zoomAboutAPoint() {
        // Twice as large, about the center.
        let center = CGPoint(x: 300, y: 200)
        let doubled = PinResizing.frame(
            Self.frame, imageSize: Self.imageSize, scaledTo: 1, about: center)
        #expect(close(doubled, CGRect(x: -100, y: 0, width: 800, height: 400)))

        // About the top-left corner, which does not move.
        let topLeft = PinResizing.frame(
            Self.frame, imageSize: Self.imageSize, scaledTo: 1, about: CGPoint(x: 100, y: 300))
        #expect(close(topLeft, CGRect(x: 100, y: -100, width: 800, height: 400)))

        // Smaller, about a point that is not on the pin at all.
        let outside = PinResizing.frame(
            Self.frame, imageSize: Self.imageSize, scaledTo: 0.25, about: CGPoint(x: 0, y: 0))
        #expect(close(outside, CGRect(x: 50, y: 50, width: 200, height: 100)))
    }

    @Test("a pointer position keeps its place on the picture through any scale")
    func zoomPreservesTheRelativePoint() {
        let point = CGPoint(x: 230, y: 140)
        for scale in [0.2, 0.5, 0.97, 1, 1.7] as [CGFloat] {
            let zoomed = PinResizing.frame(
                Self.frame, imageSize: Self.imageSize, scaledTo: scale, about: point)
            let before = (
                (point.x - Self.frame.minX) / Self.frame.width,
                (point.y - Self.frame.minY) / Self.frame.height
            )
            let after = (
                (point.x - zoomed.minX) / zoomed.width, (point.y - zoomed.minY) / zoomed.height
            )
            #expect(abs(before.0 - after.0) < 1e-9, "\(scale)")
            #expect(abs(before.1 - after.1) < 1e-9, "\(scale)")
            #expect(abs(zoomed.width / zoomed.height - 2) < 1e-9, "\(scale)")
        }
    }

    @Test("the actual size is reached about the center, within the range")
    func actualSize() {
        let actual = PinResizing.actualSize(
            Self.frame, imageSize: Self.imageSize, range: Self.range)
        #expect(close(actual, CGRect(x: -100, y: 0, width: 800, height: 400)))

        // A display that cannot show the actual size: the largest one it can.
        let limited = PinResizing.actualSize(
            Self.frame, imageSize: Self.imageSize, range: 0.1...0.8)
        #expect(close(limited, CGRect(x: -20, y: 40, width: 640, height: 320)))
    }

    @Test("zooming a stretched pin keeps its shape, about the point")
    func zoomKeepsTheShape() {
        // 600 × 200, three times as wide as high, where the screenshot is twice as wide.
        let stretched = CGRect(x: 100, y: 100, width: 600, height: 200)
        let zoomed = PinResizing.frame(
            stretched, imageSize: Self.imageSize, scaledTo: 0.9, about: CGPoint(x: 100, y: 300))
        #expect(close(zoomed, CGRect(x: 100, y: 60, width: 720, height: 240)))
        // A pin that has the shape of its screenshot gets exactly that shape, with no drift.
        let nearly = CGRect(x: 100, y: 100, width: 400, height: 202)
        let rounded = PinResizing.frame(
            nearly, imageSize: Self.imageSize, scaledTo: 0.25, about: CGPoint(x: 100, y: 100))
        #expect(close(rounded, CGRect(x: 100, y: 100, width: 200, height: 100)))
    }

    @Test("the actual size brings a stretched pin back to the shape of its screenshot")
    func actualSizeOfAStretchedPin() {
        let stretched = CGRect(x: 100, y: 100, width: 600, height: 200)
        let actual = PinResizing.actualSize(
            stretched, imageSize: Self.imageSize, range: Self.range)
        // About the center, (400, 200).
        #expect(close(actual, CGRect(x: 0, y: 0, width: 800, height: 400)))
    }

    // MARK: Corners

    @Test("the corner across the pin stays, and the larger distance sets the width")
    func cornerDrag() {
        // From the top-right corner: the bottom-left corner (100, 100) stays.
        let along = PinResizing.frame(
            Self.frame, imageSize: Self.imageSize, dragging: .topRight,
            to: CGPoint(x: 700, y: 400), range: Self.range)
        #expect(close(along, CGRect(x: 100, y: 100, width: 600, height: 300)))

        // 500 wide is the horizontal distance, 200 high is 400 wide: the horizontal one wins.
        let wider = PinResizing.frame(
            Self.frame, imageSize: Self.imageSize, dragging: .topRight,
            to: CGPoint(x: 600, y: 300), range: Self.range)
        #expect(close(wider, CGRect(x: 100, y: 100, width: 500, height: 250)))

        // 300 wide is the horizontal distance, 700 high is 1400 wide: the vertical one wins.
        let taller = PinResizing.frame(
            Self.frame, imageSize: Self.imageSize, dragging: .topRight,
            to: CGPoint(x: 400, y: 800), range: Self.range)
        #expect(close(taller, CGRect(x: 100, y: 100, width: 1400, height: 700)))
    }

    @Test(
        "dragging any corner keeps the opposite corner where it was",
        arguments: PinGeometry.Corner.allCases)
    func cornerDragKeepsTheOppositeCorner(corner: PinGeometry.Corner) {
        let anchor = corner.opposite.point(in: Self.frame)
        // Drag the corner 120 points beyond itself, diagonally outwards.
        let start = corner.point(in: Self.frame)
        let target = CGPoint(
            x: start.x + (corner.isRight ? 120 : -120), y: start.y + (corner.isTop ? 60 : -60))
        let result = PinResizing.frame(
            Self.frame, imageSize: Self.imageSize, dragging: corner, to: target, range: Self.range)

        let resultAnchor = corner.opposite.point(in: result)
        #expect(abs(resultAnchor.x - anchor.x) < 1e-9)
        #expect(abs(resultAnchor.y - anchor.y) < 1e-9)
        #expect(abs(result.width - 520) < 1e-9)
        #expect(abs(result.width / result.height - 2) < 1e-9)
    }

    @Test(
        "a corner dragged to the left of the pin ends at the smallest size, not at a mirror image")
    func cornerDragPastTheOppositeCorner() {
        let result = PinResizing.frame(
            Self.frame, imageSize: Self.imageSize, dragging: .topRight,
            to: CGPoint(x: 50, y: 50), range: Self.range)
        // The smallest scale of the range is 0.1: 80 × 40 points.
        #expect(close(result, CGRect(x: 100, y: 100, width: 80, height: 40)))
    }

    @Test("a corner drag stops at the ends of the range and snaps to the actual size")
    func cornerDragRangeAndSnap() {
        let huge = PinResizing.frame(
            Self.frame, imageSize: Self.imageSize, dragging: .bottomRight,
            to: CGPoint(x: 5000, y: -5000), range: Self.range)
        #expect(close(huge, CGRect(x: 100, y: -500, width: 1600, height: 800)))

        // 790 wide is 98.75% of the actual size.
        let snapped = PinResizing.frame(
            Self.frame, imageSize: Self.imageSize, dragging: .topRight,
            to: CGPoint(x: 890, y: 300), range: Self.range)
        #expect(close(snapped, CGRect(x: 100, y: 100, width: 800, height: 400)))
    }

    @Test("a corner drag on a stretched pin keeps its shape, and does not snap to the actual size")
    func cornerDragOfAStretchedPin() {
        // Three times as wide as high. The bottom-left corner stays.
        let stretched = CGRect(x: 100, y: 100, width: 600, height: 200)
        let along = PinResizing.frame(
            stretched, imageSize: Self.imageSize, dragging: .topRight,
            to: CGPoint(x: 1000, y: 400), range: Self.range)
        #expect(close(along, CGRect(x: 100, y: 100, width: 900, height: 300)))

        // 300 wide is the horizontal distance, 500 high is 1500 wide: the vertical one wins.
        let taller = PinResizing.frame(
            stretched, imageSize: Self.imageSize, dragging: .topRight,
            to: CGPoint(x: 400, y: 600), range: Self.range)
        #expect(close(taller, CGRect(x: 100, y: 100, width: 1500, height: 500)))

        // 790 wide is 98.75% of the width of the screenshot, but this pin is not its shape.
        let near = PinResizing.frame(
            stretched, imageSize: Self.imageSize, dragging: .topRight,
            to: CGPoint(x: 890, y: 250), range: Self.range)
        #expect(close(near, CGRect(x: 100, y: 100, width: 790, height: 790.0 / 3)))
    }

    @Test("a corner at the top does not grow the pin past the ceiling, and the corner across stays")
    func cornerDragStopsAtTheCeiling() {
        // The corner across is 400 below the ceiling: at the shape of the screenshot, 800 across.
        let topRight = PinResizing.frame(
            Self.frame, imageSize: Self.imageSize, dragging: .topRight,
            to: CGPoint(x: 3000, y: 2000), range: Self.range, ceiling: 500)
        #expect(close(topRight, CGRect(x: 100, y: 100, width: 800, height: 400)))
        // The corner across is (500, 100). The pointer is far to the left, which sets the width.
        let topLeft = PinResizing.frame(
            Self.frame, imageSize: Self.imageSize, dragging: .topLeft,
            to: CGPoint(x: -3000, y: 200), range: Self.range, ceiling: 500)
        #expect(close(topLeft, CGRect(x: -300, y: 100, width: 800, height: 400)))
        // Short of the ceiling it makes no difference.
        let short = PinResizing.frame(
            Self.frame, imageSize: Self.imageSize, dragging: .topRight,
            to: CGPoint(x: 600, y: 300), range: Self.range, ceiling: 500)
        #expect(close(short, CGRect(x: 100, y: 100, width: 500, height: 250)))
        // A corner at the bottom grows downwards, and does not look at the ceiling.
        let bottom = PinResizing.frame(
            Self.frame, imageSize: Self.imageSize, dragging: .bottomRight,
            to: CGPoint(x: 5000, y: -5000), range: Self.range, ceiling: 150)
        #expect(close(bottom, CGRect(x: 100, y: -500, width: 1600, height: 800)))
    }

    @Test("a pin that is above the ceiling already is not pulled down to it by a corner")
    func cornerDragAboveTheCeiling() {
        // The top, 300, is above 250: the pin does not grow, and can be made smaller.
        let larger = PinResizing.frame(
            Self.frame, imageSize: Self.imageSize, dragging: .topRight,
            to: CGPoint(x: 700, y: 400), range: Self.range, ceiling: 250)
        #expect(close(larger, Self.frame))
        let smaller = PinResizing.frame(
            Self.frame, imageSize: Self.imageSize, dragging: .topRight,
            to: CGPoint(x: 300, y: 200), range: Self.range, ceiling: 250)
        #expect(close(smaller, CGRect(x: 100, y: 100, width: 200, height: 100)))
    }

    @Test("a ceiling too near for the smallest pin still leaves the smallest pin")
    func cornerDragNearTheCeiling() {
        // The pin is smaller than the range allows, whose smallest scale of 0.1 is 80 × 40, as it
        // is after the usable area has changed. The room under the ceiling is smaller than that.
        let small = CGRect(x: 100, y: 100, width: 40, height: 20)
        let result = PinResizing.frame(
            small, imageSize: Self.imageSize, dragging: .topRight,
            to: CGPoint(x: 700, y: 400), range: Self.range, ceiling: 110)
        #expect(close(result, CGRect(x: 100, y: 100, width: 80, height: 40)))
    }

    // MARK: Edges

    private let usable = CGSize(width: 1512, height: 950)

    private func drag(
        _ edge: PinGeometry.Edge, to point: CGPoint, of frame: CGRect = PinResizingTests.frame,
        ceiling: CGFloat = .infinity
    ) -> CGRect {
        PinResizing.frame(
            frame, imageSize: Self.imageSize, dragging: edge, to: point, usable: usable,
            ceiling: ceiling)
    }

    @Test("an edge goes where the pointer is, the edge across stays, the other side is not touched")
    func edgeDrag() {
        // The pin is 400 × 200 at (100, 100).
        #expect(
            close(
                drag(.right, to: CGPoint(x: 700, y: 150)),
                CGRect(x: 100, y: 100, width: 600, height: 200)))
        #expect(
            close(
                drag(.left, to: CGPoint(x: 50, y: 150)),
                CGRect(x: 50, y: 100, width: 450, height: 200)))
        #expect(
            close(
                drag(.top, to: CGPoint(x: 300, y: 400)),
                CGRect(x: 100, y: 100, width: 400, height: 300)))
        #expect(
            close(
                drag(.bottom, to: CGPoint(x: 300, y: 40)),
                CGRect(x: 100, y: 40, width: 400, height: 260)))
        // Where the pointer is along the edge does not matter.
        #expect(
            close(
                drag(.right, to: CGPoint(x: 700, y: -300)),
                CGRect(x: 100, y: 100, width: 600, height: 200)))
        // Smaller works the same way.
        #expect(
            close(
                drag(.left, to: CGPoint(x: 300, y: 150)),
                CGRect(x: 300, y: 100, width: 200, height: 200)))
    }

    @Test("an edge that comes within 2% of the shape of the screenshot goes to exactly that shape")
    func edgeDragRestoresTheShape() {
        // 400 × 200 is the shape. 405 is 1.25% off: the pin stays as it is.
        #expect(close(drag(.right, to: CGPoint(x: 505, y: 150)), Self.frame))
        // 410 is 2.5% off: the pin goes on.
        #expect(
            close(
                drag(.right, to: CGPoint(x: 510, y: 150)),
                CGRect(x: 100, y: 100, width: 410, height: 200)))
        // Back from a stretched pin, to 405 wide on 200 high.
        let stretched = CGRect(x: 100, y: 100, width: 600, height: 200)
        #expect(close(drag(.right, to: CGPoint(x: 505, y: 150), of: stretched), Self.frame))
        #expect(
            close(
                drag(.left, to: CGPoint(x: 295, y: 150), of: stretched),
                CGRect(x: 300, y: 100, width: 400, height: 200)))
        // The height of 197 is 1.5% off the shape, 195 is 2.6% off.
        #expect(close(drag(.top, to: CGPoint(x: 300, y: 297)), Self.frame))
        #expect(
            close(
                drag(.top, to: CGPoint(x: 300, y: 295)),
                CGRect(x: 100, y: 100, width: 400, height: 195)))
        #expect(close(drag(.bottom, to: CGPoint(x: 300, y: 103)), Self.frame))
    }

    @Test("an edge stops at the smallest side that is still legible, and at the usable area")
    func edgeDragLimits() {
        // 28 points when the other side is 64 or more.
        #expect(
            close(
                drag(.right, to: CGPoint(x: -500, y: 150)),
                CGRect(x: 100, y: 100, width: 28, height: 200)))
        #expect(
            close(
                drag(.top, to: CGPoint(x: 300, y: -500)),
                CGRect(x: 100, y: 100, width: 400, height: 28)))
        // The long side is 64 at least: with a height of 40, the width does not go below that.
        let low = CGRect(x: 100, y: 100, width: 400, height: 40)
        #expect(
            close(
                drag(.right, to: CGPoint(x: -500, y: 110), of: low),
                CGRect(x: 100, y: 100, width: 64, height: 40)))
        // The usable area is the largest.
        #expect(
            close(
                drag(.right, to: CGPoint(x: 5000, y: 150)),
                CGRect(x: 100, y: 100, width: 1512, height: 200)))
        #expect(
            close(
                drag(.top, to: CGPoint(x: 300, y: 5000)),
                CGRect(x: 100, y: 100, width: 400, height: 950)))
        // A pin that is beyond a limit already is not pulled to it when its edge is touched.
        let wide = CGRect(x: 0, y: 0, width: 2000, height: 200)
        #expect(
            close(
                drag(.right, to: CGPoint(x: 1900, y: 100), of: wide),
                CGRect(x: 0, y: 0, width: 1900, height: 200)))
        #expect(
            close(
                drag(.right, to: CGPoint(x: 2500, y: 100), of: wide),
                CGRect(x: 0, y: 0, width: 2000, height: 200)))
        let tiny = CGRect(x: 0, y: 0, width: 20, height: 20)
        #expect(close(drag(.right, to: CGPoint(x: 15, y: 10), of: tiny), tiny))
    }

    @Test("the top edge stops at the ceiling and the edge across stays, the other edges ignore it")
    func edgeDragStopsAtTheCeiling() {
        // The pin is 400 × 200 at (100, 100): 400 below the ceiling.
        #expect(
            close(
                drag(.top, to: CGPoint(x: 300, y: 700), ceiling: 500),
                CGRect(x: 100, y: 100, width: 400, height: 400)))
        // Short of the ceiling it makes no difference.
        #expect(
            close(
                drag(.top, to: CGPoint(x: 300, y: 400), ceiling: 500),
                CGRect(x: 100, y: 100, width: 400, height: 300)))
        // The other edges do not look at it.
        #expect(
            close(
                drag(.bottom, to: CGPoint(x: 300, y: 40), ceiling: 150),
                CGRect(x: 100, y: 40, width: 400, height: 260)))
        #expect(
            close(
                drag(.right, to: CGPoint(x: 700, y: 900), ceiling: 150),
                CGRect(x: 100, y: 100, width: 600, height: 200)))
        #expect(
            close(
                drag(.left, to: CGPoint(x: 50, y: 900), ceiling: 150),
                CGRect(x: 50, y: 100, width: 450, height: 200)))
    }

    @Test("a pin that is above the ceiling already is not pulled down to it by its top edge")
    func edgeDragAboveTheCeiling() {
        // The top, 300, is above 250: the pin does not grow, and can be made smaller.
        #expect(close(drag(.top, to: CGPoint(x: 300, y: 900), ceiling: 250), Self.frame))
        #expect(
            close(
                drag(.top, to: CGPoint(x: 300, y: 220), ceiling: 250),
                CGRect(x: 100, y: 100, width: 400, height: 120)))
    }

    // MARK: Gestures

    @Test("a wheel notch is about 5%, a trackpad swipe a smaller step per point")
    func scrollFactor() {
        #expect(PinResizing.scrollFactor(deltaY: 0, precise: false) == 1)
        #expect(abs(PinResizing.scrollFactor(deltaY: 1, precise: false) - 1.05) < 1e-12)
        #expect(abs(PinResizing.scrollFactor(deltaY: 2, precise: false) - 1.05 * 1.05) < 1e-12)
        #expect(abs(PinResizing.scrollFactor(deltaY: -1, precise: false) - 1 / 1.05) < 1e-12)
        let swipe = PinResizing.scrollFactor(deltaY: 10, precise: true)
        #expect(abs(swipe - CGFloat(pow(1.005, 10))) < 1e-12)
        // The opposite directions cancel out.
        let there = PinResizing.scrollFactor(deltaY: 7, precise: true)
        let back = PinResizing.scrollFactor(deltaY: -7, precise: true)
        #expect(abs(there * back - 1) < 1e-12)
    }

    @Test("a pinch adds its magnification to 1, and never turns the picture over")
    func pinchFactor() {
        #expect(PinResizing.pinchFactor(magnification: 0) == 1)
        #expect(abs(PinResizing.pinchFactor(magnification: 0.1) - 1.1) < 1e-12)
        #expect(abs(PinResizing.pinchFactor(magnification: -0.2) - 0.8) < 1e-12)
        #expect(PinResizing.pinchFactor(magnification: -3) > 0)
    }

    @Test("small steps pass through the actual size, because the unsnapped scale is kept")
    func zoomStepsLeaveTheSnapZone() {
        var raw: CGFloat = 0.95
        var scales: [CGFloat] = []
        for _ in 0..<10 {
            let step = PinResizing.zoomStep(rawScale: raw, factor: 1.01, in: Self.range)
            raw = step.rawScale
            scales.append(step.scale)
        }
        // 0.95 · 1.01^n is 0.9595 at n = 1 and 0.9691 at n = 2, which are not within 3% of 1.
        // From n = 3 (0.9789) until n = 8 (1.0288) it is, and at n = 9 (1.0391) it is not again.
        #expect(abs(scales[0] - 0.9595) < 1e-9)
        #expect(abs(scales[1] - 0.95 * 1.01 * 1.01) < 1e-9)
        #expect(scales[2...7].allSatisfy { $0 == 1 })
        #expect(abs(scales[8] - CGFloat(0.95 * pow(1.01, 9))) < 1e-9)
        #expect(scales[9] == raw)
        #expect(scales.sorted() == scales)
    }

    @Test("a gesture that overshoots the range does not owe the overshoot on the way back")
    func zoomStepClampsTheRawScale() {
        let up = PinResizing.zoomStep(rawScale: 1.5, factor: 100, in: Self.range)
        #expect(up.rawScale == 2)
        #expect(up.scale == 2)
        let back = PinResizing.zoomStep(rawScale: up.rawScale, factor: 0.5, in: Self.range)
        #expect(back.rawScale == 1)
        #expect(back.scale == 1)
    }

    @Test("the percentage is the scale in whole percent")
    func percent() {
        #expect(PinResizing.percent(scale: 1) == 100)
        #expect(PinResizing.percent(scale: 0.754) == 75)
        #expect(PinResizing.percent(scale: 0.756) == 76)
        #expect(PinResizing.percent(scale: 3.2) == 320)
    }
}
