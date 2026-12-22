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

    @Test("an edge changes the width or the height of a pin, and nothing else")
    func edges() {
        #expect(PinGeometry.Edge.allCases.count == 4)
        #expect(PinGeometry.Edge.left.changesWidth)
        #expect(PinGeometry.Edge.right.changesWidth)
        #expect(!PinGeometry.Edge.top.changesWidth)
        #expect(!PinGeometry.Edge.bottom.changesWidth)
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

    private func place(
        _ pins: [CGRect], size: CGSize = CGSize(width: 605, height: 393),
        in visibleFrame: CGRect = CGRect(x: 0, y: 0, width: 1512, height: 950)
    ) -> CGRect {
        PinGeometry.initialFrame(size: size, pins: pins, visibleFrame: visibleFrame)
    }

    /// Whether two frames cover any area together, not counting the edges they share.
    private func overlap(_ a: CGRect, _ b: CGRect) -> Bool {
        let both = a.intersection(b)
        return !both.isNull && both.width > 0.01 && both.height > 0.01
    }

    @Test("the first pin goes to the top-right corner of the usable area, 16 points in")
    func initialFrameIsInTheTopRightCorner() {
        #expect(place([]) == CGRect(x: 891, y: 541, width: 605, height: 393))
        // A display whose area does not start at the origin.
        let secondary = CGRect(x: -1920, y: -98, width: 1920, height: 1055)
        #expect(
            place([], in: secondary) == CGRect(x: -621, y: 548, width: 605, height: 393))
    }

    @Test("the next pins go down the right edge, 12 points apart")
    func initialFrameGoesDown() {
        let first = place([])
        let second = place([first])
        #expect(second == CGRect(x: 891, y: 136, width: 605, height: 393))
        #expect(first.minY - second.maxY == PinGeometry.layoutGap)
    }

    @Test("when the right edge is full, the next pin starts a column to the left")
    func initialFrameStartsANewColumn() {
        var pins: [CGRect] = []
        for _ in 0..<4 {
            pins.append(place(pins))
        }
        #expect(pins[2] == CGRect(x: 274, y: 541, width: 605, height: 393))
        #expect(pins[3] == CGRect(x: 274, y: 136, width: 605, height: 393))
        #expect(pins[0].minX - pins[2].maxX == PinGeometry.layoutGap)
    }

    @Test("a place that was freed is used again before a new column is started")
    func initialFrameReusesAFreedPlace() {
        var pins: [CGRect] = []
        for _ in 0..<3 {
            pins.append(place(pins))
        }
        // The pin in the middle of the first column is unpinned.
        var withoutTheMiddleOne = pins
        withoutTheMiddleOne.remove(at: 1)
        #expect(place(withoutTheMiddleOne) == CGRect(x: 891, y: 136, width: 605, height: 393))
        // And the one at the very top.
        var withoutTheTopOne = pins
        withoutTheTopOne.remove(at: 0)
        #expect(place(withoutTheTopOne) == CGRect(x: 891, y: 541, width: 605, height: 393))
    }

    @Test("pins of any size keep apart from each other while there is room, and stay in the area")
    func initialFramesDoNotOverlap() {
        let sizes = [
            CGSize(width: 300, height: 200), CGSize(width: 200, height: 130),
            CGSize(width: 400, height: 260), CGSize(width: 64, height: 64),
            CGSize(width: 500, height: 80), CGSize(width: 150, height: 400),
        ]
        let area = Self.visibleFrame.insetBy(dx: 16, dy: 16)
        var pins: [CGRect] = []
        for index in 0..<12 {
            let frame = place(pins, size: sizes[index % sizes.count])
            #expect(area.contains(frame), "pin \(index): \(frame)")
            for (other, pin) in pins.enumerated() {
                #expect(!overlap(frame, pin), "pin \(index) over pin \(other)")
            }
            pins.append(frame)
        }
    }

    @Test("a pin that somebody moved is kept clear of, and so is the gap around it")
    func initialFrameAvoidsMovedPins() {
        // In the way of the top-right corner.
        let moved = CGRect(x: 1000, y: 700, width: 400, height: 200)
        let frame = place([moved])
        #expect(frame == CGRect(x: 891, y: 295, width: 605, height: 393))
        #expect(moved.minY - frame.maxY == PinGeometry.layoutGap)
        // Out of the way: nothing changes.
        #expect(place([CGRect(x: 100, y: 100, width: 300, height: 200)]) == place([]))
    }

    @Test("a place nearer than the gap to a pin is not free, though it does not touch the pin")
    func initialFrameKeepsTheGapToPinsThatAreNear() {
        // Six points to the left of where the first pin would go, so the pin goes under it.
        let left = CGRect(x: 585, y: 600, width: 300, height: 200)
        #expect(place([left]) == CGRect(x: 891, y: 195, width: 605, height: 393))
        // Six points below it, so the pin goes to the left of it.
        let below = CGRect(x: 1000, y: 400, width: 300, height: 135)
        #expect(place([below]) == CGRect(x: 383, y: 541, width: 605, height: 393))
        // A pin that is farther than the gap is no obstacle: 20 points to the left, and 20 points
        // below, of where the first pin would go.
        let farLeft = CGRect(x: 571, y: 600, width: 300, height: 200)
        #expect(place([farLeft]) == place([]))
        let farBelow = CGRect(x: 585, y: 421, width: 300, height: 100)
        #expect(place([farBelow]) == place([]))
    }

    @Test("pins on another display are no obstacle")
    func initialFrameIgnoresPinsOnOtherDisplays() {
        let elsewhere = CGRect(x: 2500, y: 600, width: 605, height: 393)
        #expect(place([elsewhere]) == place([]))
    }

    @Test("when nothing is free, the pins pile up from the corner, 24 points down and left each")
    func initialFrameCascades() {
        // A display that has room for one pin only.
        let small = CGRect(x: 0, y: 0, width: 700, height: 500)
        let first = place([], in: small)
        #expect(first == CGRect(x: 79, y: 91, width: 605, height: 393))
        let second = place([first], in: small)
        #expect(second == first.offsetBy(dx: -24, dy: -24))
        let third = place([first, second], in: small)
        #expect(third == first.offsetBy(dx: -48, dy: -48))
    }

    @Test("after six steps the pins no longer step")
    func initialFrameStepsAtMostSixTimes() {
        let small = CGRect(x: 0, y: 0, width: 700, height: 500)
        var pins: [CGRect] = []
        for _ in 0..<9 {
            pins.append(place(pins, in: small))
        }
        let first = pins[0]
        #expect(pins[6] == first.offsetBy(dx: -144, dy: -144))
        #expect(pins[7] == pins[6])
        #expect(pins[8] == pins[6])
    }

    @Test("a pin too large for the area is pulled into the display, below the menu bar")
    func initialFrameStaysBelowTheMenuBar() {
        let tall = place([], size: CGSize(width: 300, height: 940))
        #expect(tall.maxY <= 950)
        #expect(tall.maxX == 1496)
        let wide = place([], size: CGSize(width: 1500, height: 100))
        #expect(wide.maxY == 934)
        #expect(Self.visibleFrame.intersection(wide).width >= PinGeometry.keptOnDisplay)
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
        // Wider than the thumbnail, which crops it: the whole width, less high, in the middle.
        #expect(
            PinGeometry.handOffStartFrame(
                thumbnail: thumbnail, imageSize: CGSize(width: 1000, height: 250))
                == CGRect(x: 1296, y: 56, width: 200, height: 50))
        // Taller: the whole height, narrower, in the middle.
        #expect(
            PinGeometry.handOffStartFrame(
                thumbnail: thumbnail, imageSize: CGSize(width: 100, height: 400))
                == CGRect(x: 1379.75, y: 16, width: 32.5, height: 130))
    }

    // MARK: Arrival

    @Test("a pin that comes in place has exactly the frame it is given, and does not travel")
    func inPlaceKeepsTheFrame() {
        let frame = CGRect(x: 412.5, y: 233, width: 301, height: 187)

        let placement = PinGeometry.placement(
            for: .inPlace(frame), imageSize: CGSize(width: 301, height: 187), pins: [],
            visibleFrame: Self.visibleFrame)

        #expect(placement.frame == frame)
        #expect(placement.start == nil)
    }

    @Test("a pin in place is laid out by nobody: not by other pins, the display, or the sizes")
    func inPlaceIsNotLaidOut() {
        // Over another pin, as small as a pin never starts, half off the display and over the menu
        // bar, as large as the usable area, and larger than the display.
        let frames = [
            CGRect(x: 100, y: 100, width: 40, height: 20),
            CGRect(x: -50, y: 900, width: 400, height: 200),
            Self.visibleFrame,
            CGRect(x: 0, y: 0, width: 3000, height: 2000),
        ]
        let pins = [CGRect(x: 90, y: 90, width: 300, height: 200)]

        for frame in frames {
            let placement = PinGeometry.placement(
                for: .inPlace(frame), imageSize: frame.size, pins: pins,
                visibleFrame: Self.visibleFrame)
            #expect(placement.frame == frame, "\(frame)")
            #expect(placement.start == nil, "\(frame)")
        }
    }

    @Test("a pin in place is the frame, though its picture is larger than it is shown")
    func inPlaceDoesNotLookAtThePicture() {
        // The picture of a window that is shown at 60%: the pin is as large as it was shown.
        let shown = CGRect(x: 200, y: 300, width: 600, height: 400)

        let placement = PinGeometry.placement(
            for: .inPlace(shown), imageSize: CGSize(width: 1000, height: 667), pins: [],
            visibleFrame: Self.visibleFrame)

        #expect(placement.frame == shown)
    }

    @Test("a hand-off rests in the first free place, and starts from the shape of the picture")
    func handOffIsLaidOut() {
        let thumbnail = CGRect(x: 1296, y: 16, width: 200, height: 130)
        let image = CGSize(width: 400, height: 260)
        let size = PinGeometry.initialSize(imageSize: image, usable: Self.usable)
        let first = PinGeometry.initialFrame(size: size, pins: [], visibleFrame: Self.visibleFrame)

        let alone = PinGeometry.placement(
            for: .handOff(from: thumbnail), imageSize: image, pins: [],
            visibleFrame: Self.visibleFrame)
        let second = PinGeometry.placement(
            for: .handOff(from: thumbnail), imageSize: image, pins: [first],
            visibleFrame: Self.visibleFrame)

        #expect(alone.frame == first)
        #expect(
            alone.start == PinGeometry.handOffStartFrame(thumbnail: thumbnail, imageSize: image))
        #expect(
            second.frame
                == PinGeometry.initialFrame(
                    size: size, pins: [first], visibleFrame: Self.visibleFrame))
        #expect(second.frame != first)
    }

    @Test("a hand-off that has nowhere to travel to appears where it rests")
    func handOffThatDoesNotTravel() {
        let image = CGSize(width: 400, height: 260)
        let size = PinGeometry.initialSize(imageSize: image, usable: Self.usable)
        let rests = PinGeometry.initialFrame(size: size, pins: [], visibleFrame: Self.visibleFrame)

        let placement = PinGeometry.placement(
            for: .handOff(from: rests), imageSize: image, pins: [],
            visibleFrame: Self.visibleFrame)

        #expect(placement.frame == rests)
        #expect(placement.start == nil)
    }

    @Test("a hand-off of a picture that is large is made smaller, as every new pin was")
    func handOffShrinksALargePicture() {
        // A whole display of 1470 × 956 points: a pin that comes from a thumbnail is 605 × 393
        // (40% of the width), not as large as the picture.
        let thumbnail = CGRect(x: 1296, y: 16, width: 200, height: 130)

        let placement = PinGeometry.placement(
            for: .handOff(from: thumbnail), imageSize: CGSize(width: 1470, height: 956), pins: [],
            visibleFrame: Self.visibleFrame)

        #expect(placement.frame.size == CGSize(width: 605, height: 393))
    }
}
