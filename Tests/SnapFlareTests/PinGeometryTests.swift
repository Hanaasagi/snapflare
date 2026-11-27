import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("PinGeometry")
struct PinGeometryTests {
    /// The usable area of a 14-inch display, without the menu bar and the Dock.
    private static let usable = CGSize(width: 1512, height: 950)
    private static let visibleFrame = CGRect(origin: .zero, size: usable)

    // MARK: Corners

    @Test("each corner has the corner across the pin as its opposite, and a place on the rect")
    func corners() {
        let rect = CGRect(x: 10, y: 20, width: 100, height: 50)
        #expect(PinGeometry.Corner.topLeft.point(in: rect) == CGPoint(x: 10, y: 70))
        #expect(PinGeometry.Corner.topRight.point(in: rect) == CGPoint(x: 110, y: 70))
        #expect(PinGeometry.Corner.bottomLeft.point(in: rect) == CGPoint(x: 10, y: 20))
        #expect(PinGeometry.Corner.bottomRight.point(in: rect) == CGPoint(x: 110, y: 20))
        #expect(PinGeometry.Corner.topLeft.opposite == .bottomRight)
        #expect(PinGeometry.Corner.topRight.opposite == .bottomLeft)
        for corner in PinGeometry.Corner.allCases {
            #expect(corner.opposite.opposite == corner)
            #expect(corner.opposite.isRight != corner.isRight)
            #expect(corner.opposite.isTop != corner.isTop)
        }
    }

    // MARK: Size

    /// The examples of F-105 "初始大小与位置".
    @Test(
        "the initial size is the actual size, at most 40% of the width and 50% of the height",
        arguments: [
            // A whole Retina display.
            (CGSize(width: 1470, height: 956), CGSize(width: 605, height: 393)),
            // A window.
            (CGSize(width: 800, height: 600), CGSize(width: 605, height: 454)),
            // A region that is small enough stays at 100%.
            (CGSize(width: 300, height: 200), CGSize(width: 300, height: 200)),
            // Too small: the long side is raised to 64.
            (CGSize(width: 20, height: 20), CGSize(width: 64, height: 64)),
            // A thin strip: the short side would have to be 28, but the display is not wider.
            (CGSize(width: 3000, height: 50), CGSize(width: 1512, height: 25)),
            // A wide strip that fits: the width decides.
            (CGSize(width: 5120, height: 1440), CGSize(width: 605, height: 170)),
        ])
    func initialSize(imageSize: CGSize, expected: CGSize) {
        #expect(PinGeometry.initialSize(imageSize: imageSize, usable: Self.usable) == expected)
    }

    @Test("a pin is never larger than the usable area, and always has a size")
    func initialSizeStaysInRange() {
        let sizes: [CGSize] = [
            CGSize(width: 0, height: 0), CGSize(width: 1, height: 1),
            CGSize(width: 10_000, height: 10), CGSize(width: 10, height: 10_000),
            CGSize(width: 1512, height: 950), CGSize(width: 15_120, height: 9_500),
        ]
        for size in sizes {
            let result = PinGeometry.initialSize(imageSize: size, usable: Self.usable)
            #expect(result.width >= 1 && result.height >= 1, "\(size)")
            #expect(result.width <= Self.usable.width, "\(size)")
            #expect(result.height <= Self.usable.height, "\(size)")
        }
    }

    @Test("the scale range runs from the smallest legible pin to one that fills the usable area")
    func scaleRange() {
        let range = PinGeometry.scaleRange(
            imageSize: CGSize(width: 1470, height: 956), usable: Self.usable)
        // 64 / 1470 beats 28 / 956 for the lower end, and the height decides the upper end.
        #expect(abs(range.lowerBound - 64.0 / 1470.0) < 1e-12)
        #expect(abs(range.upperBound - 950.0 / 956.0) < 1e-12)

        let tiny = PinGeometry.scaleRange(
            imageSize: CGSize(width: 20, height: 20), usable: Self.usable)
        #expect(abs(tiny.lowerBound - 3.2) < 1e-12)
        #expect(abs(tiny.upperBound - 47.5) < 1e-12)
    }

    @Test("when the short side cannot reach 28 points, the usable area wins")
    func scaleRangeOfAThinStrip() {
        let range = PinGeometry.scaleRange(
            imageSize: CGSize(width: 3000, height: 50), usable: Self.usable)
        #expect(range.lowerBound == range.upperBound)
        #expect(abs(range.upperBound - 1512.0 / 3000.0) < 1e-12)
    }

    // MARK: Place

    private static let thumbnail = CGRect(x: 1296, y: 16, width: 200, height: 130)
    private static let pinSize = CGSize(width: 605, height: 393)

    private func place(_ pins: [CGRect]) -> CGRect {
        PinGeometry.initialFrame(
            size: Self.pinSize, thumbnail: Self.thumbnail, pins: pins,
            visibleFrame: Self.visibleFrame)
    }

    @Test("a pin starts at the bottom-right corner of the thumbnail and grows up and left")
    func initialFrameIsAnchoredAtTheThumbnail() {
        #expect(place([]) == CGRect(x: 891, y: 16, width: 605, height: 393))
    }

    @Test("a pin whose corner is where the new one goes makes it step 24 points up and left")
    func initialFrameSteps() {
        let first = place([])
        let second = place([first])
        #expect(second == CGRect(x: 867, y: 40, width: 605, height: 393))
        let third = place([first, second])
        #expect(third == CGRect(x: 843, y: 64, width: 605, height: 393))
    }

    @Test("a pin whose corner is 8 points away or more does not count")
    func initialFrameIgnoresDistantPins() {
        let base = place([])
        let near = base.offsetBy(dx: 7, dy: 0)
        let far = base.offsetBy(dx: 8, dy: 0)
        #expect(place([near]) == base.offsetBy(dx: -24, dy: 24))
        #expect(place([far]) == base)
        #expect(place([base.offsetBy(dx: 0, dy: -8)]) == base)
        #expect(place([base.offsetBy(dx: 3, dy: -3)]) == base.offsetBy(dx: -24, dy: 24))
    }

    @Test("the corners are compared, so a pin of another size at the same corner counts")
    func initialFrameComparesTheCorner() {
        let base = place([])
        let small = CGRect(x: base.maxX - 100, y: base.minY, width: 100, height: 60)
        #expect(place([small]) == base.offsetBy(dx: -24, dy: 24))
    }

    @Test("after six steps the pins no longer step, they pile up")
    func initialFrameStepsAtMostSixTimes() {
        var pins: [CGRect] = []
        for _ in 0..<7 {
            pins.append(place(pins))
        }
        let base = place([])
        #expect(pins[6] == base.offsetBy(dx: -144, dy: 144))
        #expect(place(pins) == pins[6])
    }

    @Test("a pin that would stand above the usable area is pulled down")
    func initialFrameStaysBelowTheMenuBar() {
        let tall = CGSize(width: 300, height: 900)
        let frame = PinGeometry.initialFrame(
            size: tall, thumbnail: Self.thumbnail,
            pins: [
                CGRect(x: 1196, y: 16, width: 300, height: 900),
                CGRect(x: 1172, y: 40, width: 300, height: 900),
            ],
            visibleFrame: Self.visibleFrame)
        #expect(frame.maxY == 950)
    }

    // MARK: Move

    @Test("a frame that is already allowed does not change")
    func constrainedKeepsAllowedFrames() {
        let frame = CGRect(x: 100, y: 100, width: 300, height: 200)
        #expect(PinGeometry.constrained(frame, to: Self.visibleFrame) == frame)
        // Mostly outside, but 48 points are inside on both axes.
        let edge = CGRect(x: 1464, y: -152, width: 300, height: 200)
        #expect(PinGeometry.constrained(edge, to: Self.visibleFrame) == edge)
    }

    @Test(
        "the top edge is never above the usable area, so a pin stays below the menu bar",
        arguments: [
            (
                CGRect(x: 100, y: 700, width: 300, height: 400),
                CGRect(x: 100, y: 550, width: 300, height: 400)
            ),
            (
                CGRect(x: 100, y: 950, width: 300, height: 400),
                CGRect(x: 100, y: 550, width: 300, height: 400)
            ),
            (
                CGRect(x: 100, y: 5000, width: 300, height: 100),
                CGRect(x: 100, y: 850, width: 300, height: 100)
            ),
        ])
    func constrainedTop(frame: CGRect, expected: CGRect) {
        #expect(PinGeometry.constrained(frame, to: Self.visibleFrame) == expected)
    }

    @Test(
        "at least 48 points of a pin stay inside the usable area on each axis",
        arguments: [
            // Too far right, left, below.
            (
                CGRect(x: 1500, y: 100, width: 300, height: 200),
                CGRect(x: 1464, y: 100, width: 300, height: 200)
            ),
            (
                CGRect(x: -290, y: 100, width: 300, height: 200),
                CGRect(x: -252, y: 100, width: 300, height: 200)
            ),
            (
                CGRect(x: 100, y: -190, width: 300, height: 200),
                CGRect(x: 100, y: -152, width: 300, height: 200)
            ),
            // Far away in both directions.
            (
                CGRect(x: 9000, y: -9000, width: 300, height: 200),
                CGRect(x: 1464, y: -152, width: 300, height: 200)
            ),
        ])
    func constrainedKeepsSomeOfThePinOnScreen(frame: CGRect, expected: CGRect) {
        #expect(PinGeometry.constrained(frame, to: Self.visibleFrame) == expected)
    }

    @Test("a pin smaller than 48 points keeps all of its small side inside")
    func constrainedSmallPins() {
        let frame = CGRect(x: 1490, y: 100, width: 30, height: 20)
        #expect(
            PinGeometry.constrained(frame, to: Self.visibleFrame)
                == CGRect(x: 1482, y: 100, width: 30, height: 20))
        let below = CGRect(x: 100, y: -19, width: 30, height: 20)
        #expect(
            PinGeometry.constrained(below, to: Self.visibleFrame)
                == CGRect(x: 100, y: 0, width: 30, height: 20))
    }

    @Test("the area of a display left of and below the main one has negative coordinates")
    func constrainedOnASecondaryDisplay() {
        let area = CGRect(x: -1920, y: -98, width: 1920, height: 1055)
        let frame = CGRect(x: -2400, y: 900, width: 400, height: 300)
        #expect(
            PinGeometry.constrained(frame, to: area)
                == CGRect(x: -2272, y: 657, width: 400, height: 300))
    }

    // MARK: Displays

    private static let main = PinGeometry.Display(
        frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 950))
    private static let external = PinGeometry.Display(
        frame: CGRect(x: 1512, y: -200, width: 1920, height: 1080),
        visibleFrame: CGRect(x: 1512, y: -200, width: 1920, height: 1055))

    @Test("the display of a point is the one whose frame has it, the menu bar included")
    func displayAtPoint() {
        let displays = [Self.main, Self.external]
        #expect(PinGeometry.display(at: CGPoint(x: 100, y: 500), in: displays) == Self.main)
        // In the menu bar: outside the usable area, inside the display.
        #expect(PinGeometry.display(at: CGPoint(x: 100, y: 970), in: displays) == Self.main)
        #expect(PinGeometry.display(at: CGPoint(x: 2000, y: 0), in: displays) == Self.external)
        // On the border between two displays, the right one owns the point.
        #expect(PinGeometry.display(at: CGPoint(x: 1512, y: 100), in: displays) == Self.external)
    }

    @Test("a point on no display belongs to the nearest one, and nowhere without displays")
    func displayAtPointOutside() {
        let displays = [Self.main, Self.external]
        #expect(PinGeometry.display(at: CGPoint(x: -50, y: 500), in: displays) == Self.main)
        // Above the main display, and above the external one: the main display is nearer.
        #expect(PinGeometry.display(at: CGPoint(x: 1500, y: 1000), in: displays) == Self.main)
        // Above the external display, but not above the main one.
        #expect(PinGeometry.display(at: CGPoint(x: 1600, y: 900), in: displays) == Self.external)
        #expect(PinGeometry.display(at: .zero, in: []) == nil)
    }

    // MARK: Display changes

    @Test("a pin that is where it can be stays where it is")
    func fittedKeepsAllowedPins() {
        let displays = [Self.main]
        let frame = CGRect(x: 100, y: 100, width: 605, height: 393)
        #expect(PinGeometry.fitted(frame, in: displays) == frame)
        let hanging = CGRect(x: 1464, y: -300, width: 605, height: 393)
        #expect(PinGeometry.fitted(hanging, in: displays) == hanging)
    }

    @Test("a pin on a display that went away moves, whole, into the nearest display")
    func fittedMovesPinsOfAWayDisplay() {
        let displays = [Self.main]
        // The external display was to the right: the pin comes in at the right edge.
        let right = CGRect(x: 2000, y: 100, width: 605, height: 393)
        #expect(
            PinGeometry.fitted(right, in: displays)
                == CGRect(x: 907, y: 100, width: 605, height: 393))
        // Below and to the left of the main display.
        let below = CGRect(x: -900, y: -600, width: 605, height: 393)
        #expect(
            PinGeometry.fitted(below, in: displays) == CGRect(x: 0, y: 0, width: 605, height: 393))
    }

    @Test("a pin on two displays belongs to the one it overlaps most")
    func fittedChoosesTheDisplayWithTheLargestOverlap() {
        let displays = [Self.main, Self.external]
        let frame = CGRect(x: 1400, y: 100, width: 605, height: 393)
        #expect(PinGeometry.fitted(frame, in: displays) == frame)
        // Too high for the external display, which takes all of it.
        let high = CGRect(x: 1700, y: 700, width: 605, height: 393)
        #expect(
            PinGeometry.fitted(high, in: displays)
                == CGRect(x: 1700, y: 462, width: 605, height: 393))
    }

    @Test("a pin larger than the usable area shrinks, keeping its shape, until it fits")
    func fittedShrinksPinsThatAreTooLarge() {
        let displays = [Self.main]
        let frame = CGRect(x: 100, y: 100, width: 1700, height: 850)
        let result = PinGeometry.fitted(frame, in: displays)
        #expect(abs(result.width - 1512) < 1e-9)
        #expect(abs(result.height - 756) < 1e-9)
        #expect(abs(result.width / result.height - 2) < 1e-9)
        #expect(Self.main.visibleFrame.contains(result))

        let tall = CGRect(x: 0, y: 0, width: 600, height: 1900)
        let shrunk = PinGeometry.fitted(tall, in: displays)
        #expect(abs(shrunk.height - 950) < 1e-9)
        #expect(Self.main.visibleFrame.contains(shrunk))
    }

    @Test("without a display nothing can be fitted")
    func fittedWithoutDisplays() {
        let frame = CGRect(x: 10, y: 10, width: 100, height: 100)
        #expect(PinGeometry.fitted(frame, in: []) == frame)
    }

    // MARK: Hand-off

    @Test("the hand-off from the thumbnail is animated only when the frames differ by 8 points")
    func handOffAnimation() {
        let from = CGRect(x: 1296, y: 16, width: 200, height: 130)
        #expect(!PinGeometry.needsHandOffAnimation(from: from, to: from))
        #expect(
            !PinGeometry.needsHandOffAnimation(from: from, to: from.insetBy(dx: -7.9, dy: -7.9)))
        #expect(PinGeometry.needsHandOffAnimation(from: from, to: from.insetBy(dx: -8, dy: -8)))
        #expect(PinGeometry.needsHandOffAnimation(from: from, to: from.offsetBy(dx: 0, dy: 8)))
        #expect(
            PinGeometry.needsHandOffAnimation(
                from: from, to: CGRect(x: 891, y: 16, width: 605, height: 393)))
    }

    @Test("the hand-off starts from the largest picture of the screenshot's shape in the thumbnail")
    func handOffStart() {
        let thumbnail = CGRect(x: 1296, y: 16, width: 200, height: 130)
        // The same shape: the thumbnail itself.
        #expect(
            PinGeometry.handOffStartFrame(
                thumbnail: thumbnail, imageSize: CGSize(width: 400, height: 260)) == thumbnail)
        // Wider than the thumbnail, which crops it: the whole width, less high, on the bottom.
        #expect(
            PinGeometry.handOffStartFrame(
                thumbnail: thumbnail, imageSize: CGSize(width: 1000, height: 250))
                == CGRect(x: 1296, y: 16, width: 200, height: 50))
        // Taller: the whole height, narrower, on the right.
        #expect(
            PinGeometry.handOffStartFrame(
                thumbnail: thumbnail, imageSize: CGSize(width: 100, height: 400))
                == CGRect(x: 1463.5, y: 16, width: 32.5, height: 130))
    }
}
